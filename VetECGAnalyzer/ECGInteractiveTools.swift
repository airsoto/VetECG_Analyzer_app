import SwiftUI
import UIKit

enum ECGImageLeadMode: String, CaseIterable, Identifiable {
    case one = "Single lead"
    case three = "I · II · III"
    case six = "I · II · III · aVR · aVL · aVF"
    var id: String { rawValue }
    var leads: [ECGLead] {
        switch self {
        case .one: return [.II]
        case .three: return [.I, .II, .III]
        case .six: return [.I, .II, .III, .aVR, .aVL, .aVF]
        }
    }
}

enum ECGImageLayout: String, CaseIterable, Identifiable {
    case rows = "Stacked rows"
    case columns = "Side-by-side columns"
    var id: String { rawValue }
}

// This is an explicit, user-selectable geometric ASSUMPTION, not lead recognition.
// Crops are equal-sized; user must check their ECG matches the selected arrangement.
enum ECGLeadCrop {
    static func image(_ image: UIImage, index: Int, count: Int, layout: ECGImageLayout) -> UIImage? {
        guard let cg = image.cgImage, count > 0 else { return nil }
        let rect: CGRect
        if layout == .rows {
            let from = cg.height * index / count
            let to = cg.height * (index + 1) / count
            rect = CGRect(x: 0, y: CGFloat(from), width: CGFloat(cg.width), height: CGFloat(to - from))
        } else {
            let from = cg.width * index / count
            let to = cg.width * (index + 1) / count
            rect = CGRect(x: CGFloat(from), y: 0, width: CGFloat(to - from), height: CGFloat(cg.height))
        }
        guard let cropped = cg.cropping(to: rect), cropped.width > 10, cropped.height > 10 else { return nil }
        return UIImage(cgImage: cropped)
    }
}

/// Manual 5 mm reference. The image is magnified for precision, but calibration
/// is converted back to ORIGINAL image pixels, not screen pixels.
struct ECGFiveMillimeterCalibrationView: View {
    @Environment(\.dismiss) private var dismiss
    let image: UIImage
    @Binding var calibration: ECGCalibration
    @State private var horizontal = true
    @State private var zoom: Double = 2
    @State private var first: CGFloat = 0.36
    @State private var second: CGFloat = 0.55
    @State private var nextIsFirst = true

    private var originalWidth: CGFloat { CGFloat(image.cgImage?.width ?? 1) }
    private var originalHeight: CGFloat { CGFloat(image.cgImage?.height ?? 1) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                Picker("Measure", selection: $horizontal) {
                    Text("Horizontal 5 mm").tag(true)
                    Text("Vertical 5 mm").tag(false)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                Text("Enlarge the ECG. Tap twice to place the two cursors 5 mm apart, or drag either cursor.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .padding(.horizontal)
                HStack {
                    Text("Magnification")
                    Slider(value: $zoom, in: 1...4, step: 0.5)
                    Text(String(format: "%.1f×", zoom)).monospacedDigit()
                }.padding(.horizontal)
                GeometryReader { viewport in
                    let width = max(viewport.size.width, originalWidth * CGFloat(zoom) * 0.6)
                    let height = width * originalHeight / originalWidth
                    ScrollView([.horizontal, .vertical]) {
                        ZStack(alignment: .topLeading) {
                            Image(uiImage: image)
                                .resizable()
                                .interpolation(.none)
                                .frame(width: width, height: height)
                            if horizontal {
                                Rectangle().fill(.red.opacity(0.85)).frame(width: 2, height: height)
                                    .offset(x: first * width)
                                Rectangle().fill(.cyan.opacity(0.95)).frame(width: 2, height: height)
                                    .offset(x: second * width)
                                handle(at: first * width, height: height, width: width, isFirst: true)
                                handle(at: second * width, height: height, width: width, isFirst: false)
                            } else {
                                Rectangle().fill(.red.opacity(0.85)).frame(width: width, height: 2)
                                    .offset(y: first * height)
                                Rectangle().fill(.cyan.opacity(0.95)).frame(width: width, height: 2)
                                    .offset(y: second * height)
                                verticalHandle(at: first * height, width: width, height: height, isFirst: true)
                                verticalHandle(at: second * height, width: width, height: height, isFirst: false)
                            }
                        }
                        .frame(width: width, height: height)
                        .coordinateSpace(name: "ecgCalibrationImage")
                        .contentShape(Rectangle())
                        .onTapGesture { location in
                            let value = horizontal ? location.x / width : location.y / height
                            if nextIsFirst { first = clamped(value) } else { second = clamped(value) }
                            nextIsFirst.toggle()
                        }
                    }
                    .background(Color.black.opacity(0.05))
                }
                let distance = Double(abs(second - first)) * Double(horizontal ? originalWidth : originalHeight)
                Text(String(format: "5 mm = %.1f original image pixels", distance))
                    .monospacedDigit()
                Button("Save this 5 mm calibration") {
                    guard distance >= 2 else { return }
                    if horizontal { calibration.horizontalPixelsPer5mm = distance }
                    else { calibration.verticalPixelsPer5mm = distance }
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(distance < 2)
                .padding(.bottom)
            }
            .navigationTitle("Manual 5 mm calibration")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }

    private func clamped(_ value: CGFloat) -> CGFloat { min(1, max(0, value)) }

    private func handle(at x: CGFloat, height: CGFloat, width: CGFloat, isFirst: Bool) -> some View {
        Circle().fill(isFirst ? Color.red : Color.cyan)
            .frame(width: 28, height: 28)
            .position(x: x, y: 25)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("ecgCalibrationImage")).onChanged { gesture in
                let value = clamped(gesture.location.x / width)
                if isFirst { first = value } else { second = value }
            })
    }

