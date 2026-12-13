import AppKit
import XCTest
@testable import fuda

/// SwiftUI が入れる標準のメインメニューから、終了や非表示の項目を外してあるか。
/// パネルは前面のアプリを変えずにキーだけ受けるので、これらが残っていると、
/// 前面のアプリに向けたつもりの ⌘Q で fuda が終了してしまう。
@MainActor
final class MainMenuTests: XCTestCase {
    private func mainMenuItems() throws -> [NSMenuItem] {
        func flatten(_ menu: NSMenu) -> [NSMenuItem] {
            menu.items.flatMap { [$0] + ($0.submenu.map(flatten) ?? []) }
        }
        return flatten(try XCTUnwrap(NSApp.mainMenu))
    }

    func testQuitHideAndMinimizeAreNotInMainMenu() throws {
        let removed: Set<Selector> = [
            #selector(NSApplication.terminate(_:)),
            #selector(NSApplication.hide(_:)),
            #selector(NSApplication.hideOtherApplications(_:)),
            #selector(NSWindow.performMiniaturize(_:)),
        ]
        let found = try mainMenuItems().filter { $0.action.map(removed.contains) ?? false }
        XCTAssertEqual(found.map(\.title), [])
    }

    /// パネルや設定ウインドウがキーを受けているあいだ、⌘, で設定を開けるようにする。
    func testSettingsItemHasCommandComma() throws {
        let settings = try mainMenuItems().filter { $0.keyEquivalent == "," && $0.keyEquivalentModifierMask == .command }
        XCTAssertEqual(settings.map(\.title), ["設定…"])
    }

    func testEditMenuKeepsPaste() throws {
        let paste = try mainMenuItems().first { $0.action == #selector(NSText.paste(_:)) }
        XCTAssertEqual(paste?.keyEquivalent, "v")
    }
}
