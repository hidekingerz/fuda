import KeyboardShortcuts

/// ショートカットで実行するアクション。
/// case を足すと、ショートカットの登録（AppDelegate）と設定画面の Recorder が自動で増える。
enum QuickAction: String, CaseIterable, Identifiable {
    /// Finder のゴミ箱を空にする。
    case emptyTrash
    /// ⌘⇧5 のツールバーを、画像を撮るモードで開く。
    case screenshot
    /// ⌘⇧5 のツールバーを、動画を撮るモードで開く。
    case screenRecording

    var id: String { rawValue }

    /// 設定画面に出す名前。
    var label: String {
        switch self {
        case .emptyTrash: "ゴミ箱を空にする"
        case .screenshot: "スクリーンショットを撮る"
        case .screenRecording: "画面を収録する"
        }
    }

    /// パネルの一覧の 2 行目に出す説明。取り消せない操作なら、そのことが分かるように書く。
    var detail: String {
        switch self {
        case .emptyTrash: "Finder のゴミ箱を確認なしで空にします"
        case .screenshot: "範囲やウインドウを選んで、画像を保存します"
        case .screenRecording: "範囲を選んで動画を撮ります。メニューバーの停止ボタンで止めます。"
        }
    }

    /// パネルの一覧に出す SF Symbols の名前。
    var symbolName: String {
        switch self {
        case .emptyTrash: "trash"
        case .screenshot: "camera.viewfinder"
        case .screenRecording: "record.circle"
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
        case .screenshot: ScreenCaptureService.start(.image)
        case .screenRecording: ScreenCaptureService.start(.video)
        }
    }
}
