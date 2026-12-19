import Foundation

/// Radar calibration of one map (stage I3, `docs/ipad-doc.md` sec. 6). The numbers are `pos_x`,
/// `pos_y`, `scale` from the game's `resource/overviews/<map>.txt` (HLTV overview format),
/// see `Resources/Maps/README.md` for where they come from and how to add a radar image.
struct RadarCalibration: Codable, Equatable {
    var map: String
    /// File name of the radar image (the image itself is not in the repository, see the README next to it).
    var image: String
    var posX: Double
    var posY: Double
    var scale: Double
    /// Side of the square radar in pixels (usually 1024 for CS2/CS:GO maps).
    var imageSize: Double = 1024
    /// Maps with several levels (Nuke, Vertigo) are not in the first version; the list is empty
    /// for ordinary maps. The field exists from the start so as not to break the calibration format later.
    var levels: [RadarLevel] = []
}

struct RadarLevel: Codable, Equatable {
    var name: String
    var image: String
    /// Height threshold (`z`, tenths of a game unit): the upper level is above it.
    var zThreshold: Int
}

/// Loads the calibration from the app bundle (`Resources/Maps/<map>.json`).
enum RadarCalibrationStore {
    private static var cache: [String: RadarCalibration?] = [:]

    /// `nil` if the map has no calibration: the app must show a warning
    /// and not treat it as an error (not every map has a calibration in the first version).
    static func calibration(for map: String, bundle: Bundle = .main) -> RadarCalibration? {
        if let cached = cache[map] {
            return cached
        }
        let result = load(map: map, bundle: bundle)
        cache[map] = result
        return result
    }

    private static func load(map: String, bundle: Bundle) -> RadarCalibration? {
        guard let url = bundle.url(forResource: map, withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? JSONDecoder().decode(RadarCalibration.self, from: data)
    }
}
