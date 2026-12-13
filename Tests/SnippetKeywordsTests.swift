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
