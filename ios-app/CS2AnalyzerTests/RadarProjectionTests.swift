import XCTest
@testable import CS2Analyzer

final class RadarProjectionTests: XCTestCase {
    /// `px = (x - posX) / scale`, `py = (posY - y) / scale`; with a unit calibration
    /// (posX=0, posY=0, scale=1) the projection just turns tenths into whole numbers.
    func testIdentityCalibration() {
        let calibration = RadarCalibration(
            map: "test", image: "test.png", posX: 0, posY: 0, scale: 1, imageSize: 1024
        )
        let projection = RadarProjection(calibration: calibration)

        let point = projection.point(x: 1234, y: -500)
        XCTAssertEqual(point.x, 123.4, accuracy: 0.001)
        XCTAssertEqual(point.y, 50.0, accuracy: 0.001)
    }

    func testOffsetAndScale() {
        let calibration = RadarCalibration(
            map: "test", image: "test.png", posX: -3230, posY: 1713, scale: 5, imageSize: 1024
        )
        let projection = RadarProjection(calibration: calibration)

        // x=1000, y=2000 (tenths) -> 100, 200 in game units.
        let point = projection.point(x: 1000, y: 2000)
        XCTAssertEqual(point.x, (100 - (-3230)) / 5, accuracy: 0.001)
        XCTAssertEqual(point.y, (1713 - 200) / 5, accuracy: 0.001)
    }

    /// A point at the calibration origin (posX, posY in game units, so *10 in tenths)
    /// is projected to (0, 0), the top left corner of the radar image.
    func testCalibrationOriginMapsToZero() {
        let calibration = RadarCalibration(
            map: "test", image: "test.png", posX: -3230, posY: 1713, scale: 5, imageSize: 1024
        )
        let projection = RadarProjection(calibration: calibration)

        let point = projection.point(x: Int(calibration.posX * 10), y: Int(calibration.posY * 10))
        XCTAssertEqual(point.x, 0, accuracy: 0.001)
        XCTAssertEqual(point.y, 0, accuracy: 0.001)
    }
}

/// Calibrations of the real maps (stage I3): the values from `resource/overviews/<map>.txt`,
/// see `Resources/Maps/README.md`. The test does not need the images: they are not in the repository.
final class RadarCalibrationStoreTests: XCTestCase {
    func testLoadsBundledMirageCalibration() throws {
        let calibration = try XCTUnwrap(RadarCalibrationStore.calibration(for: "de_mirage"))
        XCTAssertEqual(calibration.posX, -3230)
        XCTAssertEqual(calibration.posY, 1713)
        XCTAssertEqual(calibration.scale, 5)
        XCTAssertEqual(calibration.levels, [])
    }

    func testLoadsBundledAncientCalibration() throws {
        let calibration = try XCTUnwrap(RadarCalibrationStore.calibration(for: "de_ancient"))
        XCTAssertEqual(calibration.posX, -2953)
        XCTAssertEqual(calibration.posY, 2164)
        XCTAssertEqual(calibration.scale, 5)
    }

    func testMissingCalibrationReturnsNil() {
        XCTAssertNil(RadarCalibrationStore.calibration(for: "de_no_such_map"))
    }
}
