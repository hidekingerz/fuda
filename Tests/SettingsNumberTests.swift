import XCTest
@testable import fuda

/// 設定の数値の欄。打った値を範囲に収めることと、画像の最大サイズの単位の換算。
@MainActor
final class SettingsNumberTests: XCTestCase {
    func testClampKeepsValueInRange() {
        XCTAssertEqual(SettingsNumber.clamp(180, to: 10...2000), 180)
        XCTAssertEqual(SettingsNumber.clamp(10, to: 10...2000), 10)
        XCTAssertEqual(SettingsNumber.clamp(2000, to: 10...2000), 2000)
    }

    func testClampMovesOutOfRangeValueToNearestEnd() {
        XCTAssertEqual(SettingsNumber.clamp(0, to: 10...2000), 10)
        XCTAssertEqual(SettingsNumber.clamp(-5, to: 10...2000), 10)
        XCTAssertEqual(SettingsNumber.clamp(5000, to: 10...2000), 2000)
    }

    /// 既定値（20 × 1024 × 1024 バイト）は「20」と出る。10 進の表示では「21 MB」になっていた（#71）。
    func testDefaultImageMaxBytesIsTwentyMegabytes() {
        XCTAssertEqual(ImageProcessing.megabytes(fromBytes: HistoryStore.defaultImageMaxBytes), 20)
    }

    /// ステッパーの 1 刻みが、表示の 1 と合う。
    func testMegabytesRoundTrip() {
        for megabytes in [1, 20, 22, 200] {
            XCTAssertEqual(ImageProcessing.megabytes(fromBytes: ImageProcessing.bytes(fromMegabytes: megabytes)), megabytes)
        }
    }

    /// 範囲の外の保存値は、設定で選べる範囲に収めて出す。
    func testMegabytesStaysInSelectableRange() {
        XCTAssertEqual(ImageProcessing.megabytes(fromBytes: 1), 1)
        XCTAssertEqual(ImageProcessing.megabytes(fromBytes: 500 * ImageProcessing.bytesPerMegabyte), 200)
    }
}
