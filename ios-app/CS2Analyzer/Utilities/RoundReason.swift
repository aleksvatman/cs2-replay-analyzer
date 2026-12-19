import Foundation

/// Коды причины конца раунда (`docs/format.md`, раздел `rounds`). Неизвестные коды
/// показываем как есть — формат не гарантирует полноту списка.
enum RoundReason {
    static func description(_ code: Int) -> String {
        switch code {
        case 1: return "Bomb exploded"
        case 7: return "Bomb defused"
        case 8: return "All T eliminated"
        case 9: return "All CT eliminated"
        case 12: return "Time ran out"
        case 18: return "CT surrendered"
        default: return "Code \(code)"
        }
    }
}

extension Team {
    var label: String {
        switch self {
        case .t: return "T"
        case .ct: return "CT"
        }
    }
}
