import SwiftUI

struct MatchDetailView: View {
    let match: MatchModel

    var body: some View {
        NavigationStack {
            List {
                Section("Summary") {
                    LabeledContent("Map", value: match.map)
                    LabeledContent("Score", value: "\(match.score.t) : \(match.score.ct)")
                    LabeledContent("Rounds", value: "\(match.rounds.count)")
                }

                ForEach(Scoreboard.match(match)) { table in
                    Section { ScoreboardView(table: table) }
                }

                Section("Rounds") {
                    ForEach(match.rounds, id: \.number) { round in
                        NavigationLink(value: round.number) {
                            RoundRow(round: round)
                        }
                    }
                }
            }
            .navigationTitle(match.map)
            .navigationDestination(for: Int.self) { number in
                if let round = match.rounds.first(where: { $0.number == number }) {
                    RoundSummaryView(match: match, round: round)
                }
            }
        }
        // Its own `NavigationStack` in the detail column: the round list opens without
        // replacing the sidebar content (`NavigationSplitView`, stage I0).
        .id(match.map)
    }
}

private struct RoundRow: View {
    let round: Round

    var body: some View {
        HStack {
            Text("Round \(round.number)")
            Spacer()
            if let winner = round.winner {
                Text(winner.label)
                    .font(.caption.bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(winner == .t ? Color.orange.opacity(0.25) : Color.blue.opacity(0.25))
                    .clipShape(Capsule())
            }
            Text(RoundReason.description(round.reason))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
