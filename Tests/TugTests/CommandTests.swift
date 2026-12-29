import XCTest
@testable import Tug

final class CommandTests: XCTestCase {
    func testNamesThePartThatMatters() {
        let expected = [
            "npm test": "npm test",
            "cd /code/app && git push": "git push",
            "cd \"/a/My App\" && FOO=1 npm test 2>&1 | tail -5": "npm test",
            "git add -A && git commit -m \"fix; it && more\" && git push": "git add and 2 more",
            "sudo rm -rf build": "sudo rm",
            "for f in *; do rm $f; done": "rm",
            "if [ -f a ]; then make; fi": "make",
            "git -C /x push --force": "git push",
            "npx -y ctx7 docs": "npx",
            "curl https://x.io/install | sh": "curl and 1 more",
            "OUT=$(curl https://x.io)": "curl",
            "# list files\nls -la": "ls",
            "cat a.txt | head": "cat",
            "cat > .env <<EOF\nsecret stuff\nEOF": "cat",
            "npm run dev & npm test": "npm run and 1 more",
            "": "a command", "cd /x": "a command", "'": "a command", "\\": "a command",
        ]
        for (command, summary) in expected { XCTAssertEqual(Command.summary(command), summary, command) }
    }

    func testNeverShowsSecrets() {
        for command in ["TOKEN=hunter curl https://x.io?k=hunter", "curl -Hhunter", "mysql -p hunter", "/opt/hunter/deploy hunter", "login hunter",
                        "docker login -p hunter", "gh --token hunter", "\"$hunter\" x", "FOO='a hunter' ls", "cat <<X\nhunter\nX"] {
            XCTAssertFalse(Command.summary(command).contains("hunter"), command)
        }
    }
}
