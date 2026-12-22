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
            armedAction = nil
            applyFilter(resetSelection: true)
        }
    }
    /// 今表示しているモード。最後に開いていた履歴かスニペットを覚える。
    /// アクションモードは覚えない。⌘⇧V → ⏎ のつもりで取り消せないアクションを実行しないため。
    @Published var tab: PanelTab {
        didSet {
            guard tab != oldValue else { return }
            errorMessage = nil
            armedAction = nil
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
    @Published var selectedIndex: Int = 0 {
        didSet {
            if selectedIndex != oldValue { armedAction = nil }
        }
    }
    /// 1 回目の確定を済ませた、取り消せないアクション。次の確定で実行する（funpon の「破壊的な操作」）。
    /// 選択、検索語、タブを変えるか、パネルを開き直したら nil に戻す。
    @Published private(set) var armedAction: QuickAction? {
        didSet {
            if armedAction == nil { armedAt = nil }
        }
    }
    /// 1 回目の確定の時刻。
    private var armedAt: Date?
    /// 1 回目の確定から、2 回目の確定を受けるまでの最短の時間。
    /// 1 回のつもりの ⏎ が 2 回届いても（押し直し、チャタリング）、実行しないため。
    static let confirmAgainDelay: TimeInterval = 0.4
    @Published var mode: Mode = .list
    /// スニペットのフォームで、開いたときから内容が変わっているか。フォームが知らせる。
    @Published var formIsDirty = false
    /// 「変更を破棄しますか？」を出しているか。
    @Published var confirmingDiscard = false
    /// パネルに 1 行で出すエラー。起こした操作の文脈でだけ出し、選択・タブ・検索文字・フォームの開閉で消す。
    @Published var errorMessage: String? {
        didSet { showsMissingFieldError = false }
    }
    /// いま出しているエラーが、フォームの空の欄を言うものか。そのあいだは、入力に合わせて文言を直す（`formInputChanged`）。
    private var showsMissingFieldError = false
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
    /// 結果を HUD で知らせるときに呼ばれる。文言、SF Symbol の名前、⌘Z での戻し方を知らせているかを渡す。
    /// 戻し方を知らせた HUD は、パネルを閉じたときに消す（閉じたら取り消せないため）。
    var onNotify: ((_ message: String, _ symbolName: String, _ offersUndo: Bool) -> Void)?

    /// パネルの中の取り消し。パネルを閉じたら空にする（閉じたら取り消せない）。
    let undoManager = UndoManager()

    private let historyStore: HistoryStore
    private let snippetStore: SnippetStore
    private let pasteEventStore: PasteEventStore
    private let defaults: UserDefaults
    private var historyEntries: [PanelEntry] = []
    private var snippetEntries: [PanelEntry] = []

    /// 削除したが、まだストアからは消していない項目。⌘Z で戻せるよう、パネルを閉じるまで消すのを待つ。
    private struct PendingDeletion {
        let entry: PanelEntry
        let deletedAt: Date
    }
    private var pendingDeletions: [PanelEntry.ID: PendingDeletion] = [:]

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
            // 選択が先頭に戻るので、前の行について出したエラーは消す（タブの切り替えや検索と同じ。#89）
            errorMessage = nil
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
            report("一覧を読み込めませんでした。fuda を再起動してください。", error)
        }
    }

    /// フォームに未保存の変更が残っているか。残っていれば、パネルを開き直してもフォームを閉じない。
    var hasDraft: Bool {
        if case .form = mode { return formIsDirty }
        return false
    }

    /// パネルを開く直前に呼ぶ。tab を渡すとそのモードで開き、省略すると前回のモードのまま。
    ///
    /// フォームに未保存の変更があれば、フォームをそのまま残す（funpon の「開く・閉じる」。未保存の変更は、どの閉じ方でも消さない）。
    /// 呼び出しのショートカットをもう一度押したときと、キーを失ったときは、確認を出さずに閉じるので、ここで下書きを消さない。
    func resetForShow(tab: PanelTab? = nil) {
        commitDeletions()
        confirmingDiscard = false
        armedAction = nil
        guard !hasDraft else {
            reload()
            return
        }
        query = ""
        if let tab { self.tab = tab }
        mode = .list
        formIsDirty = false
        errorMessage = nil
        reload()
        selectedIndex = 0
    }

    private func entries(for tab: PanelTab) -> [PanelEntry] {
        let entries: [PanelEntry] = switch tab {
        case .history: historyEntries
        case .snippets: snippetEntries
        case .actions: []
        }
        guard !pendingDeletions.isEmpty else { return entries }
        return entries.filter { pendingDeletions[$0.id] == nil }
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
            // ピン留めは、どの並び順でも先に並べる。ピン留めの中と、それ以外の中で、それぞれ並び順を適用する（#72）。
            // ピン留めは「すぐ出せる場所に置く」ための操作なので、並び順を変えても場所を変えない。スニペットにピン留めはない
            let all = entries(for: tab)
            let sorted = [all.filter(\.isPinned), all.filter { !$0.isPinned }].flatMap { group in
                sortOrder.sort(group, stats: { usage[$0.id] ?? UsageStats() }, title: \.title)
            }
            results = PanelSearch.rank(sorted, query: query, text: \.searchableText, keywords: \.keywords)
            actionResults = []
        }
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
    ///
    /// 取り消せないアクションは、1 回目の確定では実行せず、行に「もう一度 ⏎ で…」と出す。2 回目の確定で実行する。
    /// 検索すると先頭の行が選ばれるので、名前を読まずに押した ⏎ で実行しないため。
    func confirmSelection(action: ConfirmAction? = nil, now: Date = .now) {
        if tab == .actions {
            guard let quickAction = selectedAction else { return }
            if quickAction.isIrreversible {
                guard armedAction == quickAction, let armedAt else {
                    armedAction = quickAction
                    armedAt = now
                    return
                }
                // 1 回目の直後の確定は受けない。行の「もう一度 ⏎ で…」を読む間がないため
                guard now.timeIntervalSince(armedAt) >= Self.confirmAgainDelay else { return }
            }
            armedAction = nil
            onRunAction?(quickAction)
            return
        }
        guard let entry = selectedEntry else { return }
        confirm(entry, action: action ?? ConfirmAction.current)
    }

    func confirm(_ entry: PanelEntry, action: ConfirmAction) {
        guard entry.isPastable else {
            errorMessage = "ファイルが見つからないため\(action.shortLabel)できません。移動または削除された可能性があります。"
            return
        }
        onConfirm?(entry, action)
    }

    func dismiss() {
        onDismiss?()
    }

    /// 失敗の続きに添える、次にすること。
    static let retryAdvice = "もう一度試してください。続くときは fuda を再起動してください。"

    /// 何ができなかったかと次にすることを画面に出し、システムのエラー文はログにだけ残す。
    /// SwiftData のエラー文は英語のことがあり、読んでも次にすることが分からないため。
    private func report(_ message: String, _ error: Error) {
        NSLog("\(message): \(error)")
        errorMessage = message
    }

    // MARK: - 履歴操作

    // MARK: - 選択中の項目へのキー操作（⌘⌫、⌘P、⌘S）

    /// ⌘⌫。選択中の履歴かスニペットを消す（⌘Z で戻せる）。消したら true。
    ///
    /// 検索欄に文字があるあいだは消さずに false を返し、検索欄の ⌘⌫（行頭まで消す）に任せる。
    /// どのタブでも同じにする（funpon の「検索欄と重なるキー」）。
    @discardableResult
    func deleteSelected() -> Bool {
        guard query.isEmpty else { return false }
        guard tab != .actions, let entry = selectedEntry else { return false }
        delete(entry)
        return true
    }

    /// ⌘P。選択中の履歴をピン留めする、またはピンを外す。
    @discardableResult
    func togglePinnedSelected() -> Bool {
        guard tab == .history, let entry = selectedEntry else { return false }
        togglePinned(entry)
        return true
    }

    /// ⌘S。選択中のテキストの履歴からスニペットのフォームを開く。
    @discardableResult
    func beginSnippetFromSelected() -> Bool {
        guard tab == .history, let entry = selectedEntry, entry.historyItem?.type == .text else { return false }
        beginSnippet(from: entry)
        return true
    }

    /// 確認を出さずに一覧から消し、⌘Z で戻せるようにする。ストアから消すのはパネルを閉じるとき。
    func delete(_ entry: PanelEntry, now: Date = .now) {
        pendingDeletions[entry.id] = PendingDeletion(entry: entry, deletedAt: now)
        undoManager.registerUndo(withTarget: self) { $0.restore(entry) }
        undoManager.setActionName(entry.isSnippet ? "スニペットの削除" : "履歴の削除")
        applyFilter(resetSelection: false)
        onNotify?(Self.deletedMessage(for: entry), "trash", true)
    }

    static func deletedMessage(for entry: PanelEntry) -> String {
        switch entry {
        case .history: "履歴から削除しました（⌘Z で戻せます）"
        case .snippet(let snippet): "スニペット「\(snippet.title)」を削除しました（⌘Z で戻せます）"
        }
    }

    /// 削除を取り消す。戻した項目のタブへ移り、その行を選ぶ。やり直し（⌘⇧Z）で、もう一度消せる。
    private func restore(_ entry: PanelEntry) {
        pendingDeletions[entry.id] = nil
        undoManager.registerUndo(withTarget: self) { $0.delete(entry) }
        let entryTab: PanelTab = entry.isSnippet ? .snippets : .history
        if tab != entryTab { tab = entryTab }
        applyFilter(resetSelection: false)
        if let index = results.firstIndex(where: { $0.id == entry.id }) {
            selectedIndex = index
        }
    }

    /// 取り消せるものがあれば取り消して true。なければ false（検索欄の文字の取り消しに任せる）。
    func undo() -> Bool {
        guard undoManager.canUndo else { return false }
        undoManager.undo()
        return true
    }

    func redo() -> Bool {
        guard undoManager.canRedo else { return false }
        undoManager.redo()
        return true
    }

    /// 削除を確定してストアから消す。パネルを閉じるときに呼ぶ。以後は取り消せない。
    func commitDeletions() {
        undoManager.removeAllActions()
        let pending = pendingDeletions.values
        pendingDeletions = [:]
        var failed = false
        for deletion in pending {
            do {
                switch deletion.entry {
                case .history(let item):
                    // 上限で消えていたら何もしない。消したあとに同じ内容をコピーし直していたら、新しい履歴として残す。
                    guard !item.isDeleted, item.createdAt <= deletion.deletedAt else { continue }
                    try pasteEventStore.delete(for: deletion.entry.id)
                    try historyStore.delete(item)
                case .snippet(let snippet):
                    guard !snippet.isDeleted else { continue }
                    try pasteEventStore.delete(for: deletion.entry.id)
                    try snippetStore.delete(snippet)
                }
            } catch {
                NSLog("削除の確定に失敗: \(error)")
                failed = true
            }
        }
        if failed {
            onNotify?("削除できませんでした。もう一度試してください。", "xmark.circle", false)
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
        formIsDirty = false
        confirmingDiscard = false
        mode = form
    }

    /// esc とキャンセル。変更があれば「変更を破棄しますか？」を出し、なければすぐ閉じる（#34）。
    func requestCancelForm() {
        if formIsDirty {
            confirmingDiscard = true
        } else {
            cancelForm()
        }
    }

    /// 確かめずにフォームを閉じる。フォームのエラーを一覧へ持ち帰らない。
    /// パネルを閉じてほかへ移る前（⌘, で設定を開くとき）に呼ぶ。離れてよければ true。
    /// フォームに変更があれば、離れずに「変更を破棄しますか？」を出して false を返す（esc と同じ扱い）。
    func requestLeave() -> Bool {
        guard case .form = mode, formIsDirty else { return true }
        confirmingDiscard = true
        return false
    }

    func cancelForm() {
        errorMessage = nil
        formIsDirty = false
        confirmingDiscard = false
        mode = .list
    }

    /// 空の欄があれば、その欄の名前を言う文言。なければ nil。
    /// タイトルも内容も、空白と改行だけなら空として扱う（保存する内容の空白は落とさない）。
    static func missingFieldMessage(title: String, content: String) -> String? {
        let isTitleEmpty = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let isContentEmpty = content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        switch (isTitleEmpty, isContentEmpty) {
        case (true, true): return "タイトルと内容を入力してください"
        case (true, false): return "タイトルを入力してください"
        case (false, true): return "内容を入力してください"
        case (false, false): return nil
        }
    }

    /// フォームの入力が変わったときに呼ぶ。空の欄のエラーを出しているあいだは、いまの入力に合わせて文言を直し、
    /// 空の欄がなくなったら消す（funpon の「失敗の知らせ方」: 原因がなくなったら消す）。
    /// 保存の失敗など、ほかのエラーは消さない。入力を変えても、原因がなくなったとは限らないため。
    func formInputChanged(title: String, content: String) {
        guard showsMissingFieldError else { return }
        let message = Self.missingFieldMessage(title: title, content: content)
        errorMessage = message
        showsMissingFieldError = message != nil
    }

    func saveSnippet(editing snippet: Snippet?, title: String, content: String, keyword: String) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let message = Self.missingFieldMessage(title: title, content: content) {
            errorMessage = message
            showsMissingFieldError = true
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
            formIsDirty = false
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
