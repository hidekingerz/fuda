import AppKit
import ApplicationServices

/// Accessibility（アクセシビリティ）権限の確認とシステム設定への誘導。
enum AccessibilityPermission {
    static var isTrusted: Bool {
        AXIsProcessTrusted()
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
    @MainActor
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
