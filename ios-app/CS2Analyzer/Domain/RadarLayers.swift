import Foundation

/// Какую команду выделять на радаре и в панелях (этап N7): остальные приглушаются, но не прячутся.
enum TeamFilter: String, Codable, CaseIterable, Identifiable {
    case all
    case t
    case ct

    var id: String { rawValue }

    /// `nil` (сторона игрока в раунде неизвестна) проходит только фильтр «все».
    func includes(_ team: Team?) -> Bool {
        switch self {
        case .all: return true
        case .t: return team == .t
        case .ct: return team == .ct
        }
    }
}

/// Слои радара и фильтр команды (этап N7). Чистое значение: что именно показывать при данных
/// переключателях решают методы `shows…`, а не `ReplayView` — так правила проверяются без экрана.
/// Хранится в `UserDefaults` через `RadarLayersStore`.
struct RadarLayers: Codable, Equatable {
    var grenades = true
    var bomb = true
    /// Линии убийца-жертва на радаре (лента убийств остаётся всегда).
    var kills = true
    /// Подписи игроков (номер и ник) у точек на радаре.
    var labels = true
    /// Панели команд с здоровьем и инвентарём.
    var panels = true
    var team: TeamFilter = .all

    static let `default` = RadarLayers()

    init() {}

    /// Недостающие ключи берутся по умолчанию: слой, добавленный в новой версии приложения, не
    /// сбрасывает остальные сохранённые настройки. Значение неверного типа — ошибка декодирования
    /// (`RadarLayersStore` тогда возвращает настройки по умолчанию целиком).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        grenades = try c.decodeIfPresent(Bool.self, forKey: .grenades) ?? true
        bomb = try c.decodeIfPresent(Bool.self, forKey: .bomb) ?? true
        kills = try c.decodeIfPresent(Bool.self, forKey: .kills) ?? true
        labels = try c.decodeIfPresent(Bool.self, forKey: .labels) ?? true
        panels = try c.decodeIfPresent(Bool.self, forKey: .panels) ?? true
        team = try c.decodeIfPresent(TeamFilter.self, forKey: .team) ?? .all
    }

    // MARK: - Что показывать

    /// Прозрачность команды, не выбранной в фильтре: почти незаметна, но видна (этап N7).
    static let dimmedOpacity = 0.18

    /// 1, если команда проходит фильтр, иначе `dimmedOpacity`. Фильтр ничего не прячет, а лишь
    /// приглушает: информация о другой команде остаётся на радаре и в панелях.
    func opacity(forTeam playerTeam: Team?) -> Double {
        team.includes(playerTeam) ? 1 : Self.dimmedOpacity
    }

    /// Точка игрока (и подпись, направление взгляда): `nil` — не рисовать (стороны в раунде нет),
    /// иначе прозрачность по фильтру команды.
    func playerOpacity(team playerTeam: Team?) -> Double? {
        playerTeam == nil ? nil : opacity(forTeam: playerTeam)
    }

    /// Граната: `nil` — слой выключен, иначе прозрачность по команде бросившего.
    func grenadeOpacity(throwerTeam: Team?) -> Double? {
        grenades ? opacity(forTeam: throwerTeam) : nil
    }

    /// Линия убийства: `nil` — слой выключен, иначе она ярка, если выбрана команда хотя бы одного
    /// из двоих (иначе при фильтре почти пропали бы убийства между командами).
    func killOpacity(killerTeam: Team?, victimTeam: Team?) -> Double? {
        guard kills else { return nil }
        return max(opacity(forTeam: killerTeam), opacity(forTeam: victimTeam))
    }

    func showsBomb() -> Bool { bomb }

    func showsLabels() -> Bool { labels }

    /// Панель команды: `nil` — панели выключены, иначе прозрачность по фильтру.
    func panelOpacity(for panelTeam: Team) -> Double? {
        panels ? opacity(forTeam: panelTeam) : nil
    }
}
