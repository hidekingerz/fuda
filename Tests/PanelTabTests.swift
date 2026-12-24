import SwiftData
import XCTest
@testable import fuda

final class PanelTabTests: XCTestCase {
    func testResolveDefaultsToHistory() {
        XCTAssertEqual(PanelTab.resolve(nil), .history)
        XCTAssertEqual(PanelTab.resolve("bogus"), .history)
        XCTAssertEqual(PanelTab.resolve("snippets"), .snippets)
    }

    func testTabsCycleInOrder() {
        XCTAssertEqual(PanelTab.allCases, [.history, .snippets, .actions])
        XCTAssertEqual(PanelTab.history.next, .snippets)
        XCTAssertEqual(PanelTab.snippets.next, .actions)
        XCTAssertEqual(PanelTab.actions.next, .history)
        for tab in PanelTab.allCases {
            XCTAssertEqual(tab.next.previous, tab)
        }
        XCTAssertEqual(PanelTab.resolve("actions"), .actions)
        XCTAssertTrue(PanelTab.actions.sortOrders.isEmpty)
    }

    func testSortIsResolvedPerTab() {
        XCTAssertEqual(PanelTab.history.resolveSort(nil), .newest)
        XCTAssertEqual(PanelTab.snippets.resolveSort(nil), .mostUsed)
        // 履歴では名前順を選べない
        XCTAssertEqual(PanelTab.history.resolveSort("title"), .newest)
        // スニペットでは最近貼り付けた順を選べない
        XCTAssertEqual(PanelTab.snippets.resolveSort("recentlyPasted"), .mostUsed)
        XCTAssertEqual(PanelTab.snippets.resolveSort("title"), .title)
    }

    func testSortKeysAreSeparate() {
        XCTAssertNotEqual(PanelTab.history.sortDefaultsKey, PanelTab.snippets.sortDefaultsKey)
    }

    func testNewestIsCalledUpdatedInSnippets() {
        XCTAssertEqual(PanelSortOrder.newest.label(in: .history), "新しい順")
        XCTAssertEqual(PanelSortOrder.newest.label(in: .snippets), "更新順")
    }

    func testTitleSortUsesNaturalOrderAndIsStable() {
        let items = ["b", "a10", "a2", "B"]
        let sorted = PanelSortOrder.title.sort(items, stats: { _ in UsageStats() }, title: { $0 })
        XCTAssertEqual(sorted.prefix(2), ["a2", "a10"])
        XCTAssertEqual(Set(sorted.suffix(2)), ["b", "B"])
    }
}

final class RelativeTimeTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    func testBuckets() {
        XCTAssertEqual(RelativeTime.text(for: now.addingTimeInterval(-5), now: now), "今")
        XCTAssertEqual(RelativeTime.text(for: now.addingTimeInterval(-180), now: now), "3分前")
        XCTAssertEqual(RelativeTime.text(for: now.addingTimeInterval(-7200), now: now), "2時間前")
        XCTAssertEqual(RelativeTime.text(for: now.addingTimeInterval(-86400 * 3), now: now), "3日前")
    }

    func testOlderThanAWeekShowsDate() {
        let old = now.addingTimeInterval(-86400 * 30)
        XCTAssertEqual(RelativeTime.text(for: old, now: now), RelativeTime.shortDate(old))
        XCTAssertTrue(RelativeTime.shortDate(old).hasSuffix("日"))
    }

    func testFutureDateIsNow() {
        XCTAssertEqual(RelativeTime.text(for: now.addingTimeInterval(30), now: now), "今")
    }
}

@MainActor
final class PanelViewModelTabTests: XCTestCase {
    private var container: ModelContainer!
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var viewModel: PanelViewModel!

