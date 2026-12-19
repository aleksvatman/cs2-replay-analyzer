import SwiftUI

/// Team and grenade colours, the same as on the radar, so that the panel and the dots read as one whole.
enum ReplayPalette {
    static func color(for team: Team) -> Color { team == .t ? .orange : .blue }

    static func color(for kind: GrenadeKind) -> Color {
        switch kind {
        case .smoke: return .gray
        case .he: return .red
        case .flash: return .yellow
        case .fire: return .orange
        case .decoy: return .purple
        }
    }
}

/// Panel of one team (stage N7, the reference is a broadcast): five player cards. There is no side caption
/// ("Terrorists"/"Counter-Terrorists"), to save space: the side is visible by the colour of the cards
/// and numbers; for VoiceOver the panel has an invisible label.
/// `strip` is the compact layout in a row for portrait, `column` is a column at the side of
/// the radar. `opacity` is the dimming of a team not chosen in the layer filter (no information is lost).
struct TeamPanelView: View {
    enum Layout { case column, strip }

    let panel: TeamPanel
    let layout: Layout
    var opacity: Double = 1
    /// Selected players (stage N8) and a touch on a card.
    var selection = PlayerSelection()
    var onSelect: (Int) -> Void = { _ in }

    private var accessibilityTitle: String { panel.team == .ct ? "Counter-Terrorists" : "Terrorists" }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch layout {
            case .column:
                VStack(spacing: 6) {
                    ForEach(panel.rows) { PlayerRowView(row: $0, team: panel.team, selection: selection, onSelect: onSelect) }
                }
            case .strip:
                HStack(alignment: .top, spacing: 6) {
                    ForEach(panel.rows) { PlayerRowView(row: $0, team: panel.team, selection: selection, onSelect: onSelect) }
                }
            }
        }
        .opacity(opacity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityIdentifier("team-panel-\(panel.team.rawValue)")
    }
}

/// Player card of a fixed size: it depends neither on the inventory nor on whether the player is alive;
/// every row has its own preset height, and an empty row just stays empty.
///
///  1. name, number and health (bar);
///  2. kills and deaths of the match, armour at the right edge (with or without a helmet);
///  3. what is in the hands;
///  4. inventory: the main weapon (or the pistol), grenades (a circle for each), the defuse kit or the bomb on the right;
///  5. money.
private struct PlayerRowView: View {
    let row: TeamPanelRow
    let team: Team
    let selection: PlayerSelection
    let onSelect: (Int) -> Void

    private enum Metrics {
        static let header: CGFloat = 16
        static let bar: CGFloat = 5
        static let stats: CGFloat = 12
        static let line: CGFloat = 13
        static let spacing: CGFloat = 3
        static let padding: CGFloat = 6
    }

