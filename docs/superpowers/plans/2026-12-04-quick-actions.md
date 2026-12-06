# クイックアクション Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 設定画面で割り当てたショートカットで Finder のゴミ箱を空にする。アクションは `QuickAction` 列挙型に足していける形にする。

**Architecture:** `QuickAction` 列挙型が各アクションのショートカット名・ラベル・実行内容を持つ。`AppDelegate` と `SettingsView` は `QuickAction.allCases` を回して登録・表示する。ゴミ箱は `NSAppleScript` で Finder に頼む。

**Tech Stack:** Swift / SwiftUI / AppKit、KeyboardShortcuts、XcodeGen、XCTest

**Spec:** `docs/superpowers/specs/2026-12-04-quick-actions-design.md`

## Global Constraints

- ショートカットの既定値は割り当てない（`KeyboardShortcuts.Name` に default を渡さない）。
- ショートカット名は `quickAction.<rawValue>`。
- ゴミ箱は `tell application "Finder" to empty trash` で空にする。確認ダイアログは出さない。
- Hardened Runtime 有効のまま。entitlements に `com.apple.security.automation.apple-events` = true、Info.plist に `NSAppleEventsUsageDescription` を入れる（どちらも `project.yml` から生成する）。
- 成功時は fuda から何も出さない。失敗時は `NSAlert` で、「システム設定 > プライバシーとセキュリティ > オートメーション」で fuda に Finder の操作を許可するよう案内する。
- UI の文言は日本語。コミットメッセージも日本語で、既存の書き方（1 行目は要約、必要なら箇条書き）に合わせる。
- `fuda.xcodeproj` は生成物。変更後は `xcodegen generate` を実行する。

## Review Focus

1. Finder の操作を許可していない（拒否済み）状態でショートカットを押す → 黙って失敗せず、アラートで案内が出ること（手動確認、Task 2）。
2. ゴミ箱が空のときに押す → エラーのアラートを出さないこと（Finder は空でも成功を返す。手動確認、Task 2）。
3. 署名済みビルドで初回に押す → 許可ダイアログが出ること。entitlement が抜けると、ダイアログが出ないまま errAEEventNotPermitted（-1743）で失敗する（手動確認、Task 2）。
4. アクションを足したとき、ショートカット名が重複しない → `testShortcutNamesAreUniqueAndPrefixed`（Task 1）。
5. 既定のショートカットが付いていない → `testNoDefaultShortcut`（Task 1）。

---

### Task 1: `QuickAction` と設定・登録の配線

**Files:**
- Create: `Sources/Actions/QuickAction.swift`
- Create: `Tests/QuickActionTests.swift`
- Modify: `Sources/App/AppDelegate.swift`（`toggleSnippets` の onKeyDown 登録のすぐ後）
- Modify: `Sources/Settings/SettingsView.swift`（「ショートカット」セクションの後に「アクション」セクションを追加）

**Interfaces:**
- Produces:
  - `enum QuickAction: String, CaseIterable, Identifiable { case emptyTrash }`
  - `var id: String`（rawValue）
  - `var label: String`。`emptyTrash` は `"ゴミ箱を空にする"`。
  - `var shortcutName: KeyboardShortcuts.Name`。`Self("quickAction.\(rawValue)")` で、default は渡さない。
  - `@MainActor func run()`。Task 1 では `emptyTrash` は `TrashService.empty()` を呼ぶ。`TrashService` は Task 2 で作るので、Task 1 では `Sources/Actions/TrashService.swift` に `enum TrashService { @MainActor static func empty() {} }` の空実装を置いておく。

- [ ] **Step 1: 失敗するテストを書く**（`Tests/QuickActionTests.swift`、XCTest、`@testable import fuda`）

```swift
func testEveryActionHasLabel() {
    for action in QuickAction.allCases { XCTAssertFalse(action.label.isEmpty) }
    XCTAssertEqual(QuickAction.emptyTrash.label, "ゴミ箱を空にする")
}

func testShortcutNamesAreUniqueAndPrefixed() {
    let names = QuickAction.allCases.map(\.shortcutName.rawValue)
    XCTAssertEqual(Set(names).count, names.count)
    XCTAssertEqual(QuickAction.emptyTrash.shortcutName.rawValue, "quickAction.emptyTrash")
}

func testNoDefaultShortcut() {
    for action in QuickAction.allCases { XCTAssertNil(action.shortcutName.defaultShortcut) }
}
```

- [ ] **Step 2: テストが失敗することを確認する**

Run: `xcodegen generate && xcodebuild test -project fuda.xcodeproj -scheme fuda -destination 'platform=macOS' -derivedDataPath build/DerivedData -only-testing:fudaTests/QuickActionTests`
Expected: `QuickAction` が見つからずビルドエラー

