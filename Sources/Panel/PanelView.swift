import Funpon
import KeyboardShortcuts
import SwiftUI

/// 札の色。アプリアイコンの藍と生成りに合わせる。
enum FudaColor {
    /// アイコン背景のグラデーション上端の藍。ダークモードでも沈まない明るさにする。
    static let indigo = Color(red: 0.24, green: 0.30, blue: 0.52)
    static let cream = Color(red: 0.96, green: 0.93, blue: 0.85)
}

struct PanelView: View {
    @ObservedObject var viewModel: PanelViewModel
    @FocusState private var searchFocused: Bool
    @AppStorage(TextSize.panelDefaultsKey) private var textSize: TextSize = .large
    @AppStorage(ConfirmAction.defaultsKey) private var enterAction: ConfirmAction = .default

    private var scale: CGFloat { textSize.scale }

    var body: some View {
        Group {
            switch viewModel.mode {
            case .list:
                listBody
            case .form(let snippet, let prefill):
                SnippetFormView(viewModel: viewModel, editing: snippet, prefill: prefill)
            }
        }
        .frame(width: TextSize.panelBaseSize.width * scale, height: TextSize.panelBaseSize.height * scale)
        .background(.regularMaterial)
        .environment(\.funponTextScale, scale)
    }

    private var listBody: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let match = viewModel.otherTabMatch {
                otherTabHint(match)
            }
            if let message = viewModel.errorMessage {
                Text(message)
                    .font(.system(size: 11 * scale))
                    .foregroundStyle(.red)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
            }
            content
            Divider()
            footer
        }
        .onAppear { searchFocused = true }
        .onChange(of: viewModel.mode) { _, mode in
            if mode == .list { searchFocused = true }
        }
        .onChange(of: viewModel.tab) { _, _ in searchFocused = true }
    }

    // MARK: - ヘッダー

    private var header: some View {
        HStack(spacing: 10) {
            TabSwitcher(selection: $viewModel.tab)
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("\(viewModel.tab.label)を検索", text: $viewModel.query)
                .textFieldStyle(.plain)
                .font(.system(size: 16 * scale))
                .focused($searchFocused)
                .onSubmit { viewModel.confirmSelection() }
            if !viewModel.tab.sortOrders.isEmpty {
                Menu {
                    Picker("並び順", selection: Binding(
                        get: { viewModel.sortOrder },
                        set: { viewModel.sortOrder = $0 }
                    )) {
                        ForEach(viewModel.tab.sortOrders) { order in
                            Text(order.label(in: viewModel.tab)).tag(order)
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("並び順")
                .help("並び順: \(viewModel.sortOrder.label(in: viewModel.tab))")
            }
            if viewModel.tab == .snippets {
                Button {
                    viewModel.beginNewSnippet()
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("スニペットを追加")
                .help("スニペットを追加 (⌘N)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    /// 今のモードで見つからなくても、ほかのモードにあることを知らせる。
    private func otherTabHint(_ match: (tab: PanelTab, count: Int)) -> some View {
        Button {
            viewModel.tab = match.tab
        } label: {
            HStack(spacing: 6) {
                Text("\(match.tab.label)\(viewModel.itemCount == 0 ? "に" : "にも") \(match.count) 件あります")
                if match.tab == viewModel.tab.next {
                    KeyHint(key: "⇥", label: "切り替え")
                }
                Spacer()
            }
            .font(.system(size: 11 * scale))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(FudaColor.indigo.opacity(0.08))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 本体

    @ViewBuilder
    private var content: some View {
        switch viewModel.tab {
        case .history:
            if viewModel.results.isEmpty {
                emptyState
            } else {
                resultList { index, entry in
                    HistoryRow(
                        entry: entry,
                        isSelected: index == viewModel.selectedIndex,
                        usageCount: viewModel.usageCount(for: entry)
                    )
                }
            }
        case .snippets:
            HStack(spacing: 0) {
                Group {
                    if viewModel.results.isEmpty {
                        emptyState
                    } else {
                        resultList { index, entry in
                            SnippetRow(
                                entry: entry,
                                isSelected: index == viewModel.selectedIndex,
                                query: viewModel.query
                            )
                        }
                    }
                }
                .frame(width: TextSize.panelBaseSize.width * scale * 0.4)
                Divider()
                SnippetPreview(
                    entry: viewModel.selectedEntry,
                    usageCount: viewModel.selectedEntry.map(viewModel.usageCount(for:)) ?? 0
                )
            }
        case .actions:
            if viewModel.actionResults.isEmpty {
                emptyState
            } else {
                actionList
            }
        }
    }

    /// 検索で見つからないときと、初めて使うときで書き分ける（funpon の「空の状態」）。
    /// アクションは常にあるので、空になるのは検索で一致しないときだけ。
    @ViewBuilder
    private var emptyState: some View {
        if !viewModel.query.isEmpty || viewModel.tab == .actions {
            EmptyState.noMatches
        } else {
            EmptyState(symbolName: emptyIcon, message: emptyMessage)
        }
    }

    private var emptyMessage: String {
        switch viewModel.tab {
        case .history: "コピーした内容がここに並びます"
        case .snippets: "よく使う文を登録しておくと、すぐ貼り付けられます。⌘N で追加できます。"
        case .actions: ""
        }
    }

    private var emptyIcon: String {
        switch viewModel.tab {
        case .history: "doc.on.clipboard"
        case .snippets: "text.quote"
        case .actions: "bolt"
        }
    }

    /// 取り消せないアクションもあるので、クリックで選択、ダブルクリックで実行にする。
    private var actionList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(viewModel.actionResults.enumerated()), id: \.element) { index, action in
                        ActionRow(action: action, isSelected: index == viewModel.selectedIndex)
                            .id(action)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) {
                                viewModel.selectedIndex = index
                                viewModel.confirmSelection()
                            }
                            .onTapGesture {
                                viewModel.selectedIndex = index
                            }
                            .contextMenu {
                                Button("実行") {
                                    viewModel.selectedIndex = index
                                    viewModel.confirmSelection()
                                }
                            }
                    }
                }
                .padding(6)
            }
            .onChange(of: viewModel.selectedIndex) { _, index in
                guard viewModel.actionResults.indices.contains(index) else { return }
                proxy.scrollTo(viewModel.actionResults[index], anchor: .center)
            }
        }
    }

    /// どのタブもクリックで選択、ダブルクリックで確定にそろえる（funpon の「一覧の行」、#36）。
    /// 履歴だけクリックで確定すると、スニペットに慣れた手で選ぶつもりが確定になるため。
    private func resultList<Row: View>(
        @ViewBuilder row: @escaping (Int, PanelEntry) -> Row
    ) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(viewModel.results.enumerated()), id: \.element.id) { index, entry in
                        row(index, entry)
                            .id(entry.id)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) {
                                viewModel.selectedIndex = index
                                viewModel.confirmSelection()
                            }
                            .onTapGesture {
                                viewModel.selectedIndex = index
                            }
                            .contextMenu { contextMenu(for: entry) }
                    }
                }
                .padding(6)
            }
            .onChange(of: viewModel.selectedIndex) { _, index in
                guard viewModel.results.indices.contains(index) else { return }
                proxy.scrollTo(viewModel.results[index].id, anchor: .center)
            }
        }
    }

    @ViewBuilder
    private func contextMenu(for entry: PanelEntry) -> some View {
        Button("貼り付け") { viewModel.confirm(entry, action: .paste) }
        Button("コピー") { viewModel.confirm(entry, action: .copyOnly) }
        Divider()
        switch entry {
        case .history(let item):
            if item.type == .text {
                Button("スニペットにする") { viewModel.beginSnippet(from: entry) }
                    .keyboardShortcut("s", modifiers: .command)
            }
            Button(entry.isPinned ? "ピンを外す" : "ピン留め") { viewModel.togglePinned(entry) }
                .keyboardShortcut("p", modifiers: .command)
            Button("削除", role: .destructive) { viewModel.delete(entry) }
                .keyboardShortcut(.delete, modifiers: .command)
        case .snippet(let snippet):
            Button("編集") { viewModel.beginEdit(snippet) }
                .keyboardShortcut("e", modifiers: .command)
            Button("削除", role: .destructive) { viewModel.delete(entry) }
                .keyboardShortcut(.delete, modifiers: .command)
        }
    }

    // MARK: - フッター

    private var footer: some View {
        HStack(spacing: 14) {
            if viewModel.tab == .actions {
                KeyHint(key: "⏎", label: "実行")
            } else {
                KeyHint(key: "⏎", label: enterAction.shortLabel)
                KeyHint(key: "⇧⏎", label: enterAction.alternate.shortLabel)
            }
            if viewModel.tab == .snippets {
                KeyHint(key: "⌘N", label: "追加")
                KeyHint(key: "⌘E", label: "編集")
            }
            KeyHint(key: "⇥", label: viewModel.tab.next.label)
            KeyHint(key: "esc", label: "閉じる")
            Spacer()
            if viewModel.sortOrder != viewModel.tab.defaultSort {
                Text(viewModel.sortOrder.label(in: viewModel.tab))
                    .foregroundStyle(.secondary)
            }
            Text("\(viewModel.itemCount) 件")
                .foregroundStyle(.secondary)
        }
        .font(.system(size: 11 * scale))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

// MARK: - モード切り替え

/// 履歴とスニペットを切り替えるタブ。選択中は札の藍と生成りで塗る。
private struct TabSwitcher: View {
    @Environment(\.funponTextScale) private var scale
    @Binding var selection: PanelTab

    var body: some View {
        HStack(spacing: 2) {
            ForEach(PanelTab.allCases) { tab in
                let isSelected = selection == tab
                Button {
                    selection = tab
                } label: {
                    Text(tab.label)
                        .font(.system(size: 12 * scale, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? FudaColor.cream : Color.secondary)
                        .padding(.horizontal, 8 * scale)
                        .padding(.vertical, 3 * scale)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(isSelected ? FudaColor.indigo : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7).fill(.quaternary))
        .help("⇥ で切り替え")
    }
}

// MARK: - 行

private struct HistoryRow: View {
    @Environment(\.funponTextScale) private var scale
    let entry: PanelEntry
    let isSelected: Bool
    let usageCount: Int

    var body: some View {
        HStack(spacing: 10) {
            icon
                .frame(width: (entry.isImage ? 48 : 16) * scale)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title.isEmpty ? "(空白)" : entry.title)
                    .lineLimit(1)
                    .font(.system(size: 13 * scale))
                if let subtitle = entry.subtitle {
                    Text(subtitle)
                        .lineLimit(1)
                        .font(.system(size: 11 * scale))
                        .foregroundStyle(secondaryStyle)
                }
            }
            Spacer()
            if usageCount > 0 {
                Text("×\(usageCount)")
                    .font(.system(size: 10 * scale, design: .rounded))
                    .foregroundStyle(secondaryStyle)
                    .help("貼り付け回数")
            }
            if !entry.isPastable {
                Text("見つかりません")
                    .font(.system(size: 10 * scale))
                    .foregroundStyle(secondaryStyle)
            }
            if let createdAt = entry.historyItem?.createdAt {
                Text(RelativeTime.text(for: createdAt))
                    .font(.system(size: 10 * scale))
                    .foregroundStyle(secondaryStyle)
                    .monospacedDigit()
            }
        }
        .foregroundStyle(isSelected ? .white : .primary)
        .opacity(entry.isPastable ? 1 : 0.5)
        .funponRowBackground(isSelected: isSelected)
    }

    private var secondaryStyle: Color {
        isSelected ? .white.opacity(0.8) : .secondary
    }

    @ViewBuilder
    private var icon: some View {
        if let item = entry.historyItem, item.type == .file, let url = item.fileURLs.first {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 16 * scale, height: 16 * scale)
        } else if let thumbnail = entry.historyItem?.thumbnail {
            Image(nsImage: thumbnail)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 48 * scale, height: 32 * scale)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(.quaternary))
        } else {
            Image(systemName: entry.isPinned ? "pin.fill" : "doc.on.clipboard")
                .foregroundStyle(isSelected ? .white : .secondary)
        }
    }
}