    private var color: Color { ReplayPalette.color(for: team) }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.spacing) {
            header
            ProgressView(value: Double(row.hp), total: 100)
                .tint(row.hp > 40 ? .green : (row.hp > 15 ? .yellow : .red))
                .frame(height: Metrics.bar)
            HStack(spacing: 0) {
                Text("K \(row.kills)  D \(row.deaths)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                Spacer(minLength: 4)
                if row.isAlive, row.armor > 0 {
                    // Armour at the right edge of the card (with or without a helmet).
                    Label("\(row.armor)", systemImage: row.hasHelmet ? "shield.lefthalf.filled" : "shield")
                        .labelStyle(.titleAndIcon)
                        .font(.system(size: 10))
                        .accessibilityIdentifier("player-armor-\(row.playerIndex)")
                }
            }
            .foregroundStyle(.secondary)
            .frame(height: Metrics.stats)
            handLine
            inventoryLine
            moneyLine
        }
        .padding(Metrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(color.opacity(0.5), lineWidth: 1))
        // A dead player is dimmed; an unselected one, the same way as a team outside the filter.
        .opacity(min(row.isAlive ? 1 : 0.5, selection.opacity(forPlayer: row.playerIndex)))
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .onTapGesture { onSelect(row.playerIndex) }
        .accessibilityAddTraits(selection.isSelected(row.playerIndex) ? [.isButton, .isSelected] : .isButton)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("player-row-\(row.playerIndex)")
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text("\(row.slot)")
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .frame(width: Metrics.header, height: Metrics.header)
                .background(color, in: Circle())
                .accessibilityHidden(true)
            Text(row.name)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Spacer(minLength: 2)
            Text(row.isAlive ? "\(row.hp)" : "—")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .frame(height: Metrics.header)
    }

    /// What the player is holding now.
    private var handLine: some View {
        line {
            if let weapon = row.activeWeapon {
                HStack(spacing: 4) {
                    Image(systemName: InventoryItemKind.kind(ofItemNamed: weapon).symbolName)
                        .font(.system(size: 10))
                        .accessibilityHidden(true)
                    Text(weapon).font(.caption2).lineLimit(1)
                    Spacer(minLength: 2)
                    if let ammo = row.ammo {
                        // Magazine / reserve opposite the weapon name.
                        Text("\(ammo.clip)/\(ammo.reserve)")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(ammo.clip == 0 ? .red : .secondary)
                            .accessibilityIdentifier("player-ammo-\(row.playerIndex)")
                    }
                }
            }
        }
    }

    /// The main weapon (or the pistol if there is no other), grenades and the defuse kit.
    private var inventoryLine: some View {
        line {
            if row.isAlive {
                HStack(spacing: 3) {
                    if let weapon = row.primary ?? row.pistol {
                        Text(weapon).font(.caption2).lineLimit(1)
                    }
                    // Every grenade is its own circle (two flashbangs are two circles, no number).
                    ForEach(row.grenades, id: \.kind) { grenade in
                        HStack(spacing: 1) {
                            ForEach(0..<min(grenade.count, 4), id: \.self) { _ in
                                Circle().fill(ReplayPalette.color(for: grenade.kind)).frame(width: 8, height: 8)
                            }
                        }
                    }
                    Spacer(minLength: 2)
                    // The defuse kit and the bomb at the right edge of the row (one player never has both).
                    if row.hasDefuseKit {
                        Image(systemName: "wrench.and.screwdriver").font(.system(size: 10)).fixedSize()
                    }
                    if row.hasBomb {
                        Label("C4", systemImage: "bolt.square.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.red)
                            .fixedSize()
                    }
                }
                .foregroundStyle(.secondary)
            }
        }
    }

    /// Money now (including 0); for a dead player too, if there is data.
    private var moneyLine: some View {
        line {
            if let money = row.money {
                Text("$\(money)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("player-money-\(row.playerIndex)")
            }
        }
    }

    /// A row of a preset height: an empty one stays empty, the card size does not change.
    private func line<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 0) { content() }
            .frame(maxWidth: .infinity, minHeight: Metrics.line, maxHeight: Metrics.line, alignment: .leading)
    }

    private var accessibilityText: String {
        let score = "kills \(row.kills), deaths \(row.deaths)"
        guard row.isAlive else { return "\(row.slot). \(row.name), dead, \(score)" }
        var parts = ["\(row.slot). \(row.name)", "health \(row.hp)", score]
        if let weapon = row.activeWeapon { parts.append("holding \(weapon)") }
        if let ammo = row.ammo { parts.append("ammo in magazine \(ammo.clip), in reserve \(ammo.reserve)") }
        if row.armor > 0 { parts.append("armor \(row.armor)") }
        if row.hasBomb { parts.append("carrying the bomb") }
        if let money = row.money { parts.append("money \(money)") }
        return parts.joined(separator: ", ")
    }
}

#Preview {
    let row = TeamPanelRow(
        slot: 1, playerIndex: 0, name: "player", isAlive: true, hp: 72, activeWeapon: "AK-47",
        primary: "AK-47", pistol: "Glock-18", grenades: [GrenadeCount(kind: .flash, count: 2)],
        hasBomb: true, armor: 100, hasHelmet: true, hasDefuseKit: false, money: 3000, kills: 3, deaths: 1
    )
    TeamPanelView(panel: TeamPanel(team: .t, rows: [row]), layout: .column).frame(width: 200).padding()
}