    override func setUp() async throws {
        container = try PersistenceController.inMemory()
        suiteName = "fuda.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        let history = HistoryStore(context: container.mainContext)
        let snippets = SnippetStore(context: container.mainContext)
        try history.record("signature in history")
        try history.record("brew install xcodegen")
        _ = try snippets.create(title: "メールの署名", content: "--\nhidekingerz", keyword: "sig")
        viewModel = PanelViewModel(context: container.mainContext, defaults: defaults)
        viewModel.resetForShow()
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testStartsInHistoryAndShowsOnlyHistory() {
        XCTAssertEqual(viewModel.tab, .history)
        XCTAssertEqual(viewModel.results.count, 2)
        XCTAssertTrue(viewModel.results.allSatisfy { !$0.isSnippet })
    }

    func testSwitchingTabShowsOnlySnippetsAndIsRemembered() {
        viewModel.toggleTab()
        XCTAssertEqual(viewModel.tab, .snippets)
        XCTAssertEqual(viewModel.results.map(\.title), ["メールの署名"])
        XCTAssertEqual(defaults.string(forKey: PanelTab.defaultsKey), "snippets")

        let reopened = PanelViewModel(context: container.mainContext, defaults: defaults)
        XCTAssertEqual(reopened.tab, .snippets)
    }

    func testOtherTabMatchCount() {
        viewModel.query = "hidekingerz"
        XCTAssertTrue(viewModel.results.isEmpty)
        XCTAssertEqual(viewModel.otherTabMatch?.tab, .snippets)
        XCTAssertEqual(viewModel.otherTabMatch?.count, 1)

        viewModel.query = "sig"
        XCTAssertEqual(viewModel.results.count, 1)
        XCTAssertEqual(viewModel.otherTabMatch?.tab, .snippets)
        XCTAssertEqual(viewModel.otherTabMatch?.count, 1)

        viewModel.query = ""
        XCTAssertNil(viewModel.otherTabMatch)
    }

    func testOtherTabMatchPrefersNextTab() throws {
        // 履歴にもアクションにも一致する語。スニペットからは ⇥ でアクションが先に来る
        try HistoryStore(context: container.mainContext).record("ゴミ箱のメモ")
        viewModel.tab = .snippets
        viewModel.reload()
        viewModel.query = "ゴミ箱"
        XCTAssertEqual(viewModel.otherTabMatch?.tab, .actions)
        viewModel.tab = .actions
        XCTAssertEqual(viewModel.otherTabMatch?.tab, .history)
        XCTAssertEqual(viewModel.otherTabMatch?.count, 1)
    }

    func testActionsTabListsQuickActions() {
        viewModel.tab = .actions
        XCTAssertTrue(viewModel.results.isEmpty)
        XCTAssertEqual(viewModel.actionResults, QuickAction.allCases)
        XCTAssertEqual(viewModel.itemCount, QuickAction.allCases.count)
        XCTAssertEqual(viewModel.selectedAction, .emptyTrash)
    }

    func testActionsTabIsNotRemembered() {
        // ⌘⇧V → ⏎ のつもりでゴミ箱を空にしないよう、アクションモードでは開き直さない
        viewModel.tab = .snippets
        viewModel.tab = .actions
        XCTAssertEqual(defaults.string(forKey: PanelTab.defaultsKey), "snippets")
        let reopened = PanelViewModel(context: container.mainContext, defaults: defaults)
        reopened.resetForShow()
        XCTAssertEqual(reopened.tab, .snippets)
    }

    func testConfirmInActionsRunsAction() {
        var ran: [QuickAction] = []
        var confirmed = false
        viewModel.onRunAction = { ran.append($0) }
        viewModel.onConfirm = { _, _ in confirmed = true }
        viewModel.tab = .actions
        viewModel.moveSelection(by: 1)
        viewModel.confirmSelection(action: .paste)
        XCTAssertEqual(ran, [.screenshot])
        XCTAssertFalse(confirmed)
    }

    /// 取り消せないアクションは、1 回目の確定では実行しない。2 回目で実行する（funpon #30）。
    func testIrreversibleActionNeedsSecondConfirm() {
        var ran: [QuickAction] = []
        viewModel.onRunAction = { ran.append($0) }
        viewModel.tab = .actions
        XCTAssertEqual(viewModel.selectedAction, .emptyTrash)

        let start = Date()
        viewModel.confirmSelection(now: start)
        XCTAssertEqual(ran, [])
        XCTAssertEqual(viewModel.armedAction, .emptyTrash)

        viewModel.confirmSelection(now: start.addingTimeInterval(1))
        XCTAssertEqual(ran, [.emptyTrash])
        XCTAssertNil(viewModel.armedAction)
    }

    /// 1 回目の直後に届いた確定では実行しない。1 回のつもりの ⏎ が 2 回届いても、空にしないため。
    func testSecondConfirmRightAfterTheFirstIsIgnored() {
        var ran: [QuickAction] = []
        viewModel.onRunAction = { ran.append($0) }
        viewModel.tab = .actions

        let start = Date()
        viewModel.confirmSelection(now: start)
        viewModel.confirmSelection(now: start.addingTimeInterval(0.1))
        XCTAssertEqual(ran, [])
        XCTAssertEqual(viewModel.armedAction, .emptyTrash, "1 回目のあとの状態のまま")

        viewModel.confirmSelection(now: start.addingTimeInterval(PanelViewModel.confirmAgainDelay + 0.1))
        XCTAssertEqual(ran, [.emptyTrash])
    }

    /// 取り消せるアクションは、これまでどおり 1 回で実行する。くり返しの間隔も見ない。
    func testReversibleActionRunsAtOnce() {
        var ran: [QuickAction] = []
        viewModel.onRunAction = { ran.append($0) }
        viewModel.tab = .actions
        viewModel.moveSelection(by: 1)
        let start = Date()
        viewModel.confirmSelection(now: start)
        viewModel.confirmSelection(now: start)
        XCTAssertEqual(ran, [.screenshot, .screenshot])
    }

    /// 選択、検索語、タブを変えるか、開き直したら、1 回目の前に戻す。
    func testArmedActionIsClearedByMovingAway() {
        var ran: [QuickAction] = []
        viewModel.onRunAction = { ran.append($0) }
        viewModel.tab = .actions

        viewModel.confirmSelection()
        viewModel.moveSelection(by: 1)
        XCTAssertNil(viewModel.armedAction)
        viewModel.moveSelection(by: -1)
        viewModel.confirmSelection()
        XCTAssertEqual(ran, [], "選び直したら、また 1 回目から")

        viewModel.query = "ゴミ"
        XCTAssertNil(viewModel.armedAction)

        viewModel.confirmSelection()
        viewModel.tab = .history
        XCTAssertNil(viewModel.armedAction)

        viewModel.tab = .actions
        viewModel.confirmSelection()
        viewModel.resetForShow(tab: .actions)
        XCTAssertNil(viewModel.armedAction)
        XCTAssertEqual(ran, [])
    }

    func testConfirmWithNoActionMatchDoesNothing() {
        var ran: [QuickAction] = []
        viewModel.onRunAction = { ran.append($0) }
        viewModel.tab = .actions
        viewModel.query = "存在しない"
        XCTAssertTrue(viewModel.actionResults.isEmpty)
        viewModel.confirmSelection()
        XCTAssertTrue(ran.isEmpty)
    }

    func testSearchFiltersActionsByLabel() {
        viewModel.tab = .actions
        viewModel.query = "ゴミ箱"
        XCTAssertEqual(viewModel.actionResults, [.emptyTrash])
        viewModel.query = "画面"
        XCTAssertEqual(viewModel.actionResults, [.screenRecording])
    }

    func testTabKeysCycleBothWays() {
        viewModel.toggleTab()
        viewModel.toggleTab()
        XCTAssertEqual(viewModel.tab, .actions)
        viewModel.toggleTab()
        XCTAssertEqual(viewModel.tab, .history)
        viewModel.previousTab()
        XCTAssertEqual(viewModel.tab, .actions)
    }

    func testShowWithTabOverridesRememberedTab() {
        viewModel.resetForShow(tab: .snippets)
        XCTAssertEqual(viewModel.tab, .snippets)
    }

    func testSortOrderIsPerTab() {
        viewModel.sortOrder = .mostUsed
        viewModel.toggleTab()
        viewModel.sortOrder = .title
        viewModel.previousTab()
        XCTAssertEqual(viewModel.sortOrder, .mostUsed)
        XCTAssertEqual(defaults.string(forKey: PanelTab.snippets.sortDefaultsKey), "title")
    }

    /// ピン留めは、どの並び順でも先に並ぶ（#72）。
    func testPinnedStayFirstInEverySortOrder() throws {
        let pinned = try XCTUnwrap(viewModel.results.first { $0.title == "signature in history" })
        let used = try XCTUnwrap(viewModel.results.first { $0.title == "brew install xcodegen" })
        viewModel.togglePinned(pinned)
        viewModel.recordPaste(of: used, to: nil)
        viewModel.recordPaste(of: used, to: nil)
        viewModel.reload()

        for order in PanelTab.history.sortOrders {
            viewModel.sortOrder = order
            XCTAssertEqual(
                viewModel.results.map(\.title), ["signature in history", "brew install xcodegen"],
                "並び順 \(order.rawValue) で、ピン留めが先に来ていない"
            )
        }
    }

    /// ピン留めの中と、それ以外の中で、それぞれ並び順を適用する。
    func testSortAppliesWithinPinnedAndWithinOthers() throws {
        let history = HistoryStore(context: container.mainContext)
        try history.record("third")
        try history.record("fourth")
        viewModel.reload()
        func entry(_ title: String) throws -> PanelEntry {
            try XCTUnwrap(viewModel.results.first { $0.title == title })
        }
        viewModel.togglePinned(try entry("signature in history"))
        viewModel.togglePinned(try entry("third"))
        // ピン留め: third 1 回、signature 0 回。それ以外: fourth 3 回、brew 1 回
        viewModel.recordPaste(of: try entry("third"), to: nil)
        viewModel.recordPaste(of: try entry("brew install xcodegen"), to: nil)
        for _ in 0..<3 { viewModel.recordPaste(of: try entry("fourth"), to: nil) }
        viewModel.reload()

        viewModel.sortOrder = .mostUsed
        XCTAssertEqual(
            viewModel.results.map(\.title),
            ["third", "signature in history", "fourth", "brew install xcodegen"]
        )
    }

    /// 検索語がキーワードの 1 つと一致するスニペットは、タイトルや内容に検索語を含むだけのものより先に来る。
    /// キーワードはカンマで分けてから比べる（保存した文字列 `gist, json` のままでは `json` と一致しない）。
    func testKeywordMatchComesFirstInSearch() throws {
        let snippets = SnippetStore(context: container.mainContext)
        _ = try snippets.create(title: "設定ファイル", content: "{}", keyword: "gist , json")
        // 検索語をタイトルと内容に含むが、キーワードにはない。名前順では、こちらが先に来る
        _ = try snippets.create(title: "json の整形", content: "jq . data.json", keyword: nil)
        viewModel.reload()
        viewModel.tab = .snippets
        viewModel.sortOrder = .title
        XCTAssertEqual(viewModel.results.map(\.title), ["json の整形", "メールの署名", "設定ファイル"])

        viewModel.query = "json"
        XCTAssertEqual(viewModel.results.map(\.title), ["設定ファイル", "json の整形"])
    }

    func testSnippetFromHistoryPrefillsAndSwitchesTab() throws {
        let entry = try XCTUnwrap(viewModel.results.first { $0.title == "brew install xcodegen" })
        viewModel.beginSnippet(from: entry)
        XCTAssertEqual(viewModel.tab, .snippets)
        XCTAssertEqual(viewModel.mode, .form(editing: nil, prefill: "brew install xcodegen"))

        viewModel.saveSnippet(editing: nil, title: "xcodegen", content: "brew install xcodegen", keyword: "")
        XCTAssertEqual(viewModel.mode, .list)
        XCTAssertEqual(viewModel.selectedEntry?.title, "xcodegen")
    }

    func testEditShortcutOnlyWorksInSnippets() {
        viewModel.beginEditSelectedSnippet()
        XCTAssertEqual(viewModel.mode, .list)
        viewModel.toggleTab()
        viewModel.beginEditSelectedSnippet()
        if case .form(let editing, _) = viewModel.mode {
            XCTAssertEqual(editing?.title, "メールの署名")
        } else {
            XCTFail("フォームが開いていない")
        }
    }
}

/// パネルのエラーは、起こした操作の文脈でだけ出す（#32）。
@MainActor
final class PanelErrorMessageTests: XCTestCase {
    private var container: ModelContainer!
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var viewModel: PanelViewModel!

