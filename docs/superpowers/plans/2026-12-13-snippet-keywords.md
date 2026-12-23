# スニペットのキーワードを複数にする Implementation Plan

> **記録として残している計画です（2026-12-23 追記）。** 実装の前に書いたままで、実装で変えた点は本文に反映していません。いまの動きは、コードと設計書（`docs/superpowers/specs/2026-12-13-snippet-keywords-design.md`）を見てください。本文と違う点は次のとおりです。
>
> - フォームの欄の案内は「任意（カンマで区切ると複数）」。funpon の文言の決まりに合わせて、括弧の形にした。
> - funpon は 0.3.9 ではなく 0.3.10 に上げた。その後も上げている（いまの版は `project.yml`）。
> - 一覧の行のバッジは、3 つまでに加えて幅でも絞る。使ってよい幅は、タイトルが長い行ほど小さくする（`SnippetKeywords.budget(forTitle:)`、#70）。
> - Review Focus 1（整える前の値を開いても「変更あり」にしない）は、手動確認に加えてテストにした（`SnippetFormInputTests.testOldUnnormalizedKeywordIsNotTreatedAsChange`、#67）。

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** スニペットのキーワード欄にカンマ区切りで入れたものを別々のキーワードとして扱い、どれか 1 つと検索語が一致したら先頭に上げる。

**Architecture:** 保存は今の `Snippet.keyword: String?` のまま。区切り方と整え方を `SnippetKeywords` にまとめ、`Snippet.keywords: [String]` を足す。検索（`PanelSearch`）、一覧の行、プレビューは配列だけを見る。カンマで分ける処理をほかに書かない。

**Tech Stack:** Swift 6 / SwiftUI / SwiftData、XcodeGen、XCTest

**Spec:** `docs/superpowers/specs/2026-12-13-snippet-keywords-design.md`

## Global Constraints

- SwiftData のスキーマ（`Snippet` の保存するプロパティ）は変えない。既存のキーワードを消さない、書き換えない（保存し直したときだけ整った形になる）。
- 区切りは 半角 `,`、全角 `，`、読点 `、` の 3 つ。空白は区切りにしない。
- 保存の形は `gist, json`（カンマと半角空白 1 つ）。1 つもなければ nil。
- 重複は、大文字小文字を無視して比べ、最初の 1 つだけ残す。
- 一覧の行のバッジは 3 つまで。残りは `+2` の形で数を出す。
- フォームの欄の案内は「任意。カンマで区切ると複数」。欄の名前は「キーワード」のまま。
- 分類の機能、トークン欄は作らない。
- テストのコマンド: `xcodegen generate && xcodebuild test -project fuda.xcodeproj -scheme fuda -destination 'platform=macOS' -derivedDataPath build/DerivedData`
- コミットのメッセージは日本語。これまでの履歴の書き方に合わせる。

## Review Focus

1. 整える前の古い値（`sig,署名`）を持つスニペットを編集で開き、何も変えずに esc を押す。「変更を破棄しますか？」が出てはいけない（Task 3 のフォーム。フォームの初期値と変更の判定に同じ整えた値を使う。手動確認）。
2. キーワード欄に区切りだけ（`,、，`）や空白だけを入れて保存する。キーワードなし（nil）になり、バッジは出ない（Task 1 `testOnlySeparatorsBecomesNil`）。
3. 前後に全角の空白（U+3000）が付いたキーワード。落として扱う（Task 1 `testTrimsFullWidthSpace`）。
4. 同じキーワードを 2 つのスニペットに付ける。両方が、元の並び順のまま先頭に上がる（Task 2 `testSharedKeywordPromotesAllInOriginalOrder`）。
5. 長いキーワードや数の多いキーワード。行のタイトルが読めなくなってはいけない（Task 3 `testBadgesAreLimitedToThree` と、手動確認）。

---

### Task 1: キーワードを分けて整える型

**Files:**
- Create: `Sources/Models/SnippetKeywords.swift`
- Modify: `Sources/Models/SnippetStore.swift`（`normalized` を置き換える）
- Test: `Tests/SnippetKeywordsTests.swift`（新規）、`Tests/PanelTabTests.swift` と同じ作り方のストアのテストを 1 つ足す

