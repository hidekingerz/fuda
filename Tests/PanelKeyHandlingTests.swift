import AppKit
import XCTest
@testable import fuda

@MainActor
final class PanelKeyHandlingTests: XCTestCase {
    func testKeysPassToIMEWhileComposing() {
        let textView = NSTextView()
        XCTAssertFalse(PanelController.isComposingText(textView))
        textView.setMarkedText("ごみ", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(PanelController.isComposingText(textView))
        XCTAssertFalse(PanelController.isComposingText(nil))
    }
}
