import Foundation

/// Чтение состояния раунда на заданный тик (общее для радара и панелей команд, этап N7).
/// Снимки идут раз в 4 тика (`docs/format.md`), события (убийства) — на точный тик.
enum RoundSnapshot {
    static let step = 4

    /// Индекс снимка не позже `tick`, зажатый в границы массивов раунда.
    static func index(atTick tick: Int, in round: Round) -> Int {
        let last = max(round.ticks.count - 1, 0)
        let offset = max(0, tick - round.startTick)
        return min(offset / step, last)
    }

    /// Умер ли игрок к этому тику по `events.kills`. Последнее убийство раунда приходит на тик
    /// `round_end` и в `hp` не видно, поэтому одного `hp == 0` для «мёртв» мало.
    static func hasDied(playerIndex: Int, byTick tick: Int, in round: Round) -> Bool {
        round.events.kills.contains { $0.victim == playerIndex && $0.tick <= tick }
    }

    /// Здоровье на тик; `nil`, если данных игрока нет.
    static func hp(playerIndex: Int, atTick tick: Int, in round: Round) -> Int? {
        guard round.tracks.indices.contains(playerIndex) else { return nil }
        let hp = round.tracks[playerIndex].hp
        let index = index(atTick: tick, in: round)
        return hp.indices.contains(index) ? hp[index] : nil
    }

    /// Жив: здоровье больше нуля и смерти к этому тику нет в событиях. Нет данных тика — мёртв.
    static func isAlive(playerIndex: Int, atTick tick: Int, in round: Round) -> Bool {
        guard let hp = hp(playerIndex: playerIndex, atTick: tick, in: round) else { return false }
        return hp > 0 && !hasDied(playerIndex: playerIndex, byTick: tick, in: round)
    }

    /// Активное оружие на тик: последняя смена не позже снимка `snapshotIndex`.
    static func activeWeaponId(_ track: PlayerTrack, atSnapshot snapshotIndex: Int) -> Int? {
        track.weapon.last { $0.snapshotIndex <= snapshotIndex }?.weaponId
    }

    /// Инвентарь на тик: последняя запись не позже снимка `snapshotIndex`.
    static func inventory(_ track: PlayerTrack, atSnapshot snapshotIndex: Int) -> InventoryChange? {
        track.inventory.last { $0.snapshotIndex <= snapshotIndex }
    }
}