**Interfaces:**
- Produces:
  - `enum SnippetKeywords`
    - `static func parse(_ text: String?) -> [String]` — 分ける、前後の空白を落とす、空を捨てる、重複を 1 つにする
    - `static func storageString(_ keywords: [String]) -> String?` — `", "` でつなぐ。空なら nil
    - `static func normalized(_ text: String?) -> String?` — `storageString(parse(text))`
    - `static func matched(_ keywords: [String], query: String) -> String?` — query（前後の空白を落とす）と大文字小文字を無視して等しいキーワード。なければ nil。query が空なら nil
  - `extension Snippet { var keywords: [String] }` — `SnippetKeywords.parse(keyword)`

- [ ] **Step 1: 失敗するテストを書く**（`Tests/SnippetKeywordsTests.swift`）

```swift
func testSplitsOnCommas() {
    XCTAssertEqual(SnippetKeywords.parse("gist,json"), ["gist", "json"])
    XCTAssertEqual(SnippetKeywords.parse("gist，json、署名"), ["gist", "json", "署名"])
}
func testTrimsAroundEachKeyword() {
    XCTAssertEqual(SnippetKeywords.parse("gist , json"), ["gist", "json"])
    XCTAssertEqual(SnippetKeywords.parse("  gist ,  json "), ["gist", "json"])
    XCTAssertEqual(SnippetKeywords.parse("git log, json"), ["git log", "json"])
}
func testTrimsFullWidthSpace() {
    XCTAssertEqual(SnippetKeywords.parse("\u{3000}gist\u{3000}、json"), ["gist", "json"])
}
func testDropsEmptyKeywords() {
    XCTAssertEqual(SnippetKeywords.parse("gist,,json,"), ["gist", "json"])
}
func testOnlySeparatorsBecomesNil() {
    XCTAssertEqual(SnippetKeywords.parse(",、，"), [])
    XCTAssertNil(SnippetKeywords.normalized(",、， "))
    XCTAssertNil(SnippetKeywords.normalized(nil))
    XCTAssertNil(SnippetKeywords.normalized("   "))
}
func testKeepsFirstOfCaseInsensitiveDuplicates() {
    XCTAssertEqual(SnippetKeywords.parse("gist, Gist, json, GIST"), ["gist", "json"])
}
func testStorageStringJoinsWithCommaAndSpace() {
    XCTAssertEqual(SnippetKeywords.normalized("gist , json"), "gist, json")
    XCTAssertEqual(SnippetKeywords.normalized("sig"), "sig")
}
func testMatchedIgnoresCaseAndSurroundingWhitespace() {
    XCTAssertEqual(SnippetKeywords.matched(["gist", "json"], query: " JSON "), "json")
    XCTAssertNil(SnippetKeywords.matched(["gist", "json"], query: "js"))
    XCTAssertNil(SnippetKeywords.matched(["gist"], query: ""))
    XCTAssertNil(SnippetKeywords.matched([], query: "gist"))
}
```

ストアのテスト（インメモリの `ModelContainer` を使う。`Tests/PanelTabTests.swift` の作り方に合わせる）:

```swift
func testStoreSavesNormalizedKeywords() throws {
    let snippet = try store.create(title: "gist を更新", content: "{}", keyword: "gist , json")
    XCTAssertEqual(snippet.keyword, "gist, json")
    XCTAssertEqual(snippet.keywords, ["gist", "json"])
    try store.update(snippet, title: "gist を更新", content: "{}", keyword: " , ")
    XCTAssertNil(snippet.keyword)
    XCTAssertEqual(snippet.keywords, [])
}
func testOldUnnormalizedValueReadsAsKeywords() {
    XCTAssertEqual(Snippet(title: "署名", content: "--", keyword: "sig,署名").keywords, ["sig", "署名"])
}
```

- [ ] **Step 2: テストを走らせ、失敗する（コンパイルできない）ことを確かめる**

