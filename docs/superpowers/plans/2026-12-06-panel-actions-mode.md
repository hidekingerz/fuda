# パネルの「アクション」モード Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** パネルに 3 つ目のモード「アクション」を足し、`QuickAction` をキーボードで選んで実行できるようにする。

**Architecture:** `PanelTab` に `.actions` を足し、⇥ を 3 つのモードを順に回る操作にする。`PanelViewModel` はアクションを `PanelEntry` に混ぜず、`actionResults: [QuickAction]` として別に持つ。確定すると `onRunAction` を呼び、`PanelController` がパネルを閉じてから `QuickAction.run()` を呼ぶ。

**Tech Stack:** Swift / SwiftUI / AppKit、KeyboardShortcuts、SwiftData、XCTest、XcodeGen

**Spec:** `docs/superpowers/specs/2026-12-06-panel-actions-mode-design.md`

## Global Constraints

- モードの順は 履歴 → スニペット → アクション。⇥ で次へ、⇧⇥ で前へ回る（⇧⇥ を逆回りにするのは計画時の判断。2 モードのときは ⇧⇥ も同じ切り替えだった）。⌘3 でアクションへ移る。
- `PanelTab.actions` の rawValue は `"actions"`、ラベルは `"アクション"`。
- アクションの並びは `QuickAction.allCases` の宣言順で固定する。並び替えメニューは出さない。検索の対象はラベル。
- ⏎・⇧⏎・クリックのどれでも実行する。`ConfirmAction` の設定は関係しない。パネルを閉じてから実行する。
- 実行回数は記録しない。
- 「アクションを開く」グローバルショートカットは `toggleActions` で、既定値はなし。
- UI の文言とコミットメッセージは日本語。`xcodegen generate` で生成し、テストは `xcodebuild test -project fuda.xcodeproj -scheme fuda -destination 'platform=macOS' -derivedDataPath build/DerivedData` で実行する。

## Review Focus

1. 前回アクションモードで閉じた → 次に開くとアクションモードで開き、選択は先頭にある（`testActionsTabIsRemembered`、Task 1）。
2. アクションモードで検索して 0 件のときに ⏎ → 何も実行しない（`testConfirmWithNoActionMatchDoesNothing`、Task 1）。
3. 検索語が履歴とアクションの両方に一致する → 一致件数の表示は ⇥ で次に来るモードを優先する（`testOtherTabMatchPrefersNextTab`、Task 1）。
4. アクションモードで ⌘E や ⌘N を押す → ⌘E は何もしない（既存の `tab == .snippets` ガード）。⌘N はスニペットモードへ移ってフォームを開く（既存の動作のまま）。
5. 実行に失敗したときのアラート → パネルが閉じたあとで前面に出る（手動確認、Task 2）。

---

### Task 1: 3 つのモードと ViewModel

**Files:**
- Modify: `Sources/Panel/PanelTab.swift`
- Modify: `Sources/Panel/PanelViewModel.swift`
- Modify: `Sources/Actions/QuickAction.swift`（`symbolName` を追加）
- Modify: `Tests/PanelTabTests.swift`、`Tests/QuickActionTests.swift`
- Modify: `Sources/Panel/PanelView.swift`（`tab.other` と `otherTabMatchCount` を使っている 3 か所だけ直す。コンパイルを通すため）

**Interfaces:**
- Produces:
  - `PanelTab.actions`、`var next: PanelTab`、`var previous: PanelTab`（`other` は削除）
  - `PanelTab.actions.sortOrders == []`
  - `QuickAction.symbolName: String`（`emptyTrash` は `"trash"`）
  - `PanelViewModel`:
    - `@Published private(set) var actionResults: [QuickAction]`
    - `@Published private(set) var otherTabMatch: (tab: PanelTab, count: Int)?`（`otherTabMatchCount` を置き換える）
    - `var selectedAction: QuickAction?`
    - `var itemCount: Int`（今のモードの件数）
    - `var onRunAction: ((QuickAction) -> Void)?`
    - `func toggleTab()`（next へ）、`func previousTab()`

- [ ] **Step 1: 失敗するテストを書く**

`PanelTabTests` の `testOtherFlips` は、次のテストに置き換える。

```swift
func testTabsCycleInOrder() {
    XCTAssertEqual(PanelTab.allCases, [.history, .snippets, .actions])
    XCTAssertEqual(PanelTab.history.next, .snippets)
    XCTAssertEqual(PanelTab.snippets.next, .actions)
    XCTAssertEqual(PanelTab.actions.next, .history)
    for tab in PanelTab.allCases { XCTAssertEqual(tab.next.previous, tab) }
    XCTAssertEqual(PanelTab.resolve("actions"), .actions)
    XCTAssertTrue(PanelTab.actions.sortOrders.isEmpty)
}
```

