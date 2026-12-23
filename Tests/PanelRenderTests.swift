import AppKit
import SwiftData
import SwiftUI
import XCTest
@testable import fuda

/// パネルの一覧を、架空のデータで画像に描き出す。行の割り付けを目で確かめるのに使う。実際の履歴を写さずに済む。
/// `TEST_RUNNER_FUDA_RENDER_DIR=/path/to/dir` を付けて実行したときだけ動く。
/// スニペットは `list.png`、`json.png`、`preview-many-keywords.png`、履歴は `history.png`、`history-missing.png`、`history-most-used.png`、
/// スニペットの空の状態は `snippets-empty.png` と `snippets-no-matches.png` を書き出す。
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
            ("キーワードの多いスニペット", "gist, json, markdown, yaml, signature, メール, テンプレート, git log, 議事録"),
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
            try write(host, to: dir, name: name)
        }

        // キーワードが多く、使った回数も出るとき、プレビューの「更新 …」と「N 回使用」が押し出されないことを見る（#67）
        viewModel.query = ""
        try await Task.sleep(for: .milliseconds(300))
        let many = try XCTUnwrap(viewModel.results.first { $0.title == "キーワードの多いスニペット" })
        for _ in 0..<12 { viewModel.recordPaste(of: many, to: "com.example.app") }
        viewModel.reload()
        viewModel.selectedIndex = try XCTUnwrap(viewModel.results.firstIndex { $0.title == "キーワードの多いスニペット" })
        try await Task.sleep(for: .milliseconds(300))
        try write(host, to: dir, name: "preview-many-keywords")
    }

    /// 履歴の行。ピン留め、画像、ファイル、見つからないファイル、貼り付け回数のある行を並べる。
    func testRenderHistoryList() async throws {
        guard let dir = ProcessInfo.processInfo.environment["FUDA_RENDER_DIR"] else { throw XCTSkip("FUDA_RENDER_DIR が未指定") }
        let container = try PersistenceController.inMemory()
        let store = HistoryStore(context: container.mainContext)
        let base = Date(timeIntervalSinceNow: -3600)
        let texts = [
            "git switch -c feature/panel-text-size",
            "https://example.com/docs/getting-started",
            "クリップボード履歴とスニペットを横断して検索できます",
            "brew install xcodegen",
            "let panel = NSPanel(contentRect: rect, styleMask: [.nonactivatingPanel, .titled], backing: .buffered, defer: false)",
        ]
        for (index, text) in texts.enumerated() {
            try store.record(text, at: base.addingTimeInterval(TimeInterval(index * 60)))
        }
        let pinned = try store.record("会議室の予約: https://example.com/rooms/4F-A", at: base.addingTimeInterval(-600))
        try store.togglePinned(pinned)
        try store.record("/Applications/Safari.app", type: .file, at: base.addingTimeInterval(400))
        try store.record("/Users/Shared/消えた資料.pdf", type: .file, at: base.addingTimeInterval(500))
        try store.recordImage(try XCTUnwrap(Self.demoImage()), at: base.addingTimeInterval(600))

        let suite = "fuda.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let viewModel = PanelViewModel(context: container.mainContext, defaults: defaults)
        viewModel.resetForShow(tab: .history)
        let used = try XCTUnwrap(viewModel.results.first { $0.title.hasPrefix("brew") })
        for _ in 0..<3 { viewModel.recordPaste(of: used, to: "com.example.app") }

        let host = NSHostingView(rootView: PanelView(viewModel: viewModel))
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        // 検索欄は載った直後に選択とエラーを戻すので、載せてから状態を作る
        try await Task.sleep(for: .milliseconds(300))
        viewModel.resetForShow(tab: .history)
        try await Task.sleep(for: .milliseconds(300))
        try write(host, to: dir, name: "history")

        // 見つからないファイルを選んで確定し、エラーを出す
        viewModel.selectedIndex = try XCTUnwrap(viewModel.results.firstIndex { !$0.isPastable })
        viewModel.confirmSelection()
        try await Task.sleep(for: .milliseconds(300))
        try write(host, to: dir, name: "history-missing")

        // 並び順を変えても、ピン留めは先に並び、見出しが出る（#72）
        viewModel.sortOrder = .mostUsed
        try await Task.sleep(for: .milliseconds(300))
        try write(host, to: dir, name: "history-most-used")
    }

    /// スニペットが 1 つもないときと、検索で見つからないときの空の状態。
    func testRenderSnippetEmptyStates() async throws {
        guard let dir = ProcessInfo.processInfo.environment["FUDA_RENDER_DIR"] else { throw XCTSkip("FUDA_RENDER_DIR が未指定") }
        let container = try PersistenceController.inMemory()
        let suite = "fuda.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let viewModel = PanelViewModel(context: container.mainContext, defaults: defaults)
        viewModel.resetForShow(tab: .snippets)

        let host = NSHostingView(rootView: PanelView(viewModel: viewModel))
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        try await Task.sleep(for: .milliseconds(300))
        try write(host, to: dir, name: "snippets-empty")

        _ = try SnippetStore(context: container.mainContext).create(title: "メールの署名", content: "--\n山田 太郎", keyword: "sig")
        viewModel.reload()
        viewModel.query = "zzzz"
        try await Task.sleep(for: .milliseconds(300))
        try write(host, to: dir, name: "snippets-no-matches")
    }

    /// アクションの一覧（1 回目の確定の前とあと）と、スニペットのフォーム（エラーあり）。
    /// `actions.png`、`actions-armed.png`、`form.png` を書き出す。
    func testRenderActionsAndForm() async throws {
        guard let dir = ProcessInfo.processInfo.environment["FUDA_RENDER_DIR"] else { throw XCTSkip("FUDA_RENDER_DIR が未指定") }
        let container = try PersistenceController.inMemory()
        let suite = "fuda.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let viewModel = PanelViewModel(context: container.mainContext, defaults: defaults)
        viewModel.resetForShow(tab: .actions)

        let host = NSHostingView(rootView: PanelView(viewModel: viewModel))
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        try await Task.sleep(for: .milliseconds(300))
        viewModel.resetForShow(tab: .actions)
        try await Task.sleep(for: .milliseconds(300))
        try write(host, to: dir, name: "actions")

        // 取り消せないアクションは、1 回目の確定では実行せず、次の確定で何が起きるかを行に出す
        viewModel.confirmSelection()
        try await Task.sleep(for: .milliseconds(300))
        try write(host, to: dir, name: "actions-armed")

        viewModel.beginNewSnippet()
        viewModel.saveSnippet(editing: nil, title: "", content: "", keyword: "")
        try await Task.sleep(for: .milliseconds(300))
        try write(host, to: dir, name: "form")
    }

    private func write(_ host: NSView, to dir: String, name: String) throws {
        host.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// 架空の画像（色の四角）。
    private static func demoImage() -> ImagePayload? {
        let size = NSSize(width: 320, height: 200)
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor.systemTeal.setFill()
        NSRect(origin: .zero, size: size).fill()
        NSColor.systemOrange.setFill()
        NSRect(x: 40, y: 40, width: 120, height: 80).fill()
        image.unlockFocus()
        return image.tiffRepresentation.flatMap { ImageProcessing.payload(from: $0, maxBytes: HistoryStore.defaultImageMaxBytes) }
    }
}
