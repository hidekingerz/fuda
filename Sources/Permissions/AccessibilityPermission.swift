import AppKit
import Funpon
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

    /// システムの確認を出したことがあるかを覚えておくキー。
    static let requestedKey = "accessibilityRequested"

    /// 貼り付けようとして未許可だったときの案内。
    enum Guide: Equatable {
        /// システムの確認（「fuda がこのコンピュータを制御することを求めています」）を出す。初めてのときだけ。
        /// システムの確認を出すと、システム設定のアクセシビリティの一覧に fuda が入る。
        case systemPrompt
        /// fuda の案内（内容はコピー済みであることと、許可の手順）を出す。2 回目から。
        case guideAlert

        static func next(hasRequestedBefore: Bool) -> Guide {
            hasRequestedBefore ? .guideAlert : .systemPrompt
        }
    }

    /// 貼り付けようとして未許可だったときに呼ぶ。初めてならシステムの確認を出し、2 回目からは fuda の案内を出す。
    /// 2 つを同時には出さない。
    static func guideForPaste(defaults: UserDefaults = .standard) {
        switch Guide.next(hasRequestedBefore: defaults.bool(forKey: requestedKey)) {
        case .systemPrompt:
            defaults.set(true, forKey: requestedKey)
            requestIfNeeded()
            // システムの確認は、内容がコピー済みであることを言わない。HUD で足す
            AppHUD.shared.show(copiedInsteadMessage, style: .partial)
        case .guideAlert:
            showGuideAlert()
        }
    }

    static let copiedInsteadMessage = "コピーしました\n貼り付けるには、アクセシビリティ権限を許可してください"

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