    override func setUp() async throws {
        container = try PersistenceController.inMemory()
        suiteName = "fuda.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        let history = HistoryStore(context: container.mainContext)
        try history.record("one")
        try history.record("two")
        viewModel = PanelViewModel(context: container.mainContext, defaults: defaults)
        viewModel.resetForShow()
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testCancelFormClearsFormError() {
        viewModel.beginNewSnippet()
        viewModel.saveSnippet(editing: nil, title: "", content: "", keyword: "")
        XCTAssertNotNil(viewModel.errorMessage)
        viewModel.cancelForm()
        XCTAssertNil(viewModel.errorMessage)
    }

    /// 空の欄の名前を言う（#74）。
    func testSaveNamesTheEmptyField() {
        viewModel.beginNewSnippet()
        viewModel.saveSnippet(editing: nil, title: "", content: "本文", keyword: "")
        XCTAssertEqual(viewModel.errorMessage, "タイトルを入力してください")
        viewModel.saveSnippet(editing: nil, title: "署名", content: "", keyword: "")
        XCTAssertEqual(viewModel.errorMessage, "内容を入力してください")
        viewModel.saveSnippet(editing: nil, title: " ", content: "", keyword: "")
        XCTAssertEqual(viewModel.errorMessage, "タイトルと内容を入力してください")
    }

    /// 空白と改行だけの内容は、空として扱う。保存せず、フォームも閉じない。
    func testWhitespaceOnlyContentIsTreatedAsEmpty() throws {
        viewModel.beginNewSnippet()
        viewModel.saveSnippet(editing: nil, title: "署名", content: " \n\t　", keyword: "")
        XCTAssertEqual(viewModel.errorMessage, "内容を入力してください")
        XCTAssertEqual(viewModel.mode, .form(editing: nil, prefill: nil))
        XCTAssertTrue(try SnippetStore(context: container.mainContext).fetchAll().isEmpty)
    }

    /// 内容の前後の空白と改行は、落とさずに保存する（字下げや末尾の改行を残すため）。
    func testContentIsSavedWithoutTrimming() throws {
        viewModel.beginNewSnippet()
        viewModel.saveSnippet(editing: nil, title: "字下げ", content: "  本文\n", keyword: "")
        XCTAssertNil(viewModel.errorMessage)
        XCTAssertEqual(try SnippetStore(context: container.mainContext).fetchAll().first?.content, "  本文\n")
    }

    /// 空の欄のエラーは、入力に合わせて文言を直し、空の欄がなくなったら消す。
    func testMissingFieldErrorFollowsInput() {
        viewModel.beginNewSnippet()
        viewModel.saveSnippet(editing: nil, title: "", content: "", keyword: "")
        XCTAssertEqual(viewModel.errorMessage, "タイトルと内容を入力してください")
        viewModel.formInputChanged(title: "署名", content: "")
        XCTAssertEqual(viewModel.errorMessage, "内容を入力してください")
        viewModel.formInputChanged(title: "署名", content: "本文")
        XCTAssertNil(viewModel.errorMessage)
        // 消えたあとは、また空にしても、保存するまで出さない
        viewModel.formInputChanged(title: "", content: "本文")
        XCTAssertNil(viewModel.errorMessage)
    }

    /// 保存する前は、欄が空でもエラーを出さない。
    func testInputBeforeSavingShowsNoError() {
        viewModel.beginNewSnippet()
        viewModel.formInputChanged(title: "", content: "")
        XCTAssertNil(viewModel.errorMessage)
    }

    /// 空の欄のエラーでないもの（保存の失敗など）は、入力では消さない。原因がなくなったとは限らないため。
    func testInputDoesNotClearOtherErrors() {
        viewModel.beginNewSnippet()
        viewModel.saveSnippet(editing: nil, title: "", content: "", keyword: "")
        viewModel.errorMessage = "スニペットを保存できませんでした"
        viewModel.formInputChanged(title: "署名", content: "本文")
        XCTAssertEqual(viewModel.errorMessage, "スニペットを保存できませんでした")
    }

    func testOpeningFormClearsListError() {
        viewModel.errorMessage = "一覧のエラー"
        viewModel.beginNewSnippet()
        XCTAssertNil(viewModel.errorMessage)
    }

    /// 並び順を変えると選択が先頭に戻るので、前の行について出したエラーは消す（#89）。
    func testChangingSortOrderClearsListError() {
        viewModel.errorMessage = "一覧のエラー"
        viewModel.sortOrder = .mostUsed
        XCTAssertNil(viewModel.errorMessage)
    }

    func testMovingSelectionClearsListError() {
        viewModel.errorMessage = "一覧のエラー"
        viewModel.moveSelection(by: 1)
        XCTAssertNil(viewModel.errorMessage)
    }

    func testSwitchingTabClearsListError() {
        viewModel.errorMessage = "一覧のエラー"
        viewModel.toggleTab()
        XCTAssertNil(viewModel.errorMessage)
    }

    func testChangingQueryClearsListError() {
        viewModel.errorMessage = "一覧のエラー"
        viewModel.query = "o"
        XCTAssertNil(viewModel.errorMessage)
    }
}

/// 削除は確認せずに行い、パネルを閉じるまで ⌘Z で戻せる（#33）。
@MainActor
final class PanelUndoDeleteTests: XCTestCase {
    private var container: ModelContainer!
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var viewModel: PanelViewModel!
    private var notices: [String] = []
    private var undoOffers: [Bool] = []

