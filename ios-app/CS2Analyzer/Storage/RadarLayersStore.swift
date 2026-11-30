import Foundation

/// Сохранение `RadarLayers` в `UserDefaults` (этап N7): состояние слоёв общее для всех раундов и
/// переживает перезапуск. Повреждённое значение не падает, а даёт настройки по умолчанию.
final class RadarLayersStore {
    static let shared = RadarLayersStore()
    static let key = "radarLayers.v1"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> RadarLayers {
        guard let data = defaults.data(forKey: Self.key),
              let layers = try? JSONDecoder().decode(RadarLayers.self, from: data) else {
            return .default
        }
        return layers
    }

    func save(_ layers: RadarLayers) {
        guard let data = try? JSONEncoder().encode(layers) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
