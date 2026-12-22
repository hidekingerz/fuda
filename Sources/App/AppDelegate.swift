import AppKit
import Funpon
import KeyboardShortcuts
import SwiftData

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// メニューに出す権限の状態。
    let accessibility = AccessibilityStatus()
    private var panel: PanelController?
    private var monitor: ClipboardMonitor?
    private var settings: SettingsWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let context = PersistenceController.shared.mainContext

        // 保持期間を過ぎた／対象が消えた貼り付けイベントを掃除する
        let pasteEvents = PasteEventStore(context: context)
        do {
            try pasteEvents.prune(olderThan: PasteEventStore.configuredRetentionDays)
            try pasteEvents.pruneOrphans()
        } catch {
            NSLog("貼り付けイベントの掃除に失敗: \(error)")
        }

        let panel = PanelController(context: context)
        self.panel = panel

        let monitor = ClipboardMonitor(store: HistoryStore(context: context))
        monitor.start()
        self.monitor = monitor

        settings = SettingsWindow.fuda(accessibility: accessibility)

        KeyboardShortcuts.onKeyDown(for: .togglePanel) { [weak self] in
            self?.panel?.toggle()
        }
        KeyboardShortcuts.onKeyDown(for: .toggleSnippets) { [weak self] in
            self?.panel?.toggle(tab: .snippets)
        }
        KeyboardShortcuts.onKeyDown(for: .toggleActions) { [weak self] in
            self?.panel?.toggle(tab: .actions)
        }
        for action in QuickAction.allCases {
            KeyboardShortcuts.onKeyDown(for: action.shortcutName) {
                action.run()
            }
        }

        // 権限を使うのは貼り付けだけなので、起動時には権限を求めない。初めて貼り付けるときに求める
        // （funpon の「初めての起動」。起動してすぐの確認は、何のための権限かが伝わらない）。

        // 初めての起動では、設定ウインドウを 1 回開く。パネルを開くキーがわかるよう、ショートカットのタブにする。
        if !Self.isRunningTests, FirstLaunch.consume(defaults: .standard, hasData: Self.hasData(in: context)) {
            settings?.show(tab: SettingsTab.shortcuts.index)
        }
    }

    /// テストのホストとして起動されたか。テストのたびに設定ウインドウを開かないようにする。
    private static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// 履歴かスニペットが 1 件でもあるか。あれば、すでに使っている。
    private static func hasData(in context: ModelContext) -> Bool {
        let history = (try? HistoryStore(context: context).fetchAll().isEmpty) ?? true
        let snippets = (try? SnippetStore(context: context).fetchAll().isEmpty) ?? true
        return !(history && snippets)
    }

    func openPanel() { panel?.show() }

    /// 前回のタブで開く。パネルが開いていれば、閉じてから開く（元のアプリへは戻さない）。
    /// スニペットのフォームに変更があるときは開かず、パネルが破棄の確認を出す。
    func openSettings() {
        guard panel?.closeForSettings() ?? true else { return }
        settings?.show()
    }

    /// `fuda://panel` でパネルを開く。`?q=検索語` で検索欄を埋め、`?mode=history|snippets` でモードを選ぶ。
    /// Raycast や Alfred、シェルからの呼び出し用。
    /// アクションのモードは、URL からは選べない。取り消せないアクションを、外から選んだ状態で開かせないため。
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == "fuda" {
            switch url.host {
            case "panel":
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                let query = items.first { $0.name == "q" }?.value
                let tab = Self.panelTab(forURLMode: items.first { $0.name == "mode" }?.value)
                panel?.show(query: query, tab: tab)
            case "settings": settings?.show()
            default: NSLog("未対応の URL: \(url)")
            }
        }
    }

    /// URL の `mode` からパネルのモードを決める。選べるのは履歴とスニペットだけ。それ以外は nil（前回のモード）。
    static func panelTab(forURLMode mode: String?) -> PanelTab? {
        guard let tab = mode.flatMap(PanelTab.init(rawValue:)), tab != .actions else { return nil }
        return tab
    }

    func applicationWillTerminate(_ notification: Notification) {
        // 開いたまま終了しても、パネルで消したものを確定する
        panel?.hide()
        monitor?.stop()
    }
}