    override func setUp() async throws {
        container = try PersistenceController.inMemory()
        suiteName = "fuda.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        let history = HistoryStore(context: container.mainContext)
        try history.record("old", at: Date(timeIntervalSinceNow: -60))
        try history.record("new", at: Date(timeIntervalSinceNow: -30))
        _ = try SnippetStore(context: container.mainContext).create(title: "署名", content: "--", keyword: nil)
        viewModel = PanelViewModel(context: container.mainContext, defaults: defaults)
        notices = []
        undoOffers = []
        viewModel.onNotify = { [unowned self] message, _, offersUndo in
            notices.append(message)
            undoOffers.append(offersUndo)
        }
        viewModel.resetForShow(tab: .history)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func historyCount() throws -> Int {
        try HistoryStore(context: container.mainContext).fetchAll().count
    }

    func testDeleteHidesAndUndoRestoresAndSelects() throws {
        let entry = try XCTUnwrap(viewModel.results.first { $0.title == "new" })
        viewModel.delete(entry)
        XCTAssertEqual(viewModel.results.map(\.title), ["old"])
        XCTAssertEqual(notices, ["履歴から削除しました（⌘Z で戻せます）"])
        XCTAssertEqual(undoOffers, [true], "戻し方を知らせた HUD は、パネルを閉じるときに消す")

        XCTAssertTrue(viewModel.undo())
        XCTAssertEqual(viewModel.results.map(\.title), ["new", "old"])
        XCTAssertEqual(viewModel.selectedEntry?.title, "new")
        XCTAssertFalse(viewModel.undo())

        viewModel.commitDeletions()
        XCTAssertEqual(try historyCount(), 2)
    }

    func testRedoDeletesAgain() throws {
        let entry = try XCTUnwrap(viewModel.results.first { $0.title == "new" })
        viewModel.delete(entry)
        XCTAssertTrue(viewModel.undo())
        XCTAssertTrue(viewModel.redo())
        XCTAssertEqual(viewModel.results.map(\.title), ["old"])
    }

    func testCommitOnCloseRemovesFromStoreAndClearsUndo() throws {
        let entry = try XCTUnwrap(viewModel.results.first { $0.title == "new" })
        viewModel.delete(entry)
        XCTAssertEqual(try historyCount(), 2)
        viewModel.commitDeletions()
        XCTAssertEqual(try historyCount(), 1)
        XCTAssertFalse(viewModel.undo())
    }

    func testCopiedAgainAfterDeleteIsKept() throws {
        let entry = try XCTUnwrap(viewModel.results.first { $0.title == "old" })
        viewModel.delete(entry, now: Date(timeIntervalSinceNow: -10))
        try HistoryStore(context: container.mainContext).record("old")
        viewModel.commitDeletions()
        XCTAssertEqual(try historyCount(), 2)
    }

    func testUndoSnippetDeleteSwitchesBackToSnippets() throws {
        viewModel.tab = .snippets
        let entry = try XCTUnwrap(viewModel.results.first)
        viewModel.delete(entry)
        XCTAssertEqual(notices, ["スニペット「署名」を削除しました（⌘Z で戻せます）"])
        viewModel.tab = .history
        XCTAssertTrue(viewModel.undo())
        XCTAssertEqual(viewModel.tab, .snippets)
        XCTAssertEqual(viewModel.selectedEntry?.title, "署名")
    }

    func testReopeningCommitsDeletions() throws {
        let entry = try XCTUnwrap(viewModel.results.first { $0.title == "new" })
        viewModel.delete(entry)
        viewModel.resetForShow()
        XCTAssertEqual(viewModel.results.map(\.title), ["old"])
        XCTAssertFalse(viewModel.undo())
    }
}

/// 選択中の項目へのキー操作（#35）。
@MainActor
final class PanelRowKeyTests: XCTestCase {
    private var container: ModelContainer!
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var viewModel: PanelViewModel!

