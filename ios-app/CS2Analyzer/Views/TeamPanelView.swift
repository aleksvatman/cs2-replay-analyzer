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

/// Панель одной команды (этап N7, референс — трансляция): пять карточек игроков. Подписи стороны
/// («Террористы»/«Контр-террористы») нет, чтобы не занимать место: сторона видна по цвету карточек
/// и номеров; для VoiceOver у панели есть невидимая подпись.
/// `strip` — компактная раскладка в ряд для портретной ориентации, `column` — столбец сбоку от
/// радара. `opacity` — приглушение команды, не выбранной в фильтре слоёв (информация не пропадает).
struct TeamPanelView: View {
    enum Layout { case column, strip }

    let panel: TeamPanel
    let layout: Layout
    var opacity: Double = 1
    /// Выбранные игроки (этап N8) и касание карточки.
    var selection = PlayerSelection()
    var onSelect: (Int) -> Void = { _ in }

    private var accessibilityTitle: String { panel.team == .ct ? "Контр-террористы" : "Террористы" }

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

/// Карточка игрока фиксированного размера: размер не зависит ни от инвентаря, ни от того, жив игрок —
/// у каждой из строк своя заранее заданная высота, пустая строка просто остаётся пустой.
///
///  1. ник, номер и здоровье (полоса);
///  2. убийства и смерти за матч, у правого края броня (со шлемом или без);
///  3. что в руке;
///  4. инвентарь: главное оружие (или пистолет), гранаты (каждая кружком), набор сапёра и справа бомба;
///  5. деньги.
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
                    // Броня у правого края карточки (со шлемом или без).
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
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(selection.isSelected(row.playerIndex) ? Color.white : color.opacity(0.5),
                        lineWidth: selection.isSelected(row.playerIndex) ? 2 : 1)
        )
        // Мёртвый приглушён; невыбранный при выборе — тем же приглушением, что команда вне фильтра.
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

    /// Что игрок держит в руке сейчас.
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
                        // Обойма / запас напротив названия оружия.
                        Text("\(ammo.clip)/\(ammo.reserve)")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(ammo.clip == 0 ? .red : .secondary)
                            .accessibilityIdentifier("player-ammo-\(row.playerIndex)")
                    }
                }
            }
        }
    }

    /// Главное оружие (или пистолет, если другого нет), гранаты и набор сапёра.
    private var inventoryLine: some View {
        line {
            if row.isAlive {
                HStack(spacing: 3) {
                    if let weapon = row.primary ?? row.pistol {
                        Text(weapon).font(.caption2).lineLimit(1)
                    }
                    // Каждая граната своим кружком (две световые — два кружка, без цифры).
                    ForEach(row.grenades, id: \.kind) { grenade in
                        HStack(spacing: 1) {
                            ForEach(0..<min(grenade.count, 4), id: \.self) { _ in
                                Circle().fill(ReplayPalette.color(for: grenade.kind)).frame(width: 8, height: 8)
                            }
                        }
                    }
                    if row.hasDefuseKit {
                        Image(systemName: "wrench.and.screwdriver").font(.system(size: 10))
                    }
                    Spacer(minLength: 2)
                    // Бомба у правого края строки.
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

    /// Деньги сейчас (в том числе 0); у мёртвого тоже, если данные есть.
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

    /// Строка заранее заданной высоты: пустая остаётся пустой, размер карточки не меняется.
    private func line<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 0) { content() }
            .frame(maxWidth: .infinity, minHeight: Metrics.line, maxHeight: Metrics.line, alignment: .leading)
    }

    private var accessibilityText: String {
        let score = "убийств \(row.kills), смертей \(row.deaths)"
        guard row.isAlive else { return "\(row.slot). \(row.name), мёртв, \(score)" }
        var parts = ["\(row.slot). \(row.name)", "здоровье \(row.hp)", score]
        if let weapon = row.activeWeapon { parts.append("в руках \(weapon)") }
        if let ammo = row.ammo { parts.append("патронов в обойме \(ammo.clip), в запасе \(ammo.reserve)") }
        if row.armor > 0 { parts.append("броня \(row.armor)") }
        if row.hasBomb { parts.append("несёт бомбу") }
        if let money = row.money { parts.append("денег \(money)") }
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
