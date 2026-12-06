import CoreGraphics
import Funpon

/// fuda のパネルの文字サイズ。値と倍率は Funpon の TextSize を使い、保存先のキーと標準の大きさは fuda が持つ。
extension TextSize {
    /// 保存先のキー。保存済みの設定を引き継ぐため、名前は変えない。
    static let panelDefaultsKey = "panelTextSize"
    /// 文字サイズが標準のときのパネルの大きさ。
    static let panelBaseSize = CGSize(width: 520, height: 420)

    /// 今の設定のパネルの文字サイズ。
    static var currentPanel: TextSize { current(key: panelDefaultsKey) }
}