    override func setUp() async throws {
        container = try PersistenceController.inMemory()
        suiteName = "fuda.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        let history = HistoryStore(context: container.mainContext)
        try history.record("/tmp/a.txt", type: .file, at: Date(timeIntervalSinceNow: -60))
        try history.record("text", at: Date(timeIntervalSinceNow: -30))
        _ = try SnippetStore(context: container.mainContext).create(title: "署名", content: "--", keyword: nil)
        viewModel = PanelViewModel(context: container.mainContext, defaults: defaults)
        viewModel.resetForShow(tab: .history)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testDeleteSelectedIsUndoable() {
        XCTAssertEqual(viewModel.selectedEntry?.title, "text")
        XCTAssertTrue(viewModel.deleteSelected())
        XCTAssertEqual(viewModel.results.count, 1)
        XCTAssertTrue(viewModel.undo())
        XCTAssertEqual(viewModel.results.count, 2)
    }

    /// 検索欄に文字があるあいだは、⌘⌫ を検索欄（行頭まで消す）に任せる（funpon #24）。
    func testDeleteSelectedDoesNothingWhileSearching() {
        viewModel.query = "te"
        XCTAssertEqual(viewModel.selectedEntry?.title, "text")
        XCTAssertFalse(viewModel.deleteSelected())
        XCTAssertEqual(viewModel.results.count, 1)

        viewModel.query = ""
        XCTAssertTrue(viewModel.deleteSelected())
    }

    func testDeleteSelectedDoesNothingInActions() {
        viewModel.tab = .actions
        XCTAssertFalse(viewModel.deleteSelected())
    }

    func testTogglePinnedSelectedOnlyInHistory() {
        XCTAssertTrue(viewModel.togglePinnedSelected())
        XCTAssertEqual(viewModel.results.first?.isPinned, true)
        viewModel.tab = .snippets
        XCTAssertFalse(viewModel.togglePinnedSelected())
    }

    func testBeginSnippetFromSelectedOnlyForText() {
        viewModel.moveSelection(by: 1)
        XCTAssertTrue(viewModel.selectedEntry?.isFile ?? false)
        XCTAssertFalse(viewModel.beginSnippetFromSelected())
        XCTAssertEqual(viewModel.mode, .list)

        viewModel.moveSelection(by: -1)
        XCTAssertTrue(viewModel.beginSnippetFromSelected())
        XCTAssertEqual(viewModel.mode, .form(editing: nil, prefill: "text"))
    }
}

/// スニペットの編集中の esc は、変更があるときだけ確かめる（#34）。
@MainActor
final class PanelDiscardFormTests: XCTestCase {
    private var container: ModelContainer!
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var viewModel: PanelViewModel!

