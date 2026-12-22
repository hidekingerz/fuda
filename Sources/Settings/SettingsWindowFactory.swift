import Funpon
import SwiftUI

extension SettingsWindow {
    /// fuda の設定ウィンドウ。タブは SettingsTab の順に並べる。
    @MainActor
    static func fuda(accessibility: AccessibilityStatus) -> SettingsWindow {
        SettingsWindow(tabs: SettingsTab.allCases.map { tab in
            Tab(
                label: tab.label, systemSymbolName: tab.symbolName,
                content: AnyView(tab.content(accessibility: accessibility))
            )
        })
    }
}
