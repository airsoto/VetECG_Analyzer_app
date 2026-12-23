import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import CoreMotion
import AVFoundation
import UIKit


/// Language preference is stored on the device and defaults to English.
enum AppLanguage {
    static func text(_ english: String, _ language: String) -> String {
        guard language == "es" else { return english }
        return translations[english] ?? english
    }
    private static let translations: [String: String] = [
    "Place the ECG on a horizontal surface": "Sitúa el ECG sobre una superficie horizontal",
    "Level": "Nivelado",
    "Adjust tilt": "Ajusta la inclinación",
    "Level unavailable": "Nivel no disponible",
    "Take ECG photo": "Fotografiar ECG",
    "Camera": "Cámara",
    "OK": "Aceptar",
    "Import ECG": "Importar ECG",
    "Guided camera": "Cámara guiada",
    "Photos": "Fotos",
    "Choose from Files": "Elegir desde Archivos",
    "The level helps with paper on a horizontal surface; perspective correction is still needed.": "La cámara incluye nivel para ECG sobre superficie horizontal. La inclinación no sustituye la corrección de perspectiva.",
    "Image and trace color": "Imagen y selección de color",
    "Tap the ECG trace to select its color.": "Toca sobre la línea del ECG para seleccionar su color.",
    "Selected color": "Color elegido",
    "Tolerance": "Tolerancia",
    "Experimental calibration": "Calibración experimental",
    "Lead": "Derivación",
    "Speed": "Velocidad",
    "Gain": "Sensibilidad",
    "Pending: magnifier with two cursors and perspective correction.": "Pendiente: lupa con dos cursores y corrección de perspectiva.",
    "Digitize": "Digitalizar",
    "Processing…": "Procesando…",
    "Extract signal (experimental)": "Extraer señal (experimental)",
    "Share JSON": "Compartir JSON",
    "Digitized ECG": "ECG digitalizado",
    "These estimates are NOT validated clinical measurements.": "Estas estimaciones NO son medidas clínicas validadas.",
    "Select an ECG to begin.": "Selecciona un ECG para comenzar.",
    "Processing image…": "Procesando imagen…",
    "No continuous trace found. Try another color or tolerance.": "No se identificó un trazado continuo. Cambia el color o la tolerancia.",
    "Extraction complete; review the results.": "Extracción realizada; revisa los resultados.",
    "Camera permission denied.": "Permiso de cámara denegado.",
    "Enable camera access in Settings.": "Activa el permiso de cámara en Ajustes.",
    "Unable to start camera.": "No se puede iniciar la cámara.",
    "pixels": "píxeles",
    "Valid samples": "Muestras válidas",
    "Candidate peaks": "Picos candidatos",
    "Approximate HR: %.0f bpm": "FC aproximada: %.0f lpm",
    "5 mm horizontal": "5 mm horizontales",
    "5 mm vertical": "5 mm verticales"
]
}

@main
struct VetECGAnalyzerApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

@MainActor
final class LevelMonitor: ObservableObject {
    @Published var tiltDegrees = 90.0
    @Published var supported = true
    private let motion = CMMotionManager()

    func start() {
        guard motion.isDeviceMotionAvailable else { supported = false; return }
        motion.deviceMotionUpdateInterval = 0.1
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let g = data?.gravity else { return }
            // Portrait display facing upward on a horizontal paper:
            // gravity is almost parallel to the camera's optical axis.
            let z = min(1.0, max(0, abs(g.z)))
            self?.tiltDegrees = acos(z) * 180 / .pi
        }
    }

    func stop() { motion.stopDeviceMotionUpdates() }
}

final class CameraController: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    private func tr(_ key: String) -> String {
        AppLanguage.text(key, UserDefaults.standard.string(forKey: "preferredLanguage") ?? "en")
    }
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    @Published var capturedImage: UIImage?
    @Published var errorMessage: String?

    func configure() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: startSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] allowed in
                DispatchQueue.main.async {
                    if allowed { self?.startSession() }
                    else { self?.errorMessage = self?.tr("Camera permission denied.") }
                }
            }
        default: errorMessage = tr("Enable camera access in Settings.")
        }
    }

    private func startSession() {
        guard session.inputs.isEmpty else {
            DispatchQueue.global(qos: .userInitiated).async { self.session.startRunning() }
            return
        }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input), session.canAddOutput(output) else {
            errorMessage = tr("Unable to start camera.")
            return
        }
        session.beginConfiguration()
        session.sessionPreset = .photo
        session.addInput(input)
        session.addOutput(output)
        session.commitConfiguration()
        DispatchQueue.global(qos: .userInitiated).async { self.session.startRunning() }
    }

    func capture() {
        guard session.isRunning else { return }
        output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
    }

    func stop() {
        DispatchQueue.global(qos: .userInitiated).async { self.session.stopRunning() }
    }

    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let bytes = photo.fileDataRepresentation(), let image = UIImage(data: bytes) else { return }
        DispatchQueue.main.async { self.capturedImage = image }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspectFill
        return v
    }
    func updateUIView(_ uiView: PreviewView, context: Context) {}
}

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

