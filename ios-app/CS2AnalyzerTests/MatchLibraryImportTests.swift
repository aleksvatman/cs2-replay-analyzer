import XCTest
@testable import CS2Analyzer

/// Сквозной тест этапа I9: выбор файла -> мост -> `MatchStore` -> список. Как и
/// `LocalParserTests`, пропускается без `samples/test_demo.dem`.
final class MatchLibraryImportTests: XCTestCase {
    private func sampleDemoURL() -> URL? {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("samples/test_demo.dem")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private func makeIsolatedLibrary() -> MatchLibrary {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("match-library-import-test-\(UUID().uuidString)", isDirectory: true)
        return MatchLibrary(store: MatchStore(rootDirectory: tempDir))
    }

    func testImportAddsTheMatchAndSkipsReparsing() async throws {
        guard let demoURL = sampleDemoURL() else {
            throw XCTSkip("samples/test_demo.dem отсутствует (не в git)")
        }
        let library = makeIsolatedLibrary()
        var sawProgress = false

        let summary = try await library.importDemo(at: demoURL) { _ in sawProgress = true }

        XCTAssertTrue(sawProgress)
        XCTAssertEqual(summary.map, "de_mirage")
        XCTAssertEqual(summary.roundsCount, 10)
        XCTAssertTrue(library.items.contains { $0.id == summary.id })
        let opened = try await library.match(for: summary.id)
        XCTAssertEqual(opened.rounds.count, 10)

        // Повторный импорт той же демки не должен снова звать мост — только проверить
        // кэш (`MatchStore`, разд. 9 `ipad-doc.md`) и обновить `lastOpenedAt`.
        var sawProgressAgain = false
        let summaryAgain = try await library.importDemo(at: demoURL) { _ in sawProgressAgain = true }

        XCTAssertFalse(sawProgressAgain)
        XCTAssertEqual(summaryAgain.id, summary.id)
    }

    // ---- отмена (этап N4) -----------------------------------------------------------------------

    private func makeJunkFile() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("junk-\(UUID().uuidString).dem")
        try Data("не демка".utf8).write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func leftoverImportTempFiles() -> Set<String> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)) ?? []
        return Set(names.filter { $0.hasPrefix("import-") && $0.hasSuffix(".json.gz") })
    }

    func testCancelledBeforeStartThrowsCancelledAndStoresNothing() async throws {
        let junk = try makeJunkFile() // демка не нужна: отмена срабатывает до обращения к мосту
        let library = makeIsolatedLibrary()
        await library.load()
        let itemsBefore = library.items
        XCTAssertEqual(itemsBefore.count, 2)
        let token = ParseCancellation()
        token.cancel()
        var progressCalls = 0

        do {
            _ = try await library.importDemo(at: junk, cancellation: token) { _ in progressCalls += 1 }
            XCTFail("ожидали отмену")
        } catch LocalParserError.cancelled {
            // ожидаемо
        }

        XCTAssertEqual(progressCalls, 0)
        XCTAssertEqual(library.items, itemsBefore)
        XCTAssertEqual(library.cacheSizeBytes, 0)
    }

    func testWithoutCancelAJunkFileIsAParseFailureNotACancellation() async throws {
        let junk = try makeJunkFile()
        let library = makeIsolatedLibrary()

        do {
            _ = try await library.importDemo(at: junk) { _ in }
            XCTFail("ожидали ошибку разбора")
        } catch LocalParserError.cancelled {
            XCTFail("без отмены это не должно быть .cancelled")
        } catch LocalParserError.parseFailed {
            // ожидаемо
        }
    }

    func testCancellingDuringTheParseStoresNothingLeavesNoTempFilesAndALaterImportWorks() async throws {
        guard let demoURL = sampleDemoURL() else {
            throw XCTSkip("samples/test_demo.dem отсутствует (не в git)")
        }
        let library = makeIsolatedLibrary()
        await library.load()
        let itemsBefore = library.items
        XCTAssertEqual(itemsBefore.count, 2)
        let tempFilesBefore = leftoverImportTempFiles()
        let token = ParseCancellation()
        var stages: [ParseStage] = []

        do {
            _ = try await library.importDemo(at: demoURL, cancellation: token) { progress in
                stages.append(progress.stage)
                if progress.stage == .players { token.cancel() }
            }
            XCTFail("ожидали отмену")
        } catch LocalParserError.cancelled {
            // ожидаемо
        }

        // Токен должен дойти до моста: разбор останавливается внутри прохода, а не доходит до конца
        // (иначе результат «отменяется» уже только перед записью, и цена отмены — весь разбор).
        XCTAssertEqual(stages, [.events, .players])

        XCTAssertEqual(library.items, itemsBefore, "после отмены список не меняется")
        XCTAssertEqual(library.cacheSizeBytes, 0, "после отмены в кэш ничего не записано")
        XCTAssertEqual(leftoverImportTempFiles(), tempFilesBefore, "временный файл должен быть удалён")

        // Ничего не «залипло»: следующий импорт тем же файлом с новым токеном проходит.
        let summary = try await library.importDemo(at: demoURL, cancellation: ParseCancellation()) { _ in }
        XCTAssertEqual(summary.map, "de_mirage")
        XCTAssertTrue(library.items.contains { $0.id == summary.id })
        XCTAssertGreaterThan(library.cacheSizeBytes, 0)
    }
}
