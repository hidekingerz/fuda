import AppKit
import SwiftData
import SwiftUI
import XCTest
@testable import fuda

/// スニペットのフォームの欄に打ったときに、空の欄のエラーが入力に合わせて変わること（#74）。
/// 実際の文字欄に打って、フォームからビューモデルへ入力が伝わることを確かめる。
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
