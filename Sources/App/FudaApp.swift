import SwiftUI

/// アプリのエントリポイント。シーンはメニューバー項目だけで、パネルと設定ウインドウは AppKit の窓（`AppDelegate` が持つ）。
@main
struct FudaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(delegate: delegate)
        } label: {
            Image("MenuBarIcon")
                .accessibilityLabel("fuda")
        }
        .commands {
            // SwiftUI は標準のメインメニューを入れる。編集メニュー（⌘V など）は文字欄に要るので残す。
            // 終了や非表示のキーは外す。パネルは前面のアプリを変えずにキーだけ受けるので、
            // 前面のアプリに向けたつもりの ⌘Q で fuda が終了してしまう。終了はメニューバーのメニューから行う。
            CommandGroup(replacing: .appTermination) {}
            CommandGroup(replacing: .appVisibility) {}
            CommandGroup(replacing: .windowSize) {}
            CommandGroup(replacing: .sidebar) {}
            CommandGroup(replacing: .help) {}
            // パネルや設定ウインドウがキーを受けているあいだ、⌘, で設定を開く。
            // メニューバーのメニューの ⌘, は、メニューを開いているあいだしか効かない。
            CommandGroup(replacing: .appSettings) {
                Button("設定…") {
                    delegate.openSettings()
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}
