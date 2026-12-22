import AppKit
import Funpon
import SwiftData
import SwiftUI

/// 呼び出し元アプリのフォーカスを奪わない NSPanel に SwiftUI ビューをホストする。
@MainActor
final class PanelController {
    private let panel: FloatingPanel
    private let viewModel: PanelViewModel
    private var keyMonitor: Any?
    private var previousApp: NSRunningApplication?
    /// 開いた時刻。閉じているときは nil。開いた直後のキーの喪失を見分けるのに使う。
    private var shownAt: Date?
    /// ⌘Z での戻し方を知らせている HUD。パネルを閉じたら取り消せないので、閉じるときに消す。
    private var undoNotice: HUD.Presentation?

    /// 開いてからこの秒数のうちにキーを失ったら、利用者の操作ではなく、ほかのアプリの切り替えとみなす。
    static let reclaimKeyGrace: TimeInterval = 0.5

    static let copiedMessage = "コピーしました"

    init(context: ModelContext) {
        viewModel = PanelViewModel(context: context)

        // 呼び出し元のアプリのフォーカスを残すため、非アクティブ化パネルにする
        panel = FloatingPanel(contentSize: TextSize.panelBaseSize, activates: false)
        panel.contentView = NSHostingView(rootView: PanelView(viewModel: viewModel))

        viewModel.onConfirm = { [weak self] entry, action in self?.confirm(entry, action: action) }
        viewModel.onDismiss = { [weak self] in self?.hide() }
        viewModel.onNotify = { [weak self] message, symbolName, offersUndo in
            let presentation = AppHUD.shared.show(message, symbolName: symbolName)
            if offersUndo { self?.undoNotice = presentation }
        }
        // 失敗時のアラートがパネルの陰に隠れないよう、閉じてから実行する
        viewModel.onRunAction = { [weak self] action in
            self?.hide()
            action.run()
        }

        NotificationCenter.default.addObserver(
            forName: .historyDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.panel.isVisible else { return }
                self.viewModel.reload()
            }
        }
        NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.panelDidResignKey() }
        }
    }

    var isVisible: Bool { panel.isVisible }

    /// tab を省略すると前回のモードで開く。開いているときは閉じる。
    /// tab を指定したときに別のモードで開いていれば、閉じずにそのモードへ切り替える。
    func toggle(tab: PanelTab? = nil) {
        guard panel.isVisible else {
            show(tab: tab)
            return
        }
        if let tab, viewModel.tab != tab, viewModel.mode == .list {
            viewModel.tab = tab
        } else {
            hide()
        }
    }

    /// query を渡すと検索欄にその文字列を入れた状態で開く。tab を省略すると前回のモード。
    func show(query: String? = nil, tab: PanelTab? = nil) {
        previousApp = NSWorkspace.shared.frontmostApplication
        viewModel.resetForShow(tab: tab)
        if let query, !query.isEmpty {
            viewModel.query = query
        }
        panel.place(size: FloatingPanel.size(base: TextSize.panelBaseSize, scale: TextSize.currentPanel.scale))
        panel.makeKeyAndOrderFront(nil)
        shownAt = Date()
        installKeyMonitor()
    }

    /// 閉じたら削除を確定する（閉じたら取り消せない）。
    /// フォームの未保存の変更は消さない。次に開いたときに、下書きの入ったフォームを出す（`resetForShow`）。
    func hide() {
        shownAt = nil
        removeKeyMonitor()
        panel.orderOut(nil)
        // 「⌘Z で戻せます」を出したまま閉じると、利用者が押した ⌘Z が元のアプリに届く。取り消せなくなるので消す。
        if let undoNotice {
            AppHUD.shared.hide(undoNotice)
            self.undoNotice = nil
        }
        viewModel.commitDeletions()
    }

    /// 設定を開く前に閉じる。閉じたら（または開いていなければ）true。
    /// スニペットのフォームに変更があれば、閉じずに破棄の確認を出して false を返す。
    func closeForSettings() -> Bool {
        guard panel.isVisible else { return true }
        guard viewModel.requestLeave() else { return false }
        hide()
        return true
    }

    /// キーを失ったら閉じる。ただし開いた直後なら、ほかのアプリの切り替えに巻き込まれたとみなして閉じない。
    /// 例: tatami のピッカーを開いたまま呼び出すと、ピッカーが閉じるときに元のアプリを前面に戻し、キーを奪っていく。
    /// そのときは前面に来たアプリを貼り付け先にして、キーを取り戻す。
    private func panelDidResignKey() {
        guard panel.isVisible else { return }
        // 「変更を破棄しますか？」のシートがキーを取っただけなら閉じない
        if panel.attachedSheet != nil { return }
        guard Self.shouldReclaimKey(shownAt: shownAt, now: Date()) else {
            hide()
            return
        }
        if let front = NSWorkspace.shared.frontmostApplication, front != .current {
            previousApp = front
        }
        panel.makeKeyAndOrderFront(nil)
    }

    static func shouldReclaimKey(shownAt: Date?, now: Date) -> Bool {
        guard let shownAt else { return false }
        return now.timeIntervalSince(shownAt) < reclaimKeyGrace
    }

    // MARK: - 確定

    /// コピーのみならペーストボードに書いて閉じる。貼り付けなら Cmd+V を送り、送れたときだけ記録する。
    private func confirm(_ entry: PanelEntry, action: ConfirmAction) {
        let target = previousApp
        hide()
        switch action {
        case .copyOnly:
            // 貼り付けと違って結果が画面に見えないので、HUD で知らせる（funpon の HUD の「いつ出すか」）
            PasteService.copyToPasteboard(entry)
            AppHUD.shared.show(Self.copiedMessage, symbolName: "doc.on.doc")
        case .paste:
            if PasteService.paste(entry, into: target) {
                viewModel.recordPaste(of: entry, to: target?.bundleIdentifier)
            }
        }
    }

    // MARK: - キー操作

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isVisible, event.window === self.panel else { return event }
            return self.handle(event) ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    /// ⏎ を確定として扱うか。キーを押し続けたときのくり返しは、確定にしない（飲み込む）。
    static func confirms(isRepeat: Bool) -> Bool {
        !isRepeat
    }

    /// 日本語入力などで変換中の文字があるか。あれば ⏎ や ↑↓ は変換の操作なので、パネルでは扱わない。
    static func isComposingText(_ responder: NSResponder?) -> Bool {
        (responder as? NSTextView)?.hasMarkedText() ?? false
    }

    /// 処理したら true（イベントを飲み込む）。
    private func handle(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        // 変換を確定する ⏎ で項目を確定（アクションなら実行）しないよう、入力メソッドに任せる
        if Self.isComposingText(panel.firstResponder) {
            return false
        }

        if case .form = viewModel.mode {
            if event.keyCode == 53 { // esc。変更があれば確かめてから閉じる
                viewModel.requestCancelForm()
                return true
            }
            return false
        }

        switch event.keyCode {
        case 53: // esc
            viewModel.dismiss()
            return true
        case 126: // ↑
            viewModel.moveSelection(by: -1)
            return true
        case 125: // ↓
            viewModel.moveSelection(by: 1)
            return true
        case 48 where flags.isEmpty: // tab で次のモードへ
            viewModel.toggleTab()
            return true
        case 48 where flags == .shift: // ⇧tab で前のモードへ
            viewModel.previousTab()
            return true
        case 51 where flags == .command: // ⌘⌫ で削除（⌘Z で戻せる）
            return viewModel.deleteSelected()
        case 36, 76: // return / enter（⇧ でもう一方の動作）
            // 押し続けたときのくり返しは確定にしない。取り消せないアクションの 2 回目の確定になってしまう
            guard Self.confirms(isRepeat: event.isARepeat) else { return true }
            viewModel.confirmSelection(
                action: ConfirmAction.action(enterAction: .current, shift: flags.contains(.shift))
            )
            return true
        default:
            break
        }

        if flags == .command, let chars = event.charactersIgnoringModifiers {
            switch chars {
            case "n":
                viewModel.beginNewSnippet()
                return true
            case "e":
                viewModel.beginEditSelectedSnippet()
                return true
            case "p":
                return viewModel.togglePinnedSelected()
            case "s":
                return viewModel.beginSnippetFromSelected()
            case "z":
                // 取り消せる削除がなければ、検索欄の文字の取り消しに任せる
                return viewModel.undo()
            case "1":
                viewModel.tab = .history
                return true
            case "2":
                viewModel.tab = .snippets
                return true
            case "3":
                viewModel.tab = .actions
                return true
            default:
                break
            }
        }
        if flags == [.command, .shift], event.charactersIgnoringModifiers?.lowercased() == "z" {
            return viewModel.redo()
        }
        if flags == .control, let chars = event.charactersIgnoringModifiers {
            switch chars {
            case "p": viewModel.moveSelection(by: -1); return true
            case "n": viewModel.moveSelection(by: 1); return true
            default: break
            }
        }
        return false
    }
}
