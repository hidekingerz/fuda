import Funpon

/// fuda が結果を出すのに使う HUD。アプリで 1 つだけ持ち、続けて出すと前の表示を置き換える。
@MainActor
enum AppHUD {
    /// パネルの文字サイズの倍率を、HUD の文言とアイコンにも掛ける（funpon の「文字サイズ」）。
    static let shared = HUD(textScale: { TextSize.currentPanel.scale })
}
