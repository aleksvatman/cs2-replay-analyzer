import Foundation
import Observation

/// App settings (stage I6, `docs/ipad-doc.md` sec. 11), only the cache limit so far; without
/// online parsing (sec. 8a) there is no source choice and no server settings here.
@Observable
final class AppSettings {
    static let defaultMaxCacheBytes = 1024 * 1_048_576 // 1 GB
    /// Options for the `Picker` in `SettingsView`, in megabytes.
    static let cacheSizeOptionsMB = [256, 512, 1024, 2048, 4096]

    private static let maxCacheBytesKey = "maxCacheBytes"
    private let defaults: UserDefaults

    var maxCacheBytes: Int {
        didSet { defaults.set(maxCacheBytes, forKey: Self.maxCacheBytesKey) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.integer(forKey: Self.maxCacheBytesKey)
        maxCacheBytes = stored > 0 ? stored : Self.defaultMaxCacheBytes
    }
}
