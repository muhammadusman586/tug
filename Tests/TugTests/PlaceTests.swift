import XCTest
@testable import Tug

final class PlaceTests: XCTestCase {
    func testThreadLinks() {
        let t3 = Place(app: "com.t3tools.t3code", thread: "abc-1")
        XCTAssertEqual(t3.threadLink(environment: "env-2")?.absoluteString, "t3code://threads/env-2/abc-1")
        XCTAssertNil(t3.threadLink(environment: nil))
        XCTAssertNil(Place(app: "com.t3tools.t3code", thread: "a/../b?x").threadLink(environment: "env"))
        XCTAssertNil(Place(app: "com.apple.Terminal", thread: "abc-1").threadLink(environment: "env"))
    }

    func testNewVersions() {
        func newer(_ tag: String) -> String? { Updates.newer(than: "0.9.0", in: Data(#"{"tag_name":"\#(tag)"}"#.utf8)) }
        XCTAssertEqual(newer("v0.10.0"), "0.10.0")
        XCTAssertNil(newer("v0.9.0"))
        XCTAssertNil(newer("v0.8.1"))
        XCTAssertNil(newer("v9 click evil.example"))
        XCTAssertNil(Updates.newer(than: "0.9.0", in: Data("rate limited".utf8)))
    }

    func testFindsTheTerminalOfAProcess() throws {
        let child = Process() // script(1) gives its command a real terminal
        child.executableURL = URL(fileURLWithPath: "/usr/bin/script")
        child.arguments = ["-q", "/dev/null", "/bin/sh", "-c", "echo $$ $(tty); sleep 5"]
        let out = Pipe()
        child.standardOutput = out
        child.standardInput = Pipe()
        try child.run()
        defer { child.terminate() }
        let words = String(decoding: out.fileHandleForReading.availableData, as: UTF8.self).split(whereSeparator: \.isWhitespace).map(String.init)
        let i = try XCTUnwrap(words.firstIndex { $0.hasPrefix("/dev/") }, "\(words)")
        let digits = String(words[i - 1].filter(\.isNumber))
        XCTAssertEqual(Processes.tty(of: try XCTUnwrap(pid_t(digits))), words[i])
    }
}
