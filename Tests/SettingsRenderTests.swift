import AppKit
import SwiftUI
import XCTest
@testable import fuda

/// 設定の各タブを画像に描き出す。割り付けを目で確かめるのに使う。
/// `TEST_RUNNER_FUDA_RENDER_DIR=/path/to/dir` を付けて実行したときだけ動く。
/// `settings-general.png`、`settings-shortcuts.png`、`settings-history.png`、`settings-permissions.png` を書き出す。
/// 値は、いまの設定（UserDefaults）のものが出る。貼り付けの記録の件数は、テストを動かしたアプリのストアのもの。
@MainActor
final class SettingsRenderTests: XCTestCase {
    func testRenderSettingsTabs() async throws {
        guard let dir = ProcessInfo.processInfo.environment["FUDA_RENDER_DIR"] else { throw XCTSkip("FUDA_RENDER_DIR が未指定") }
        try await render(GeneralSettingsView(), to: dir, name: "settings-general")
        try await render(ShortcutSettingsView(), to: dir, name: "settings-shortcuts")
        try await render(HistorySettingsView(), to: dir, name: "settings-history")
        try await render(
            PermissionSettingsView(accessibility: AccessibilityStatus(readTrust: { true })), to: dir, name: "settings-permissions"
        )
        try await render(
            PermissionSettingsView(accessibility: AccessibilityStatus(readTrust: { false })),
            to: dir, name: "settings-permissions-untrusted"
        )
    }

    private func render<Content: View>(_ view: Content, to dir: String, name: String) async throws {
        // 窓の外で描くと地が透けるので、ウインドウの地の色を敷く
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        try await Task.sleep(for: .milliseconds(300))
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }
}
