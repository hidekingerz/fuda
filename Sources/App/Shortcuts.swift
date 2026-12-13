import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    /// パネルの表示／非表示。既定は ⌘⇧V。
    static let togglePanel = Self("togglePanel", initial: .init(.v, modifiers: [.command, .shift]))
    /// スニペットモードでパネルを開く。⌘⇧S などは他のアプリと衝突しやすいので既定では割り当てない。
    static let toggleSnippets = Self("toggleSnippets")
    /// アクションモードでパネルを開く。既定では割り当てない。
    static let toggleActions = Self("toggleActions")
}

/// 設定に出すグローバルなショートカットの一覧と、欄どうしの重複の確認。
@MainActor
enum ShortcutCatalog {
    struct Entry {
        let name: KeyboardShortcuts.Name
        /// 設定の欄の名前。重複を断る文言にも使う。
        let label: String
    }

    static let panel: [Entry] = [
        Entry(name: .togglePanel, label: "パネルを開く"),
        Entry(name: .toggleSnippets, label: "スニペットを開く"),
        Entry(name: .toggleActions, label: "アクションを開く"),
    ]

    static var actions: [Entry] {
        QuickAction.allCases.map { Entry(name: $0.shortcutName, label: $0.label) }
    }

    static var all: [Entry] { panel + actions }

    /// name の欄に shortcut を入れてよいか。ほかの欄で使っていれば、その欄の名前を添えて断る。
    /// KeyboardShortcuts は、同じキーを持つ名前のハンドラをすべて呼ぶ。重複を許すと、1 回押すだけで両方の動作が走る
    /// （順番は決まっていない）。システムやメインメニューとの重複は確かめてくれるが、アプリ内の欄どうしは確かめない。
    static func validate(
        _ shortcut: KeyboardShortcuts.Shortcut,
        for name: KeyboardShortcuts.Name,
        current: (KeyboardShortcuts.Name) -> KeyboardShortcuts.Shortcut? = { KeyboardShortcuts.getShortcut(for: $0) }
    ) -> KeyboardShortcuts.ValidationResult {
        guard let conflict = all.first(where: { $0.name != name && current($0.name) == shortcut }) else {
            return .allow
        }
        return .disallow(reason: "このショートカットは「\(conflict.label)」で使っています。別のキーを選んでください。")
    }
}
