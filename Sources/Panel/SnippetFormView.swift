import Funpon
import SwiftUI

/// パネル内のスニペット登録・編集フォーム。
struct SnippetFormView: View {
    @ObservedObject var viewModel: PanelViewModel
    let editing: Snippet?
    /// 履歴から作るときの初期内容。
    let prefill: String?

    @State private var title: String
    @State private var content: String
    @State private var keyword: String
    @FocusState private var titleFocused: Bool
    @Environment(\.funponTextScale) private var scale

    init(viewModel: PanelViewModel, editing: Snippet?, prefill: String? = nil) {
        self.viewModel = viewModel
        self.editing = editing
        self.prefill = prefill
        _title = State(initialValue: editing?.title ?? prefill.map { String($0.firstLine.prefix(40)) } ?? "")
        _content = State(initialValue: editing?.content ?? prefill ?? "")
        _keyword = State(initialValue: editing?.keyword ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(heading)
                .font(.system(size: 15 * scale, weight: .semibold))

            // 入力を始めるとプレースホルダーは消えるので、欄の名前は横に出しておく
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    fieldLabel("タイトル")
                    TextField("タイトル", text: $title, prompt: Text(""))
                        .font(.system(size: 13 * scale))
                        .textFieldStyle(.roundedBorder)
                        .focused($titleFocused)
                }
                GridRow {
                    fieldLabel("キーワード")
                    TextField("キーワード", text: $keyword, prompt: Text("任意"))
                        .font(.system(size: 13 * scale))
                        .textFieldStyle(.roundedBorder)
                }
                GridRow(alignment: .top) {
                    fieldLabel("内容")
                        .padding(.top, 4)
                    TextEditor(text: $content)
                        .font(.system(size: 13 * scale, design: .monospaced))
                        .frame(minHeight: 160)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
                        .accessibilityLabel("内容")
                }
            }

            if let message = viewModel.errorMessage {
                Text(message)
                    .font(.system(size: 11 * scale))
                    .foregroundStyle(.red)
            }

            HStack {
                if let editing {
                    Button("削除", role: .destructive) {
                        viewModel.delete(.snippet(editing))
                        viewModel.cancelForm()
                    }
                }
                Spacer()
                Button("キャンセル") { viewModel.cancelForm() }
                    .keyboardShortcut(.cancelAction)
                Button("保存") {
                    viewModel.saveSnippet(editing: editing, title: title, content: content, keyword: keyword)
                }
                .keyboardShortcut("s", modifiers: .command)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(14)
        .onAppear { titleFocused = true }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12 * scale))
            .foregroundStyle(.secondary)
            .gridColumnAlignment(.trailing)
            .accessibilityHidden(true)
    }

    private var heading: String {
        if editing != nil { return "スニペットを編集" }
        return prefill == nil ? "スニペットを追加" : "履歴をスニペットにする"
    }
}
