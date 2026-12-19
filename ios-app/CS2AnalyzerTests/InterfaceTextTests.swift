import XCTest
@testable import CS2Analyzer

final class InterfaceTextTests: XCTestCase {
    /// Codes come from the game's round end reasons; 12 is a round where the time ran out.
    func testKnownRoundEndCodesHaveReadableText() {
        XCTAssertEqual(RoundReason.description(1), "Bomb exploded")
        XCTAssertEqual(RoundReason.description(7), "Bomb defused")
        XCTAssertEqual(RoundReason.description(8), "All T eliminated")
        XCTAssertEqual(RoundReason.description(9), "All CT eliminated")
        XCTAssertEqual(RoundReason.description(12), "Time ran out")
        XCTAssertEqual(RoundReason.description(18), "CT surrendered")
    }

    func testUnknownRoundEndCodeIsShownAsIs() {
        XCTAssertEqual(RoundReason.description(99), "Code 99")
    }

    /// The app ships in English only, so system controls and size units must be English too,
    /// whatever the device language is.
    func testAppIsEnglishOnly() {
        XCTAssertEqual(Bundle.main.developmentLocalization, "en")
        XCTAssertEqual(Bundle.main.preferredLocalizations, ["en"])
    }
}
