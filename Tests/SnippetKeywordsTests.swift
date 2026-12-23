import SwiftData
import XCTest
@testable import fuda

/// キーワード欄の文字列を、カンマで分けて整える。
final class SnippetKeywordsTests: XCTestCase {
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

    /// 整えた形を、もう一度整えても変わらない。
    /// フォームは整えた形を欄に出し、変更の判定にも同じ形を使う。2 回目で形が変わると、開いて保存し直すたびに値が変わる（#67）。
    func testNormalizedIsIdempotent() {
        XCTAssertEqual(SnippetKeywords.normalized("sig,署名"), "sig, 署名")
        for raw in ["sig,署名", "gist , json", "  gist ,  json ", "gist，json、署名", "gist,,json,", "gist, Gist, json, GIST", "git log, json", "sig"] {
            let once = SnippetKeywords.normalized(raw)
            XCTAssertEqual(SnippetKeywords.normalized(once), once, "「\(raw)」を 2 回整えると形が変わる")
        }
    }

    func testMatchedIgnoresCaseAndSurroundingWhitespace() {
        XCTAssertEqual(SnippetKeywords.matched(["gist", "json"], query: " JSON "), "json")
        XCTAssertNil(SnippetKeywords.matched(["gist", "json"], query: "js"))
        XCTAssertNil(SnippetKeywords.matched(["gist"], query: ""))
        XCTAssertNil(SnippetKeywords.matched([], query: "gist"))
    }

    // MARK: - 一覧の行に出すバッジ

    func testBadgesShowAllWhenFew() {
        XCTAssertEqual(
            SnippetKeywords.badges(["gist", "json"], query: "json"),
            .init(shown: ["gist", "json"], hiddenCount: 0, matched: "json")
        )
        XCTAssertEqual(
            SnippetKeywords.badges([], query: "json"),
            .init(shown: [], hiddenCount: 0, matched: nil)
        )
    }

    /// 行が溢れないように、3 つまで出して、残りは数で出す。
    func testBadgesAreLimitedToThree() {
        XCTAssertEqual(
            SnippetKeywords.badges(["a", "b", "c", "d", "e"], query: ""),
            .init(shown: ["a", "b", "c"], hiddenCount: 2, matched: nil)
        )
    }

    /// ちょうど 3 つなら全部出して、「+N」は出さない。4 つなら 3 つ出して「+1」。
    func testBadgesAtTheLimitBoundary() {
        XCTAssertEqual(
            SnippetKeywords.badges(["a", "b", "c"], query: ""),
            .init(shown: ["a", "b", "c"], hiddenCount: 0, matched: nil)
        )
        XCTAssertEqual(
            SnippetKeywords.badges(["a", "b", "c", "d"], query: ""),
            .init(shown: ["a", "b", "c"], hiddenCount: 1, matched: nil)
        )
    }

    /// 一致したキーワードが、はじめから出す分の中にあれば、並びを変えずにそのまま出す。
    func testMatchedKeywordAlreadyShownIsNotMoved() {
        XCTAssertEqual(
            SnippetKeywords.badges(["a", "b", "c", "d", "e"], query: "B"),
            .init(shown: ["a", "b", "c"], hiddenCount: 2, matched: "b")
        )
        // 出す分の最後にあるとき
        XCTAssertEqual(
            SnippetKeywords.badges(["a", "b", "c", "d"], query: "c"),
            .init(shown: ["a", "b", "c"], hiddenCount: 1, matched: "c")
        )
    }

    /// 一致したキーワードが 4 つ目以降にあっても、先頭に上がった理由が見えるように出す。
    func testMatchedKeywordIsShownEvenIfBeyondLimit() {
        XCTAssertEqual(
            SnippetKeywords.badges(["a", "b", "c", "d", "e"], query: "E"),
            .init(shown: ["a", "b", "e"], hiddenCount: 2, matched: "e")
        )
    }

    /// 長いキーワードは幅を取るので、出す数を減らす。バッジを潰さず、タイトルの幅も残すため。
    func testLongKeywordsShowFewerBadges() {
        XCTAssertEqual(
            SnippetKeywords.badges(["gist", "json", "markdown"], query: ""),
            .init(shown: ["gist", "json"], hiddenCount: 1, matched: nil)
        )
    }

