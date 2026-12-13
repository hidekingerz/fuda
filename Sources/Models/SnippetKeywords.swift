import Foundation

/// スニペットのキーワード。キーワード欄にカンマ区切りで入れた文字列を、分けて整える。
///
/// 保存は 1 つの文字列（`Snippet.keyword`）のままにして、読むときに分ける。SwiftData のスキーマを変えずに済む。
/// カンマで分ける処理はここだけに置き、ほかのコードは配列（`Snippet.keywords`）を見る。
enum SnippetKeywords {
    /// 区切り。半角のカンマ、全角のカンマ、読点。空白は区切りにしない（`git log` のようなキーワードを入れられるように）。
    private static let separators: Set<Character> = [",", "，", "、"]

    /// 保存するときのつなぎ方。
    private static let storageSeparator = ", "

    /// 文字列を分けて整える。前後の空白を落とし、空のものを捨て、大文字小文字だけが違うものは最初の 1 つを残す。
    static func parse(_ text: String?) -> [String] {
        guard let text else { return [] }
        var keywords: [String] = []
        for piece in text.split(whereSeparator: separators.contains) {
            let keyword = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !keyword.isEmpty, !keywords.contains(where: { isSame($0, keyword) }) else { continue }
            keywords.append(keyword)
        }
        return keywords
    }

    /// 保存用の文字列（`gist, json`）。1 つもなければ nil。
    static func storageString(_ keywords: [String]) -> String? {
        keywords.isEmpty ? nil : keywords.joined(separator: storageSeparator)
    }

    /// キーワード欄の文字列を、保存する形に整える。
    static func normalized(_ text: String?) -> String? {
        storageString(parse(text))
    }

    /// 検索語と一致するキーワード。前後の空白と大文字小文字は無視する。部分一致は数えない。
    static func matched(_ keywords: [String], query: String) -> String? {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        return keywords.first { isSame($0, query) }
    }

    private static func isSame(_ lhs: String, _ rhs: String) -> Bool {
        lhs.caseInsensitiveCompare(rhs) == .orderedSame
    }
}

extension Snippet {
    /// キーワード。保存してある文字列を分けたもの。
    var keywords: [String] {
        SnippetKeywords.parse(keyword)
    }
}
