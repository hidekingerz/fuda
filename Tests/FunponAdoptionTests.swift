import XCTest
@testable import fuda

/// funpon の決まりに合わせた動きのうち、ビューモデルの外にあるもの。
@MainActor
final class FunponAdoptionTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() async throws {
        suiteName = "fuda.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    // MARK: - 初めての起動（funpon #40）

    func testFirstLaunchOpensSettingsOnlyOnce() {
        XCTAssertTrue(FirstLaunch.consume(defaults: defaults, hasData: false))
        XCTAssertFalse(FirstLaunch.consume(defaults: defaults, hasData: false), "2 回目からは開かない")
    }

    /// このキーを入れる前から使っている利用者には開かない。
    func testExistingUserIsNotFirstLaunch() {
        XCTAssertFalse(FirstLaunch.consume(defaults: defaults, hasData: true), "履歴やスニペットがあれば、すでに使っている")

        for key in FirstLaunch.knownKeys {
            defaults.removePersistentDomain(forName: suiteName)
            defaults.set("x", forKey: key)
            XCTAssertFalse(FirstLaunch.consume(defaults: defaults, hasData: false), "\(key) が保存されていれば、すでに使っている")
        }
    }

    func testFirstLaunchOpensShortcutsTab() {
        XCTAssertEqual(SettingsTab.shortcuts.index, 1)
        XCTAssertEqual(SettingsTab.general.index, 0)
    }

    // MARK: - 権限を求める時期（funpon #40）

    /// 初めて貼り付けるときはシステムの確認、2 回目からは fuda の案内。2 つを同時には出さない。
    func testPasteGuideIsSystemPromptOnlyTheFirstTime() {
        XCTAssertEqual(AccessibilityPermission.Guide.next(hasRequestedBefore: false), .systemPrompt)
        XCTAssertEqual(AccessibilityPermission.Guide.next(hasRequestedBefore: true), .guideAlert)
    }

    // MARK: - 取り消せないアクションの確定（funpon #30）

    /// ⏎ を押し続けたときのくり返しは、確定にしない。2 回目の確定になってしまう。
    func testHeldReturnKeyDoesNotConfirm() {
        XCTAssertTrue(PanelController.confirms(isRepeat: false))
        XCTAssertFalse(PanelController.confirms(isRepeat: true))
    }

    /// URL からは、アクションのモードを選べない。
    func testURLCannotOpenActions() {
        XCTAssertEqual(AppDelegate.panelTab(forURLMode: "history"), .history)
        XCTAssertEqual(AppDelegate.panelTab(forURLMode: "snippets"), .snippets)
        XCTAssertNil(AppDelegate.panelTab(forURLMode: "actions"))
        XCTAssertNil(AppDelegate.panelTab(forURLMode: "x"))
        XCTAssertNil(AppDelegate.panelTab(forURLMode: nil))
    }

    // MARK: - まとまりの見出し（funpon #35）

    func testSectionTitlesSplitPinnedAndOthers() {
        XCTAssertEqual(
            PanelSections.titles(isPinned: [true, true, false, false], query: ""),
            [0: "ピン留め", 2: "履歴"]
        )
    }

    /// まとまりが 1 つしかないときと、検索中は出さない。
    func testSectionTitlesAreHiddenWhenThereIsOneGroupOrSearching() {
        XCTAssertEqual(PanelSections.titles(isPinned: [false, false], query: ""), [:])
        XCTAssertEqual(PanelSections.titles(isPinned: [true, true], query: ""), [:])
        XCTAssertEqual(PanelSections.titles(isPinned: [], query: ""), [:])
        XCTAssertEqual(PanelSections.titles(isPinned: [true, false], query: "a"), [:])
    }

    /// ピン留めした行が先頭にまとまっていない並びには出さない（いまは、どの並び順でも先頭にまとまる。#72）。
    func testSectionTitlesAreHiddenWhenPinnedRowsAreNotGrouped() {
        XCTAssertEqual(PanelSections.titles(isPinned: [false, true, false], query: ""), [:])
        XCTAssertEqual(PanelSections.titles(isPinned: [true, false, true], query: ""), [:])
    }

    // MARK: - 文言（funpon #31、#38）

    func testPermissionTabUsesTheSameWordingAsTheMenu() {
        XCTAssertEqual(PermissionSettingsView.trustedText, "アクセシビリティ権限: 許可済み")
        XCTAssertEqual(PermissionSettingsView.untrustedText, "アクセシビリティ権限: 未許可")
    }

    @MainActor
    func testRetryAdviceIsPlainRequest() {
        XCTAssertEqual(PanelViewModel.retryAdvice, "もう一度試してください。続くときは fuda を再起動してください。")
    }
}