`PanelViewModelTabTests` に次を追加する（setUp のデータはそのまま）。

```swift
func testActionsTabListsQuickActions() {
    viewModel.tab = .actions
    XCTAssertTrue(viewModel.results.isEmpty)
    XCTAssertEqual(viewModel.actionResults, QuickAction.allCases)
    XCTAssertEqual(viewModel.itemCount, QuickAction.allCases.count)
    XCTAssertEqual(viewModel.selectedAction, .emptyTrash)
}

func testActionsTabIsRemembered() {
    viewModel.tab = .actions
    let reopened = PanelViewModel(context: container.mainContext, defaults: defaults)
    reopened.resetForShow()
    XCTAssertEqual(reopened.tab, .actions)
    XCTAssertEqual(reopened.selectedIndex, 0)
}

func testConfirmInActionsRunsAction() {
    var ran: [QuickAction] = []
    var confirmed = false
    viewModel.onRunAction = { ran.append($0) }
    viewModel.onConfirm = { _, _ in confirmed = true }
    viewModel.tab = .actions
    viewModel.confirmSelection(action: .paste)
    XCTAssertEqual(ran, [.emptyTrash])
    XCTAssertFalse(confirmed)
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
}

func testOtherTabMatchPrefersNextTab() {
    // 履歴にもアクションにも一致する語。スニペットからは ⇥ でアクションが先に来る
    try? HistoryStore(context: container.mainContext).record("ゴミ箱のメモ")
    viewModel.tab = .snippets
    viewModel.reload()
    viewModel.query = "ゴミ箱"
    XCTAssertEqual(viewModel.otherTabMatch?.tab, .actions)
    viewModel.tab = .actions
    XCTAssertEqual(viewModel.otherTabMatch?.tab, .history)
    XCTAssertEqual(viewModel.otherTabMatch?.count, 1)
}

func testTabKeysCycleBothWays() {
    viewModel.toggleTab(); viewModel.toggleTab()
    XCTAssertEqual(viewModel.tab, .actions)
    viewModel.toggleTab()
    XCTAssertEqual(viewModel.tab, .history)
    viewModel.previousTab()
    XCTAssertEqual(viewModel.tab, .actions)
}
```

既存の `testOtherTabMatchCount` は、`otherTabMatch?.count` と `otherTabMatch?.tab == .snippets` を確かめる形に書き換える。空のクエリのときは `XCTAssertNil(viewModel.otherTabMatch)` にする。

`QuickActionTests` に `XCTAssertEqual(QuickAction.emptyTrash.symbolName, "trash")` を追加する。

- [ ] **Step 2: テストが失敗することを確認する**

Run: `xcodegen generate && xcodebuild test ... -only-testing:fudaTests/PanelTabTests -only-testing:fudaTests/PanelViewModelTabTests -only-testing:fudaTests/QuickActionTests`
Expected: `.actions`、`next`、`actionResults` などが見つからずビルドエラー

- [ ] **Step 3: `PanelTab` を実装する**

- `.actions` を足し、`next` と `previous` は `allCases` の順で回す。
- `sortOrders` は `.actions` なら `[]`。`defaultSort` は `.title`（使わないが、型の都合で値が要る）。`sortDefaultsKey` は `"actionSortOrder"`。

- [ ] **Step 4: `PanelViewModel` を実装する**

- `sortOrder` は、`.actions` のとき getter が `tab.defaultSort` を返し、setter は何もしない。
- `applyFilter` は、`.actions` のとき `results = []`、`actionResults = PanelSearch.filter(QuickAction.allCases, query:, text: \.label)` にする。それ以外のモードでは `actionResults = []`。
- `otherTabMatch` は、`[tab.next, tab.next.next]` の順に一致件数を数え、最初に 1 件以上あったモードとその件数にする。クエリが空なら nil。
- `moveSelection` は `results.count` のかわりに `itemCount` を使う。
- `confirmSelection` は、`.actions` のとき `selectedAction` があれば `onRunAction?(action)` を呼んで終わる。
- `toggleTab()` は `tab = tab.next`、`previousTab()` は `tab = tab.previous`。
- `QuickAction.symbolName` を追加する。

- [ ] **Step 5: `PanelView` がコンパイルできるように直す**

