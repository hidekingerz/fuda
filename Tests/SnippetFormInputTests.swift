import AppKit
import SwiftData
import SwiftUI
import XCTest
@testable import fuda

/// スニペットのフォームの欄に打ったときに、ビューモデルへ入力が伝わること。実際の文字欄に打って確かめる。
/// 空の欄のエラーが入力に合わせて変わること（#74）と、変更ありの判定（#67）を見る。
@MainActor
final class SnippetFormInputTests: XCTestCase {
    func testTypingTitleUpdatesMissingFieldError() async throws {
        let container = try PersistenceController.inMemory()
        let suite = "fuda.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let viewModel = PanelViewModel(context: container.mainContext, defaults: defaults)
        viewModel.resetForShow(tab: .snippets)

        let host = NSHostingView(rootView: PanelView(viewModel: viewModel))
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        try await Task.sleep(for: .milliseconds(300))

        viewModel.beginNewSnippet()
        try await Task.sleep(for: .milliseconds(300))
        viewModel.saveSnippet(editing: nil, title: "", content: "", keyword: "")
        XCTAssertEqual(viewModel.errorMessage, "タイトルと内容を入力してください")

        // フォームの最初の文字欄がタイトル
        host.layoutSubtreeIfNeeded()
        let titleField = try XCTUnwrap(Self.textFields(in: host).first, "タイトルの欄が見つからない")
        XCTAssertTrue(window.makeFirstResponder(titleField))
        let editor = try XCTUnwrap(titleField.currentEditor() as? NSTextView, "欄を編集中にできない")
        editor.insertText("署名", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(300))

        XCTAssertEqual(viewModel.errorMessage, "内容を入力してください")
    }

    /// 整える前のキーワード（`sig,署名`）を持つスニペットを開くと、欄には整えた形が出る。
    /// 変更の判定も同じ形と比べるので、ほかの欄を打って元に戻せば「変更なし」に戻る（#67）。
    /// 欄の初期値と判定の片方だけが整える前の値を使うと、何も変えていないのに「変更を破棄しますか？」が出る。
    func testOldUnnormalizedKeywordIsNotTreatedAsChange() async throws {
        let container = try PersistenceController.inMemory()
        // 保存の処理を通すと整えられるので、古い値はモデルを直接入れて作る
        let snippet = Snippet(title: "署名", content: "--", keyword: "sig,署名")
        container.mainContext.insert(snippet)
        try container.mainContext.save()
        let suite = "fuda.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let viewModel = PanelViewModel(context: container.mainContext, defaults: defaults)
        viewModel.resetForShow(tab: .snippets)

        let host = NSHostingView(rootView: PanelView(viewModel: viewModel))
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        try await Task.sleep(for: .milliseconds(300))

        viewModel.beginEdit(snippet)
        try await Task.sleep(for: .milliseconds(300))
        host.layoutSubtreeIfNeeded()
        // 上から、タイトル、キーワードの順
        let fields = Self.textFields(in: host)
        XCTAssertEqual(fields.map(\.stringValue), ["署名", "sig, 署名"])
        XCTAssertFalse(viewModel.formIsDirty)

        let titleField = try XCTUnwrap(fields.first, "タイトルの欄が見つからない")
        XCTAssertTrue(window.makeFirstResponder(titleField))
        let editor = try XCTUnwrap(titleField.currentEditor() as? NSTextView, "欄を編集中にできない")
        editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
        editor.insertText("x", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(viewModel.formIsDirty, "タイトルを変えたのに、変更ありになっていない")

        editor.deleteBackward(nil)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(titleField.stringValue, "署名")
        XCTAssertFalse(viewModel.formIsDirty, "元に戻したのに、変更ありのままになっている")
    }

    /// 上から順に並んだ、編集できる文字欄。
    private static func textFields(in view: NSView) -> [NSTextField] {
        var fields: [NSTextField] = []
        if let field = view as? NSTextField, field.isEditable { fields.append(field) }
        for subview in view.subviews { fields += textFields(in: subview) }
        return fields.sorted { lhs, rhs in
            let l = lhs.convert(lhs.bounds, to: nil), r = rhs.convert(rhs.bounds, to: nil)
            return l.maxY > r.maxY
        }
    }
}
