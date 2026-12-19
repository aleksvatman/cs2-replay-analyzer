import XCTest
@testable import CS2Analyzer

/// States of the opened match. Loading is replaced with one the test finishes by hand, so the order of events
/// does not depend on timing.
@MainActor
final class MatchOpenerTests: XCTestCase {
    private struct Broken: LocalizedError {
        var errorDescription: String? { "the file is broken" }
    }

    /// Loads that wait until the test completes them.
    @MainActor
    private final class ManualLoader {
        private var waiting: [String: CheckedContinuation<MatchModel, Error>] = [:]

        func load(_ id: String) async throws -> MatchModel {
            try await withCheckedThrowingContinuation { waiting[id] = $0 }
        }

        func waitUntilAsked(for id: String) async {
            while waiting[id] == nil { await Task.yield() }
        }

        func finish(_ id: String, with result: Result<MatchModel, Error>) {
            waiting.removeValue(forKey: id)?.resume(with: result)
        }
    }

    private func match(map: String) -> MatchModel {
        var match = ReplayFixtures.makeMatch()
        match.map = map
        return match
    }

    func testMatchIsLoadingUntilItIsRead() async {
        let opener = MatchOpener()
        let loader = ManualLoader()
        XCTAssertEqual(opener.state(for: "a"), .loading)

        let opening = Task { await opener.open("a", using: loader.load) }
        await loader.waitUntilAsked(for: "a")
        XCTAssertEqual(opener.state(for: "a"), .loading)

        loader.finish("a", with: .success(match(map: "de_a")))
        await opening.value
        XCTAssertEqual(opener.state(for: "a"), .loaded(match(map: "de_a")))
        XCTAssertEqual(opener.state(for: "b"), .loading, "another match never shows this one")
    }

    func testFailureIsShownAndAnotherAttemptCanSucceed() async {
        let opener = MatchOpener()
        await opener.open("a") { _ in throw Broken() }
        XCTAssertEqual(opener.state(for: "a"), .failed("the file is broken"))

        await opener.open("a") { _ in self.match(map: "de_a") }
        XCTAssertEqual(opener.state(for: "a"), .loaded(match(map: "de_a")))
    }

    /// The first match takes longer than the one chosen after it: its late result changes nothing.
    func testLateResultOfThePreviousSelectionIsIgnored() async {
        let opener = MatchOpener()
        let loader = ManualLoader()
        let first = Task { await opener.open("a", using: loader.load) }
        await loader.waitUntilAsked(for: "a")
        let second = Task { await opener.open("b", using: loader.load) }
        await loader.waitUntilAsked(for: "b")

        loader.finish("b", with: .success(match(map: "de_b")))
        await second.value
        loader.finish("a", with: .success(match(map: "de_a")))
        await first.value
        XCTAssertEqual(opener.state(for: "b"), .loaded(match(map: "de_b")))
    }

    func testLateFailureOfThePreviousSelectionIsIgnored() async {
        let opener = MatchOpener()
        let loader = ManualLoader()
        let first = Task { await opener.open("a", using: loader.load) }
        await loader.waitUntilAsked(for: "a")
        let second = Task { await opener.open("b", using: loader.load) }
        await loader.waitUntilAsked(for: "b")

        loader.finish("a", with: .failure(Broken()))
        await first.value
        XCTAssertEqual(opener.state(for: "b"), .loading)
        loader.finish("b", with: .success(match(map: "de_b")))
        await second.value
        XCTAssertEqual(opener.state(for: "b"), .loaded(match(map: "de_b")))
    }
}
