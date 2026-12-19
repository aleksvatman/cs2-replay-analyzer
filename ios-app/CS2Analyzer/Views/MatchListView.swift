import SwiftUI

struct MatchListView: View {
    let items: [MatchSummary]
    let loadErrors: [String]
    let isLoading: Bool
    @Binding var selection: String?
    let onImportTapped: () -> Void
    let onSettingsTapped: () -> Void

    var body: some View {
        List(selection: $selection) {
            if !loadErrors.isEmpty {
                Section("Could not load") {
                    ForEach(loadErrors, id: \.self) { error in
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
            ForEach(items) { item in
                MatchRow(item: item).tag(item.id)
            }
        }
        .navigationTitle("Matches")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: onImportTapped) {
                    Label("Add demo", systemImage: "plus")
                }
                .accessibilityLabel("Add demo")
            }
            ToolbarItem(placement: .primaryAction) {
                Button(action: onSettingsTapped) {
                    Label("Settings", systemImage: "gearshape")
                }
                .accessibilityLabel("Settings")
            }
        }
        .overlay {
            if isLoading && items.isEmpty {
                LoadingView(title: "Loading matches…")
            } else if items.isEmpty && loadErrors.isEmpty {
                ContentUnavailableView(
                    "No matches yet",
                    systemImage: "tray",
                    description: Text("Tap “+” to parse a demo on this device.")
                )
            }
        }
    }
}

private struct MatchRow: View {
    let item: MatchSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.map)
                .font(.headline)
            Text("\(item.scoreT) : \(item.scoreCT) · \(item.roundsCount) rounds · \(item.playersCount) players")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        MatchListView(
            items: [
                MatchSummary(id: "1", map: "de_mirage", scoreT: 11, scoreCT: 13, roundsCount: 24, playersCount: 10),
            ],
            loadErrors: [],
            isLoading: false,
            selection: .constant(nil),
            onImportTapped: {},
            onSettingsTapped: {}
        )
    }
}
