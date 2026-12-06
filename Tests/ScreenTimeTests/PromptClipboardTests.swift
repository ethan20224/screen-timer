import AppKit
import XCTest
@testable import ScreenTime

@MainActor
final class PromptClipboardTests: XCTestCase {
    private func makePasteboard() -> NSPasteboard {
        NSPasteboard(name: NSPasteboard.Name("screentime-test-\(UUID().uuidString)"))
    }

    func test_copyPutsExactlyTheOperatingRulesOnThePasteboard() {
        let pasteboard = makePasteboard()
        XCTAssertTrue(PromptCopier(pasteboard: pasteboard).copy())
        XCTAssertEqual(pasteboard.string(forType: .string), PromptText.operatingRules)
    }

    func test_copyReplacesWhatWasThereInsteadOfAppending() {
        let pasteboard = makePasteboard()
        pasteboard.clearContents()
        pasteboard.setString("something else the user copied", forType: .string)
        PromptCopier(pasteboard: pasteboard).copy()
        XCTAssertEqual(pasteboard.string(forType: .string), PromptText.operatingRules)
        XCTAssertEqual(pasteboard.pasteboardItems?.count, 1)
    }

    func test_textStartsAndEndsAsApproved() {
        XCTAssertTrue(PromptText.operatingRules.hasPrefix("I am anti AI slop."))
        XCTAssertTrue(PromptText.operatingRules.hasSuffix("genuinely impress me."))
    }

    func test_noOriginalTyposSurvive() {
        for typo in ["whhatever", "dispclined", "udnertand", "asusmtpinos", "arhcitecture", "geuinely"] {
            XCTAssertFalse(PromptText.operatingRules.contains(typo), typo)
        }
    }

    func test_oneWordChangedFromTheOriginalIsApplied() {
        XCTAssertTrue(PromptText.operatingRules.contains("the architecture of it."))
    }
}
