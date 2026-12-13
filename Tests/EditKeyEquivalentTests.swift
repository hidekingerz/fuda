import AppKit
import Funpon
import XCTest
@testable import fuda

/// パネルの文字欄で、⌘V などの編集のキーが効くか。
/// これらのキーは、メインメニューの編集メニューが受けて、フォーカスのある文字欄へ送る。
/// メニューがないと、右クリックでは貼り付けられるのにキーでは貼り付けられない。
@MainActor
final class EditKeyEquivalentTests: XCTestCase {
    /// 届いた操作を覚えるだけの文字欄。クリップボードには触らない。
    private final class SpyTextView: NSTextView {
        var received: [String] = []

        override func paste(_ sender: Any?) { received.append("paste") }
        override func copy(_ sender: Any?) { received.append("copy") }
        override func cut(_ sender: Any?) { received.append("cut") }
        override func selectAll(_ sender: Any?) { received.append("selectAll") }
        @objc func undo(_ sender: Any?) { received.append("undo") }
        @objc func redo(_ sender: Any?) { received.append("redo") }

        /// クリップボードが空でも項目を有効にする。
        override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool { true }
    }

    private var panel: FloatingPanel!
    private var textView: SpyTextView!

    override func setUp() async throws {
        panel = FloatingPanel(contentSize: CGSize(width: 200, height: 100), activates: false)
        textView = SpyTextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        panel.contentView = textView
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(textView)
    }

    override func tearDown() async throws {
        panel.orderOut(nil)
        panel = nil
        textView = nil
    }

    /// キーウインドウ（パネル）へ ⌘ 付きのキーを送る。文字はキーボードの配列から決まる（keyCode は US 配列の位置）。
    private func press(_ keyCode: CGKeyCode, shift: Bool = false) throws {
        let cgEvent = try XCTUnwrap(CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true))
        cgEvent.flags = shift ? [.maskCommand, .maskShift] : .maskCommand
        NSApp.sendEvent(try XCTUnwrap(NSEvent(cgEvent: cgEvent)))
    }

    func testCommandVPastesIntoFocusedTextView() throws {
        try press(9)
        XCTAssertEqual(textView.received, ["paste"])
    }

    func testCommandCXACopyCutSelectAll() throws {
        try press(8)
        try press(7)
        try press(0)
        XCTAssertEqual(textView.received, ["copy", "cut", "selectAll"])
    }

    func testCommandZUndoAndShiftCommandZRedo() throws {
        try press(6)
        try press(6, shift: true)
        XCTAssertEqual(textView.received, ["undo", "redo"])
    }
}
