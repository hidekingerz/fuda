import XCTest
@testable import fuda

final class PanelSearchTests: XCTestCase {
    private let items = ["Hello World", "hello swift", "Goodbye", "swift ui world"]

    func testEmptyQueryReturnsEverything() {
        XCTAssertEqual(PanelSearch.filter(items, query: "   ", text: { $0 }), items)
    }

    func testCaseInsensitiveMatch() {
        XCTAssertEqual(PanelSearch.filter(items, query: "HELLO", text: { $0 }), ["Hello World", "hello swift"])
    }

    func testMultipleTermsAreAnded() {
        XCTAssertEqual(PanelSearch.filter(items, query: "swift world", text: { $0 }), ["swift ui world"])
    }

    func testFirstLine() {
        XCTAssertEqual("  first\nsecond".firstLine, "first")
        XCTAssertEqual("single".firstLine, "single")
    }
}

final class PanelSearchRankTests: XCTestCase {
    private struct Entry: Equatable {
        let text: String
        let keywords: [String]
    }

    private let entries = [
        Entry(text: "signature history line json gist", keywords: []),
        Entry(text: "sig\nBest regards, hidekingerz", keywords: ["sig"]),
        Entry(text: "gist を更新 sig json", keywords: ["gist", "json"]),
        Entry(text: "json を整形", keywords: ["json"]),
        Entry(text: "sig another", keywords: ["sigx"]),
    ]

    private func rank(_ query: String) -> [Entry] {
        PanelSearch.rank(entries, query: query, text: \.text, keywords: \.keywords)
    }

    func testExactKeywordMatchComesFirst() {
        XCTAssertEqual(rank("sig").first?.keywords, ["sig"])
        XCTAssertEqual(rank("sig").count, 4)
    }

    func testKeywordMatchIgnoresCaseAndSurroundingWhitespace() {
        XCTAssertEqual(rank(" SIG ").first?.keywords, ["sig"])
        XCTAssertTrue(PanelSearch.matchesKeyword(["Sig"], query: "sig"))
    }

    /// キーワードが複数あるとき、どれか 1 つと一致すれば先頭に上がる。
    func testAnyKeywordMatchComesFirst() {
        XCTAssertEqual(rank("gist").first?.text, "gist を更新 sig json")
        XCTAssertTrue(PanelSearch.matchesKeyword(["gist", "json"], query: " JSON "))
    }

    /// 同じキーワードを持つものは、元の並び順のまま、そろって先頭に上がる。
    func testSharedKeywordPromotesAllInOriginalOrder() {
        // 本文に json を含むだけの行（キーワードなし）を追い越す
        XCTAssertEqual(
            rank("json").map(\.text),
            ["gist を更新 sig json", "json を整形", "signature history line json gist"]
        )
    }

    func testPartialKeywordIsNotPromoted() {
        XCTAssertEqual(rank("si").first?.keywords, [])
        XCTAssertFalse(PanelSearch.matchesKeyword(["sig"], query: "si"))
        XCTAssertFalse(PanelSearch.matchesKeyword(["gist", "json"], query: "js"))
        XCTAssertFalse(PanelSearch.matchesKeyword([], query: "sig"))
        XCTAssertFalse(PanelSearch.matchesKeyword(["sig"], query: ""))
    }

    func testEmptyQueryKeepsOriginalOrder() {
        XCTAssertEqual(rank(""), entries)
    }
}