private struct ActionRow: View {
    @Environment(\.funponTextScale) private var scale
    let action: QuickAction
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: action.symbolName)
                .foregroundStyle(isSelected ? .white : .secondary)
                .frame(width: 16 * scale)
            VStack(alignment: .leading, spacing: 2) {
                Text(action.label)
                    .lineLimit(1)
                    .font(.system(size: 13 * scale))
                // 「確認なしで」などの注意が切れて読めないと意味がないので、2 行まで折り返す
                Text(action.detail)
                    .lineLimit(2)
                    .font(.system(size: 11 * scale))
                    .foregroundStyle(isSelected ? .white.opacity(0.8) : .secondary)
            }
            Spacer()
            if let shortcut = KeyboardShortcuts.getShortcut(for: action.shortcutName) {
                Text(shortcut.description)
                    .font(.system(size: 11 * scale, design: .rounded))
                    .foregroundStyle(isSelected ? .white.opacity(0.8) : .secondary)
                    .help("割り当て済みのショートカット")
            } else {
                Text("未割り当て")
                    .font(.system(size: 11 * scale))
                    .foregroundStyle(isSelected ? .white.opacity(0.8) : .secondary)
                    .help("設定の「ショートカット」で割り当てられます")
            }
        }
        .foregroundStyle(isSelected ? .white : .primary)
        .funponRowBackground(isSelected: isSelected)
        .help(action.detail)
    }
}

