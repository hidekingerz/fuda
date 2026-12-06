import AppKit

/// Finder のゴミ箱を操作する。
enum TrashService {
    /// AppleScript の実行に失敗したときの内容。
    struct Failure: Equatable {
        let number: Int?
        let message: String?
    }

    typealias Runner = @Sendable () -> Failure?

    /// Apple Events の送信が許可されていないときのエラー番号（errAEEventNotPermitted）。
    static let notPermittedErrorNumber = -1743
    /// Finder の返事を待ちきれなかったときのエラー番号（errAETimeout）。Finder は空にし続けている。
    static let timeoutErrorNumber = -1712

    private static let automationSettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
    )!

    /// Finder は空にし終えるまで返事をしないので、メインスレッドを塞がないよう専用のキューで実行する。
    /// NSAppleScript は 1 つのスレッドに閉じていればメイン以外でも使える。
    private static let queue = DispatchQueue(label: "com.hidekingerz.fuda.trash")

    @MainActor private static var isRunning = false

    /// Finder にゴミ箱を空にさせる。外付けディスクのゴミ箱も対象になる。
    /// 確認は出さない。実行中に押されたぶんは無視する。
    /// 成功時は Finder の効果音に任せ、失敗時だけアラートで知らせる。
    @MainActor
    static func empty(
        runner: @escaping Runner = runFinderScript,
        completion: @escaping @MainActor (Failure?) -> Void = report
    ) {
        guard !isRunning else { return }
        isRunning = true
        queue.async {
            let failure = runner()
            Task { @MainActor in
                isRunning = false
                completion(failure)
            }
        }
    }

    /// アラートで知らせるべき失敗か。タイムアウトは Finder がまだ空にしている途中なので知らせない。
    static func shouldReport(_ failure: Failure?) -> Bool {
        guard let failure else { return false }
        return failure.number != timeoutErrorNumber
    }

    /// Finder は空のゴミ箱に empty trash を送ると -128（操作を完了できません）を返すので、
    /// 中身があるときだけ空にする。
    static let scriptSource = """
        tell application "Finder"
            if (count items of trash) > 0 then empty trash
        end tell
        """

    @Sendable private static func runFinderScript() -> Failure? {
        guard let script = NSAppleScript(source: scriptSource) else {
            return Failure(number: nil, message: "AppleScript を用意できませんでした。")
        }
        var error: NSDictionary?
        script.executeAndReturnError(&error)
        guard let error else { return nil }
        return Failure(
            number: error[NSAppleScript.errorNumber] as? Int,
            message: error[NSAppleScript.errorMessage] as? String
        )
    }

    @MainActor
    private static func report(_ failure: Failure?) {
        guard let failure else { return }
        NSLog("ゴミ箱を空にできませんでした: \(failure)")
        guard shouldReport(failure) else { return }

        let notPermitted = failure.number == notPermittedErrorNumber
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "ゴミ箱を空にできませんでした"
        if notPermitted {
            alert.informativeText = "システム設定 > プライバシーとセキュリティ > オートメーション で、fuda に Finder の操作を許可してください。"
            alert.addButton(withTitle: "システム設定を開く")
            alert.addButton(withTitle: "閉じる")
        } else {
            alert.informativeText = failure.message ?? "不明なエラーが発生しました。"
            alert.addButton(withTitle: "閉じる")
        }

        // LSUIElement アプリなので、前面に出してからアラートを出す
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn, notPermitted {
            NSWorkspace.shared.open(automationSettingsURL)
        }
    }
}