    private func verticalHandle(at y: CGFloat, width: CGFloat, height: CGFloat, isFirst: Bool) -> some View {
        Circle().fill(isFirst ? Color.red : Color.cyan)
            .frame(width: 28, height: 28)
            .position(x: 25, y: y)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("ecgCalibrationImage")).onChanged { gesture in
                let value = clamped(gesture.location.y / height)
                if isFirst { first = value } else { second = value }
            })
    }
}

/// Initial boundaries are unvalidated estimates around candidate QRS peaks.
/// The ECG waveform itself is plotted from actual extracted samples.
struct ECGBeatGuides: Identifiable {
    let id: Int
    let rTime: Double
    var pStart: Double
    var pEnd: Double
    var qrsStart: Double
    var qrsEnd: Double
    var tStart: Double
    var tEnd: Double
}

enum ECGCandidateDetector {
    static func guides(for trace: ECGTrace) -> [ECGBeatGuides] {
        let points = trace.samples
        guard points.count > 6 else { return [] }
        let values = points.map(\.voltageMV)
        let sorted = values.sorted()
        let median = sorted[sorted.count / 2]
        let absDev = values.map { abs($0 - median) }.sorted()
        let threshold = max(0.15, absDev[absDev.count / 2] * 4)
        var peaks: [Double] = []
        for i in 2..<(points.count - 2) {
            let amplitude = abs(values[i] - median)
            let isPeak = amplitude > threshold &&
                amplitude >= abs(values[i - 1] - median) &&
                amplitude > abs(values[i + 1] - median)
            let t = points[i].timeMs
            if isPeak && (peaks.last == nil || t - peaks.last! > 180) {
                peaks.append(t)
            }
        }
        return peaks.enumerated().map { index, r in
            ECGBeatGuides(
                id: index, rTime: r,
                pStart: max(0, r - 190), pEnd: max(0, r - 110),
                qrsStart: max(0, r - 45), qrsEnd: r + 55,
                tStart: r + 90, tEnd: r + 240
            )
        }
    }
}

