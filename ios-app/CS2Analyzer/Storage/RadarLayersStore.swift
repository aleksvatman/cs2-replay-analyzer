import Foundation

/// Stores `RadarLayers` in `UserDefaults` (stage N7): the layer state is shared by all the rounds and
/// survives a restart. A corrupted value does not crash, it gives the default settings.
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
