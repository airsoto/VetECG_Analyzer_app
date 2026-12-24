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
    "5 mm vertical": "5 mm verticales",
    "Lead configuration": "Configuración de derivaciones",
    "ECG leads in image": "Derivaciones en la imagen",
    "Single lead": "Una derivación",
    "I · II · III": "I · II · III",
    "I · II · III · aVR · aVL · aVF": "I · II · III · aVR · aVL · aVF",
    "Arrangement": "Disposición",
    "Stacked rows": "Filas superpuestas",
    "Side-by-side columns": "Columnas contiguas",
    "Leads are cropped into equal rows or columns, in the chosen order. Check that the printed ECG matches before analysis.": "Las derivaciones se recortan en filas o columnas iguales, siguiendo el orden elegido. Comprueba que coincida con el ECG original.",
    "ECG calibration": "Calibración del ECG",
    "Place 5 mm cursors on enlarged ECG": "Colocar cursores de 5 mm en ECG ampliado",
    "Measure 5 mm both horizontally and vertically using the image cursors. Calibration is based on original image pixels.": "Mide 5 mm en horizontal y vertical con los cursores. Se utilizan los píxeles de la imagen original.",
    "ECG waveform review": "Revisión de ondas ECG",
    "Detect and review ECG waves": "Detectar y revisar ondas ECG",
    "Could not load the selected photo.": "No se pudo cargar la fotografía seleccionada.",
    "Could not load the selected image.": "No se pudo cargar la imagen seleccionada.",
    "No continuous trace found. Try another color, layout or tolerance.": "No se encontró un trazado continuo. Cambia el color, la disposición o la tolerancia.",
    "Review provisional waveform boundaries and correct them as needed.": "Revisa los límites provisionales de las ondas y corrígelos cuando sea necesario."
]
}

@main
struct VetECGAnalyzerApp: App {
    var body: some Scene {
        WindowGroup { ECGWebRootView() }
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
    @State private var showingCalibration = false
    @State private var image: UIImage?
    @State private var selectedColor: (UInt8, UInt8, UInt8) = (25, 25, 25)
    @State private var tolerance = 45.0
    @State private var calibration = ECGCalibration()
    @State private var lead = ECGLead.II
    @State private var leadMode = ECGImageLeadMode.one
    @State private var layout = ECGImageLayout.rows
    @State private var traces: [ECGTrace] = []
    @State private var status = "Select an ECG to begin."
    @State private var working = false

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Import ECG")) {
                    // Separate full-width rows prevent the camera Button from stealing
                    // taps intended for PhotosPicker inside a shared HStack.
                    Button {
                        showingCamera = true
                    } label: {
                        Label(tr("Guided camera"), systemImage: "camera.viewfinder")
                    }
                    .buttonStyle(.borderless)

                    PhotosPicker(selection: $selectedPhoto, matching: .images, photoLibrary: .shared()) {
                        Label(tr("Photos"), systemImage: "photo.on.rectangle")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)

                    Button {
                        showingFiles = true
                    } label: {
                        Label(tr("Choose from Files"), systemImage: "folder")
                    }
                    .buttonStyle(.borderless)

                    Text(tr("The level helps with paper on a horizontal surface; perspective correction is still needed."))
                        .font(.caption).foregroundStyle(.secondary)
                }

