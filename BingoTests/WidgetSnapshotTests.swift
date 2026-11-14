import XCTest
@testable import Bingo

final class WidgetSnapshotTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testStoreOnlyReportsRealChanges() {
        let snap = WidgetSnapshot(title: "Sample", year: 2027, squares: Fixtures.card(done: [0, 1]))
        XCTAssertTrue(WidgetSnapshot.store(snap, in: dir))
        XCTAssertFalse(WidgetSnapshot.store(snap, in: dir), "unchanged card shouldn't reload widgets")
        XCTAssertEqual(WidgetSnapshot.load(from: dir), snap)

        var changed = snap
        changed.squares[2].status = .completed
        XCTAssertTrue(WidgetSnapshot.store(changed, in: dir))

        XCTAssertTrue(WidgetSnapshot.store(nil, in: dir))
        XCTAssertNil(WidgetSnapshot.load(from: dir))
        XCTAssertFalse(WidgetSnapshot.store(nil, in: dir))
    }

    func testNoAppGroupMeansNoWrite() {
        XCTAssertFalse(WidgetSnapshot.store(.sample, in: nil))
        XCTAssertNil(WidgetSnapshot.load(from: nil))
    }

    func testRejectsMalformedFile() throws {
        let bad = WidgetSnapshot(title: "Sample", year: 2027, squares: [SquareState()])
        try JSONEncoder().encode(bad).write(to: dir.appendingPathComponent(WidgetSnapshot.fileName))
        XCTAssertNil(WidgetSnapshot.load(from: dir))
    }

    func testSampleAndHints() {
        XCTAssertEqual(WidgetSnapshot.sample.squares.count, BingoRules.squareCount)
        let snap = WidgetSnapshot(title: "Sample", year: 2027, squares: Fixtures.card(done: [0, 1, 2]))
        XCTAssertTrue(snap.oneAwayTitles.contains(snap.squares[3].title))
        XCTAssertEqual(snap.stats.completed, 3)
    }
}
