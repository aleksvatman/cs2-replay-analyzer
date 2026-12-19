import XCTest
@testable import CS2Analyzer

final class ErrorLogTests: XCTestCase {
    private func makeLog() -> ErrorLog {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("error-log-test-\(UUID().uuidString).json")
        return ErrorLog(fileURL: fileURL)
    }

    func testAppendAndLoadRoundTrips() {
        let log = makeLog()
        log.append("test error")

        let entries = log.load()
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.message, "test error")
    }

    func testCapsAtFiftyEntriesDroppingOldest() {
        let log = makeLog()
        for i in 0..<55 {
            log.append("error \(i)")
        }

        let entries = log.load()
        XCTAssertEqual(entries.count, 50)
        XCTAssertEqual(entries.first?.message, "error 5")
        XCTAssertEqual(entries.last?.message, "error 54")
    }

    func testClearRemovesAllEntries() {
        let log = makeLog()
        log.append("something went wrong")
        log.clear()

        XCTAssertTrue(log.load().isEmpty)
    }

    func testFormattedForCopyingHasNewestFirst() {
        let log = makeLog()
        log.append("first")
        log.append("second")

        let text = log.formattedForCopying()
        let firstLineRange = text.range(of: "first")
        let secondLineRange = text.range(of: "second")
        XCTAssertNotNil(firstLineRange)
        XCTAssertNotNil(secondLineRange)
        XCTAssertLessThan(secondLineRange!.lowerBound, firstLineRange!.lowerBound)
    }

    func testRedactsFilesystemPaths() {
        let message = "could not open /Users/someone/Documents/match.dem: no access"
        let redacted = ErrorLog.redactingPaths(message)

        XCTAssertFalse(redacted.contains("/Users/someone"))
        XCTAssertTrue(redacted.contains("<path hidden>"))
    }

    func testLeavesOrdinaryTextUntouched() {
        let message = "the demo is corrupted: wrong signature"
        XCTAssertEqual(ErrorLog.redactingPaths(message), message)
    }
}
