import SwiftUI

/// Summary of one round: the outcome, the team tables and a link to the replay (`ReplayView`, stage I4).
struct RoundSummaryView: View {
    let match: MatchModel
    let round: Round

    var body: some View {
        List {
            Section("Round \(round.number)") {
                if let winner = round.winner {
                    LabeledContent("Winner", value: winner.label)
                }
                LabeledContent("Reason", value: RoundReason.description(round.reason))
                if round.bomb.plantTick != nil {
                    LabeledContent("Bomb", value: bombOutcome)
                }
                NavigationLink("Replay") {
                    ReplayView(match: match, round: round)
                }
            }

            ForEach(Scoreboard.round(round, in: match)) { table in
                Section { ScoreboardView(table: table) }
            }
        }
        .navigationTitle("Round \(round.number)")
    }

    private var bombOutcome: String {
        switch round.bomb.endType {
        case .exploded: return "Exploded"
        case .defused: return "Defused"
        case nil: return "Planted"
        }
    }
}
