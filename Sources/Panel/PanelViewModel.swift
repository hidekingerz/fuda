import AppKit
import Foundation
import SwiftData

/// パネルの状態。モード（履歴／スニペット／アクション）・検索・選択・スニペットフォームを管理する。
@MainActor
final class PanelViewModel: ObservableObject {
    enum Mode: Equatable {
        case list
        /// prefill は履歴からスニペットを作るときの初期内容。
        case form(editing: Snippet?, prefill: String?)
    }

    @Published var query: String = "" {
        didSet {
            errorMessage = nil
            applyFilter(resetSelection: true)
        }
    }
    /// 今表示しているモード。最後に開いていた履歴かスニペットを覚える。
    /// アクションモードは覚えない。⌘⇧V → ⏎ のつもりで取り消せないアクションを実行しないため。
    @Published var tab: PanelTab {
        didSet {
            guard tab != oldValue else { return }
            errorMessage = nil
            if tab != .actions {
                defaults.set(tab.rawValue, forKey: PanelTab.defaultsKey)
            }
            applyFilter(resetSelection: true)
        }
    }
    @Published private(set) var results: [PanelEntry] = []
    /// アクションモードの一覧。アクションは SwiftData のデータではないので results とは別に持つ。
    @Published private(set) var actionResults: [QuickAction] = []
    /// 検索中に、ほかのモードで一致するもの。⇥ で次に来るモードを優先する。
    @Published private(set) var otherTabMatch: (tab: PanelTab, count: Int)?
    /// 検索文字列とキーワードが完全一致している項目の ID。
    @Published private(set) var keywordMatches: Set<PanelEntry.ID> = []
    @Published var selectedIndex: Int = 0
    @Published var mode: Mode = .list
    /// パネルに 1 行で出すエラー。起こした操作の文脈でだけ出し、選択・タブ・検索文字・フォームの開閉で消す。
    @Published var errorMessage: String?
    @Published private(set) var historySort: PanelSortOrder
    @Published private(set) var snippetSort: PanelSortOrder
    /// 項目ごとの貼り付け回数と最終貼り付け日時。
    @Published private(set) var usage: [PanelEntry.ID: UsageStats] = [:]

    /// 項目を確定したときに呼ばれる。action は貼り付けかコピーのみか。
    var onConfirm: ((PanelEntry, ConfirmAction) -> Void)?
    /// アクションモードで確定したときに呼ばれる。
    var onRunAction: ((QuickAction) -> Void)?
    /// Esc で閉じるときに呼ばれる。
    var onDismiss: (() -> Void)?

    private let historyStore: HistoryStore
    private let snippetStore: SnippetStore
    private let pasteEventStore: PasteEventStore
    private let defaults: UserDefaults
    private var historyEntries: [PanelEntry] = []
    private var snippetEntries: [PanelEntry] = []

    init(context: ModelContext, defaults: UserDefaults = .standard) {
        self.historyStore = HistoryStore(context: context)
        self.snippetStore = SnippetStore(context: context)
        self.pasteEventStore = PasteEventStore(context: context)
        self.defaults = defaults
        self.tab = PanelTab.resolve(defaults.string(forKey: PanelTab.defaultsKey))
        self.historySort = PanelTab.history.resolveSort(defaults.string(forKey: PanelTab.history.sortDefaultsKey))
        self.snippetSort = PanelTab.snippets.resolveSort(defaults.string(forKey: PanelTab.snippets.sortDefaultsKey))
    }

    /// 今のモードの並び順。
    var sortOrder: PanelSortOrder {
        get {
            switch tab {
            case .history: historySort
            case .snippets: snippetSort
            case .actions: tab.defaultSort
            }
        }
        set {
            switch tab {
            case .history: historySort = newValue
            case .snippets: snippetSort = newValue
            case .actions: return
            }
            defaults.set(newValue.rawValue, forKey: tab.sortDefaultsKey)
            applyFilter(resetSelection: true)
        }
    }

    var selectedEntry: PanelEntry? {
        results.indices.contains(selectedIndex) ? results[selectedIndex] : nil
    }

    var selectedAction: QuickAction? {
        actionResults.indices.contains(selectedIndex) ? actionResults[selectedIndex] : nil
    }

    /// 今のモードの件数。
    var itemCount: Int {
        tab == .actions ? actionResults.count : results.count
    }

    // MARK: - 読み込み・検索

    func reload() {
        do {
            snippetEntries = try snippetStore.fetchAll().map(PanelEntry.snippet)
            let history = try historyStore.fetchAll().map(PanelEntry.history)
            // ピン留め → 通常の履歴 の順
            historyEntries = history.filter(\.isPinned) + history.filter { !$0.isPinned }
            let stats = try pasteEventStore.usageStats()
            usage = Dictionary(uniqueKeysWithValues: (historyEntries + snippetEntries).compactMap { entry in
                stats[PasteEvent.encode(entry.id)].map { (entry.id, $0) }
            })
            applyFilter(resetSelection: false)
        } catch {
            report("一覧を読み込めませんでした。fuda を再起動してください", error)
        }
    }

    /// パネルを開く直前に呼ぶ。tab を渡すとそのモードで開き、省略すると前回のモードのまま。
    func resetForShow(tab: PanelTab? = nil) {
        query = ""
        if let tab { self.tab = tab }
        mode = .list
        errorMessage = nil
        reload()
        selectedIndex = 0
    }

    private func entries(for tab: PanelTab) -> [PanelEntry] {
        switch tab {
        case .history: historyEntries
        case .snippets: snippetEntries
        case .actions: []
        }
    }

    private func filteredActions() -> [QuickAction] {
        PanelSearch.filter(QuickAction.allCases, query: query, text: \.label)
    }

