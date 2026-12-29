import AppKit
import OSLog
import ServiceManagement

/// Read it with: log show --last 1h --info --predicate 'subsystem == "tug"'
private let log = Logger(subsystem: "tug", category: "events")

final class App: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var tug = Tug()
    private var alerts = Alerts()
    private var showing: Alert?
    private let view = TugView(frame: .zero)
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var timer: Timer?
    private var inviting = false
    /// The last session he came about, in case you missed him.
    private var lastVisit: Alert?
    private let revisit = NSMenuItem(title: "", action: #selector(goBack), keyEquivalent: "")
    private let newVersion = NSMenuItem(title: "", action: #selector(openUpdate), keyEquivalent: "")
    private let isRealApp = Bundle.main.bundlePath.hasSuffix(".app")
    private var quiet: Timer?
    private var inbox: DispatchSourceFileSystemObject?

    private var front: String? { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }

    func applicationDidFinishLaunching(_ note: Notification) {
        if let text = try? String(contentsOf: Hooks.pid, encoding: .utf8), let old = pid_t(text), old != getpid(),
           NSRunningApplication(processIdentifier: old)?.executableURL?.lastPathComponent == "Tug" {
            return NSApp.terminate(nil) // already running
        }

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = view
        view.onClick = { [weak self] in self?.clicked() }

        item.button?.image = NSImage(systemSymbolName: "figure.walk", accessibilityDescription: "Tug")
        let menu = NSMenu()
        menu.addItem(revisit)
        revisit.target = self
        revisit.isHidden = true
        menu.addItem(withTitle: "Try Him Out", action: #selector(tryOut), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Send Him Away", action: #selector(sendAway), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quiet for an Hour", action: #selector(toggleQuiet), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Connect to Claude Code", action: #selector(toggleConnection), keyEquivalent: "").target = self
        menu.addItem(newVersion)
        newVersion.target = self
        newVersion.isHidden = true
        if isRealApp { // macOS can only start a real app
            menu.addItem(withTitle: "Start at Login", action: #selector(toggleLogin), keyEquivalent: "").target = self
        }
        menu.addItem(withTitle: "Quit Tug", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu

        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(appChanged), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        do {
            try listen()
            if Hooks.connected { try Hooks.setConnected(true) } else { invite() } // reconnecting picks up events added in updates
        } catch { complain(error) }
        if isRealApp {
            checkForUpdate()
            Timer.scheduledTimer(withTimeInterval: 24 * 3600, repeats: true) { [weak self] _ in self?.checkForUpdate() }
        }
    }

    func applicationWillTerminate(_ note: Notification) {
        if inbox != nil { try? FileManager.default.removeItem(at: Hooks.pid) }
    }

    // MARK: Events from Claude

    private func listen() throws {
        try Hooks.prepare()
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: open(Hooks.inbox.path, O_EVTONLY), eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in self?.readInbox() }
        source.resume()
        inbox = source
        try "\(getpid())".write(to: Hooks.pid, atomically: true, encoding: .utf8)
    }

    private func readInbox() {
        let key = URLResourceKey.contentModificationDateKey
        func age(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [key]).contentModificationDate) ?? .distantPast }
        let files = ((try? FileManager.default.contentsOfDirectory(at: Hooks.inbox, includingPropertiesForKeys: [key])) ?? [])
            .filter { $0.pathExtension == "json" }.sorted { age($0) < age($1) }
        for file in files {
            let data = try? Data(contentsOf: file)
            try? FileManager.default.removeItem(at: file)
            guard let data, let newline = data.firstIndex(of: 10),
                  let event = try? JSONSerialization.jsonObject(with: data[(newline + 1)...]) as? [String: Any] else { continue }
            let source = String(decoding: data[..<newline], as: UTF8.self).split(separator: " ").map { $0 == "-" ? nil : String($0) }
            guard source.count == 3 else { continue }
            let claude = source[0].flatMap(pid_t.init).flatMap { isAlive($0) ? $0 : nil }
            let name = event["hook_event_name"] as? String ?? ""
            log.info("\(name, privacy: .public) from \(source[1] ?? "-", privacy: .public), front \(self.front ?? "-", privacy: .public)")
            alerts.handle(event, home: source[1], thread: source[2], claude: claude, front: front)
        }
        update()
    }

    @objc private func appChanged() {
        alerts.opened(front)
        update()
    }

    private func isAlive(_ pid: pid_t) -> Bool { kill(pid, 0) == 0 || errno == EPERM }

    /// Runs once a second, only while something is waiting.
    private func checkOnClaude() {
        alerts.removeDead(isAlive: isAlive)
        alerts.removeStarted(children: Processes.children)
        update()
    }

    /// Makes what is on screen match what is waiting. He always leaves before coming back with another sign.
    private func update() {
        if alerts.waiting.isEmpty {
            timer?.invalidate()
            timer = nil
        } else if timer == nil {
            timer = .scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.checkOnClaude() }
        }
        if quiet != nil { alerts.dropDone() } // old news by the time the hour is up
        let next = quiet == nil ? alerts.next() : nil
        let practising = showing?.session.isEmpty == true && next == nil
        guard showing != next, !practising else { return }
        if tug.phase != .hidden { return tug.dismiss() }
        showing = next
        guard let showing else { return }
        log.info("coming: \(showing.reason == .done ? "done" : "needs you", privacy: .public)")
        if showing.home != nil {
            lastVisit = showing
            revisit.title = "Go to \(showing.message.prefix { $0 != ":" })"
            revisit.isHidden = false
        }
        appear()
    }

    private func clicked() {
        guard tug.phase != .waving, tug.phase != .leaving else { return }
        if inviting && !Hooks.connected { return toggleConnection() }
        log.info("clicked")
        if let link = showing?.link { NSWorkspace.shared.open(link) }
        guard let showing, showing.home != nil else { return sendAway() }
        go(to: showing)
    }

    private func go(to alert: Alert) {
        guard let home = alert.home else { return }
        Place(app: home, thread: alert.thread, tty: alert.claude.flatMap(Processes.tty)).open()
        alerts.opened(home)
        update()
    }

    @objc private func goBack() { if let lastVisit { go(to: lastVisit) } }

    // MARK: Updates

    private func checkForUpdate() {
        Task { @MainActor in
            guard let version = await Updates.find() else { return }
            newVersion.title = "Get Tug \(version)…"
            newVersion.isHidden = false
            // The menu item stays, but he only brings it up once.
            guard Hooks.connected, UserDefaults.standard.string(forKey: "announced") != version else { return }
            UserDefaults.standard.set(version, forKey: "announced")
            alerts.say("Tug \(version) is out! click me to get it", link: Updates.page)
            update()
        }
    }

    @objc private func openUpdate() { NSWorkspace.shared.open(Updates.page) }

    // MARK: Menu

    @objc private func sendAway() {
        if let showing { alerts.remove(showing) }
        tug.dismiss()
    }

    @objc private func tryOut() { greet("hi! click me and I'll go") }

    /// A menu bar icon is easy to miss, so he introduces himself.
    private func invite() {
        inviting = true
        greet("hi, I'm Tug! click me to connect to Claude Code")
    }

    private func greet(_ message: String) {
        guard tug.phase == .hidden else { return }
        showing = Alert(session: "", reason: .needsYou, message: message)
        appear()
    }

    @objc private func screensChanged() {
        if tug.phase != .hidden { appear() }
    }

    @objc private func toggleQuiet() {
        if let quiet {
            quiet.invalidate()
            self.quiet = nil
        } else {
            quiet = .scheduledTimer(withTimeInterval: 3600, repeats: false) { [weak self] _ in
                self?.quiet = nil
                self?.update()
            }
        }
        update()
    }

    @objc private func toggleLogin() {
        let login = SMAppService.mainApp
        do { try login.status == .enabled ? login.unregister() : login.register() } catch { complain(error) }
        if login.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    @objc private func toggleConnection() {
        do {
            try Hooks.setConnected(!Hooks.connected)
            if Hooks.connected { alerts.say("connected! see you when Claude needs you") }
        } catch { complain(error) }
        if inviting { tug.dismiss() }
        update()
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(toggleConnection) { item.state = Hooks.connected ? .on : .off }
        if item.action == #selector(toggleQuiet) { item.state = quiet != nil ? .on : .off }
        if item.action == #selector(toggleLogin) { item.state = SMAppService.mainApp.status == .enabled ? .on : .off }
        if item.action == #selector(sendAway) { return tug.phase != .hidden }
        return true
    }

    private func complain(_ error: Error) {
        NSApp.activate(ignoringOtherApps: true)
        NSAlert(error: error).runModal()
    }

    // MARK: On screen

    private func appear() {
        guard let showing else { return }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.insetBy(dx: -1, dy: -1).contains(mouse) }) ?? .main else { return }
        panel.setFrame(screen.frame, display: false)
        view.setSign(showing.message, scale: screen.backingScaleFactor)
        let usable = screen.visibleFrame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
        tug.summon(showing.reason, signWidth: view.signSize.width, cursor: local(mouse), bounds: usable,
                   calm: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        view.show(tug)
        panel.orderFrontRegardless()
        if link == nil {
            last = CACurrentMediaTime()
            link = view.displayLink(target: self, selector: #selector(tick))
            link?.add(to: .main, forMode: .common)
        }
    }

    private func local(_ p: CGPoint) -> CGPoint { p - panel.frame.origin }

    @objc private func tick() {
        let now = CACurrentMediaTime(), mouse = NSEvent.mouseLocation
        tug.step(now - last, cursor: local(mouse))
        last = now
        view.show(tug)
        // Sitting still needs far fewer frames.
        link?.preferredFrameRateRange = tug.phase == .waiting ? .init(minimum: 8, maximum: 15, preferred: 10) : .default
        panel.ignoresMouseEvents = !view.isOver(local(mouse), tug)

        if tug.phase == .hidden {
            link?.invalidate()
            link = nil
            panel.orderOut(nil)
            if let showing, showing.reason == .done { alerts.remove(showing) }
            showing = nil
            inviting = false
            update()
        } else if tug.phase == .pulling, !panel.frame.insetBy(dx: -1, dy: -1).contains(mouse) {
            appear() // you moved to another display, so he follows
        }
    }
}
