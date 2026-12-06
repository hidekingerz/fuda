import AppKit
import SwiftUI

/// 設定ウィンドウ。macOS 標準の設定画面と同じく、ツールバーのタブで切り替える。
/// 高さはタブごとの中身に合わせて変わるので、スクロールせずに全項目が見える。
@MainActor
final class SettingsWindowController {
    private lazy var window: NSWindow = {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        tabs.transitionOptions = [.crossfade, .allowUserInteraction]
        for tab in SettingsTab.allCases {
            let hosting = NSHostingController(rootView: tab.content)
            hosting.sizingOptions = .preferredContentSize
            // タブを切り替えると、ウィンドウのタイトルがタブの名前になる（macOS 標準の設定画面と同じ）
            hosting.title = tab.label
            let item = NSTabViewItem(viewController: hosting)
            item.label = tab.label
            item.image = NSImage(systemSymbolName: tab.symbolName, accessibilityDescription: tab.label)
            tabs.addTabViewItem(item)
        }

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }()

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