    /// 幅が足りないときも、一致したキーワードは出す。
    func testMatchedKeywordIsKeptWhenWidthIsTight() {
        XCTAssertEqual(
            SnippetKeywords.badges(["alpha", "beta", "gamma", "delta", "json"], query: "json"),
            .init(shown: ["alpha", "json"], hiddenCount: 3, matched: "json")
        )
    }

    /// 1 つで幅を超える長いキーワードも、1 つは出す（画面の側で切り詰める）。一致したものがあれば、そちらを出す。
    func testOverlongKeywordIsShownAlone() {
        XCTAssertEqual(
            SnippetKeywords.badges(["very-long-keyword-name-here", "json"], query: ""),
            .init(shown: ["very-long-keyword-name-here"], hiddenCount: 1, matched: nil)
        )
        XCTAssertEqual(
            SnippetKeywords.badges(["very-long-keyword-name-here", "json"], query: "json"),
            .init(shown: ["json"], hiddenCount: 1, matched: "json")
        )
    }

    /// タイトルが短い行は、バッジにこれまでどおりの幅（16）を使う。
    func testBudgetForShortTitleIsFull() {
        XCTAssertEqual(SnippetKeywords.budget(forTitle: "gist を更新"), 16)
        XCTAssertEqual(SnippetKeywords.budget(forTitle: ""), 16)
    }

    /// タイトルが長い行は、タイトルを全角 9 字ほど読めるように、バッジの幅を短いキーワード 1 つぶん（9）まで減らす。
    func testBudgetForLongTitleIsOneShortKeyword() {
        XCTAssertEqual(SnippetKeywords.budget(forTitle: "とても長いタイトルのスニペットで行の幅をこえるもの"), 9)
        // ちょうど全角 9 字
        XCTAssertEqual(SnippetKeywords.budget(forTitle: "あいうえおかきくけ"), 9)
    }

    /// そのあいだの長さでは、タイトルの幅を引いた残りを使う。
    func testBudgetShrinksWithTitleWidth() {
        // 「キーワード 5 つ」は半角 15 字ぶん
        XCTAssertEqual(SnippetKeywords.budget(forTitle: "キーワード 5 つ"), 12)
    }

    /// 長いタイトルの行では、キーワードを 1 つだけ出して、残りは数で出す。
    func testLongTitleShowsOneBadge() {
        let budget = SnippetKeywords.budget(forTitle: "とても長いタイトルのスニペットで行の幅をこえるもの")
        XCTAssertEqual(
            SnippetKeywords.badges(["json", "gist", "markdown", "yaml"], query: "", budget: budget),
            .init(shown: ["json"], hiddenCount: 3, matched: nil)
        )
    }

    /// 長いタイトルの行でも、一致したキーワードは出す。先頭のものと入れ替わる。
    func testLongTitleStillShowsMatchedKeyword() {
        let budget = SnippetKeywords.budget(forTitle: "とても長いタイトルのスニペットで行の幅をこえるもの")
        XCTAssertEqual(
            SnippetKeywords.badges(["gist", "json", "markdown"], query: "json", budget: budget),
            .init(shown: ["json"], hiddenCount: 2, matched: "json")
        )
    }

    /// 全角の文字は、半角の 2 倍の幅として数える。
    func testWideCharactersCountDouble() {
        XCTAssertEqual(
            SnippetKeywords.badges(["署名", "メール", "テンプレート"], query: ""),
            .init(shown: ["署名", "メール"], hiddenCount: 1, matched: nil)
        )
    }

    /// 整える前の値（保存し直していないもの）も、読むときに分ける。
    func testOldUnnormalizedValueReadsAsKeywords() {
        XCTAssertEqual(Snippet(title: "署名", content: "--", keyword: "sig,署名").keywords, ["sig", "署名"])
    }
}

/// 保存するときに、整った形の文字列にする。
@MainActor
final class SnippetStoreKeywordTests: XCTestCase {
    func testStoreSavesNormalizedKeywords() throws {
        let container = try PersistenceController.inMemory()
        let store = SnippetStore(context: container.mainContext)

        let snippet = try store.create(title: "gist を更新", content: "{}", keyword: "gist , json")
        XCTAssertEqual(snippet.keyword, "gist, json")
        XCTAssertEqual(snippet.keywords, ["gist", "json"])

        try store.update(snippet, title: "gist を更新", content: "{}", keyword: " , ")
        XCTAssertNil(snippet.keyword)
        XCTAssertEqual(snippet.keywords, [])
    }
}
