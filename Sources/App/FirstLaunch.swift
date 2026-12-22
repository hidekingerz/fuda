import Foundation

/// 初めての起動かどうか。初めての起動では、設定ウインドウを 1 回開く（funpon の「初めての起動」）。
///
/// fuda は Dock に出ないので、起動しても窓が出ない。メニューバーのアイコンに気づかないと、次にすることがわからない。
@MainActor
enum FirstLaunch {
    /// 起動したことがあるかを覚えておくキー。
    static let launchedKey = "hasLaunchedBefore"

    /// 初めての起動なら true を返し、起動したことを保存する。2 回目からは false。
    ///
    /// このキーを入れる前から使っている利用者には開かない。ほかの設定が保存されているか、
    /// 履歴やスニペットがあれば、初めての起動ではないとみなす。
    static func consume(defaults: UserDefaults, hasData: Bool) -> Bool {
        guard !defaults.bool(forKey: launchedKey) else { return false }
        defaults.set(true, forKey: launchedKey)
        return !hasData && !knownKeys.contains { defaults.object(forKey: $0) != nil }
    }

    /// fuda が保存する設定のキー。どれかがあれば、すでに使っている。
    static let knownKeys = [
        PanelTab.defaultsKey,
        "panelTextSize",
        ConfirmAction.defaultsKey,
        HistoryStore.limitKey,
        HistoryStore.imageLimitKey,
        HistoryStore.imageMaxBytesKey,
        PasteEventStore.retentionDaysKey,
    ]
}