- [ ] **Step 3: `SnippetKeywords` と `Snippet.keywords` を実装し、`SnippetStore.normalized` を `SnippetKeywords.normalized` に置き換える**

  前後の空白は `.whitespacesAndNewlines` で落とす。重複の比較は `caseInsensitiveCompare`。

- [ ] **Step 4: テストを走らせ、全件が通ることを確かめる**

- [ ] **Step 5: コミット**（「スニペットのキーワードをカンマで分けて整える」）

### Task 2: どれか 1 つとの一致で先頭に上げる

**Files:**
- Modify: `Sources/Panel/PanelEntry.swift`（`PanelEntry.keyword`、`PanelSearch.matchesKeyword`、`PanelSearch.rank`）
- Modify: `Sources/Panel/PanelViewModel.swift:179-182`
- Test: `Tests/PanelSearchTests.swift`

**Interfaces:**
- Consumes: `Snippet.keywords`、`SnippetKeywords.matched(_:query:)`
- Produces:
  - `PanelEntry.keywords: [String]`（`keyword: String?` を置き換える。履歴は `[]`）
  - `PanelSearch.matchesKeyword(_ keywords: [String], query: String) -> Bool`
  - `PanelSearch.rank<T>(_ items: [T], query: String, text: (T) -> String, keywords: (T) -> [String]) -> [T]`
  - `PanelViewModel.keywordMatches` は消す（行は Task 3 で検索語から一致を出す）

- [ ] **Step 1: 失敗するテストを書く**（`PanelSearchRankTests` を配列の形に直し、次を足す）

```swift
// Entry を { text: String, keywords: [String] } にする
private let entries = [
    Entry(text: "signature history line", keywords: []),
    Entry(text: "gist を更新", keywords: ["gist", "json"]),
    Entry(text: "json を整形", keywords: ["json"]),
    Entry(text: "sig another", keywords: ["sigx"]),
]

func testAnyKeywordMatchComesFirst() {
    XCTAssertEqual(rank("gist").first?.text, "gist を更新")
    XCTAssertTrue(PanelSearch.matchesKeyword(["gist", "json"], query: " JSON "))
}
func testSharedKeywordPromotesAllInOriginalOrder() {
    XCTAssertEqual(rank("json").map(\.text), ["gist を更新", "json を整形"])
}
func testPartialKeywordIsNotPromoted() {
    XCTAssertFalse(PanelSearch.matchesKeyword(["gist", "json"], query: "js"))
    XCTAssertFalse(PanelSearch.matchesKeyword([], query: "gist"))
    XCTAssertFalse(PanelSearch.matchesKeyword(["gist"], query: ""))
}
```

  いまある `testExactKeywordMatchComesFirst`、`testKeywordMatchIgnoresCaseAndSurroundingWhitespace`、`testEmptyQueryKeepsOriginalOrder` は、キーワード 1 つの場合として配列の形で残す。

- [ ] **Step 2: テストを走らせ、失敗することを確かめる**

- [ ] **Step 3: `PanelEntry.keywords`、`matchesKeyword`、`rank` を上の形に変え、`PanelViewModel.applyFilter` を合わせる。`keywordMatches` を消す**

  `searchableText` は今のまま（保存してある文字列をそのまま含める）。`PanelView.swift` はこの時点でコンパイルが通る最小の直しだけにする（`SnippetRow` に渡す一致の判定を `PanelSearch.matchesKeyword(entry.keywords, query: viewModel.query)` にし、バッジは先頭の 1 つを出す）。見た目は Task 3 で仕上げる。

- [ ] **Step 4: テストを走らせ、全件が通ることを確かめる**

- [ ] **Step 5: コミット**（「キーワードのどれか 1 つと一致したら先頭に上げる」）

### Task 3: バッジ、プレビュー、フォーム

**Files:**
- Modify: `Sources/Models/SnippetKeywords.swift`（行に出すバッジの選び方）
- Modify: `Sources/Panel/PanelView.swift`（`SnippetRow`、`KeywordBadge`、`SnippetPreview`）
- Modify: `Sources/Panel/SnippetFormView.swift`（案内、初期値）
- Test: `Tests/SnippetKeywordsTests.swift`

