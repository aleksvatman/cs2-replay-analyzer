import CoreGraphics

/// Converts game coordinates to pixels of the radar image (`docs/ipad-doc.md` sec. 6):
/// `px = (x - posX) / scale`, `py = (posY - y) / scale`.
struct RadarProjection {
    let calibration: RadarCalibration

    /// `x`, `y` are coordinates from the JSON (tenths of a game unit, as in `PlayerTrack`/`Grenade`).
    /// The result is a point in pixels of the radar image (`0...calibration.imageSize` on both axes
    /// for a point inside the map; a point may fall outside, the calibration does not guarantee it).
    func point(x: Int, y: Int) -> CGPoint {
        let gameX = Double(x) / 10
        let gameY = Double(y) / 10
        let px = (gameX - calibration.posX) / calibration.scale
        let py = (calibration.posY - gameY) / calibration.scale
        return CGPoint(x: px, y: py)
    }
}
