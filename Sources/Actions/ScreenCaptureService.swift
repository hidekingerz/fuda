import AppKit

/// macOS の screencapture で、⌘⇧5 と同じツールバーを開く。
/// 保存先や撮影前のタイマーなどは、ツールバーの「オプション」で選んだ macOS の設定に従う。
enum ScreenCaptureService {
    enum Mode {
        /// 範囲やウインドウを選んで画像を撮る。
        case image
        /// 範囲を選んで動画を撮る。止めるのはメニューバーの停止ボタン。
        case video

        /// -i 対話で選ぶ、-U ツールバーを出す、-p macOS の設定どおりに保存する、-J 開いたときのモード。
        var arguments: [String] {
            ["-i", "-U", "-p", "-J", self == .image ? "selection" : "video"]
        }
    }

    /// screencapture を起動し、終わったら onExit を呼ぶ。起動できなければ throw する。
    typealias Launcher = @MainActor (_ arguments: [String], _ onExit: @escaping @Sendable () -> Void) throws -> Void

    private static let executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")

    @MainActor private static var isRunning = false

    /// ツールバーを開く。開いている間に押されたぶんは無視する（ツールバーは 1 つしか出せない）。
    @MainActor
    static func start(
        _ mode: Mode,
        launch: Launcher = launchProcess,
        onFailure: @MainActor (Error) -> Void = report
    ) {
        guard !isRunning else { return }
        isRunning = true
        do {
            try launch(mode.arguments) {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { isRunning = false }
                }
            }
        } catch {
            isRunning = false
            onFailure(error)
        }
    }

    @MainActor
    private static func launchProcess(arguments: [String], onExit: @escaping @Sendable () -> Void) throws {
        let process = Process()
        process.executableURL = executableURL
        process.arguments = arguments
        process.terminationHandler = { _ in onExit() }
        try process.run()
    }

    @MainActor
    private static func report(_ error: Error) {
        NSLog("screencapture を起動できませんでした: \(error)")
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "スクリーンショットのツールを開けませんでした"
        alert.informativeText = "⌘⇧5 で開いてください"
        alert.addButton(withTitle: "閉じる")
        // LSUIElement アプリなので、前面に出してからアラートを出す
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