**Interfaces:**
- Consumes: `PanelEntry.keywords`、`SnippetKeywords.matched`、`SnippetKeywords.normalized`
- Produces:
  - `struct SnippetKeywords.Badges: Equatable { let shown: [String]; let hiddenCount: Int; let matched: String? }`
  - `static func SnippetKeywords.badges(_ keywords: [String], query: String, limit: Int = 3) -> Badges`
    - `shown` は先頭から `limit` 個。一致したキーワードがその外にあるときは、`shown` の最後の 1 つをそれに置き換える
    - `hiddenCount` は `keywords.count - shown.count`

- [ ] **Step 1: 失敗するテストを書く**

```swift
func testBadgesShowAllWhenFew() {
    XCTAssertEqual(SnippetKeywords.badges(["gist", "json"], query: "json"),
                   .init(shown: ["gist", "json"], hiddenCount: 0, matched: "json"))
    XCTAssertEqual(SnippetKeywords.badges([], query: "json"),
                   .init(shown: [], hiddenCount: 0, matched: nil))
}
func testBadgesAreLimitedToThree() {
    XCTAssertEqual(SnippetKeywords.badges(["a", "b", "c", "d", "e"], query: ""),
                   .init(shown: ["a", "b", "c"], hiddenCount: 2, matched: nil))
}
func testMatchedKeywordIsShownEvenIfBeyondLimit() {
    XCTAssertEqual(SnippetKeywords.badges(["a", "b", "c", "d", "e"], query: "E"),
                   .init(shown: ["a", "b", "e"], hiddenCount: 2, matched: "e"))
}
```

- [ ] **Step 2: テストを走らせ、失敗することを確かめる**

- [ ] **Step 3: `badges` を実装する**

- [ ] **Step 4: 画面を直す**
  - `SnippetRow`: `isKeywordMatch` をやめて `query: String` を受ける。`SnippetKeywords.badges(entry.keywords, query: query)` の `shown` をバッジで並べ、`matched` と同じものだけ橙にする。`hiddenCount > 0` なら最後に `+N` のバッジを出す（今の `KeywordBadge` の見た目で、一致の色は付けない）。タイトルが先に縮まないよう、タイトルに `layoutPriority(1)` を付ける。バッジの `.help` は今のまま（一致なら「キーワードが一致」、ほかは「キーワード」）
  - `SnippetPreview`: `snippet.keywords` が空でなければ、`", "` でつないで今の `Label`（`character.cursor.ibeam`）に出す
  - `SnippetFormView`: 案内を `Text("任意。カンマで区切ると複数")` にする。欄の初期値と `initialValues` の両方を `SnippetKeywords.normalized(editing?.keyword) ?? ""` にする（Review Focus 1）

- [ ] **Step 5: 全テストを走らせ、通ることを確かめる**

- [ ] **Step 6: コミット**（「キーワードごとにバッジを出し、フォームの案内を直す」）

### Task 4: funpon 0.3.9 と仕上げ

**Files:**
- Modify: `project.yml`（Funpon の `from: 0.3.8` を `from: 0.3.9` に）

- [ ] **Step 1: `project.yml` を直し、全テストを走らせて通ることを確かめる。`Package.resolved` の funpon が 0.3.9 であることを見る**

- [ ] **Step 2: コミット**（「funpon 0.3.9 に上げる」。0.3.9 は design-system.md だけの変更）

- [ ] **Step 3: 設計書と計画書をコミットする**

- [ ] **Step 4: 実機確認用にビルドして起動する**（進め方はメモリの `fuda-verify-and-merge-flow`。常用の fuda を終了してからビルド版を起動し、済んだら戻す）

  利用者に見てもらうこと:
  - `gist , json` と入れて保存 → 行にバッジが 2 つ。`gist` でも `json` でも先頭に上がり、一致したほうだけ橙
  - 編集で開くと、欄が `gist, json` になっている
  - キーワードを 5 つ入れる → 行はバッジ 3 つと `+2`、プレビューには 5 つ
  - 整える前の値を持つスニペットがあれば、編集で開いて何も変えずに esc → 確認が出ない
