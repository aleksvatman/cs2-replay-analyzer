import XCTest
@testable import CS2Analyzer

final class ReplayClockTests: XCTestCase {
    func testStartsAtStartTick() {
        let clock = ReplayClock(startTick: 100, endTick: 500, tickRate: 64)
        XCTAssertEqual(clock.tick, 100)
        XCTAssertEqual(clock.snapshotIndex(), 0)
        XCTAssertFalse(clock.isPlaying)
    }

    func testResetStopsPlaybackAndRewindsToTheStartOfTheRound() {
        let clock = ReplayClock(startTick: 100, endTick: 500, tickRate: 64)
        clock.togglePlay()
        clock.advance(by: 2) // 128 ticks -> 228
        XCTAssertEqual(clock.tick, 228)
        clock.speed = .double
        clock.reset()
        XCTAssertFalse(clock.isPlaying)
        XCTAssertEqual(clock.tick, 100)
        clock.advance(by: 1)
        XCTAssertEqual(clock.tick, 100, "after a reset the time does not run until \"play\" is pressed")
        XCTAssertEqual(clock.speed, .double, "the speed is a user setting, a reset does not touch it")
    }

    func testAdvanceDoesNothingWhilePaused() {
        let clock = ReplayClock(startTick: 100, endTick: 500, tickRate: 64)
        clock.advance(by: 1)
        XCTAssertEqual(clock.tick, 100)
    }

    /// One second of playback at `tickRate=64` and speed 1x is 64 ticks.
    func testAdvanceMovesByTickRateAtNormalSpeed() {
        let clock = ReplayClock(startTick: 100, endTick: 1000, tickRate: 64)
        clock.isPlaying = true
        clock.advance(by: 1)
        XCTAssertEqual(clock.tick, 164)
    }

    func testAdvanceScalesWithSpeed() {
        let clock = ReplayClock(startTick: 0, endTick: 1000, tickRate: 64)
        clock.isPlaying = true
        clock.speed = .double
        clock.advance(by: 1)
        XCTAssertEqual(clock.tick, 128)
    }

    func testAdvanceStopsAtEndTick() {
        let clock = ReplayClock(startTick: 0, endTick: 100, tickRate: 64)
        clock.isPlaying = true
        clock.advance(by: 10)
        XCTAssertEqual(clock.tick, 100)
        XCTAssertFalse(clock.isPlaying)
    }

    func testSnapshotIndexMatchesStepOfFour() {
        let clock = ReplayClock(startTick: 1000, endTick: 2000, tickRate: 64)
        clock.seek(toTick: 1017)
        // (1017 - 1000) / 4 = 4 (integer division).
        XCTAssertEqual(clock.snapshotIndex(), 4)
    }

    func testSeekClampsToRoundBounds() {
        let clock = ReplayClock(startTick: 100, endTick: 500, tickRate: 64)
        clock.seek(toTick: 50)
        XCTAssertEqual(clock.tick, 100)
        clock.seek(toTick: 9999)
        XCTAssertEqual(clock.tick, 500)
    }

    func testTogglePlayRestartsFromBeginningAtEnd() {
        let clock = ReplayClock(startTick: 0, endTick: 100, tickRate: 64)
        clock.seek(toTick: 100)
        clock.togglePlay()
        XCTAssertEqual(clock.tick, 0)
        XCTAssertTrue(clock.isPlaying)
    }

    /// At 1x one game tick must equal exactly 1/`tickRate` of real time,
    /// that is, the round is played in real time. `advance(by:)` is called often
    /// with small steps (like a 30 Hz timer) to check the accumulated rounding error
    /// over a whole round and not one big step.
    func testRealTimePlaybackMatchesRoundDurationAtNormalSpeed() {
        let tickRate = 64
        let roundTicks = 8904
        let clock = ReplayClock(startTick: 0, endTick: roundTicks, tickRate: tickRate)
        clock.isPlaying = true

        let frameSeconds = 1.0 / 30.0
        let expectedSeconds = Double(roundTicks) / Double(tickRate)
        var elapsed = 0.0
        while clock.isPlaying {
            clock.advance(by: frameSeconds)
            elapsed += frameSeconds
        }

        XCTAssertEqual(clock.tick, roundTicks)
        XCTAssertEqual(elapsed, expectedSeconds, accuracy: frameSeconds)
    }
}