struct GuidedCameraView: View {
    @AppStorage("preferredLanguage") private var preferredLanguage = "en"
    private func tr(_ key: String) -> String { AppLanguage.text(key, preferredLanguage) }
    @Environment(\.dismiss) private var dismiss
    @StateObject private var camera = CameraController()
    @StateObject private var level = LevelMonitor()
    var onImage: (UIImage) -> Void
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreview(session: camera.session).ignoresSafeArea()
            VStack {
                Text(tr("Place the ECG on a horizontal surface"))
                    .font(.subheadline).padding(10)
                    .background(.black.opacity(0.7), in: Capsule())
                Spacer()
                ZStack {
                    Circle().stroke(level.tiltDegrees < 2 ? .green : .yellow, lineWidth: 3)
                        .frame(width: 92, height: 92)
                    Circle().fill(level.tiltDegrees < 2 ? .green : .yellow)
                        .frame(width: 12, height: 12)
                        .offset(x: CGFloat(min(28, level.tiltDegrees * 3)), y: 0)
                    Text(String(format: "%.1f°", level.tiltDegrees)).offset(y: 62)
                }.frame(height: 130)
                Text(level.supported ? (level.tiltDegrees < 2 ? tr("Level") : tr("Adjust tilt")) : tr("Level unavailable"))
                    .padding(8)
                Button(action: camera.capture) {
                    Circle().fill(.white).frame(width: 72, height: 72)
                        .overlay(Circle().stroke(.black, lineWidth: 3).padding(5))
                }
                .accessibilityLabel(tr("Take ECG photo"))
                .padding(.bottom, 30)
            }
            .foregroundStyle(.white)
        }
        .onAppear { camera.configure(); level.start() }
        .onDisappear { camera.stop(); level.stop() }
        .onChange(of: camera.capturedImage) { _, image in
            if let image { onImage(image); dismiss() }
        }
        .alert(tr("Camera"), isPresented: Binding(
            get: { camera.errorMessage != nil },
            set: { if !$0 { camera.errorMessage = nil } }
        )) {
            Button(tr("OK"), role: .cancel) {}
        } message: { Text(camera.errorMessage ?? "") }
    }
}