private struct SnippetRow: View {
    @Environment(\.funponTextScale) private var scale
    let entry: PanelEntry
    let isSelected: Bool
    /// 検索語。一致したキーワードのバッジを目立たせる。
    let query: String

    var body: some View {
        let badges = SnippetKeywords.badges(
            entry.keywords, query: query, budget: SnippetKeywords.budget(forTitle: entry.title)
        )
        HStack(spacing: 6) {
            Text(entry.title)
                .lineLimit(1)
                .font(.system(size: 13 * scale, weight: .semibold))
            Spacer(minLength: 4)
            if !badges.shown.isEmpty {
                HStack(spacing: 4) {
                    ForEach(badges.shown, id: \.self) { keyword in
                        KeywordBadge(text: keyword, isSelected: isSelected, isMatch: keyword == badges.matched)
                            .help(keyword == badges.matched ? "キーワードが一致" : "キーワード")
                    }
                    if badges.hiddenCount > 0 {
                        KeywordBadge(text: "+\(badges.hiddenCount)", isSelected: isSelected, isMatch: false)
                            .help("ほかに \(badges.hiddenCount) 個のキーワード")
                            .accessibilityLabel("ほかに \(badges.hiddenCount) 個のキーワード")
                    }
                }
                // バッジは潰さず、長いタイトルのほうを切り詰める（出す数は SnippetKeywords.badges が、タイトルの長さに合わせた幅で絞ってある）
                .layoutPriority(1)
            }
        }
        .foregroundStyle(isSelected ? .white : .primary)
        .funponRowBackground(isSelected: isSelected)
    }
}

