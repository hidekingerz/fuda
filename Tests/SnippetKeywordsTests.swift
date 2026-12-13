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
