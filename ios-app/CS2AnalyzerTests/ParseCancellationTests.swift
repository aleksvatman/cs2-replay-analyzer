import XCTest
@testable import CS2Analyzer

final class ParseCancellationTests: XCTestCase {
    func testStartsNotCancelledAndCancelSticksAndIsIdempotent() {
        let token = ParseCancellation()
        XCTAssertFalse(token.isCancelled)
        XCTAssertNoThrow(try token.throwIfCancelled())

        token.cancel()
        token.cancel()

        XCTAssertTrue(token.isCancelled)
        XCTAssertThrowsError(try token.throwIfCancelled()) { error in
            guard case LocalParserError.cancelled = error else {
                return XCTFail("expected .cancelled, got \(error)")
            }
        }
    }

    func testTokensAreIndependent() {
        let a = ParseCancellation()
        let b = ParseCancellation()
        a.cancel()
        XCTAssertFalse(b.isCancelled)
    }

    func testCancelFromAnotherThreadIsVisible() {
        let token = ParseCancellation()
        let done = expectation(description: "cancelled from a background thread")
        DispatchQueue.global().async {
            token.cancel()
            done.fulfill()
        }
        wait(for: [done], timeout: 2)
        XCTAssertTrue(token.isCancelled)
    }

    func testManyTokensCanBeCreatedCancelledAndReleased() {
        // Freeing the C token in deinit (a cancelled one too) must not crash or leak.
        for _ in 0..<1000 {
            let token = ParseCancellation()
            token.cancel()
        }
    }
}
