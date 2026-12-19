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

    /// The expected numbers are written by hand from the sources named in `Resources/Maps/README.md`.
    func testLoadsCalibrationOfEveryAddedMap() throws {
        let expected: [(map: String, posX: Double, posY: Double, scale: Double, imageSize: Double)] = [
            ("cs_italy", -2647, 2592, 4.6, 1024),
            ("cs_office", -1838, 1858, 4.1, 1024),
            ("de_anubis", -2796, 3328, 5.22, 1024),
            ("de_cache", -2000, 3250, 5.5, 1024),
            ("de_cbble", -3615, 2712, 4.724792, 1024),
            ("de_dogtown", -1741.0228, 3295.1, 4.0646486, 1024),
            ("de_dust", -2850, 4073, 6, 1024),
            ("de_dust2", -2476, 3239, 4.4, 1024),
            ("de_edin", -383.30038, 4420.2134, 4.803717, 1024),
            ("de_inferno", -2087, 3870, 4.9, 1024),
            ("de_jura", -2126.9092, 2389.8, 2.504188, 2048),
            ("de_lake", -2419.096, -7451, 5.2, 1024),
            ("de_nuke", -3453, 2887, 7, 1024),
            ("de_overpass", -4831, 1781, 5.2, 1024),
            ("de_train", -2308, 2078, 4.082077, 1024),
            ("de_vertigo", -3168, 1762, 4, 1024)
        ]
        for item in expected {
            let calibration = try XCTUnwrap(RadarCalibrationStore.calibration(for: item.map), item.map)
            XCTAssertEqual(calibration.map, item.map)
            XCTAssertEqual(calibration.image, "\(item.map).png")
            XCTAssertEqual(calibration.posX, item.posX, item.map)
            XCTAssertEqual(calibration.posY, item.posY, item.map)
            XCTAssertEqual(calibration.scale, item.scale, item.map)
            XCTAssertEqual(calibration.imageSize, item.imageSize, item.map)
        }
    }

    /// The images are not in git, so without them the test is skipped. With them: every image has
    /// a calibration, is square and has exactly the size the calibration numbers are for
    /// (a wrong size would shift every player).
    func testBundledRadarImagesMatchTheirCalibration() throws {
        let urls = (Bundle.main.urls(forResourcesWithExtension: "png", subdirectory: nil) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("de_") || $0.lastPathComponent.hasPrefix("cs_") }
        try XCTSkipIf(urls.isEmpty, "no radar images in the bundle")
        for url in urls {
            let map = url.deletingPathExtension().lastPathComponent
            let calibration = try XCTUnwrap(RadarCalibrationStore.calibration(for: map), map)
            let image = try XCTUnwrap(UIImage(contentsOfFile: url.path)?.cgImage, map)
            XCTAssertEqual(Double(image.width), calibration.imageSize, map)
            XCTAssertEqual(Double(image.height), calibration.imageSize, map)
        }
    }

    func testMissingCalibrationReturnsNil() {
        XCTAssertNil(RadarCalibrationStore.calibration(for: "de_no_such_map"))
    }
}