    override func setUp() async throws {
        container = try PersistenceController.inMemory()
        suiteName = "fuda.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        viewModel = PanelViewModel(context: container.mainContext, defaults: defaults)
        viewModel.resetForShow()
        viewModel.beginNewSnippet()
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testCancelWithoutChangesClosesRightAway() {
        viewModel.requestCancelForm()
        XCTAssertEqual(viewModel.mode, .list)
        XCTAssertFalse(viewModel.confirmingDiscard)
    }

    func testCancelWithChangesAsksFirst() {
        viewModel.formIsDirty = true
        viewModel.requestCancelForm()
        XCTAssertTrue(viewModel.confirmingDiscard)
        XCTAssertEqual(viewModel.mode, .form(editing: nil, prefill: nil))

        viewModel.cancelForm()
        XCTAssertEqual(viewModel.mode, .list)
        XCTAssertFalse(viewModel.formIsDirty)
        XCTAssertFalse(viewModel.confirmingDiscard)
    }

    func testOpeningFormAgainStartsClean() {
        viewModel.formIsDirty = true
        viewModel.cancelForm()
        viewModel.beginNewSnippet()
        XCTAssertFalse(viewModel.formIsDirty)
    }

    /// 未保存の変更があるままパネルを閉じて開き直しても、フォームを残す（funpon #23）。
    func testReopeningKeepsDraft() {
        viewModel.formIsDirty = true
        XCTAssertTrue(viewModel.hasDraft)
        viewModel.resetForShow()
        XCTAssertEqual(viewModel.mode, .form(editing: nil, prefill: nil))
        XCTAssertTrue(viewModel.formIsDirty)

        // タブを指定して開いても、下書きを先に出す
        viewModel.resetForShow(tab: .history)
        XCTAssertEqual(viewModel.mode, .form(editing: nil, prefill: nil))
        XCTAssertEqual(viewModel.tab, .snippets)
    }

    /// 変更のないフォームは、これまでどおり開き直すと一覧に戻る。
    func testReopeningClosesCleanForm() {
        XCTAssertFalse(viewModel.hasDraft)
        viewModel.resetForShow()
        XCTAssertEqual(viewModel.mode, .list)
    }

    /// ⌘, で設定を開く前。変更がなければ、そのままパネルを離れてよい。
    func testLeavingWithoutChangesIsAllowed() {
        XCTAssertTrue(viewModel.requestLeave())
        XCTAssertFalse(viewModel.confirmingDiscard)

        viewModel.cancelForm()
        XCTAssertTrue(viewModel.requestLeave(), "一覧からはいつでも離れてよい")
    }

    /// 変更があれば、離れずに「変更を破棄しますか？」を出す（esc と同じ扱い）。
    func testLeavingWithChangesAsksFirst() {
        viewModel.formIsDirty = true
        XCTAssertFalse(viewModel.requestLeave())
        XCTAssertTrue(viewModel.confirmingDiscard)
        XCTAssertEqual(viewModel.mode, .form(editing: nil, prefill: nil))
    }
}