    private func matchCount(in tab: PanelTab) -> Int {
        switch tab {
        case .actions: filteredActions().count
        default: PanelSearch.filter(entries(for: tab), query: query, text: \.searchableText).count
        }
    }

    private func applyFilter(resetSelection: Bool) {
        if tab == .actions {
            results = []
            actionResults = filteredActions()
        } else {
            let sorted = sortOrder.sort(entries(for: tab), stats: { usage[$0.id] ?? UsageStats() }, title: \.title)
            results = PanelSearch.rank(sorted, query: query, text: \.searchableText, keyword: \.keyword)
            actionResults = []
        }
        keywordMatches = Set(results.filter { PanelSearch.matchesKeyword($0.keyword, query: query) }.map(\.id))
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            otherTabMatch = nil
        } else {
            otherTabMatch = [tab.next, tab.next.next]
                .lazy
                .map { (tab: $0, count: self.matchCount(in: $0)) }
                .first { $0.count > 0 }
        }
        if resetSelection || !(0..<itemCount).contains(selectedIndex) {
            selectedIndex = 0
        }
    }

    // MARK: - キー操作

    func toggleTab() {
        tab = tab.next
    }

    func previousTab() {
        tab = tab.previous
    }

    func moveSelection(by delta: Int) {
        errorMessage = nil
        guard itemCount > 0 else { return }
        selectedIndex = min(max(selectedIndex + delta, 0), itemCount - 1)
    }

    /// 選択中の項目を確定する。action を省略すると設定された Enter の動作。
    /// アクションモードでは action に関係なく、選択中のアクションを実行する。
    func confirmSelection(action: ConfirmAction? = nil) {
        if tab == .actions {
            if let quickAction = selectedAction { onRunAction?(quickAction) }
            return
        }
        guard let entry = selectedEntry else { return }
        confirm(entry, action: action ?? ConfirmAction.current)
    }

    func confirm(_ entry: PanelEntry, action: ConfirmAction) {
        guard entry.isPastable else {
            errorMessage = "ファイルが見つからないため\(action.shortLabel)できません。移動または削除された可能性があります"
            return
        }
        onConfirm?(entry, action)
    }

    func dismiss() {
        onDismiss?()
    }

    /// 失敗の続きに添える、次にすること。
    static let retryAdvice = "もう一度お試しください。続くときは fuda を再起動してください"

    /// 何ができなかったかと次にすることを画面に出し、システムのエラー文はログにだけ残す。
    /// SwiftData のエラー文は英語のことがあり、読んでも次にすることが分からないため。
    private func report(_ message: String, _ error: Error) {
        NSLog("\(message): \(error)")
        errorMessage = message
    }

    // MARK: - 履歴操作

    func delete(_ entry: PanelEntry) {
        do {
            try pasteEventStore.delete(for: entry.id)
            switch entry {
            case .history(let item): try historyStore.delete(item)
            case .snippet(let snippet): try snippetStore.delete(snippet)
            }
            reload()
        } catch {
            report("削除できませんでした。\(Self.retryAdvice)", error)
        }
    }

    func togglePinned(_ entry: PanelEntry) {
        guard case .history(let item) = entry else { return }
        do {
            try historyStore.togglePinned(item)
            reload()
        } catch {
            report("ピン留めを変更できませんでした。\(Self.retryAdvice)", error)
        }
    }

    // MARK: - 貼り付けイベント

    func recordPaste(of entry: PanelEntry, to bundleID: String?) {
        do {
            try pasteEventStore.record(targetID: entry.id, targetBundleID: bundleID)
        } catch {
            NSLog("貼り付けイベントの記録に失敗: \(error)")
        }
    }

    func usageCount(for entry: PanelEntry) -> Int {
        usage[entry.id]?.count ?? 0
    }

    // MARK: - スニペットフォーム

    /// 新しいスニペットのフォームを開く。スニペットモードへ切り替える。
    func beginNewSnippet() {
        tab = .snippets
        openForm(.form(editing: nil, prefill: nil))
    }

    /// テキストの履歴を初期内容にしてスニペットのフォームを開く。
    func beginSnippet(from entry: PanelEntry) {
        guard let item = entry.historyItem, item.type == .text else { return }
        tab = .snippets
        openForm(.form(editing: nil, prefill: item.content))
    }

    func beginEditSelectedSnippet() {
        guard tab == .snippets, case .snippet(let snippet)? = selectedEntry else { return }
        openForm(.form(editing: snippet, prefill: nil))
    }

    func beginEdit(_ snippet: Snippet) {
        openForm(.form(editing: snippet, prefill: nil))
    }

    /// 一覧で出ていたエラーをフォームへ持ち込まない。
    private func openForm(_ form: Mode) {
        errorMessage = nil
        mode = form
    }

    /// フォームのエラーを一覧へ持ち帰らない。
    func cancelForm() {
        errorMessage = nil
        mode = .list
    }

    func saveSnippet(editing snippet: Snippet?, title: String, content: String, keyword: String) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, !content.isEmpty else {
            errorMessage = "タイトルと内容を入力してください"
            return
        }
        do {
            let saved: Snippet
            if let snippet {
                try snippetStore.update(snippet, title: trimmedTitle, content: content, keyword: keyword)
                saved = snippet
            } else {
                saved = try snippetStore.create(title: trimmedTitle, content: content, keyword: keyword)
            }
            errorMessage = nil
            mode = .list
            reload()
            // 保存したスニペットを選択状態にする
            if let index = results.firstIndex(where: { $0.id == saved.persistentModelID }) {
                selectedIndex = index
            }
        } catch {
            report("スニペットを保存できませんでした。\(Self.retryAdvice)", error)
        }
    }
}
