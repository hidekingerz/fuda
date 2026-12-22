import AppKit
import Funpon

/// Finder のゴミ箱を操作する。
enum TrashService {
    /// AppleScript の実行に失敗したときの内容。
    struct Failure: Equatable {
        let number: Int?
        let message: String?
    }

    /// ゴミ箱を空にした結果。
    enum Outcome: Equatable {
        /// 空にした。値はゴミ箱にあった項目数（Finder の表示と同じく最上位の項目だけ数える）。
        case emptied(Int)
        /// もともと空だった。
        case alreadyEmpty
        /// Finder の返事を待ちきれなかった。Finder は空にし続けている。
        case stillEmptying
        case failed(Failure)

        /// 画面に短く出す文言。失敗はアラートで知らせるので nil。
        var hudMessage: String? {
            switch self {
            // ショートカットから実行するとパネルを見ていないので、何を消したかを言う
            case .emptied(let count): "ゴミ箱の \(count) 項目を削除しました"
            case .alreadyEmpty: "ゴミ箱は空です"
            case .stillEmptying: "ゴミ箱を空にしています"
            case .failed: nil
            }
        }

        /// 実際に空にしたときだけ、Finder と同じ効果音を鳴らす。
        var playsSound: Bool {
            if case .emptied = self { return true }
            return false
        }
    }

    typealias Runner = @Sendable () -> Outcome

    /// Apple Events の送信が許可されていないときのエラー番号（errAEEventNotPermitted）。
    static let notPermittedErrorNumber = -1743
    /// Finder の返事を待ちきれなかったときのエラー番号（errAETimeout）。Finder は空にし続けている。
    static let timeoutErrorNumber = -1712

    private static let automationSettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
    )!

    /// Finder がゴミ箱を空にしたときに鳴らす音。
    private static let emptyTrashSoundURL = URL(
        fileURLWithPath: "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/finder/empty trash.aif"
    )

    /// Finder は空にし終えるまで返事をしないので、メインスレッドを塞がないよう専用のキューで実行する。
    /// NSAppleScript は 1 つのスレッドに閉じていればメイン以外でも使える。
    private static let queue = DispatchQueue(label: "com.hidekingerz.fuda.trash")

    @MainActor private static var isRunning = false

    static let progressDelay: TimeInterval = 1
    static let progressMessage = "ゴミ箱を空にしています…"

    /// Finder にゴミ箱を空にさせる。外付けディスクのゴミ箱も対象になる。
    /// 確認は出さない。実行中に押されたぶんは無視する。
    /// 結果は画面に短く表示し、失敗したときだけアラートで知らせる。
    @MainActor
    static func empty(
        runner: @escaping Runner = runFinderScript,
        completion: @escaping @MainActor (Outcome) -> Void = report
    ) {
        guard !isRunning else { return }
        isRunning = true
        // Finder は中身が多いと空にし終えるまで時間がかかるので、1 秒を超えたら処理中の表示を出す（funpon の showProgress）
        DispatchQueue.main.asyncAfter(deadline: .now() + progressDelay) {
            MainActor.assumeIsolated {
                if isRunning { AppHUD.shared.showProgress(progressMessage) }
            }
        }
        queue.async {
            let outcome = runner()
            Task { @MainActor in
                isRunning = false
                completion(outcome)
            }
        }
    }

    /// スクリプトが返した項目数と失敗から結果を決める。
    static func outcome(count: Int?, failure: Failure?) -> Outcome {
        if let failure {
            return failure.number == timeoutErrorNumber ? .stillEmptying : .failed(failure)
        }
        guard let count, count > 0 else { return .alreadyEmpty }
        return .emptied(count)
    }

    /// Finder は空のゴミ箱に empty trash を送ると -128（操作を完了できません）を返すので、
    /// 中身があるときだけ空にする。空にする前の項目数を返す。
    static let scriptSource = """
        tell application "Finder"
            set itemCount to count items of trash
            if itemCount > 0 then empty trash
            return itemCount
        end tell
        """

    @Sendable private static func runFinderScript() -> Outcome {
        guard let script = NSAppleScript(source: scriptSource) else {
            return .failed(Failure(number: nil, message: "AppleScript を用意できませんでした"))
        }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        let failure = error.map {
            Failure(
                number: $0[NSAppleScript.errorNumber] as? Int,
                message: $0[NSAppleScript.errorMessage] as? String
            )
        }
        return outcome(count: failure == nil ? Int(result.int32Value) : nil, failure: failure)
    }

    @MainActor
    private static func report(_ outcome: Outcome) {
        if let message = outcome.hudMessage {
            AppHUD.shared.show(message, symbolName: "trash")
            if outcome.playsSound {
                NSSound(contentsOf: emptyTrashSoundURL, byReference: true)?.play()
            }
            return
        }
        guard case .failed(let failure) = outcome else { return }
        // 処理中の表示が出ていたら消してから、アラートを出す
        AppHUD.shared.hide()
        NSLog("ゴミ箱を空にできませんでした: \(failure)")

        // 利用者が選ぶものがない失敗は、アラートではなく HUD で知らせる（funpon の「失敗の知らせ方」）。
        // Finder のエラー文は次にすることが分からないので、ログにだけ残す
        guard failure.number == notPermittedErrorNumber else {
            AppHUD.shared.show(failedMessage, style: .failure)
            return
        }

        // 権限がないときは、システム設定を開くかを利用者が選ぶので、アラートにする
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "ゴミ箱を空にできませんでした"
        alert.informativeText = "システム設定 > プライバシーとセキュリティ > オートメーション で、fuda に Finder の操作を許可してください"
        alert.addButton(withTitle: "システム設定を開く")
        alert.addButton(withTitle: "閉じる")

        // LSUIElement アプリなので、前面に出してからアラートを出す
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(automationSettingsURL)
        }
    }

    static let failedMessage = "ゴミ箱を空にできませんでした\nFinder でゴミ箱を開き、そこから空にしてください"
}
