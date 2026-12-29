import XCTest
@testable import Tug

final class TugTests: XCTestCase {
    let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)

    private func run(_ tug: inout Tug, _ seconds: Double, cursor: CGPoint) {
        for _ in 0..<Int(seconds * 60) { tug.step(1 / 60, cursor: cursor) }
    }

    func testReachesTheCursorFromAnywhereWithRoomForHisSign() {
        for x in stride(from: 0, through: 1440, by: 40) {
            let cursor = CGPoint(x: CGFloat(x), y: 500)
            var tug = Tug()
            tug.summon(.needsYou, signWidth: 214, cursor: cursor, bounds: screen)
            run(&tug, 6, cursor: cursor)
            XCTAssertEqual(tug.phase, .pulling, "cursor at \(x)")
            XCTAssertTrue(screen.minX...screen.maxX ~= tug.x - tug.facing * 200, "sign cut off, cursor at \(x)")
        }
    }

    func testHoldsStillWhenYouComeToClickHimThenLeaves() {
        var tug = Tug()
        tug.summon(.needsYou, signWidth: 214, cursor: CGPoint(x: 600, y: 500), bounds: screen)
        run(&tug, 6, cursor: CGPoint(x: 600, y: 500))
        let spot = tug.x
        run(&tug, 1, cursor: CGPoint(x: spot, y: 50))
        XCTAssertEqual(tug.x, spot)
        tug.dismiss()
        run(&tug, 6, cursor: CGPoint(x: spot, y: 50))
        XCTAssertEqual(tug.phase, .hidden)
    }

    func testIsDraggedWhenTheCursorRunsAway() {
        var tug = Tug()
        tug.summon(.needsYou, signWidth: 214, cursor: CGPoint(x: 400, y: 500), bounds: screen)
        run(&tug, 6, cursor: CGPoint(x: 400, y: 500))
        run(&tug, 3, cursor: CGPoint(x: 1300, y: 500))
        XCTAssertEqual(abs(1300 - tug.x), Tug.ropeReach, accuracy: 2)
    }

    func testSitsDownWhenIgnored() {
        let cursor = CGPoint(x: 600, y: 500)
        var tug = Tug()
        tug.summon(.needsYou, signWidth: 214, cursor: cursor, bounds: screen)
        run(&tug, 30, cursor: cursor)
        XCTAssertEqual(tug.phase, .pulling)
        run(&tug, 40, cursor: cursor)
        XCTAssertEqual(tug.phase, .waiting)
        tug.dismiss()
        run(&tug, 6, cursor: cursor)
        XCTAssertEqual(tug.phase, .hidden)
    }

    func testReduceMotionNeverMovesHim() {
        for reason in [Tug.Reason.needsYou, .done] {
            var tug = Tug()
            tug.summon(reason, signWidth: 214, cursor: CGPoint(x: 600, y: 500), bounds: screen, calm: true)
            let spot = tug.x
            XCTAssertTrue(screen.minX...screen.maxX ~= spot)
            run(&tug, 3, cursor: CGPoint(x: 1300, y: 500))
            XCTAssertEqual(tug.x, spot)
            tug.dismiss()
            XCTAssertEqual(tug.phase, .hidden)
        }
    }

    func testDoneLeavesByItself() {
        var tug = Tug()
        tug.summon(.done, signWidth: 120, cursor: CGPoint(x: 700, y: 500), bounds: screen)
        run(&tug, 3, cursor: .zero)
        XCTAssertEqual(tug.phase, .showing)
        run(&tug, 20, cursor: CGPoint(x: tug.x + 50, y: 80))
        XCTAssertEqual(tug.phase, .showing, "he waits while you reach for him")
        run(&tug, 5, cursor: CGPoint(x: 700, y: 800))
        XCTAssertEqual(tug.phase, .hidden)
    }
}
