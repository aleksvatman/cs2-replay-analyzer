import Foundation

/// Player selection on the radar screen (stage N8): touching a card selects the player, the others
/// are dimmed; several can be selected; touching a selected one again deselects only that one.
/// While at least one player is selected, "Clear selection" is visible and deselects everybody.
/// A pure value without a screen: the rules are checked by unit tests. It lives within one replay
/// screen, so the selection is empty when another round is opened.
struct PlayerSelection: Equatable {
    private(set) var selected: Set<Int> = []

    /// Whether any player is selected (if so, the others are dimmed and the clear button is visible).
    var isActive: Bool { !selected.isEmpty }

    func isSelected(_ playerIndex: Int) -> Bool { selected.contains(playerIndex) }

    /// Select a dimmed player, deselect a selected one.
    mutating func toggle(_ playerIndex: Int) {
        if !selected.insert(playerIndex).inserted { selected.remove(playerIndex) }
    }

    /// Deselect everybody.
    mutating func clear() { selected.removeAll() }

    /// Opacity of a player (dots on the radar, cards): 1 without a selection and for the selected ones,
    /// otherwise the same dimming as for a team outside the layer filter.
    func opacity(forPlayer playerIndex: Int) -> Double {
        !isActive || isSelected(playerIndex) ? 1 : RadarLayers.dimmedOpacity
    }
}
