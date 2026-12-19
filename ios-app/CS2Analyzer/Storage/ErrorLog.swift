import Foundation

struct ErrorLogEntry: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let message: String
}

/// Import error log for diagnostics (stage I6, `docs/ipad-doc.md` sec. 11): the last entries
/// are on disk (`Application Support/error-log.json`), `SettingsView` has a copy button.
/// Paths to the user's files (a demo chosen in Files) are removed before writing:
/// the copied log must not contain them.
final class ErrorLog {
    static let shared = ErrorLog()

    private static let maxEntries = 50
    private let fileURL: URL
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            self.fileURL = support.appendingPathComponent("error-log.json")
        }
    }

    func append(_ message: String) {
        var entries = load()
        entries.append(ErrorLogEntry(date: Date(), message: Self.redactingPaths(message)))
        if entries.count > Self.maxEntries {
            entries.removeFirst(entries.count - Self.maxEntries)
        }
        try? encoder.encode(entries).write(to: fileURL, options: .atomic)
    }

    func load() -> [ErrorLogEntry] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? decoder.decode([ErrorLogEntry].self, from: data)) ?? []
    }

    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// Text for copying: new entries on top, the date format is fixed (does not depend on
    /// the device locale, which makes it easier to read in a ticket).
    func formattedForCopying() -> String {
        let formatter = ISO8601DateFormatter()
        return load()
            .reversed()
            .map { "[\(formatter.string(from: $0.date))] \($0.message)" }
            .joined(separator: "\n")
    }

    /// Replaces whatever looks like an absolute file system path (`/Users/...`, `/var/...`,
    /// `/private/...` and any run without spaces that has two or more `/`) with
    /// a placeholder: file access errors (`NSFileCoordinator`, `NSError`) sometimes carry
    /// the path to the user's demo in `localizedDescription`.
    static func redactingPaths(_ message: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"\S*/\S+/\S+"#) else { return message }
        let range = NSRange(message.startIndex..., in: message)
        return regex.stringByReplacingMatches(in: message, range: range, withTemplate: "<path hidden>")
    }
}
