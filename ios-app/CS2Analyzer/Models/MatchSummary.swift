import Foundation

/// A row of the match list (stage I2): the little that has to be shown before the whole match
/// is opened. Bundled matches (`Resources/SampleMatches`) and matches parsed on the device
/// (`MatchStore`) both give it.
struct MatchSummary: Identifiable, Equatable {
    var id: String
    var map: String
    /// Final score by round winners (not by halves): rounds won by T and by CT.
    var scoreT: Int
    var scoreCT: Int
    var roundsCount: Int
    var playersCount: Int
}

extension MatchModel {
    /// Final score of the match: how many rounds each side won (a round with `winner == nil`,
    /// that is without a known outcome, does not count; the format does not have such rounds,
    /// but the parser does not guarantee it as a separate invariant).
    var score: (t: Int, ct: Int) {
        rounds.reduce(into: (t: 0, ct: 0)) { score, round in
            switch round.winner {
            case .t: score.t += 1
            case .ct: score.ct += 1
            case nil: break
            }
        }
    }

    /// Player name by index (`Player.index`); `nil` for the "nobody" index (`-1`) and for
    /// indices missing from `players` (the format should not allow it).
    func playerName(_ index: Int) -> String? {
        players.first { $0.index == index }?.name
    }
}
