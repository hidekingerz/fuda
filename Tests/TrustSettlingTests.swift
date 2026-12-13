import XCTest
@testable import fuda

/// 権限が変わった通知の直後は読まない。読むと、変更前の答えをつかんで持ち続けてしまう。
final class TrustSettlingTests: XCTestCase {
    private let start = ContinuousClock.now

    func testReadsEveryTimeWithoutNotification() {
        var settling = TrustSettling()
        var answer = true
        XCTAssertTrue(settling.value(now: start) { answer })
        answer = false
        XCTAssertFalse(settling.value(now: start + .seconds(1)) { answer })
    }

    func testRightAfterNotificationReturnsLastValueWithoutReading() {
        var settling = TrustSettling()
        var reads = 0
        XCTAssertTrue(settling.value(now: start) { reads += 1; return true })
        settling.permissionChanged(now: start + .seconds(1))
        // 取り消された直後。ここで読むと古い答え（許可）をつかむので、読まない。
        XCTAssertTrue(settling.value(now: start + .seconds(1) + .milliseconds(10)) { reads += 1; return false })
        XCTAssertEqual(reads, 1)
    }

    func testReadsAgainAfterWindow() {
        var settling = TrustSettling()
        XCTAssertTrue(settling.value(now: start) { true })
        settling.permissionChanged(now: start + .seconds(1))
        let later = start + .seconds(1) + TrustSettling.window
        XCTAssertFalse(settling.value(now: later) { false })
        // 読み直した値を覚える。
        settling.permissionChanged(now: later + .seconds(1))
        XCTAssertFalse(settling.value(now: later + .seconds(1)) { true })
    }

    func testReadsRightAfterNotificationIfNeverRead() {
        var settling = TrustSettling()
        settling.permissionChanged(now: start)
        XCTAssertTrue(settling.value(now: start) { true })
    }
}
