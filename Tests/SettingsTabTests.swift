import XCTest
@testable import fuda

final class SettingsTabTests: XCTestCase {
    func testTabsInOrder() {
        XCTAssertEqual(SettingsTab.allCases.map(\.label), ["一般", "ショートカット", "履歴", "権限"])
        XCTAssertEqual(
            SettingsTab.allCases.map(\.symbolName),
            ["gearshape", "keyboard", "clock.arrow.circlepath", "lock.shield"]
        )
    }
}
