import XCTest
@testable import CS2Analyzer

final class DemoHasherTests: XCTestCase {
    private func makeFile(_ data: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hasher-test-\(UUID().uuidString)")
        try data.write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    // SHA-256 reference values from the standard (FIPS 180-2), not computed by the code itself.
    func testKnownVectors() throws {
        XCTAssertEqual(
            try DemoHasher.sha256Hex(ofFileAt: makeFile(Data("abc".utf8))),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
        XCTAssertEqual(
            try DemoHasher.sha256Hex(ofFileAt: makeFile(Data())),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        )
    }

    func testAnUncancelledTokenDoesNotChangeTheHash() throws {
        let url = try makeFile(Data("abc".utf8))
        let token = ParseCancellation()
        XCTAssertEqual(
            try DemoHasher.sha256Hex(ofFileAt: url, cancellation: token),
            try DemoHasher.sha256Hex(ofFileAt: url)
        )
    }

    func testACancelledTokenStopsHashingWithCancelledNotAnotherError() throws {
        // More than one chunk (4 MB), so that the check between the chunks really runs.
        let url = try makeFile(Data(count: 9 * 1024 * 1024))
        let token = ParseCancellation()
        token.cancel()

        XCTAssertThrowsError(try DemoHasher.sha256Hex(ofFileAt: url, cancellation: token)) { error in
            guard case LocalParserError.cancelled = error else {
                return XCTFail("expected .cancelled, got \(error)")
            }
        }
    }

    func testAMissingFileIsStillAnErrorOtherThanCancelled() {
        let token = ParseCancellation()
        let url = URL(fileURLWithPath: "/no/such/file")
        XCTAssertThrowsError(try DemoHasher.sha256Hex(ofFileAt: url, cancellation: token)) { error in
            if case LocalParserError.cancelled = error { XCTFail("a missing file is not a cancellation") }
        }
    }
}
