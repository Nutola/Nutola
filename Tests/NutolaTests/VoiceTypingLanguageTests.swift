import XCTest
@testable import Nutola

final class VoiceTypingLanguageTests: XCTestCase {
    func testAutomaticLeavesLocaleSelectionToSystem() {
        XCTAssertNil(VoiceTypingLanguage.automatic.localeOverride)
    }

    func testEnglishUsesUSEnglishLocale() {
        XCTAssertEqual(
            VoiceTypingLanguage.englishUS.localeOverride?.identifier(.bcp47),
            "en-US")
    }

    func testBrazilianPortugueseUsesPortugueseLocale() {
        XCTAssertEqual(
            VoiceTypingLanguage.brazilianPortuguese.localeOverride?.identifier(.bcp47),
            "pt-BR")
    }
}
