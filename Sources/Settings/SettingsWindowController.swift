import AppKit
import SwiftUI

/// 設定ウィンドウ。macOS 標準の設定画面と同じく、ツールバーのタブで切り替える。
/// 高さはタブごとの中身に合わせて変わるので、スクロールせずに全項目が見える。
@MainActor
final class SettingsWindowController {
    private lazy var window: NSWindow = {
        let tabs = SettingsTabViewController()
        tabs.tabStyle = .toolbar
        // フェードさせると、新しいタブの中身が古い高さのまま見えてからずれるので、切り替えは一度に行う
        tabs.transitionOptions = []
        for tab in SettingsTab.allCases {
            let hosting = NSHostingController(rootView: AnyView(tab.content))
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
        // 別のデスクトップや、全画面表示のアプリを見ているときでも、今の画面に出てくるようにする
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.center()
        return window
    }()

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // URL から開いたときなど、アプリが前面に出してもらえない場合でもウィンドウは前に出す
        window.orderFrontRegardless()
    }
}

/// タブを切り替える前に、新しいタブの中身の高さへウィンドウを合わせる。
/// NSTabViewController に任せると、中身を差し替えてからウィンドウを伸ばすので、
/// 新しい中身が古い高さのまま一瞬見えて、そのあと下へずれる。
final class SettingsTabViewController: NSTabViewController {
    override func tabView(_ tabView: NSTabView, willSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, willSelect: tabViewItem)
        guard let window = view.window, let next = tabViewItem?.viewController else { return }
        let delta = next.view.fittingSize.height - view.frame.height
        guard abs(delta) > 0.5 else { return }
        window.setFrame(Self.frame(resizing: window.frame, contentHeightDelta: delta), display: true)
    }

    /// 上端の位置を変えずに、中身の高さの差だけウィンドウの高さを変えた枠。
    /// AppKit の座標は下が原点なので、上端を保つには高さの差だけ下端を動かす。
    nonisolated static func frame(resizing frame: NSRect, contentHeightDelta delta: CGFloat) -> NSRect {
        NSRect(x: frame.minX, y: frame.minY - delta, width: frame.width, height: frame.height + delta)
    }
}
