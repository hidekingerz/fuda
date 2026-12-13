import AppKit
import SwiftData
import SwiftUI
import XCTest
@testable import fuda

/// パネルのスニペットの一覧を、架空のデータで画像に描き出す。行の割り付け（タイトルとキーワードのバッジ）を
/// 目で確かめるのに使う。実際の履歴を写さずに済む。
/// `TEST_RUNNER_FUDA_RENDER_DIR=/path/to/dir` を付けて実行したときだけ動く。`list.png` と `json.png` を書き出す。
@MainActor
final class PanelRenderTests: XCTestCase {
    func testRenderSnippetList() async throws {
        guard let dir = ProcessInfo.processInfo.environment["FUDA_RENDER_DIR"] else { throw XCTSkip("FUDA_RENDER_DIR が未指定") }
        let container = try PersistenceController.inMemory()
        let store = SnippetStore(context: container.mainContext)
        let rows: [(String, String)] = [
            ("キーワードなしのスニペット", ""),
            ("長いキーワードのスニペット", "very-long-keyword-name-here, json"),
            ("キーワード 5 つ", "alpha, beta, gamma, delta, json"),
            ("とても長いタイトルのスニペットでキーワードが三つあるもの", "gist, json, markdown"),
            ("とても長いタイトルのスニペットで行の幅をこえるもの", "sig"),
            ("gist を更新", "gist , json"),
        ]
        for (title, keyword) in rows {
            _ = try store.create(title: title, content: "本文 \(title)", keyword: keyword)
            try await Task.sleep(for: .milliseconds(15))
        }
        let suite = "fuda.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let viewModel = PanelViewModel(context: container.mainContext, defaults: defaults)
        viewModel.resetForShow(tab: .snippets)

        let host = NSHostingView(rootView: PanelView(viewModel: viewModel))
        let size = host.fittingSize
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host

        for (name, query) in [("list", ""), ("json", "json")] {
            viewModel.query = query
            try await Task.sleep(for: .milliseconds(300))
            host.layoutSubtreeIfNeeded()
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
