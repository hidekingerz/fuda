import AppKit
import XCTest
@testable import fuda

/// メニューに出す権限の状態が、今の状態に追いつくか。
@MainActor
final class AccessibilityStatusTests: XCTestCase {
    /// 許可の状態を外から変えられる、OS の代わり。
    private final class FakeTrust: @unchecked Sendable {
        var isTrusted: Bool
        init(_ isTrusted: Bool) { self.isTrusted = isTrusted }
    }

    func testStartsWithCurrentState() {
        XCTAssertTrue(AccessibilityStatus(readTrust: { true }).isTrusted)
        XCTAssertFalse(AccessibilityStatus(readTrust: { false }).isTrusted)
    }

    func testRefreshReadsAgain() {
        let trust = FakeTrust(true)
        let status = AccessibilityStatus(readTrust: { trust.isTrusted })
        trust.isTrusted = false
        XCTAssertTrue(status.isTrusted, "読み直すまでは前の状態のまま")
        status.refresh()
        XCTAssertFalse(status.isTrusted)
    }

    /// メニューを開いたら、メニューが出る前に（通知の中で）読み直す。
    func testOpeningMenuRefreshesBeforeMenuAppears() {
        let trust = FakeTrust(true)
        let status = AccessibilityStatus(readTrust: { trust.isTrusted })
        trust.isTrusted = false
        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: NSMenu())
        XCTAssertFalse(status.isTrusted)
    }

    /// 権限が変わった通知の直後は読まない。通知は変更が反映される少し前に届くので、
    /// すぐ読むと変更前の答えをつかむ。少し待ってから読み直す。
    func testPermissionChangeIsReadAfterSettling() async throws {
        let trust = FakeTrust(true)
        let status = AccessibilityStatus(readTrust: { trust.isTrusted }, settleDelay: .milliseconds(50))
        trust.isTrusted = false
        status.permissionDidChange()
        XCTAssertTrue(status.isTrusted, "通知の直後は読まない")
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertFalse(status.isTrusted)
    }

    /// 未許可のあいだは通知を待たずに読み直し、許可されたら追いつく。
    func testPollsUntilTrusted() async throws {
        let trust = FakeTrust(false)
        let status = AccessibilityStatus(readTrust: { trust.isTrusted }, pollInterval: .milliseconds(20))
        trust.isTrusted = true
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(status.isTrusted)
    }
}
