import AppKit
import SwiftUI
import XCTest
@testable import fuda

/// 設定の数値の行に、欄から値を打ったときの動き。実際の文字欄に打って確定し、保存される値と欄の表示を確かめる。
@MainActor
final class NumberSettingRowTests: XCTestCase {
    private final class Model: ObservableObject {
        @Published var value = 180
    }

    private struct Harness: View {
        @ObservedObject var model: Model

        var body: some View {
            Form {
                NumberSettingRow(label: "保存件数の上限", value: $model.value, range: 10...2000, step: 10, unit: "件")
            }
            .formStyle(.grouped)
            .frame(width: 420)
        }
    }

    /// 範囲の中の値は、そのまま保存する。
    func testTypedValueInRangeIsSaved() async throws {
        let (model, field, window) = try await makeRow()
        try await type("250", into: field, in: window)
        XCTAssertEqual(model.value, 250)
        XCTAssertEqual(field.stringValue, "250")
    }

    /// 範囲より大きい値は上端に収めて保存し、欄にも収めた値を出す。
    func testTypedValueAboveRangeIsClampedAndShown() async throws {
        let (model, field, window) = try await makeRow()
        try await type("5000", into: field, in: window)
        XCTAssertEqual(model.value, 2000)
        XCTAssertEqual(field.stringValue, "2000")
    }

    /// 範囲より小さい値は下端に収める。
    func testTypedValueBelowRangeIsClampedAndShown() async throws {
        let (model, field, window) = try await makeRow()
        try await type("3", into: field, in: window)
        XCTAssertEqual(model.value, 10)
        XCTAssertEqual(field.stringValue, "10")
    }

    /// 数字でないものを打っても、保存してある値は変えない。
    func testTypedNonNumberKeepsValue() async throws {
        let (model, field, window) = try await makeRow()
        try await type("abc", into: field, in: window)
        XCTAssertEqual(model.value, 180)
    }

    private func makeRow() async throws -> (Model, NSTextField, NSWindow) {
        let model = Model()
        let host = NSHostingView(rootView: Harness(model: model))
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        try await Task.sleep(for: .milliseconds(200))
        host.layoutSubtreeIfNeeded()
        let field = try XCTUnwrap(Self.textField(in: host), "数値の欄が見つからない")
        XCTAssertEqual(field.stringValue, "180")
        return (model, field, window)
    }

    /// 欄の中身を選んで打ち、⏎ で確定する。
    private func type(_ text: String, into field: NSTextField, in window: NSWindow) async throws {
        XCTAssertTrue(window.makeFirstResponder(field))
        let editor = try XCTUnwrap(field.currentEditor() as? NSTextView, "欄を編集中にできない")
        editor.selectAll(nil)
        editor.insertText(text, replacementRange: editor.selectedRange())
        editor.insertNewline(nil)
        try await Task.sleep(for: .milliseconds(200))
    }

    private static func textField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        for subview in view.subviews {
            if let found = textField(in: subview) { return found }
        }
        return nil
    }
}
