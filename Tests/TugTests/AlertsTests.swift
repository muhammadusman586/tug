import XCTest
@testable import Tug

final class AlertsTests: XCTestCase {
    private func send(_ alerts: inout Alerts, _ name: String, session: String = "a", home: String? = "term", front: String = "browser", _ extra: [String: Any] = [:]) {
        var event: [String: Any] = ["session_id": session, "hook_event_name": name, "cwd": "/code/my-app"]
        event.merge(extra) { $1 }
        alerts.handle(event, home: home, front: front)
    }
    private let bash: [String: Any] = ["tool_name": "Bash", "tool_input": ["command": "npm test"]]

    func testPermissionWaitsUntilThatToolRuns() {
        var a = Alerts()
        send(&a, "PermissionRequest", bash)
        XCTAssertEqual(a.next()?.message, "my-app: can I run npm test?")
        send(&a, "PostToolUse", ["tool_name": "Read"])
        send(&a, "PostToolUse", bash.merging(["agent_id": "helper"]) { $1 })
        send(&a, "PostToolUse", session: "b", bash)
        XCTAssertNotNil(a.next())
        send(&a, "PostToolUse", bash)
        XCTAssertNil(a.next())
    }

    func testStopsAsSoonAsAnApprovedCommandStarts() {
        let command = #"cd app && echo "it's" > a.txt"#
        let wrapped = #"/bin/zsh -c source /snap.sh && eval 'cd app && echo "it'\\''s" > a.txt' < /dev/null"#
        var a = Alerts()
        a.handle(["session_id": "a", "hook_event_name": "PermissionRequest", "tool_name": "Bash", "tool_input": ["command": command]],
                 home: "term", claude: 50, front: "browser")
        a.removeStarted { pid in [(parent: 51, command: wrapped), (parent: 50, command: "/bin/zsh -c other")].filter { $0.parent == pid }.map(\.command) }
        XCTAssertNotNil(a.next())
        a.removeStarted { pid in [(parent: 50, command: wrapped)].filter { $0.parent == pid }.map(\.command) }
        XCTAssertNil(a.next())
    }

    func testReadsRealChildProcesses() throws {
        let command = "sleep 5\n: second \"line\" é"
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sh")
        child.arguments = ["-c", command]
        try child.run()
        defer { child.terminate() }
        usleep(200_000)
        let children = Processes.children(of: getpid())
        XCTAssertTrue(Processes.isRunning(command, in: children))
        XCTAssertFalse(Processes.isRunning("npm test", in: children))
        XCTAssertEqual(Processes.children(of: 999_999), [])
    }

    func testStopsWhenYouSayNo() {
        var a = Alerts()
        send(&a, "PermissionRequest", bash)
        send(&a, "PostToolBatch", ["agent_id": "helper"])
        XCTAssertNotNil(a.next())
        send(&a, "PostToolBatch")
        XCTAssertNil(a.next())
    }

    func testParallelRequestsAreSeparate() {
        var a = Alerts()
        send(&a, "PermissionRequest", bash)
        send(&a, "PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": "git push"]])
        send(&a, "PostToolUse", bash)
        XCTAssertEqual(a.next()?.message, "my-app: can I run git push?")
    }

    func testRemindsYouIfYouLookedButDidNotAnswer() {
        let now = Date()
        for front in ["term", "browser"] {
            var a = Alerts()
            a.handle(["session_id": "a", "hook_event_name": "PermissionRequest"].merging(bash) { $1 }, home: "term", front: front, now: now)
            a.handle(["session_id": "b", "hook_event_name": "Stop"], home: "term", front: front, now: now)
            a.opened("term", now: now)
            XCTAssertNil(a.next(at: now + 59))
            XCTAssertEqual(a.next(at: now + 61)?.session, "a")
        }
    }

    func testForgetsSessionsThatDied() {
        var a = Alerts()
        a.handle(["session_id": "a", "hook_event_name": "Stop"], home: "term", claude: 50, front: "browser")
        a.removeDead { _ in true }
        XCTAssertNotNil(a.next())
        a.removeDead { _ in false }
        XCTAssertNil(a.next())
    }

    func testQuietWhenYouAreAlreadyThere() {
        var a = Alerts()
        send(&a, "Stop", front: "term")
        XCTAssertNil(a.next())
        send(&a, "Stop")
        a.opened("term")
        XCTAssertNil(a.next())
        send(&a, "Stop", home: nil)
        a.opened(nil)
        XCTAssertNotNil(a.next())
    }

    func testBlockedSessionsGoFirstAndNewPromptClearsOnlyItsOwn() {
        var a = Alerts()
        send(&a, "Stop", session: "b")
        send(&a, "PermissionRequest", bash)
        XCTAssertEqual(a.next()?.session, "a")
        send(&a, "UserPromptSubmit")
        XCTAssertEqual(a.next()?.session, "b")
    }

    func testNotDoneWhileHelpersRun() {
        var a = Alerts()
        send(&a, "Stop", ["background_tasks": [["type": "subagent"]]])
        XCTAssertNil(a.next())
        send(&a, "Stop", ["background_tasks": [["type": "shell"]]])
        XCTAssertEqual(a.next()?.reason, .done)
    }

    func testConnectKeepsEverythingElseAndDisconnectUndoesIt() throws {
        let mine = """
        {
          "zebra": 1,
          "hooks": {
            "Stop": [
              {
                "hooks": [
                  {
                    "type": "command",
                    "command": "other"
                  }
                ]
              }
            ]
          },
          "apple": "a/b"
        }

        """
        let once = try Hooks.edit(mine, connect: true)
        XCTAssertTrue(once.contains("\"other\"") && once.contains("/Tug/hook"))
        XCTAssertEqual(try Hooks.edit(once, connect: true), once)
        let outdated = once.replacingOccurrences(of: "PostToolBatch", with: "Retired")
        let updated = try Hooks.edit(outdated, connect: true)
        XCTAssertTrue(updated.contains("PostToolBatch") && !updated.contains("Retired"))
        let compact = #"{"hooks":{"Stop":[]},"a":1}"#
        XCTAssertEqual(try Hooks.edit(compact, connect: false), compact)
        XCTAssertEqual(try Hooks.edit(once, connect: false), mine)
        XCTAssertThrowsError(try Hooks.edit("{ broken", connect: true))
    }
}
