import AppKit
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

final class SettingsWindowLayoutTests: XCTestCase {
    func testResizeKeepsTopEdge() {
        let current = NSRect(x: 100, y: 400, width: 420, height: 337)
        let grown = SettingsTabViewController.frame(resizing: current, contentHeightDelta: 164)
        XCTAssertEqual(grown.maxY, current.maxY)
        XCTAssertEqual(grown.height, 501)
        XCTAssertEqual(grown.minX, current.minX)
        XCTAssertEqual(grown.width, current.width)

        let shrunk = SettingsTabViewController.frame(resizing: grown, contentHeightDelta: -264)
        XCTAssertEqual(shrunk.maxY, current.maxY)
        XCTAssertEqual(shrunk.height, 237)
    }
}
