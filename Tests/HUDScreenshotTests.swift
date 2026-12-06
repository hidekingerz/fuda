import XCTest
@testable import fuda

/// スクリーンショット用に HUD を出したままにする。
/// `TEST_RUNNER_FUDA_HUD_SECONDS=秒数` を付けて実行したときだけ動く。
@MainActor
final class HUDScreenshotTests: XCTestCase {
    func testShowHUDForScreenshot() async throws {
        guard let value = ProcessInfo.processInfo.environment["FUDA_HUD_SECONDS"], let seconds = Double(value) else {
            throw XCTSkip("FUDA_HUD_SECONDS が未指定")
        }
        AppHUD.shared.show(TrashService.Outcome.emptied(3).hudMessage ?? "", symbolName: "trash")
        try await Task.sleep(for: .seconds(seconds))
    }
}
