import XCTest
@testable import SonaSpeechCore

final class HeldSoundMeterTests: XCTestCase {
    /// One 60 Hz frame whose energy sits around `hertz`.
    private func frame(_ index: Int, hertz: Double, level: Double = 0.06, available: Bool = true) -> PracticeAcousticFrame {
        let spectrum = (0..<512).map { bin -> Float in
            Float(-30 - 18 * abs(log2(max(1, Double(bin)) * 46.875 / hertz)))
        }
        return .init(timestampMilliseconds: Double(index) * 1000 / 60, sampleRate: 48_000,
                     samples: (0..<1024).map { $0.isMultiple(of: 2) ? 0.05 : -0.05 },
                     spectrumDecibels: spectrum, energyRMS: level, isAvailable: available)
    }

    func testAHeldSoundCountsOnceItHasBeenSteady() {
        var meter = HeldSoundMeter()
        let heard = (0..<60).first { meter.ingest(frame($0, hertz: 500), threshold: 0.035) }
        XCTAssertNotNil(heard)
        XCTAssertGreaterThanOrEqual(Double(heard!) * 1000 / 60, HeldSoundMeter.requiredMilliseconds)
        XCTAssertLessThan(Double(heard!) * 1000 / 60, 500)
    }
    func testAVoiceMayFadeWhileItIsHeld() {
        var meter = HeldSoundMeter()
        XCTAssertTrue((0..<40).contains { meter.ingest(frame($0, hertz: 500, level: 0.2 - Double($0) * 0.003), threshold: 0.035) })
    }
    func testAWordThatKeepsMovingNeverCounts() {
        var meter = HeldSoundMeter()
        for i in 0..<60 {
            let hertz = 400 * pow(2, 2.2 * abs(sin(Double(i) / 9)))
            XCTAssertFalse(meter.ingest(frame(i, hertz: hertz), threshold: 0.035))
        }
    }
    func testQuietAMissingFrameOrAGapStartsOver() {
        for stop in ["quiet", "missing", "gap"] {
            var meter = HeldSoundMeter()
            for i in 0..<20 { XCTAssertFalse(meter.ingest(frame(i, hertz: 500), threshold: 0.035)) }
            if stop == "quiet" { XCTAssertFalse(meter.ingest(frame(20, hertz: 500, level: 0.01), threshold: 0.035)) }
            if stop == "missing" { XCTAssertFalse(meter.ingest(frame(20, hertz: 500, available: false), threshold: 0.035)) }
            let again = stop == "gap" ? 40 : 21
            for i in again..<(again + 20) { XCTAssertFalse(meter.ingest(frame(i, hertz: 500), threshold: 0.035), stop) }
        }
    }
    func testShortSoundsAreNotOnTheHeldList() {
        for sound in ["K", "G", "P", "B", "T", "D", "CH", "J"] { XCTAssertFalse(HeldSoundMeter.sounds.contains(sound)) }
    }
    func testAVoiceThatChargesAGameIsLoudEnoughToSlowIt() {
        XCTAssertEqual(ArcadeCheckpointDetector.bar(roomFloor: 0, timing: .livePower), 0.035)
        XCTAssertEqual(ArcadeCheckpointDetector.bar(roomFloor: 0.02, timing: .livePower), 0.06, accuracy: 1e-9)
        XCTAssertEqual(ArcadeCheckpointDetector.bar(roomFloor: 0, timing: .checkpoint), 0.05)
        XCTAssertEqual(ArcadeCheckpointDetector.bar(roomFloor: 0.02, timing: .checkpoint), 0.07, accuracy: 1e-9)
    }
}