struct ECGTraceReviewView: View {
    let trace: ECGTrace
    @State private var guides: [ECGBeatGuides] = []
    @State private var selectedBeat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Extracted ECG — \(trace.lead.rawValue)").font(.headline)
            Text("Detected waveform and provisional P, QRS and T guides. Boundaries are editable estimates, not validated automatic measurements.")
                .font(.caption).foregroundStyle(.orange)
            ECGTraceGraph(trace: trace, selected: guides.indices.contains(selectedBeat) ? guides[selectedBeat] : nil)
                .frame(height: 225)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            Text("Valid waveform points: \(trace.samples.count) · Candidate QRS peaks: \(guides.count)")
                .font(.caption)
            if let hr = trace.summary.meanHeartRateBPM {
                Text(String(format: "Estimated heart rate: %.0f bpm", hr))
                    .font(.subheadline)
            }
            if !guides.isEmpty {
                Picker("Beat", selection: $selectedBeat) {
                    ForEach(guides.indices, id: \.self) { i in
                        Text("Beat \(i + 1)").tag(i)
                    }
                }
                .pickerStyle(.menu)
                let end = max(100, trace.samples.last?.timeMs ?? 100)
                boundary("P onset", keyPath: \.pStart, maximum: end)
                boundary("P end", keyPath: \.pEnd, maximum: end)
                boundary("QRS onset", keyPath: \.qrsStart, maximum: end)
                boundary("QRS end", keyPath: \.qrsEnd, maximum: end)
                boundary("T onset", keyPath: \.tStart, maximum: end)
                boundary("T end", keyPath: \.tEnd, maximum: end)
            } else {
                Text("No reliable candidate QRS peaks. Try another trace color or region.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .onAppear { if guides.isEmpty { guides = ECGCandidateDetector.guides(for: trace) } }
    }

    private func boundary(_ name: String, keyPath: WritableKeyPath<ECGBeatGuides, Double>, maximum: Double) -> some View {
        HStack {
            Text(name).font(.caption).frame(width: 90, alignment: .leading)
            Slider(value: Binding(
                get: { guides.indices.contains(selectedBeat) ? guides[selectedBeat][keyPath: keyPath] : 0 },
                set: { if guides.indices.contains(selectedBeat) { guides[selectedBeat][keyPath: keyPath] = $0 } }
            ), in: 0...maximum)
            Text(String(format: "%.0f ms", guides.indices.contains(selectedBeat) ? guides[selectedBeat][keyPath: keyPath] : 0))
                .font(.caption).monospacedDigit().frame(width: 75, alignment: .trailing)
        }
    }
}

struct ECGTraceGraph: View {
    let trace: ECGTrace
    let selected: ECGBeatGuides?

    var body: some View {
        GeometryReader { geo in
            Canvas { context, size in
                let points = trace.samples
                guard let first = points.first, let last = points.last, last.timeMs > first.timeMs else { return }
                let values = points.map(\.voltageMV)
                let bottom = (values.min() ?? -1) - 0.1
                let top = (values.max() ?? 1) + 0.1
                let scaleY = max(0.01, top - bottom)
                func x(_ t: Double) -> CGFloat {
                    CGFloat((t - first.timeMs) / (last.timeMs - first.timeMs)) * size.width
                }
                if let selected {
                    for (begin, end, color) in [
                        (selected.pStart, selected.pEnd, Color.green),
                        (selected.qrsStart, selected.qrsEnd, Color.red),
                        (selected.tStart, selected.tEnd, Color.blue)
                    ] {
                        let left = x(min(begin, end))
                        let right = x(max(begin, end))
                        context.fill(Path(CGRect(x: left, y: 0, width: max(0, right - left), height: size.height)), with: .color(color.opacity(0.16)))
                        var bounds = Path()
                        bounds.move(to: CGPoint(x: left, y: 0))
                        bounds.addLine(to: CGPoint(x: left, y: size.height))
                        bounds.move(to: CGPoint(x: right, y: 0))
                        bounds.addLine(to: CGPoint(x: right, y: size.height))
                        context.stroke(bounds, with: .color(color), lineWidth: 1)
                    }
                }
                var path = Path()
                for (i, point) in points.enumerated() {
                    let p = CGPoint(x: x(point.timeMs), y: size.height * (1 - CGFloat((point.voltageMV - bottom) / scaleY)))
                    if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                context.stroke(path, with: .color(.primary), lineWidth: 1.5)
            }
        }
        .padding(8)
    }
}