- `otherTabHint` は `viewModel.otherTabMatch` を使う。ラベルは `match.tab.label`、ボタンを押すと `viewModel.tab = match.tab`。
- フッターの ⇥ の案内は `viewModel.tab.next.label`。
- `content` と `emptyMessage` の switch には `.actions` を足す。ここではまだ `EmptyView()` と空文字でよい（Task 2 で作る）。

- [ ] **Step 6: テストを実行して通ることを確認する**

Run: 全体のテストコマンド
Expected: `** TEST SUCCEEDED **`

- [ ] **Step 7: コミットする**

```bash
git add Sources/Panel Sources/Actions/QuickAction.swift Tests docs/superpowers
git commit -m "パネルのモードに「アクション」を足す（一覧と実行の状態管理）"
```

### Task 2: 表示・キー操作・設定

**Files:**
- Modify: `Sources/Panel/PanelView.swift`
- Modify: `Sources/Panel/PanelController.swift`
- Modify: `Sources/App/Shortcuts.swift`、`Sources/App/AppDelegate.swift`、`Sources/Settings/SettingsView.swift`
- Modify: `README.md`

**Interfaces:**
- Consumes: Task 1 の `actionResults`、`selectedIndex`、`onRunAction`、`previousTab()`、`otherTabMatch`、`QuickAction.symbolName`、`PanelTab.next`
- Produces: `KeyboardShortcuts.Name.toggleActions`（既定なし）

- [ ] **Step 1: `PanelView` でアクションモードを表示する**

- `content` の `.actions` は `ActionRow` の一覧にする。
  - `ActionRow` は、`Image(systemName: action.symbolName)`、ラベル、右端に `KeyboardShortcuts.getShortcut(for: action.shortcutName)?.description`（nil なら出さない）を並べる。
  - 選択中の見た目は `HistoryRow` に合わせる。
  - 1 回クリックで選択と実行（`selectedIndex = i; confirmSelection()`）。
  - 右クリックメニューは「実行」だけ。
  - `selectedIndex` が変わったら、`scrollTo` で選択行が見える位置まで動かす。
- 検索欄の placeholder は `"アクションを検索"`。
- アクションモードでは並び替えメニューを出さない（`tab.sortOrders.isEmpty` で判定する）。
- `emptyState` のアイコンは `"bolt"`。文言は、検索中なら既存の「一致する項目がありません」、そうでなければ「アクションはありません」。
- フッターは、アクションモードでは `⏎ 実行` だけを出し、⇧⏎ の案内は出さない。件数は `viewModel.itemCount` を使う。

- [ ] **Step 2: `PanelController` を直す**

- `viewModel.onRunAction = { [weak self] action in self?.hide(); action.run() }`
- ⇥ の処理を、修飾キーなしなら `toggleTab()`、⇧ なら `previousTab()` に分ける。
- ⌘3 で `viewModel.tab = .actions`。

- [ ] **Step 3: 「アクションを開く」ショートカットを足す**

- `Shortcuts.swift` に `static let toggleActions = Self("toggleActions")` を追加する。
- `AppDelegate` で `toggle(tab: .actions)` を登録する。
- `SettingsView` の「ショートカット」セクションに `KeyboardShortcuts.Recorder("アクションを開く:", name: .toggleActions)` を足す。
- 同じセクションの説明文は「⇥ で履歴・スニペット・アクションを切り替えられます。」に変える。

- [ ] **Step 4: README を更新する**

- 冒頭の説明は「履歴」「スニペット」「アクション」の 3 つのモードにする。
- 操作表の切り替えの行は `⇥ / ⇧⇥（または ⌘1 / ⌘2 / ⌘3）` にする。
- ゴミ箱の行は「パネルのアクションモードで ⏎、または設定で割り当てたキー」にする。

- [ ] **Step 5: テストとビルドを実行する**

Run: 全体のテストコマンド
Expected: `** TEST SUCCEEDED **`

- [ ] **Step 6: 手動で確認する**（ゴミ箱が実際に空になるので、利用者に任せる）

`open build/DerivedData/Build/Products/Debug/fuda.app` で起動し、次を確かめる。
- ⇥ と ⇧⇥ で 3 つのモードを回れる
- ⌘3 でアクションモードに移れる
- 「ゴミ箱」と検索すると絞り込まれる
- ⏎ でパネルが閉じ、ゴミ箱が空になる
- 失敗したときのアラートが前面に出る
- 設定の「アクションを開く」が使える

- [ ] **Step 7: コミットする**

```bash
git add Sources README.md
git commit -m "パネルのアクションモードの表示とキー操作を追加する"
```
