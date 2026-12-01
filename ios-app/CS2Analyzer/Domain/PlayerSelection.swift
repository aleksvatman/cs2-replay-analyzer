import Foundation

/// Выбор игроков на экране радара (этап N8): касание карточки выбирает игрока, остальные
/// приглушаются; можно выбрать нескольких; повторное касание выбранного снимает выбор с него.
/// Пока выбран хотя бы один игрок, виден «Отменить выделение», который снимает выбор со всех.
/// Чистое значение без экрана: правила проверяются юнит-тестами. Живёт в рамках одного экрана
/// повтора, поэтому при открытии другого раунда выбор начинается пустым.
struct PlayerSelection: Equatable {
    private(set) var selected: Set<Int> = []

    /// Есть ли хоть один выбранный игрок (пока да, невыбранные приглушены, кнопка сброса видна).
    var isActive: Bool { !selected.isEmpty }

    func isSelected(_ playerIndex: Int) -> Bool { selected.contains(playerIndex) }

    /// Выбрать приглушённого, снять выбор с выбранного.
    mutating func toggle(_ playerIndex: Int) {
        if !selected.insert(playerIndex).inserted { selected.remove(playerIndex) }
    }

    /// Снять выбор со всех.
    mutating func clear() { selected.removeAll() }

    /// Прозрачность игрока (точки на радаре, карточки): 1 без выбора и у выбранных, иначе то же
    /// приглушение, что у команды вне фильтра слоёв.
    func opacity(forPlayer playerIndex: Int) -> Double {
        !isActive || isSelected(playerIndex) ? 1 : RadarLayers.dimmedOpacity
    }
}
