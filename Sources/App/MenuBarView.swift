import SwiftUI

/// メニューバー項目をクリックしたときのメニュー。項目の並びと文言は funpon の決まりに従う（tatami と同じ）。
struct MenuBarView: View {
    let delegate: AppDelegate

    var body: some View {
        Button("パネルを開く") {
            delegate.openPanel()
        }
        Divider()
        Button(delegate.accessibility.isTrusted ? "アクセシビリティ権限: 許可済み" : "アクセシビリティ権限を許可…") {
            AccessibilityPermission.openSystemSettings()
        }
        Button("設定…") {
            delegate.openSettings()
        }
        .keyboardShortcut(",")
        Divider()
        Button("fuda を終了") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
