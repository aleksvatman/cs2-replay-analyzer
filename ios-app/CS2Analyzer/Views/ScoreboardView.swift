import SwiftUI

/// Table of one team: a coloured header and one line per player. When all the columns do not fit the width
/// (Split View, Slide Over), only the main ones stay, and in the narrowest window without the numbers in brackets.
struct ScoreboardView: View {
    let table: ScoreboardTable

    /// Column widths follow the text size chosen in the system settings.
    /// The base is 100, not 1: the system rounds the scaled value to whole pixels.
    @ScaledMetric(relativeTo: .subheadline) private var percent: CGFloat = 100
    private var scale: CGFloat { percent / 100 }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            content(columns: table.columns, compact: false)
            content(columns: table.compactColumns, compact: false)
            content(columns: table.compactColumns, compact: true)
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scoreboard-\(table.team.rawValue)")
    }

    private var color: Color { ReplayPalette.color(for: table.team) }

    private func content(columns: [ScoreboardColumn], compact: Bool) -> some View {
        VStack(spacing: 3) {
            line(columns: columns, compact: compact, name: table.title, isHeader: true) { column in
                headerTitle(column, compact: compact)
            }
                .background(color.opacity(0.55))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(table.title)
                .accessibilityAddTraits(.isHeader)
            ForEach(table.rows) { row in
                line(columns: columns, compact: compact, name: row.name, isHeader: false) { column in
                    guard let cell = row.cells[column] else { return "" }
                    return compact ? cell.short : cell.text
                }
                .background(color.opacity(0.2))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.name)
                .accessibilityValue(spokenValues(of: row))
                .accessibilityIdentifier("scoreboard-row-\(row.id)")
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func headerTitle(_ column: ScoreboardColumn, compact: Bool) -> String {
        // One round has only one opening duel.
        if column == .openingDuels, !table.columns.contains(.multiKills) { return "Op.\nduel" }
        return compact ? column.compactTitle : column.title
    }

    private func line(
        columns: [ScoreboardColumn], compact: Bool, name: String, isHeader: Bool,
        text: @escaping (ScoreboardColumn) -> String
    ) -> some View {
        HStack(spacing: 0) {
            Text(name)
                .font(.subheadline.bold())
                .lineLimit(1)
                .frame(
                    minWidth: compact ? 60 : 110 * scale, idealWidth: compact ? 80 : 110 * scale, maxWidth: .infinity,
                    alignment: .leading
                )
            ForEach(columns, id: \.self) { column in
                Text(text(column))
                    .font(isHeader ? .caption.bold() : .subheadline)
                    .monospacedDigit()
                    .lineLimit(isHeader ? 2 : 1)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.center)
                    .frame(width: (compact ? column.compactWidth : column.width) * scale)
            }
        }
        .padding(.horizontal, compact ? 6 : 12)
        .frame(minHeight: isHeader ? 40 : 38)
    }

    private func spokenValues(of row: ScoreboardRow) -> String {
        table.columns.compactMap { column in
            row.cells[column].map { "\(column.spokenTitle) \($0.text == "✓" ? "yes" : $0.text == "–" ? "no" : $0.text)" }
        }
        .joined(separator: ", ")
    }
}

private extension ScoreboardColumn {
    var title: String {
        switch self {
        case .openingDuels: return "Op.\nduels"
        case .multiKills: return "2+\nkills"
        case .kast: return "KAST"
        case .clutches: return "1vsX"
        case .kills: return "K (hs)"
        case .assists: return "A (f)"
        case .deaths: return "D (t)"
        case .adr: return "ADR"
        case .damage: return "DMG"
        }
    }

    var compactTitle: String {
        switch self {
        case .kills: return "K"
        case .assists: return "A"
        case .deaths: return "D"
        default: return title
        }
    }

    var spokenTitle: String {
        switch self {
        case .openingDuels: return "opening duels won and lost"
        case .multiKills: return "rounds with two or more kills"
        case .kast: return "KAST"
        case .clutches: return "clutches won"
        case .kills: return "kills and headshots"
        case .assists: return "assists and flash assists"
        case .deaths: return "deaths and traded deaths"
        case .adr: return "average damage per round"
        case .damage: return "damage"
        }
    }

    var width: CGFloat {
        switch self {
        case .kast, .kills: return 68
        case .deaths: return 62
        case .multiKills, .clutches: return 50
        default: return 58
        }
    }

    var compactWidth: CGFloat {
        switch self {
        case .kills, .assists, .deaths: return 32
        default: return 48
        }
    }
}
