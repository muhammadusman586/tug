import AppKit

let arguments = CommandLine.arguments
if let flag = arguments.firstIndex(of: "--preview"), arguments.count > flag + 1 {
    try preview(to: URL(fileURLWithPath: arguments[flag + 1]))
} else if arguments.contains("--connect") {
    try Hooks.prepare()
    try Hooks.setConnected(true)
} else if arguments.contains("--disconnect") {
    try Hooks.setConnected(false)
} else {
    let app = NSApplication.shared, delegate = App()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
