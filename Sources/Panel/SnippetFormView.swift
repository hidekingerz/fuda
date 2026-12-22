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
        _keyword = State(initialValue: Self.initialKeyword(editing))
    }

    var body: some View {
        VStack(spacing: 0) {
            fields
            Divider()
            // フォームを開いているあいだも、キーをフッターに出す。件数は出さない（funpon の「フッター」）
            Footer(count: nil) {
                KeyHint(key: "⌘S", label: "保存")
                KeyHint(key: "esc", label: "キャンセル")
            }
        }
        .onAppear { titleFocused = true }
        .onChange(of: [title, content, keyword]) { _, values in
            viewModel.formIsDirty = values != initialValues
            viewModel.formInputChanged(title: title, content: content)
        }
        .confirmationDialog("変更を破棄しますか？", isPresented: $viewModel.confirmingDiscard) {
            Button("破棄", role: .destructive) { viewModel.cancelForm() }
            Button("編集を続ける", role: .cancel) {}
        } message: {
            Text("このスニペットに書いた内容は保存されません。")
        }
    }

    private var fields: some View {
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
                    TextField("キーワード", text: $keyword, prompt: Text("任意（カンマで区切ると複数）"))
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
                PanelError(message: message)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            HStack {
                if let editing {
                    Button("削除", role: .destructive) {
                        viewModel.delete(.snippet(editing))
                        viewModel.cancelForm()
                    }
                }
                Spacer()
                Button("キャンセル") { viewModel.requestCancelForm() }
                    .keyboardShortcut(.cancelAction)
                Button("保存") {
                    viewModel.saveSnippet(editing: editing, title: title, content: content, keyword: keyword)
                }
                .keyboardShortcut("s", modifiers: .command)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(14)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// 開いたときの内容。これと違えば変更ありとみなす。
    private var initialValues: [String] {
        [
            editing?.title ?? prefill.map { String($0.firstLine.prefix(40)) } ?? "",
            editing?.content ?? prefill ?? "",
            Self.initialKeyword(editing),
        ]
    }

    /// キーワード欄の初期値。整えた形（`gist, json`）で出す。
    /// 変更の判定にも同じ値を使う。整える前の古い値を開いただけで「変更あり」にならないように。
    private static func initialKeyword(_ editing: Snippet?) -> String {
        SnippetKeywords.normalized(editing?.keyword) ?? ""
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
