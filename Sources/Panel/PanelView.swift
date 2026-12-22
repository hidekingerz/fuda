import Funpon
import KeyboardShortcuts
import SwiftUI

/// ヘッダーの右に並ぶアイコンのボタンの中身（並び順、スニペットの追加）。
/// 色をそろえ、アイコンの周りもクリックできるようにする（#76）。
/// ボタンの種類（Menu と Button）で色の決まり方が違い、「+」だけ暗く、押せないように見えていた。
struct HeaderIcon: View {
    /// クリックできる範囲の 1 辺。アイコンそのもの（約 16pt）より広く取る。
    static let hitSize: CGFloat = 24

    let systemName: String
    @State private var isHovered = false

    var body: some View {
        // 飾りの虫めがね（secondary）より濃くして、押せるものだとわかるようにする。マウスが載ったら、一覧の行と同じように薄く塗る
        Image(systemName: systemName)
            .foregroundStyle(.primary)
            .frame(width: Self.hitSize, height: Self.hitSize)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(isHovered ? 0.08 : 0)))
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
    }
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
                // ⇥ で移る先がそのタブのときだけ、⇥ のヒントを出す
                OtherTabHint(
                    tabLabel: match.tab.label, count: match.count, isOnlyMatch: viewModel.itemCount == 0,
                    showsKey: match.tab == viewModel.tab.next
                ) {
                    viewModel.tab = match.tab
                }
            }
            if let message = viewModel.errorMessage {
                PanelError(message: message)
            }
            content
                .funponAnnouncesSelection(selectionAnnouncement)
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
            // 選択中のタブは、選択行と同じ色になる。札の藍は AccentColor に入れてある
            TabSwitcher(PanelTab.allCases.map { .init($0, label: $0.label) }, selection: $viewModel.tab)
                .help("⇥ で切り替え")
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("\(viewModel.tab.label)を検索", text: $viewModel.query)
                .textFieldStyle(.plain)
                .funponFont(.search)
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
                    HeaderIcon(systemName: "arrow.up.arrow.down")
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("並び順")
                .help("並び順: \(viewModel.sortOrder.label(in: viewModel.tab))")
            }
            if viewModel.tab == .snippets {
                Button {
                    viewModel.beginNewSnippet()
                } label: {
                    HeaderIcon(systemName: "plus")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("スニペットを追加")
                .help("スニペットを追加 (⌘N)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    /// 選択が動いたときに VoiceOver で読み上げる文言。フォーカスは検索欄に残るので、選んだ行は知らせないと読まれない。
    /// 取り消せないアクションの 1 回目の確定のあとは、次の確定で何が起きるかを読み上げる。
    private var selectionAnnouncement: String? {
        if viewModel.tab == .actions {
            guard let action = viewModel.selectedAction else { return nil }
            return viewModel.armedAction == action ? action.confirmPrompt : action.label
        }
        return viewModel.selectedEntry?.title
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
            // 一覧が空なら、選ぶものがないのでプレビューの列は出さず、空の状態を全幅で 1 つ出す（#69）
            if viewModel.results.isEmpty {
                emptyState
            } else {
                HStack(spacing: 0) {
                    resultList { index, entry in
                        SnippetRow(
                            entry: entry,
                            isSelected: index == viewModel.selectedIndex,
                            query: viewModel.query
                        )
                    }
                    .frame(width: TextSize.panelBaseSize.width * scale * 0.4)
                    Divider()
                    SnippetPreview(
                        entry: viewModel.selectedEntry,
                        usageCount: viewModel.selectedEntry.map(viewModel.usageCount(for:)) ?? 0
                    )
                }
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
        // 既定の確定は「コピーのみ」なので、「貼り付けられます」とは書かない
        case .snippets: "よく使う文を登録しておくと、すぐ呼び出せます。⌘N で追加できます。"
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
                        ActionRow(
                            action: action, isSelected: index == viewModel.selectedIndex,
                            isArmed: viewModel.armedAction == action
                        )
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
                        // 見出しは選択の対象にしない。↑↓ は results の番号で動くので、見出しを飛ばす
                        if let title = sectionTitles[index] {
                            SectionHeader(title)
                        }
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

    /// 行の前に出す、まとまりの見出し（行の番号 → 見出し）。
    private var sectionTitles: [Int: String] {
        guard viewModel.tab == .history else { return [:] }
        return PanelSections.titles(isPinned: viewModel.results.map(\.isPinned), query: viewModel.query)
    }

    // MARK: - フッター

    /// フッターは 1 行に収める。収まらないときは「esc 閉じる」を外す（funpon の「フッター」）。
    private var footer: some View {
        ViewThatFits(in: .horizontal) {
            footer(showsClose: true)
            footer(showsClose: false)
        }
    }

    private func footer(showsClose: Bool) -> some View {
        Footer(count: viewModel.itemCount, status: sortStatus) {
            if viewModel.tab == .actions {
                KeyHint(key: "⏎", label: "実行")
            } else {
                KeyHint(key: "⏎", label: enterAction.shortLabel)
                KeyHint(key: "⇧⏎", label: enterAction.alternate.shortLabel)
            }
            // 補助操作は、そのタブでいちばん使う 1 つだけを出す
            if viewModel.tab == .history {
                KeyHint(key: "⌘P", label: viewModel.selectedEntry?.isPinned == true ? "ピンを外す" : "ピン留め")
            }
            if viewModel.tab == .snippets {
                KeyHint(key: "⌘N", label: "追加")
                KeyHint(key: "⌘E", label: "編集")
            }
            KeyHint.nextTab(viewModel.tab.next.label)
            if showsClose {
                KeyHint(key: "esc", label: "閉じる")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// 並び順が既定と違うときだけ、件数の前に並び順の名前を出す。
    private var sortStatus: String? {
        viewModel.sortOrder != viewModel.tab.defaultSort ? viewModel.sortOrder.label(in: viewModel.tab) : nil
    }
}

/// 履歴の一覧の、まとまりの見出し。
enum PanelSections {
    static let pinned = "ピン留め"
    static let others = "履歴"

    /// 行の前に出す見出し（行の番号 → 見出し）。
    ///
    /// 出すのは、検索欄が空で、ピン留めした行が先頭にまとまっていて、それ以外の行もあるときだけ
    /// （funpon の「一覧の行」。検索中は一致した順に並ぶので出さない。まとまりが 1 つなら出さない）。
    /// ピン留めした行は、どの並び順でも先頭にまとまる（#72）。まとまっていない並びを渡されたときは出さない。
    static func titles(isPinned: [Bool], query: String) -> [Int: String] {
        guard query.isEmpty else { return [:] }
        let pinnedCount = isPinned.prefix(while: { $0 }).count
        guard pinnedCount > 0, pinnedCount < isPinned.count, !isPinned.dropFirst(pinnedCount).contains(true) else {
            return [:]
        }
        return [0: pinned, pinnedCount: others]
    }
}

// MARK: - 行

private struct HistoryRow: View {
    @Environment(\.funponTextScale) private var scale
    let entry: PanelEntry
    let isSelected: Bool
    let usageCount: Int

    /// 確定できない行（実体が消えたファイル）は、見出しとアイコンだけを薄くする。
    /// 理由の「見つかりません」は薄くしない（funpon の「一覧の行」。行全体を薄くすると、理由がいちばん読みにくくなる）。
    private var dimming: Double { entry.isPastable ? 1 : 0.5 }

    var body: some View {
        HStack(spacing: 10) {
            icon
                .frame(width: (entry.isImage ? 48 : 16) * scale)
                .opacity(dimming)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title.isEmpty ? "(空白)" : entry.title)
                    .lineLimit(1)
                    .funponFont(.rowTitle)
                if let subtitle = entry.subtitle {
                    Text(subtitle)
                        .lineLimit(1)
                        .funponFont(.rowDetail)
                        .foregroundStyle(.funponSecondary)
                }
            }
            .opacity(dimming)
            Spacer()
            if usageCount > 0 {
                Text("×\(usageCount)")
                    .funponFont(.rowDetail, design: .rounded)
                    .foregroundStyle(.funponSecondary)
                    .help("貼り付け回数")
            }
            if !entry.isPastable {
                Text("見つかりません")
                    .funponFont(.rowDetail)
                    .foregroundStyle(.funponSecondary)
            }
            if let createdAt = entry.historyItem?.createdAt {
                Text(RelativeTime.text(for: createdAt))
                    .funponFont(.rowDetail)
                    .foregroundStyle(.funponSecondary)
                    .monospacedDigit()
            }
        }
        // 選択中の文字色は funponRowBackground が決める。行の中で白などの色を直接指定しない
        .funponRowBackground(isSelected: isSelected)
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
        } else if entry.isPinned {
            Image(systemName: "pin.fill")
                .foregroundStyle(.funponSecondary)
        } else {
            // テキストの行にはアイコンを出さない。どの行も同じ絵だと、ピン、ファイル、画像の行が埋もれるため（#75）。
            // 列の幅は呼び出し側の frame が残すので、見出しの左端はそろう
            Color.clear
        }
    }
}

private struct ActionRow: View {
    @Environment(\.funponTextScale) private var scale
    let action: QuickAction
    let isSelected: Bool
    /// 取り消せないアクションの 1 回目の確定を済ませたか。次の確定で何が起きるかを、説明の代わりに出す。
    let isArmed: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: action.symbolName)
                .foregroundStyle(.funponSecondary)
                .frame(width: 16 * scale)
            VStack(alignment: .leading, spacing: 2) {
                Text(action.label)
                    .lineLimit(1)
                    .funponFont(.rowTitle)
                if isArmed, let prompt = action.confirmPrompt {
                    Text(prompt)
                        .lineLimit(2)
                        .funponFont(.rowDetail, weight: .semibold)
                } else {
                    // 「取り消せません」などの注意が切れて読めないと意味がないので、2 行まで折り返す
                    Text(action.detail)
                        .lineLimit(2)
                        .funponFont(.rowDetail)
                        .foregroundStyle(.funponSecondary)
                }
            }
            Spacer()
            // 割当キーがない行には、何も出さない（funpon の「一覧の行」）
            if let shortcut = KeyboardShortcuts.getShortcut(for: action.shortcutName) {
                KeyChip(label: shortcut.description, isSelected: isSelected)
                    .help("割り当て済みのショートカット")
            }
        }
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
            // 利用者が名前を付けた項目なので、見出しは semibold（funpon の「一覧の行」）
            Text(entry.title)
                .lineLimit(1)
                .funponFont(.rowTitle, weight: .semibold)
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
                .funponFont(.rowDetail)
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
            // 一覧に行があれば、どれかが選ばれている。削除の直後などに選択が外れたあいだだけ、何も出さない
            Color.clear
        }
    }
}