                if let image {
                    Section(tr("Image and trace color")) {
                        GeometryReader { geo in
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(width: geo.size.width, height: 230)
                                .contentShape(Rectangle())
                                .onTapGesture { location in
                                    pickColor(in: image, at: location, viewSize: geo.size)
                                    traces = []
                                }
                        }
                        .frame(height: 230)
                        Text(tr("Tap the ECG trace to select its color."))
                            .font(.caption)
                        HStack {
                            Text(tr("Selected color"))
                            Circle()
                                .fill(Color(
                                    red: Double(selectedColor.0) / 255,
                                    green: Double(selectedColor.1) / 255,
                                    blue: Double(selectedColor.2) / 255
                                ))
                                .frame(width: 26, height: 26)
                            Text("RGB \(selectedColor.0), \(selectedColor.1), \(selectedColor.2)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        HStack {
                            Text(tr("Tolerance"))
                            Slider(value: $tolerance, in: 5...120)
                            Text("\(Int(tolerance))").monospacedDigit()
                        }
                        .onChange(of: tolerance) { _, _ in traces = [] }
                    }

                    Section(tr("Lead configuration")) {
                        Picker(tr("ECG leads in image"), selection: $leadMode) {
                            ForEach(ECGImageLeadMode.allCases) { mode in
                                Text(tr(mode.rawValue)).tag(mode)
                            }
                        }
                        .onChange(of: leadMode) { _, _ in traces = [] }
                        if leadMode == .one {
                            Picker(tr("Lead"), selection: $lead) {
                                ForEach(ECGLead.allCases) { Text($0.rawValue).tag($0) }
                            }
                            .onChange(of: lead) { _, _ in traces = [] }
                        } else {
                            Picker(tr("Arrangement"), selection: $layout) {
                                ForEach(ECGImageLayout.allCases) { option in
                                    Text(tr(option.rawValue)).tag(option)
                                }
                            }
                            .onChange(of: layout) { _, _ in traces = [] }
                            Text(tr("Leads are cropped into equal rows or columns, in the chosen order. Check that the printed ECG matches before analysis."))
                                .font(.caption).foregroundStyle(.orange)
                        }
                    }

                    Section(tr("ECG calibration")) {
                        Picker(tr("Speed"), selection: $calibration.speedMmPerSecond) {
                            Text("25 mm/s").tag(25.0)
                            Text("50 mm/s").tag(50.0)
                        }
                        Picker(tr("Gain"), selection: $calibration.mmPerMillivolt) {
                            Text("5 mm/mV").tag(5.0)
                            Text("10 mm/mV").tag(10.0)
                            Text("20 mm/mV").tag(20.0)
                        }
                        Button {
                            showingCalibration = true
                        } label: {
                            Label(tr("Place 5 mm cursors on enlarged ECG"), systemImage: "ruler")
                        }
                        Text(String(format: "5 mm horizontal: %.1f px · vertical: %.1f px",
                                    calibration.horizontalPixelsPer5mm,
                                    calibration.verticalPixelsPer5mm))
                            .font(.caption).monospacedDigit()
                        Text(tr("Measure 5 mm both horizontally and vertically using the image cursors. Calibration is based on original image pixels."))
                            .font(.caption).foregroundStyle(.secondary)
                    }

                    Section(tr("ECG waveform review")) {
                        Button {
                            analyze(image)
                        } label: {
                            Label(working ? tr("Processing…") : tr("Detect and review ECG waves"),
                                  systemImage: "waveform.path.ecg")
                        }
                        .disabled(working)
                        Text(tr(status)).font(.caption).foregroundStyle(.secondary)
                        ForEach(traces.indices, id: \.self) { index in
                            ECGTraceReviewView(trace: traces[index])
                                .id(index)
                        }
                        if !traces.isEmpty {
                            Text(tr("These estimates are NOT validated clinical measurements."))
                                .font(.caption).foregroundStyle(.orange)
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
                GuidedCameraView { newImage in
                    image = newImage
                    traces = []
                    selectedPhoto = nil
                }
            }
            .sheet(isPresented: $showingCalibration) {
                if let image {
                    ECGFiveMillimeterCalibrationView(image: image, calibration: $calibration)
                }
            }
            .onChange(of: selectedPhoto) { _, photo in
                guard let photo else { return }
                Task {
                    if let data = try? await photo.loadTransferable(type: Data.self),
                       let result = UIImage(data: data) {
                        image = result
                        traces = []
                        status = "Select an ECG to begin."
                    } else {
                        status = "Could not load the selected photo."
                    }
                }
            }
            .fileImporter(isPresented: $showingFiles, allowedContentTypes: [.image]) { result in
                guard case .success(let url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url), let loaded = UIImage(data: data) {
                    image = loaded
                    traces = []
                } else {
                    status = "Could not load the selected image."
                }
            }
        }
    }

    private func analyze(_ source: UIImage) {
        working = true
        traces = []
        status = "Processing image…"
        let rgb = selectedColor
        let config = calibration
        let tol = tolerance
        let mode = leadMode
        let selectedLead = lead
        let selectedLayout = layout
        Task.detached(priority: .userInitiated) {
            let leads = mode == .one ? [selectedLead] : mode.leads
            var newTraces: [ECGTrace] = []
            for (index, currentLead) in leads.enumerated() {
                let cropped = mode == .one ? source : ECGLeadCrop.image(source, index: index, count: leads.count, layout: selectedLayout)
                if let cropped,
                   let detected = ECGTraceExtractor.extract(
                      image: cropped, rgb: rgb, tolerance: tol,
                      calibration: config, lead: currentLead
                   ) {
                    newTraces.append(detected)
                }
            }
            await MainActor.run {
                self.traces = newTraces
                self.status = newTraces.isEmpty
                    ? "No continuous trace found. Try another color, layout or tolerance."
                    : "Review provisional waveform boundaries and correct them as needed."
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
