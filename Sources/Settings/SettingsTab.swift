import SwiftUI

/// 設定ウィンドウのタブ。allCases の順でツールバーに並ぶ。
enum SettingsTab: CaseIterable {
    case general
    case shortcuts
    case history
    case permissions

    var label: String {
        switch self {
        case .general: "一般"
        case .shortcuts: "ショートカット"
        case .history: "履歴"
        case .permissions: "権限"
        }
    }

    var symbolName: String {
        switch self {
        case .general: "gearshape"
        case .shortcuts: "keyboard"
        case .history: "clock.arrow.circlepath"
        case .permissions: "lock.shield"
        }
    }

    /// タブの中身。
    @MainActor @ViewBuilder
    var content: some View {
        switch self {
        case .general: GeneralSettingsView()
        case .shortcuts: ShortcutSettingsView()
        case .history: HistorySettingsView()
        case .permissions: PermissionSettingsView()
        }
    }
}
