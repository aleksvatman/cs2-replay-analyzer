import Foundation

/// Какую команду показывать на радаре и в панелях (этап N7).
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

    /// Точка игрока (и подпись, направление взгляда) на радаре.
    func showsPlayer(team playerTeam: Team?) -> Bool {
        playerTeam != nil && team.includes(playerTeam)
    }

    /// Граната: слой включён и бросил её игрок показываемой команды.
    func showsGrenade(throwerTeam: Team?) -> Bool {
        grenades && team.includes(throwerTeam)
    }

    /// Линия убийства: слой включён, и виден хотя бы один из двоих (иначе при фильтре по команде
    /// пропали бы именно убийства между командами).
    func showsKill(killerTeam: Team?, victimTeam: Team?) -> Bool {
        guard kills else { return false }
        return team == .all || team.includes(killerTeam) || team.includes(victimTeam)
    }

    func showsBomb() -> Bool { bomb }

    func showsLabels() -> Bool { labels }

    /// Панель этой команды: панели включены и команда проходит фильтр.
    func showsPanel(for panelTeam: Team) -> Bool {
        panels && team.includes(panelTeam)
    }
}
