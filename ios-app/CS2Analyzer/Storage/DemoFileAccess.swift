import CryptoKit
import Foundation

enum DemoAccessError: Error, LocalizedError {
    case coordinatorFailed(String)

    var errorDescription: String? {
        switch self {
        case .coordinatorFailed(let message): return "Could not read the file: \(message)"
        }
    }
}

/// Opens a `.dem` chosen with `fileImporter` (`docs/ipad-doc.md` sec. 10): starts
/// security-scoped access and coordinates the reading with `NSFileCoordinator`, which itself
/// waits for the download if the file is in iCloud Drive. `body` is called synchronously on
/// the current thread: the call must already be in the background, this function does not switch to it.
func withDemoFileAccess<T>(_ url: URL, _ body: (URL) throws -> T) throws -> T {
    // `false` does not mean "no access": a file not chosen by the user (for example, in the container
    // of the app itself) needs no security-scoped access, the call returns `false`, and the file
    // can be read. A real denial comes as an error of the coordinator or of the reading. The access
    // has to be stopped only if it was started.
    let startedScopedAccess = url.startAccessingSecurityScopedResource()
    defer { if startedScopedAccess { url.stopAccessingSecurityScopedResource() } }

    var coordinatorError: NSError?
    var bodyResult: Result<T, Error>!
    NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinatorError) { coordinatedURL in
        bodyResult = Result { try body(coordinatedURL) }
    }
    if let coordinatorError {
        throw DemoAccessError.coordinatorFailed(coordinatorError.localizedDescription)
    }
    return try bodyResult.get()
}

enum DemoHasher {
    /// SHA-256 of a demo, streamed: demos can be close to 400 MB and are not read into memory whole
    /// (the same reason why `parser-core` reads them with mmap and not `read_to_end`).
    /// Between the chunks it checks `cancellation` (stage N4): hashing a demo of almost 400 MB
    /// takes noticeable time by itself, and cancelling must not wait for its end.
    static func sha256Hex(ofFileAt url: URL, cancellation: ParseCancellation? = nil) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 4 * 1024 * 1024), !chunk.isEmpty {
            try cancellation?.throwIfCancelled()
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
