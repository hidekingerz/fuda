import XCTest
@testable import fuda

final class QuickActionTests: XCTestCase {
    func testEveryActionHasLabel() {
        for action in QuickAction.allCases {
            XCTAssertFalse(action.label.isEmpty)
        }
        XCTAssertEqual(QuickAction.emptyTrash.label, "ゴミ箱を空にする")
        XCTAssertEqual(QuickAction.emptyTrash.symbolName, "trash")
        XCTAssertEqual(QuickAction.screenshot.label, "スクリーンショットを撮る")
        XCTAssertEqual(QuickAction.screenRecording.label, "画面を収録する")
    }

    func testEveryActionHasDetail() {
        for action in QuickAction.allCases {
            XCTAssertFalse(action.detail.isEmpty)
        }
        XCTAssertEqual(QuickAction.emptyTrash.detail, "Finder のゴミ箱を空にします。取り消せません。")
        XCTAssertTrue(QuickAction.emptyTrash.isIrreversible)
        XCTAssertEqual(QuickAction.emptyTrash.confirmPrompt, "もう一度 ⏎ で空にします")
        XCTAssertFalse(QuickAction.screenshot.isIrreversible)
        XCTAssertNil(QuickAction.screenshot.confirmPrompt)
    }

    func testShortcutNamesAreUniqueAndPrefixed() {
        let names = QuickAction.allCases.map(\.shortcutName.rawValue)
        XCTAssertEqual(Set(names).count, names.count)
        XCTAssertEqual(QuickAction.emptyTrash.shortcutName.rawValue, "quickAction.emptyTrash")
        XCTAssertEqual(QuickAction.screenshot.shortcutName.rawValue, "quickAction.screenshot")
        XCTAssertEqual(QuickAction.screenRecording.shortcutName.rawValue, "quickAction.screenRecording")
    }

    func testNoDefaultShortcut() {
        for action in QuickAction.allCases {
            XCTAssertNil(action.shortcutName.initialShortcut)
        }
    }
}
