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
        XCTAssertEqual(a.next?.message, "my-app: can I run npm test?")
        send(&a, "PostToolUse", ["tool_name": "Read"])
        send(&a, "PostToolUse", bash.merging(["agent_id": "helper"]) { $1 })
        send(&a, "PostToolUse", session: "b", bash)
        XCTAssertNotNil(a.next)
        send(&a, "PostToolUse", bash)
        XCTAssertNil(a.next)
    }

    func testStopsAsSoonAsAnApprovedCommandStarts() {
        let command = #"cd app && echo "it's" > a.txt"#
        let wrapped = #"/bin/zsh -c source /snap.sh && eval 'cd app && echo "it'\\''s" > a.txt' < /dev/null"#
        var a = Alerts()
        a.handle(["session_id": "a", "hook_event_name": "PermissionRequest", "tool_name": "Bash", "tool_input": ["command": command]],
                 home: "term", claude: 50, front: "browser")
        a.check(Processes(running: [(parent: 51, command: wrapped), (parent: 50, command: "/bin/zsh -c other")]))
        XCTAssertNotNil(a.next)
        a.check(Processes(running: [(parent: 50, command: wrapped)]))
        XCTAssertNil(a.next)
    }

    func testForgetsSessionsThatDied() {
        var a = Alerts()
        a.handle(["session_id": "a", "hook_event_name": "Stop"], home: "term", claude: 50, front: "browser")
        a.removeDead { _ in true }
        XCTAssertNotNil(a.next)
        a.removeDead { _ in false }
        XCTAssertNil(a.next)
    }

    func testQuietWhenYouAreAlreadyThere() {
        var a = Alerts()
        send(&a, "Stop", front: "term")
        XCTAssertNil(a.next)
        send(&a, "Stop")
        a.opened("term")
        XCTAssertNil(a.next)
        send(&a, "Stop", home: nil)
        a.opened(nil)
        XCTAssertNotNil(a.next)
    }

    func testBlockedSessionsGoFirstAndNewPromptClearsOnlyItsOwn() {
        var a = Alerts()
        send(&a, "Stop", session: "b")
        send(&a, "PermissionRequest", bash)
        XCTAssertEqual(a.next?.session, "a")
        send(&a, "UserPromptSubmit")
        XCTAssertEqual(a.next?.session, "b")
    }

    func testNotDoneWhileHelpersRun() {
        var a = Alerts()
        send(&a, "Stop", ["background_tasks": [["type": "subagent"]]])
        XCTAssertNil(a.next)
        send(&a, "Stop", ["background_tasks": [["type": "shell"]]])
        XCTAssertEqual(a.next?.reason, .done)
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
        XCTAssertEqual(try Hooks.edit(once, connect: false), mine)
        XCTAssertThrowsError(try Hooks.edit("{ broken", connect: true))
    }
}
