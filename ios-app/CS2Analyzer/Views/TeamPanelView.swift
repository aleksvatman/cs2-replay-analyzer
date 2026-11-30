import SwiftUI

/// Цвета команд и гранат — те же, что на радаре, чтобы панель и точки читались как одно целое.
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

/// Панель одной команды (этап N7, референс — трансляция): заголовок и пять строк игроков с
/// номером, ником, здоровьем и инвентарём вместо роли. `strip` — компактная раскладка в ряд для
/// портретной ориентации, `column` — столбец сбоку от радара.
struct TeamPanelView: View {
    enum Layout { case column, strip }

    let panel: TeamPanel
    let layout: Layout

    private var title: String { panel.team == .ct ? "Контр-террористы" : "Террористы" }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.bold())
                .foregroundStyle(ReplayPalette.color(for: panel.team))
                .accessibilityAddTraits(.isHeader)
            switch layout {
            case .column:
                VStack(spacing: 6) {
                    ForEach(panel.rows) { PlayerRowView(row: $0, team: panel.team) }
                }
            case .strip:
                HStack(alignment: .top, spacing: 6) {
                    ForEach(panel.rows) { PlayerRowView(row: $0, team: panel.team) }
                }
            }
        }
        .accessibilityIdentifier("team-panel-\(panel.team.rawValue)")
    }
}

private struct PlayerRowView: View {
    let row: TeamPanelRow
    let team: Team

    private var color: Color { ReplayPalette.color(for: team) }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text("\(row.slot)")
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .frame(width: 16, height: 16)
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
            ProgressView(value: Double(row.hp), total: 100)
                .tint(row.hp > 40 ? .green : (row.hp > 15 ? .yellow : .red))
                .scaleEffect(x: 1, y: 0.6, anchor: .center)
            if row.isAlive {
                if let weapon = row.activeWeapon {
                    HStack(spacing: 4) {
                        Image(systemName: InventoryItemKind.kind(ofItemNamed: weapon).symbolName)
                            .font(.system(size: 10))
                            .accessibilityHidden(true)
                        Text(weapon).font(.caption2).lineLimit(1)
                    }
                }
                chips
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(color.opacity(0.5), lineWidth: 1))
        .opacity(row.isAlive ? 1 : 0.4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("player-row-\(row.playerIndex)")
    }

    /// Броня, шлем, набор сапёра, бомба и гранаты кружками цвета гранаты со счётчиком.
    private var chips: some View {
        HStack(spacing: 5) {
            if row.armor > 0 {
                Label("\(row.armor)", systemImage: row.hasHelmet ? "shield.lefthalf.filled" : "shield")
                    .labelStyle(.titleAndIcon)
                    .font(.system(size: 10))
            }
            if row.hasDefuseKit {
                Image(systemName: "wrench.and.screwdriver").font(.system(size: 10))
            }
            if row.hasBomb {
                Image(systemName: "bolt.square.fill").font(.system(size: 10)).foregroundStyle(.red)
            }
            ForEach(row.grenades, id: \.kind) { grenade in
                HStack(spacing: 1) {
                    Circle().fill(ReplayPalette.color(for: grenade.kind)).frame(width: 8, height: 8)
                    if grenade.count > 1 { Text("\(grenade.count)").font(.system(size: 9)) }
                }
            }
        }
        .foregroundStyle(.secondary)
    }

    private var accessibilityText: String {
        guard row.isAlive else { return "\(row.slot). \(row.name), мёртв" }
        var parts = ["\(row.slot). \(row.name)", "здоровье \(row.hp)"]
        if let weapon = row.activeWeapon { parts.append("в руках \(weapon)") }
        if row.armor > 0 { parts.append("броня \(row.armor)") }
        return parts.joined(separator: ", ")
    }
}

#Preview {
    let row = TeamPanelRow(
        slot: 1, playerIndex: 0, name: "player", isAlive: true, hp: 72, activeWeapon: "AK-47",
        primary: "AK-47", pistol: "Glock-18", grenades: [GrenadeCount(kind: .flash, count: 2)],
        hasBomb: true, armor: 100, hasHelmet: true, hasDefuseKit: false, money: 3000
    )
    TeamPanelView(panel: TeamPanel(team: .t, rows: [row]), layout: .column).frame(width: 220).padding()
}
