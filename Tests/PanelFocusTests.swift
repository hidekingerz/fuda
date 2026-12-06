import XCTest
@testable import fuda

@MainActor
final class PanelFocusTests: XCTestCase {
    private let shownAt = Date(timeIntervalSinceReferenceDate: 1000)

    /// 開いた直後にキーを失ったのは、ほかのアプリの切り替えとみなして閉じない（tatami のピッカーが元のアプリを戻す場合）。
    func testKeyLossRightAfterShowIsReclaimed() {
        XCTAssertTrue(PanelController.shouldReclaimKey(shownAt: shownAt, now: shownAt.addingTimeInterval(0.03)))
        XCTAssertTrue(PanelController.shouldReclaimKey(shownAt: shownAt, now: shownAt.addingTimeInterval(0.49)))
    }

    /// しばらく経ってからキーを失ったのは、利用者がほかへ移ったので閉じる。
    func testKeyLossAfterGraceCloses() {
        XCTAssertFalse(PanelController.shouldReclaimKey(shownAt: shownAt, now: shownAt.addingTimeInterval(0.5)))
        XCTAssertFalse(PanelController.shouldReclaimKey(shownAt: shownAt, now: shownAt.addingTimeInterval(5)))
    }

    /// 開いていないとき（shownAt が nil）は取り戻さない。
    func testNotShownIsNotReclaimed() {
        XCTAssertFalse(PanelController.shouldReclaimKey(shownAt: nil, now: shownAt))
    }
}