private struct KeywordBadge: View {
    @Environment(\.funponTextScale) private var scale
    /// キーワード、または出さなかった数（「+2」）。
    let text: String
    let isSelected: Bool
    let isMatch: Bool

    var body: some View {
        Text(text)
            .font(.system(size: 10 * scale, weight: isMatch ? .semibold : .regular))
            .lineLimit(1)
            .truncationMode(.tail)
            // 1 つで行を埋めるほど長いキーワードは、ここで切り詰める
            .frame(maxWidth: 96 * scale)
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(isSelected && isMatch ? AnyShapeStyle(Color.black.opacity(0.85)) : AnyShapeStyle(.foreground))
            .background(Capsule().fill(background))
    }

    /// 一致したキーワードは橙。選択中の行（青の地）でも見分けられるように、選択中は濃い橙に暗い文字にする。
    private var background: Color {
        switch (isSelected, isMatch) {
        case (true, true): .orange
        case (true, false): .white.opacity(0.25)
        case (false, true): .orange.opacity(0.3)
        case (false, false): .accentColor.opacity(0.15)
        }
    }
}

/// 選択中のスニペットの中身。貼る前に確かめられるようにする。
private struct SnippetPreview: View {
    @Environment(\.funponTextScale) private var scale
    let entry: PanelEntry?
    let usageCount: Int

    var body: some View {
        if case .snippet(let snippet)? = entry {
            VStack(alignment: .leading, spacing: 8) {
                Text(snippet.title)
                    .font(.system(size: 15 * scale, weight: .semibold))
                    .lineLimit(2)
                HStack(spacing: 10) {
                    if !snippet.keywords.isEmpty {
                        Label(snippet.keywords.joined(separator: ", "), systemImage: "character.cursor.ibeam")
                    }
                    Text("更新 \(RelativeTime.shortDate(snippet.updatedAt))")
                    if usageCount > 0 {
                        Text("\(usageCount) 回使用")
                    }
                }
                .font(.system(size: 11 * scale))
                .foregroundStyle(.secondary)
                Divider()
                ScrollView {
                    Text(snippet.content)
                        .font(.system(size: 12 * scale, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            Text("スニペットを選ぶと内容を表示します")
                .font(.system(size: 12 * scale))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

