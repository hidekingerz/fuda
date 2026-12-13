import KeyboardShortcuts
import XCTest
@testable import fuda

/// 設定で、同じショートカットを 2 つの欄に入れられないこと。
/// 入れられると、1 回押すだけで両方の動作が走る（KeyboardShortcuts は、同じキーを持つ名前のハンドラをすべて呼ぶ）。
@MainActor
final class ShortcutCatalogTests: XCTestCase {
    private let shortcut = KeyboardShortcuts.Shortcut(.v, modifiers: [.command, .shift])
    private let other = KeyboardShortcuts.Shortcut(.s, modifiers: [.command, .shift])

    /// 保存済みのショートカットの代わり。実際の設定（UserDefaults）には触らない。
    private func stored(_ pairs: [KeyboardShortcuts.Name: KeyboardShortcuts.Shortcut]) -> (KeyboardShortcuts.Name) -> KeyboardShortcuts.Shortcut? {
        { pairs[$0] }
    }

    func testShortcutUsedByAnotherFieldIsRefused() {
        let result = ShortcutCatalog.validate(shortcut, for: .toggleSnippets, current: stored([.togglePanel: shortcut]))
        XCTAssertEqual(result, .disallow(reason: "このショートカットは「パネルを開く」で使っています。別のキーを選んでください。"))
    }

    func testShortcutUsedByQuickActionIsRefused() {
        let trash = QuickAction.emptyTrash
        let result = ShortcutCatalog.validate(shortcut, for: .togglePanel, current: stored([trash.shortcutName: shortcut]))
        XCTAssertEqual(result, .disallow(reason: "このショートカットは「\(trash.label)」で使っています。別のキーを選んでください。"))
    }

    func testRecordingSameShortcutAgainIsAllowed() {
        let result = ShortcutCatalog.validate(shortcut, for: .togglePanel, current: stored([.togglePanel: shortcut]))
        XCTAssertEqual(result, .allow)
    }

    func testUnusedShortcutIsAllowed() {
        let result = ShortcutCatalog.validate(other, for: .toggleSnippets, current: stored([.togglePanel: shortcut]))
        XCTAssertEqual(result, .allow)
    }

    /// 設定に出す欄がすべて一覧に入っている。入っていない欄とは重複を確かめられない。
    func testCatalogCoversEveryField() {
        let names = ShortcutCatalog.all.map(\.name)
        XCTAssertEqual(names.count, 3 + QuickAction.allCases.count)
        XCTAssertEqual(Set(names).count, names.count)
        for action in QuickAction.allCases {
            XCTAssertTrue(names.contains(action.shortcutName), action.label)
        }
    }
}
