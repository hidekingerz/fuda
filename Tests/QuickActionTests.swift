import XCTest
@testable import fuda

final class QuickActionTests: XCTestCase {
    func testEveryActionHasLabel() {
        for action in QuickAction.allCases {
            XCTAssertFalse(action.label.isEmpty)
        }
        XCTAssertEqual(QuickAction.emptyTrash.label, "ゴミ箱を空にする")
        XCTAssertEqual(QuickAction.emptyTrash.symbolName, "trash")
    }

    func testEveryActionHasDetail() {
        for action in QuickAction.allCases {
            XCTAssertFalse(action.detail.isEmpty)
        }
        XCTAssertEqual(QuickAction.emptyTrash.detail, "Finder のゴミ箱を確認なしで空にします")
    }

    func testShortcutNamesAreUniqueAndPrefixed() {
        let names = QuickAction.allCases.map(\.shortcutName.rawValue)
        XCTAssertEqual(Set(names).count, names.count)
        XCTAssertEqual(QuickAction.emptyTrash.shortcutName.rawValue, "quickAction.emptyTrash")
    }

    func testNoDefaultShortcut() {
        for action in QuickAction.allCases {
            XCTAssertNil(action.shortcutName.defaultShortcut)
        }
    }
}
