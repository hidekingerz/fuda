import AppKit
import ApplicationServices

/// Accessibility（アクセシビリティ）権限の確認とシステム設定への誘導。
@MainActor
enum AccessibilityPermission {
    /// 許可されているか。OS に聞くのはここだけにする。
    /// 権限が変わった通知の直後は聞かずに、前に読んだ値を返す（`TrustSettling`）。
    static var isTrusted: Bool {
        watcher.isTrusted
    }

    /// 権限が変わった通知を見張りながら、OS に聞く。最初に `isTrusted` を読んだときに作られる。
    private static let watcher = Watcher()

    @MainActor
    private final class Watcher {
        private var settling = TrustSettling()

        init() {
            DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.settling.permissionChanged(now: .now) }
            }
        }

        var isTrusted: Bool {
            settling.value(now: .now) { AXIsProcessTrusted() }
        }
    }

    /// 未許可ならシステムのプロンプトを出す。戻り値は現在の許可状態。
    @discardableResult
    static func requestIfNeeded() -> Bool {
        // kAXTrustedCheckOptionPrompt はグローバル変数で Swift 6 では並行処理安全でないため、同じ値の文字列を使う
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// システム設定の「プライバシーとセキュリティ > アクセシビリティ」を開く。
    static func openSystemSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    /// 未許可のときに案内ダイアログを出す。
    static func showGuideAlert() {
        let alert = NSAlert()
        // このダイアログが出る時点で、内容はクリップボードにコピー済み（PasteService.paste が先にコピーする）。
        alert.messageText = "貼り付けるにはアクセシビリティ権限が必要です"
        alert.informativeText = "内容はクリップボードにコピーしました。⌘V で貼り付けられます。選んだら元のアプリへ直接貼り付けるには、システム設定 > プライバシーとセキュリティ > アクセシビリティ で fuda を許可してください。"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "システム設定を開く")
        alert.addButton(withTitle: "あとで")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            openSystemSettings()
        }
    }
}
