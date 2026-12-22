import Foundation
import CoreGraphics
import UIKit

enum ECGLead: String, CaseIterable, Identifiable, Codable {
    case II = "II", I = "I", III = "III", aVR = "aVR", aVL = "aVL", aVF = "aVF"
    var id: String { rawValue }
}

struct ECGCalibration: Codable {
    var horizontalPixelsPer5mm: Double = 100
    var verticalPixelsPer5mm: Double = 100
    var speedMmPerSecond: Double = 50
    var mmPerMillivolt: Double = 10

    var millisecondsPerPixel: Double { 5000 / (speedMmPerSecond * horizontalPixelsPer5mm) }
    var millivoltsPerPixel: Double { 5 / (mmPerMillivolt * verticalPixelsPer5mm) }

    func ms(forHorizontalPixels pixels: Double) -> Double { pixels * millisecondsPerPixel }
    func mV(forVerticalPixels pixels: Double) -> Double { pixels * millivoltsPerPixel }
}

struct ECGPoint: Codable, Identifiable {
    let id: Int
    let timeMs: Double
    let voltageMV: Double
    let confidence: Double
}

struct ECGSummary: Codable {
    let detectedPeaks: Int
    let meanRRMs: Double?
    let meanHeartRateBPM: Double?
    let minRRMs: Double?
    let maxRRMs: Double?
}

struct ECGTrace: Codable {
    var lead: ECGLead
    var samples: [ECGPoint]
    var summary: ECGSummary
}

/// Basic experimental per-column extraction on a selected RGB color.
/// Does not repair gaps or diagnose arrhythmias; not clinically validated.
enum ECGTraceExtractor {
    static func extract(
        image: UIImage,
        rgb: (UInt8, UInt8, UInt8),
        tolerance: Double,
        calibration: ECGCalibration,
        lead: ECGLead = .II
    ) -> ECGTrace? {
        guard let cg = image.cgImage, cg.width > 10, cg.height > 10 else { return nil }
        let width = cg.width, height = cg.height
        guard width * height <= 30_000_000 else { return nil }

        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        guard let context = CGContext(
            data: &bytes, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))

        var previousY = height / 2
        var points: [ECGPoint] = []
        let baseline = Double(height) / 2
        let threshold = max(4, min(160, tolerance))
        for x in 0..<width {
            var bestY: Int?
            var bestScore = Double.infinity
            let low = max(0, previousY - max(24, height / 7))
            let high = min(height - 1, previousY + max(24, height / 7))
            for y in low...high {
                let idx = (y * width + x) * 4
                let dr = Double(Int(bytes[idx]) - Int(rgb.0))
                let dg = Double(Int(bytes[idx + 1]) - Int(rgb.1))
                let db = Double(Int(bytes[idx + 2]) - Int(rgb.2))
                let colorDistance = sqrt((dr*dr + dg*dg + db*db) / 3)
                guard colorDistance <= threshold else { continue }
                let score = colorDistance + Double(abs(y - previousY)) * 0.3
                if score < bestScore { bestScore = score; bestY = y }
            }
            if let y = bestY {
                previousY = y
                points.append(ECGPoint(
                    id: x, timeMs: calibration.ms(forHorizontalPixels: Double(x)),
                    voltageMV: calibration.mV(forVerticalPixels: baseline - Double(y)),
                    confidence: max(0, 1 - bestScore / (threshold + Double(height) * 0.3))
                ))
            }
        }
        guard points.count > max(10, width / 4) else { return nil }
        return ECGTrace(lead: lead, samples: points, summary: summarize(points))
    }

    /// Coarse peak finder for prototype QA only: requires manual verification.
    static func summarize(_ points: [ECGPoint]) -> ECGSummary {
        guard points.count > 6 else {
            return ECGSummary(detectedPeaks: 0, meanRRMs: nil, meanHeartRateBPM: nil, minRRMs: nil, maxRRMs: nil)
        }
        let values = points.map(\.voltageMV)
        let sorted = values.sorted()
        let median = sorted[sorted.count / 2]
        let absDev = values.map { abs($0 - median) }.sorted()
        let threshold = max(0.15, absDev[absDev.count / 2] * 4)
        var peaks: [Double] = []
        for i in 2..<(points.count - 2) {
            let value = abs(values[i] - median)
            let isPeak = value > threshold && value >= abs(values[i - 1] - median) && value > abs(values[i + 1] - median)
            let t = points[i].timeMs
            if isPeak && (peaks.last == nil || t - peaks.last! > 180) {
                peaks.append(t)
            }
        }
        let rr = zip(peaks, peaks.dropFirst()).map { $1 - $0 }.filter { $0 > 0 }
        guard !rr.isEmpty else {
            return ECGSummary(detectedPeaks: peaks.count, meanRRMs: nil, meanHeartRateBPM: nil, minRRMs: nil, maxRRMs: nil)
        }
        let mean = rr.reduce(0, +) / Double(rr.count)
        return ECGSummary(detectedPeaks: peaks.count, meanRRMs: mean, meanHeartRateBPM: 60000 / mean, minRRMs: rr.min(), maxRRMs: rr.max())
    }
}