struct ContentView: View {
    @AppStorage("preferredLanguage") private var preferredLanguage = "en"
    private func tr(_ key: String) -> String { AppLanguage.text(key, preferredLanguage) }
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showingCamera = false
    @State private var showingFiles = false
    @State private var image: UIImage?
    @State private var selectedColor: (UInt8, UInt8, UInt8) = (25,25,25)
    @State private var tolerance = 45.0
    @State private var calibration = ECGCalibration()
    @State private var lead = ECGLead.II
    @State private var trace: ECGTrace?
    @State private var status = "Select an ECG to begin."
    @State private var working = false

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Import ECG")) {
                    HStack {
                        Button {
                            showingCamera = true
                        } label: { Label(tr("Guided camera"), systemImage: "camera.viewfinder") }
                        Spacer()
                        PhotosPicker(selection: $selectedPhoto, matching: .images) {
                            Label(tr("Photos"), systemImage: "photo")
                        }
                    }
                    Button { showingFiles = true } label: {
                        Label(tr("Choose from Files"), systemImage: "folder")
                    }
                    Text(tr("The level helps with paper on a horizontal surface; perspective correction is still needed."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let image {
                    Section(tr("Image and trace color")) {
                        GeometryReader { geo in
                            Image(uiImage: image)
                                .resizable().scaledToFit()
                                .frame(width: geo.size.width, height: 230)
                                .contentShape(Rectangle())
                                .onTapGesture { location in
                                    pickColor(in: image, at: location, viewSize: geo.size)
                                }
                        }
                        .frame(height: 230)
                        Text(tr("Tap the ECG trace to select its color."))
                            .font(.caption)
                        HStack {
                            Text(tr("Selected color"))
                            Circle().fill(Color(red: Double(selectedColor.0)/255, green: Double(selectedColor.1)/255, blue: Double(selectedColor.2)/255)).frame(width: 24, height: 24)
                        }
                        HStack {
                            Text(tr("Tolerance"))
                            Slider(value: $tolerance, in: 5...120)
                            Text("\(Int(tolerance))").monospacedDigit()
                        }
                    }
                    Section(tr("Experimental calibration")) {
                        Picker(tr("Lead"), selection: $lead) {
                            ForEach(ECGLead.allCases) { Text($0.rawValue).tag($0) }
                        }
                        Picker(tr("Speed"), selection: $calibration.speedMmPerSecond) {
                            Text("25 mm/s").tag(25.0)
                            Text("50 mm/s").tag(50.0)
                        }
                        Picker(tr("Gain"), selection: $calibration.mmPerMillivolt) {
                            Text("5 mm/mV").tag(5.0)
                            Text("10 mm/mV").tag(10.0)
                            Text("20 mm/mV").tag(20.0)
                        }
                        VStack(alignment: .leading) {
                            Text("\(tr("5 mm horizontal")): \(Int(calibration.horizontalPixelsPer5mm)) \(tr("pixels"))")
                            Slider(value: $calibration.horizontalPixelsPer5mm, in: 20...400, step: 1)
                            Text("\(tr("5 mm vertical")): \(Int(calibration.verticalPixelsPer5mm)) \(tr("pixels"))")
                            Slider(value: $calibration.verticalPixelsPer5mm, in: 20...400, step: 1)
                        }
                        Text(tr("Pending: magnifier with two cursors and perspective correction."))
                            .font(.caption).foregroundStyle(.orange)
                    }
                    Section(tr("Digitize")) {
                        Button(working ? tr("Processing…") : tr("Extract signal (experimental)")) {
                            process(image)
                        }.disabled(working)
                        Text(tr(status)).font(.caption)
                        if let trace {
                            Text("\(tr("Valid samples")): \(trace.samples.count)")
                            Text("\(tr("Candidate peaks")): \(trace.summary.detectedPeaks)")
                            if let hr = trace.summary.meanHeartRateBPM {
                                Text(String(format: tr("Approximate HR: %.0f bpm"), hr))
                            }
                            ShareLink(item: exportJSON(trace), preview: SharePreview(tr("Digitized ECG"))) {
                                Label(tr("Share JSON"), systemImage: "square.and.arrow.up")
                            }
                            Text(tr("These estimates are NOT validated clinical measurements."))
                                .foregroundStyle(.orange).font(.caption)
                        }
                    }
                }
            }
            .navigationTitle("VetECG Analyzer")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("English") { preferredLanguage = "en" }
                        Button("Español") { preferredLanguage = "es" }
                    } label: {
                        Text(preferredLanguage == "es" ? "ES" : "EN")
                            .font(.caption.weight(.bold))
                    }
                    .accessibilityLabel("Language / Idioma")
                }
            }
            .sheet(isPresented: $showingCamera) {
                GuidedCameraView { newImage in image = newImage; trace = nil }
            }
            .onChange(of: selectedPhoto) { _, photo in
                Task {
                    if let data = try? await photo?.loadTransferable(type: Data.self),
                       let result = UIImage(data: data) {
                        image = result
                        trace = nil
                    }
                }
            }
            .fileImporter(isPresented: $showingFiles, allowedContentTypes: [.image]) { result in
                guard case .success(let url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url), let loaded = UIImage(data: data) {
                    image = loaded
                    trace = nil
                }
            }
        }
    }

    private func exportJSON(_ trace: ECGTrace) -> String {
        guard let data = try? JSONEncoder().encode(trace),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    private func process(_ image: UIImage) {
        working = true
        status = "Processing image…"
        let color = selectedColor
        let config = calibration
        let tol = tolerance
        let chosenLead = lead
        Task.detached(priority: .userInitiated) {
            let result = ECGTraceExtractor.extract(image: image, rgb: color, tolerance: tol, calibration: config, lead: chosenLead)
            await MainActor.run {
                self.trace = result
                self.status = result == nil ? "No continuous trace found. Try another color or tolerance." : "Extraction complete; review the results."
                self.working = false
            }
        }
    }

    private func pickColor(in image: UIImage, at point: CGPoint, viewSize: CGSize) {
        guard let cg = image.cgImage, viewSize.width > 0 else { return }
        let scale = min(viewSize.width / CGFloat(cg.width), 230 / CGFloat(cg.height))
        let displayedWidth = CGFloat(cg.width) * scale
        let displayedHeight = CGFloat(cg.height) * scale
        let left = (viewSize.width - displayedWidth) / 2
        let top = (230 - displayedHeight) / 2
        let x = Int((point.x - left) / scale)
        let y = Int((point.y - top) / scale)
        guard (0..<cg.width).contains(x), (0..<cg.height).contains(y) else { return }
        var rgba = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &rgba, width: 1, height: 1, bitsPerComponent: 8,
                                  bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        ctx.translateBy(x: -CGFloat(x), y: -CGFloat(y))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        selectedColor = (rgba[0], rgba[1], rgba[2])
    }
}
