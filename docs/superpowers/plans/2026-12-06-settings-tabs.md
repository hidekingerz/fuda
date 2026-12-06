# 設定画面のタブ化と UI の細かな改善 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 設定画面をツールバー形式のタブに分けてスクロールを無くし、アプリを日本語扱いにし、アクションの行に説明と「未割り当て」を出す。

**Architecture:** `SettingsWindowController` が `NSTabViewController`（`.toolbar` 形式）を持ち、各タブに `NSHostingController` で SwiftUI のビューを入れる。`SettingsView` は 4 つのタブ用ビューに分ける。設定画面の項目の並びは `SettingsTab` 列挙型で決める。

**Tech Stack:** Swift / SwiftUI / AppKit、KeyboardShortcuts、XcodeGen、XCTest

**Spec:** `docs/superpowers/specs/2026-12-06-settings-tabs-design.md`

## Global Constraints

- タブの順・ラベル・アイコンは 一般 `gearshape`、ショートカット `keyboard`、履歴 `clock.arrow.circlepath`、権限 `lock.shield`。
- 横幅は 420 のまま、高さは中身に合わせる。どのタブもスクロールなしで全項目が見えること。
- ゴミ箱のアクションの説明文は「Finder のゴミ箱を確認なしで空にします」。未割り当てのときの表示は「未割り当て」。
- 開発言語は `options.developmentLanguage: ja`。
- テストのコマンド: `xcodegen generate && xcodebuild test -project fuda.xcodeproj -scheme fuda -destination 'platform=macOS' -derivedDataPath build/DerivedData`

## Review Focus

1. 項目がいちばん多い「履歴」タブも、スクロールなしで収まる（手動確認とスクリーンショット、Task 1）。
2. 権限タブにある 1 秒ごとの許可状態の更新が、タブを分けたあとも動き続ける（手動確認、Task 1）。
3. 設定ウィンドウを開き直しても、タブの状態や高さが崩れない（手動確認、Task 1）。
4. ショートカット入力欄が「キーを記録」になる（ビルドした Info.plist の `CFBundleDevelopmentRegion` が ja であることと、スクリーンショット、Task 2）。
5. 新しいアクションを足したとき、説明文がないままにならない（`testEveryActionHasDetail`、Task 2）。

---

### Task 1: 設定画面をタブに分ける

**Files:**
- Modify: `Sources/Settings/SettingsView.swift`（4 つのビューに分ける）
- Modify: `Sources/Settings/SettingsWindowController.swift`
- Create: `Sources/Settings/SettingsTab.swift`
- Create: `Tests/SettingsTabTests.swift`

**Interfaces:**
- Produces:
  - `enum SettingsTab: CaseIterable { case general, shortcuts, history, permissions }`
  - `var label: String`、`var symbolName: String`
  - SwiftUI ビュー `GeneralSettingsView`、`ShortcutSettingsView`、`HistorySettingsView`、`PermissionSettingsView`

- [ ] **Step 1: 失敗するテストを書く**

```swift
func testTabsInOrder() {
    XCTAssertEqual(SettingsTab.allCases.map(\.label), ["一般", "ショートカット", "履歴", "権限"])
    XCTAssertEqual(SettingsTab.allCases.map(\.symbolName), ["gearshape", "keyboard", "clock.arrow.circlepath", "lock.shield"])
}
```

- [ ] **Step 2: テストが失敗することを確認する**（`SettingsTab` が見つからずビルドエラー）

- [ ] **Step 3: `SettingsTab` を実装し、`SettingsView` を 4 つのビューに分ける**

- 中身はそのまま移す。「アクション」セクションは `ShortcutSettingsView` に入れる。
- `.formStyle(.grouped)` と `.frame(width: 420)` は各ビューに付ける。
- 貼り付けの記録の消去確認（`confirmationDialog`）は `HistorySettingsView` へ、1 秒タイマーは `PermissionSettingsView` へ移す。

- [ ] **Step 4: `SettingsWindowController` を作り直す**

- `NSTabViewController` の `tabStyle = .toolbar` を使う。
- タブごとに `NSTabViewItem` を作る。`viewController` は `NSHostingController`（`sizingOptions = .preferredContentSize`）、`label` と `image` は `NSImage(systemSymbolName:accessibilityDescription:)` から作る。
- ウィンドウは `NSWindow(contentViewController:)` で作り、タイトルは「fuda 設定」のまま。

- [ ] **Step 5: テストを実行して通ることを確認する**（全件）

- [ ] **Step 6: スクリーンショットで確かめる**

デモ用データで起動し、`fuda://settings` で開く。4 タブを順に撮って目で確認する。タブの切り替えは、ウィンドウのツールバーを `osascript` から System Events でクリックして行う。クリックできないときは、利用者に確認を任せる。

- [ ] **Step 7: コミットする** `設定画面をタブに分けてスクロールを無くす`

### Task 2: 日本語化とアクションの行

**Files:**
- Modify: `project.yml`
- Modify: `Sources/Actions/QuickAction.swift`、`Sources/Panel/PanelView.swift`（`ActionRow`）
- Modify: `Tests/QuickActionTests.swift`

**Interfaces:**
- Produces: `QuickAction.detail: String`

- [ ] **Step 1: 失敗するテストを書く**

```swift
func testEveryActionHasDetail() {
    for action in QuickAction.allCases { XCTAssertFalse(action.detail.isEmpty) }
    XCTAssertEqual(QuickAction.emptyTrash.detail, "Finder のゴミ箱を確認なしで空にします")
}
```

- [ ] **Step 2: テストが失敗することを確認する**

- [ ] **Step 3: 実装する**

- `QuickAction.detail` を追加する。
- `ActionRow` はラベルの下に detail を 11pt の secondary で出す（`HistoryRow` の subtitle に合わせる）。
- 右端は、ショートカットがあれば `description`、なければ「未割り当て」を `.tertiary` で出す。
- `project.yml` の `options` に `developmentLanguage: ja` を足す。

- [ ] **Step 4: テストとビルドを実行し、Info.plist の `CFBundleDevelopmentRegion` が ja であることを確認する**

- [ ] **Step 5: スクリーンショットで、ショートカット入力欄が「キーを記録」に、アクションの行に説明と「未割り当て」が出ていることを確かめる**

- [ ] **Step 6: コミットする** `アプリを日本語扱いにし、アクションの行に説明と未割り当てを出す`
