import XCTest
@testable import VetECGAnalyzer

final class ECGCalibrationTests: XCTestCase {
    func testDefaultSpeedAndGain() {
        let c = ECGCalibration()
        XCTAssertEqual(c.millisecondsPerPixel, 1, accuracy: 0.00001)
        XCTAssertEqual(c.millivoltsPerPixel, 0.005, accuracy: 0.00001)
        XCTAssertEqual(c.ms(forHorizontalPixels: 100), 100, accuracy: 0.00001)
        XCTAssertEqual(c.mV(forVerticalPixels: 100), 0.5, accuracy: 0.00001)
    }

    func testTwentyFiveMillimetersPerSecond() {
        var c = ECGCalibration()
        c.speedMmPerSecond = 25
        XCTAssertEqual(c.ms(forHorizontalPixels: 100), 200, accuracy: 0.00001)
    }

    func testGainSelections() {
        var c = ECGCalibration()
        c.mmPerMillivolt = 5
        XCTAssertEqual(c.mV(forVerticalPixels: 100), 1.0, accuracy: 0.00001)
        c.mmPerMillivolt = 20
        XCTAssertEqual(c.mV(forVerticalPixels: 100), 0.25, accuracy: 0.00001)
    }

    func testRRAndRateComputation() {
        let points = stride(from: 0, through: 1800, by: 10).map { t -> ECGPoint in
            let peak = [200, 700, 1200, 1700].contains(t)
            return ECGPoint(id: t / 10, timeMs: Double(t),
                            voltageMV: peak ? 1.5 : 0,
                            confidence: 1)
        }
        let summary = ECGTraceExtractor.summarize(points)
        XCTAssertEqual(summary.detectedPeaks, 4)
        XCTAssertEqual(summary.meanRRMs ?? 0, 500, accuracy: 0.01)
        XCTAssertEqual(summary.meanHeartRateBPM ?? 0, 120, accuracy: 0.01)
    }
}
