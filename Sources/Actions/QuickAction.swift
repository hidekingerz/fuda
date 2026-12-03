import KeyboardShortcuts

/// ショートカットで実行するアクション。
/// case を足すと、ショートカットの登録（AppDelegate）と設定画面の Recorder が自動で増える。
enum QuickAction: String, CaseIterable, Identifiable {
    /// Finder のゴミ箱を空にする。
    case emptyTrash

    var id: String { rawValue }

    /// 設定画面に出す名前。
    var label: String {
        switch self {
        case .emptyTrash: "ゴミ箱を空にする"
        }
    }

    /// 誤操作を避けるため、どのアクションにも既定のショートカットは割り当てない。
    var shortcutName: KeyboardShortcuts.Name {
        KeyboardShortcuts.Name("quickAction.\(rawValue)")
    }

    @MainActor
    func run() {
        switch self {
        case .emptyTrash: TrashService.empty()
        }
    }
}
