import XCTest
@testable import PocketChess

final class ChessEngineSmokeTests: XCTestCase {
    func testProjectLoads() {
        XCTAssertEqual(ChessPosition.startFEN.hasPrefix("rnbqkbnr"), true)
    }
}
