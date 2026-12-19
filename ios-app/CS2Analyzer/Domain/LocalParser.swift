import Foundation
import IosBridge

/// Parsing stages, as in `parser_core::Stage`/`Cs2Stage` (`ios-bridge/src/lib.rs`).
enum ParseStage: UInt32, Equatable {
    case events = 0
    case players = 1
    case grenades = 2
    case assemble = 3
    case done = 4
}

struct ParseProgress: Equatable {
    let stage: ParseStage
    let percent: Int
}

enum LocalParserError: Error, LocalizedError {
    case invalidArgument(String)
    case io(String)
    case parseFailed(String)
    case internalError(String)
    /// The user stopped the parsing (`ParseCancellation`); not an error of the demo.
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidArgument(let message): return "Invalid file path: \(message)"
        case .io(let message): return "Read or write error: \(message)"
        case .parseFailed(let message): return "Could not parse the demo: \(message)"
        case .internalError(let message): return "Internal bridge error: \(message)"
        case .cancelled: return "Parsing cancelled"
        }
    }
}

/// Thin wrapper over the `ios-bridge` C interface (stage I8, `ios-bridge/src/lib.rs`).
///
/// `parse` is synchronous and CPU-heavy; as with `parser-core` itself, the caller chooses
/// the thread (`Task.detached(priority: .userInitiated)`, not the main thread).
/// Cancelling (stage N4): `ParseCancellation.cancel()` from any thread stops the parsing within
/// one demo frame, `parse` throws `LocalParserError.cancelled`, no output file is created, the memory
/// is freed at once (`docs/ipad-doc.md` sec. 10).
enum LocalParser {
    /// Parses the demo at `demoPath` and writes gzip-compressed JSON to `outPath` (as
    /// described in `docs/format.md`), overwriting the file if it exists.
    static func parse(
        demoPath: String,
        outPath: String,
        cancellation: ParseCancellation? = nil,
        onProgress: @escaping (ParseProgress) -> Void
    ) throws {
        final class ProgressBox {
            let callback: (ParseProgress) -> Void
            init(_ callback: @escaping (ParseProgress) -> Void) { self.callback = callback }
        }

        let box = ProgressBox(onProgress)
        let userData = Unmanaged.passRetained(box).toOpaque()
        defer { Unmanaged<ProgressBox>.fromOpaque(userData).release() }

        // The token must outlive the bridge call (a requirement of the C interface).
        let status = withExtendedLifetime(cancellation) {
            demoPath.withCString { demoC in
            outPath.withCString { outC in
                cs2_parse_file(
                    demoC, outC,
                    { stage, percent, userData in
                        guard let userData else { return }
                        let box = Unmanaged<ProgressBox>.fromOpaque(userData).takeUnretainedValue()
                        let parsedStage = ParseStage(rawValue: stage) ?? .events
                        box.callback(ParseProgress(stage: parsedStage, percent: Int(percent)))
                    },
                    userData,
                    cancellation?.rawToken
                )
            }
            }
        }

        guard status != 0 else { return }
        let message = Self.takeLastError() ?? "unknown error"
        switch status {
        case 1: throw LocalParserError.invalidArgument(message)
        case 2: throw LocalParserError.io(message)
        case 3: throw LocalParserError.parseFailed(message)
        case 5: throw LocalParserError.cancelled
        default: throw LocalParserError.internalError(message)
        }
    }

    private static func takeLastError() -> String? {
        guard let pointer = cs2_last_error() else { return nil }
        defer { cs2_string_free(pointer) }
        return String(cString: pointer)
    }

    /// Version of the `ios-bridge` crate (`Cargo.toml`), for the diagnostics screen (stage I6). The string
    /// is static ('static in Rust): unlike `cs2_last_error`, it does not have to be freed.
    static var bridgeVersion: String {
        String(cString: cs2_bridge_version())
    }
}
