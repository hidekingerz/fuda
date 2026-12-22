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

    /// 一覧の行に出すバッジ。
    struct Badges: Equatable {
        /// 出すキーワード。元の並び順。
        let shown: [String]
        /// 出さなかった数。0 より大きければ「+2」のように出す。
        let hiddenCount: Int
        /// 検索語と一致したキーワード。あれば `shown` の中にある。
        let matched: String?
    }

    /// 行に出すキーワードを選ぶ。一覧の行は狭いので、バッジを潰さず、タイトルの幅も残るように、数と幅の両方で絞る。
    ///
    /// - 先頭から順に、limit 個まで、幅の合計が budget に収まるあいだ出す。budget は `budget(forTitle:)` で、タイトルが長いほど小さくする。
    /// - 1 つも収まらないほど長いキーワードでも、1 つは出す（画面の側で切り詰める）。
    /// - 検索語と一致したキーワードは必ず出す。収まらなければ、後ろのものから外して場所を空ける
    ///   （先頭に上がった理由が見えるように）。
    ///
    /// 幅は文字数から見積もる（`cost`）。実際の描画幅ではないが、行の中で比べるには足りる。
    static func badges(_ keywords: [String], query: String, limit: Int = 3, budget: Int = 16) -> Badges {
        let matched = matched(keywords, query: query)
        var shown: [String] = []
        var used = 0
        for keyword in keywords {
            guard shown.count < limit, shown.isEmpty || used + cost(keyword) <= budget else { break }
            shown.append(keyword)
            used += cost(keyword)
        }
        if let matched, !shown.contains(matched) {
            while let last = shown.last, shown.count >= limit || used + cost(matched) > budget {
                shown.removeLast()
                used -= cost(last)
            }
            shown.append(matched)
        }
        return Badges(shown: shown, hiddenCount: keywords.count - shown.count, matched: matched)
    }

    /// バッジ 1 つが取る幅の見積もり。半角を 1、それ以外（全角）を 2 と数え、バッジの余白と間隔の分として 3 を足す。
    private static func cost(_ keyword: String) -> Int {
        width(keyword) + 3
    }

    /// 文字列の幅の見積もり。半角を 1、それ以外（全角）を 2 と数える。
    private static func width(_ text: String) -> Int {
        text.reduce(0) { $0 + ($1.isASCII ? 1 : 2) }
    }

    /// 行に並ぶ幅の見積もり。タイトル、バッジ、「+2」のバッジを合わせて、このくらいまで収まる。
    private static let rowCapacity = 32
    /// 「+2」のバッジのために空けておく幅。
    private static let overflowReserve = 5
    /// 長いタイトルに残す幅（全角 9 字ぶん）。これより短いタイトルには、タイトルの幅だけを残す。
    private static let titleReserve = 18
    /// バッジに使う幅の範囲。下限は短いキーワード 1 つぶん、上限はタイトルが短いときの幅。
    private static let budgetRange = 9...16

    /// タイトルの長さに合わせた、バッジに使ってよい幅（`badges` の budget）。
    ///
    /// 行を見分ける手がかりはタイトルなので、タイトルが長い行ではバッジを減らして、タイトルを全角 9 字ほど読めるようにする（#70）。
    /// タイトルが短い行は、これまでどおりの幅（16）を使う。
    static func budget(forTitle title: String) -> Int {
        let available = rowCapacity - overflowReserve - min(width(title), titleReserve)
        return min(max(available, budgetRange.lowerBound), budgetRange.upperBound)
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
