import SwiftUI

/// Сводка одного раунда: исход, `round.summary` и ссылка на повтор (`ReplayView`, этап I4).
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
                LabeledContent("Ticks", value: "\(round.startTick)...\(round.endTick)")
                if round.bomb.plantTick != nil {
                    LabeledContent("Bomb", value: bombOutcome)
                }
                NavigationLink("Replay") {
                    ReplayView(match: match, round: round)
                }
            }

            Section("Players") {
                ForEach(playerRows, id: \.player.index) { row in
                    PlayerRoundRow(name: row.player.name, team: row.team, summary: row.summary)
                }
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

    private struct Row {
        let player: Player
        let team: Team?
        let summary: PlayerRound
    }

    private var playerRows: [Row] {
        match.players.map { player in
            let team = round.teams.indices.contains(player.index) ? round.teams[player.index] : nil
            let summary = round.summary.indices.contains(player.index)
                ? round.summary[player.index]
                : PlayerRound()
            return Row(player: player, team: team, summary: summary)
        }
        .filter { $0.team != nil }
        .sorted { ($0.team?.label ?? "") < ($1.team?.label ?? "") }
    }
}

private struct PlayerRoundRow: View {
    let name: String
    let team: Team?
    let summary: PlayerRound

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline)
                Text("\(summary.kills)/\(summary.deaths)/\(summary.assists) · damage \(summary.damage)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if summary.kast {
                Text("KAST")
                    .font(.caption2.bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.green.opacity(0.25))
                    .clipShape(Capsule())
            }
        }
        .accessibilityElement(children: .combine)
    }
}
