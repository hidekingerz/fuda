import AppKit
import SwiftUI
import XCTest
@testable import fuda

/// ヘッダーの右のボタン（並び順、スニペットの追加）の中身の大きさ（#76）。
/// アイコンの絵の外を押して動くかは、ここでは確かめていない。窓の外で合成したクリックは、SwiftUI のボタンに届かないため。
@MainActor
final class PanelHeaderButtonTests: XCTestCase {
    /// ボタンの大きさは 24 × 24。アイコンの絵（約 16pt）より広い。
    func testButtonIsAtLeast24PointsSquare() {
        let host = NSHostingView(rootView: Button {} label: { HeaderIcon(systemName: "plus") }.buttonStyle(.plain))
        XCTAssertEqual(host.fittingSize.width, HeaderIcon.hitSize)
        XCTAssertEqual(host.fittingSize.height, HeaderIcon.hitSize)
        XCTAssertGreaterThanOrEqual(HeaderIcon.hitSize, 24)
    }
}
