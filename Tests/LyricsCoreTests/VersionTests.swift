import XCTest
@testable import LyricsCore

final class VersionTests: XCTestCase {
    func testVersionString() {
        XCTAssertEqual(LyricsKuInfo.version, "0.1.1")
    }

    func testDefaultUserAgent() {
        XCTAssertEqual(
            LyricsKuInfo.userAgent(),
            "LyricsKu/0.1.1 (https://github.com/massenaldo/lyricsku)"
        )
    }

    func testUserAgentUsesGivenVersion() {
        XCTAssertEqual(
            LyricsKuInfo.userAgent(version: "0.1.1"),
            "LyricsKu/0.1.1 (https://github.com/massenaldo/lyricsku)"
        )
    }

    func testUserAgentHasNoEmail() {
        XCTAssertFalse(LyricsKuInfo.userAgent().contains("@"))
    }
}
