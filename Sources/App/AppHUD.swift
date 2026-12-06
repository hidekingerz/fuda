import Funpon

/// fuda が結果を出すのに使う HUD。アプリで 1 つだけ持ち、続けて出すと前の表示を置き換える。
@MainActor
enum AppHUD {
    static let shared = HUD()
}
