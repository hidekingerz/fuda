import KeyboardShortcuts
import SwiftUI

/// メニューバー項目をクリックしたときのメニュー。項目の並びと文言は funpon の決まりに従う（tatami と同じ）。
struct MenuBarView: View {
    let delegate: AppDelegate

    var body: some View {
        Button("パネルを開く") {
            delegate.openPanel()
        }
        // 利用者が割り当てたキーを項目の右に出す。表示だけで、項目の動作は変えない（funpon の「メニューバーのメニュー」）
        .globalKeyboardShortcut(.togglePanel)
        Divider()
        // 許可済みのときは状態の表示なので、押せない項目にする
        Button(delegate.accessibility.isTrusted ? "アクセシビリティ権限: 許可済み" : "アクセシビリティ権限を許可…") {
            AccessibilityPermission.openSystemSettings()
        }
        .disabled(delegate.accessibility.isTrusted)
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