- [ ] **Step 3: `QuickAction` と `TrashService` の空実装を追加する**

- [ ] **Step 4: `AppDelegate` で登録する**

`for action in QuickAction.allCases { KeyboardShortcuts.onKeyDown(for: action.shortcutName) { action.run() } }`

- [ ] **Step 5: `SettingsView` に「アクション」セクションを足す**

`ForEach(QuickAction.allCases) { KeyboardShortcuts.Recorder("\($0.label):", name: $0.shortcutName) }` を並べ、caption に次の文言を添える。
`"ショートカットを割り当てると、どのアプリを使っていても実行できます。ゴミ箱を空にするときは確認しません。"`

- [ ] **Step 6: テストを実行して通ることを確認する**

Run: `xcodegen generate && xcodebuild test -project fuda.xcodeproj -scheme fuda -destination 'platform=macOS' -derivedDataPath build/DerivedData`
Expected: `** TEST SUCCEEDED **`（既存テストを含めすべて通る）

- [ ] **Step 7: コミットする**（設計書と計画書も一緒に入れる）

```bash
git add Sources/Actions Tests/QuickActionTests.swift Sources/App/AppDelegate.swift Sources/Settings/SettingsView.swift docs/superpowers
git commit -m "ショートカットで実行するアクションの仕組みを追加する"
```

### Task 2: ゴミ箱を空にする処理と権限

**Files:**
- Modify: `Sources/Actions/TrashService.swift`
- Modify: `project.yml`（fuda ターゲットに `entitlements:`、`info.properties` に `NSAppleEventsUsageDescription`）
- Modify: `README.md`（「使い方」表）
- Modify: `.gitignore`（`Sources/fuda.entitlements` を Info.plist と同じく生成物として追加）

**Interfaces:**
- Consumes: Task 1 の `QuickAction.emptyTrash.run()` → `TrashService.empty()`
- Produces: `@MainActor static func empty()`

- [ ] **Step 1: `project.yml` に権限を追加する**

fuda ターゲットに次を追加する。

```yaml
    entitlements:
      path: Sources/fuda.entitlements
      properties:
        com.apple.security.automation.apple-events: true
```

`info.properties` に `NSAppleEventsUsageDescription: "ショートカットでゴミ箱を空にするために Finder を操作します。"` を追加する。

- [ ] **Step 2: `TrashService.empty()` を実装する**

`NSAppleScript(source: "tell application \"Finder\" to empty trash")` を `executeAndReturnError` で実行する。エラーがあれば `NSLog` に残し、`NSAlert` を出す。

- messageText: `"ゴミ箱を空にできませんでした"`
- informativeText: エラー番号が -1743（許可なし）のときは `"システム設定 > プライバシーとセキュリティ > オートメーション で、fuda に Finder の操作を許可してください。"`。それ以外のときは `NSAppleScript.errorMessage` の内容。
- -1743 のときはボタン「システム設定を開く」を足し、`x-apple.systempreferences:com.apple.preference.security?Privacy_Automation` を開く。

アラートは LSUIElement アプリなので、`NSApp.activate(ignoringOtherApps: true)` してから `runModal()` する。

- [ ] **Step 3: ビルドして entitlement が入ったことを確認する**

Run: `xcodegen generate && xcodebuild build -project fuda.xcodeproj -scheme fuda -configuration Debug -derivedDataPath build/DerivedData && codesign -d --entitlements - build/DerivedData/Build/Products/Debug/fuda.app`
Expected: `com.apple.security.automation.apple-events` が出力に含まれる

- [ ] **Step 4: 手動で確認する**（Review Focus の 1〜3）

`open -a build/DerivedData/Build/Products/Debug/fuda.app` で起動する。設定でショートカットを割り当て、次の 3 つを確かめる。
(a) 初回に許可ダイアログが出て、許可するとゴミ箱が空になる
(b) 空のゴミ箱で押してもアラートが出ない
(c) `tccutil reset AppleEvents com.hidekingerz.fuda` のあと拒否すると、案内のアラートが出る

- [ ] **Step 5: README の「使い方」表に行を足す**

`| ゴミ箱を空にする | 設定の「アクション」で割り当て（既定なし） |`

- [ ] **Step 6: 全テストを実行して通ることを確認する**

Run: `xcodebuild test -project fuda.xcodeproj -scheme fuda -destination 'platform=macOS' -derivedDataPath build/DerivedData`
Expected: `** TEST SUCCEEDED **`

- [ ] **Step 7: コミットする**

```bash
git add Sources/Actions/TrashService.swift project.yml .gitignore README.md
git commit -m "ショートカットでゴミ箱を空にできるようにする"
```
