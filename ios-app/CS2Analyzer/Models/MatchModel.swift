import Foundation

/// JSON contract, `docs/format.md` (schemaVersion 1). The structures match
/// `parser-core/src/models.rs` one to one; JSON keys are already `camelCase`, so custom `CodingKeys`
/// are hardly needed anywhere.
enum MatchModelError: Error, LocalizedError {
    case unsupportedSchemaVersion(Int)

    var errorDescription: String? {
        switch self {
        case .unsupportedSchemaVersion(let version):
            return "Unsupported format version: \(version) (expected 1)"
        }
    }
}

/// Supported format version (`docs/format.md`). An incompatible format change
/// raises `schemaVersion` in `parser-core`.
let supportedSchemaVersion = 1

struct MatchModel: Codable, Equatable {
    var schemaVersion: Int
    var map: String
    var tickRate: Int
    var players: [Player]
    /// Weapon or item index -> name. The data holds only indices (in order of first appearance).
    var weapons: [String]
    var rounds: [Round]
    var stats: Stats
}

extension MatchModel {
    /// Decodes the JSON and checks `schemaVersion`; the rest of the app
    /// is not protected from an unsupported version.
    static func decode(from data: Data, using decoder: JSONDecoder = JSONDecoder()) throws -> MatchModel {
        let match = try decoder.decode(MatchModel.self, from: data)
        guard match.schemaVersion == supportedSchemaVersion else {
            throw MatchModelError.unsupportedSchemaVersion(match.schemaVersion)
        }
        return match
    }
}

enum Team: String, Codable, Equatable {
    case t = "T"
    case ct = "CT"
}

struct Player: Codable, Equatable {
    /// The index other parts of the file refer to (killer, thrower, ...).
    var index: Int
    var steamId: UInt64
    var name: String
    /// Side at the end of the match; teams swap at half-time, the side in a particular
    /// round is in `Round.teams`.
    var finalTeam: Team?
}
