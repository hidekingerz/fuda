import AppKit

/// Finder のゴミ箱を操作する。
enum TrashService {
    /// Apple Events の送信が許可されていないときのエラー番号（errAEEventNotPermitted）。
    static let notPermittedErrorNumber = -1743

    private static let automationSettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
    )!

    /// Finder にゴミ箱を空にさせる。外付けディスクのゴミ箱も対象になる。
    /// 確認は出さない。成功時は Finder の効果音に任せ、失敗時だけアラートで知らせる。
    @MainActor
    static func empty() {
        var error: NSDictionary?
        NSAppleScript(source: "tell application \"Finder\" to empty trash")?
            .executeAndReturnError(&error)
        guard let error else { return }

        NSLog("ゴミ箱を空にできませんでした: \(error)")
        let number = error[NSAppleScript.errorNumber] as? Int
        let message = error[NSAppleScript.errorMessage] as? String
        showFailure(notPermitted: number == notPermittedErrorNumber, message: message)
    }

    @MainActor
    private static func showFailure(notPermitted: Bool, message: String?) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "ゴミ箱を空にできませんでした"
        if notPermitted {
            alert.informativeText = "システム設定 > プライバシーとセキュリティ > オートメーション で、fuda に Finder の操作を許可してください。"
            alert.addButton(withTitle: "システム設定を開く")
            alert.addButton(withTitle: "閉じる")
        } else {
            alert.informativeText = message ?? "不明なエラーが発生しました。"
            alert.addButton(withTitle: "閉じる")
        }

        // LSUIElement アプリなので、前面に出してからアラートを出す
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn, notPermitted {
            NSWorkspace.shared.open(automationSettingsURL)
        }
    }
}
