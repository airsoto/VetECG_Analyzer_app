import SwiftUI
import WebKit
import PhotosUI
import UIKit

// Keep the full ECG editor in an offline, bundled web resource. Images and
// saved clinical studies remain in the application's private sandbox.
@MainActor
final class ECGWebModel: ObservableObject {
    @Published var showCamera = false
    @Published var showPhotos = false
    @Published var language = "en"
    @Published var importError: String?
    weak var webView: WKWebView?

    func importPhoto(_ original: Data) {
        guard let image = UIImage(data: original) else {
            importError = "The selected image could not be opened."
            return
        }
        // Normalize orientation and preserve ECG grid detail at a bounded pixel size.
        // Explicit renderer scale = 1 avoids accidental 3× memory use on Retina phones.
        let maxEdge: CGFloat = 5000
        let sourcePixels = CGSize(width: image.size.width * image.scale,
                                  height: image.size.height * image.scale)
        let ratio = min(1.0, maxEdge / max(sourcePixels.width, sourcePixels.height))
        let newSize = CGSize(width: max(1, sourcePixels.width * ratio),
                             height: max(1, sourcePixels.height * ratio))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        let output = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
        guard let bytes = output.jpegData(compressionQuality: 0.92) else {
            importError = "The selected image could not be processed."
            return
        }
        let url = "data:image/jpeg;base64," + bytes.base64EncodedString()
        let argument = jsQuoted(url)
        webView?.evaluateJavaScript("window.VetECGiOS && window.VetECGiOS.importImage(\(argument));") { _, error in
            if error != nil { self.importError = "Unable to import photo into ECG editor." }
        }
    }

    func send(_ object: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object),
              let argument = String(data: data, encoding: .utf8) else { return }
        webView?.evaluateJavaScript("window.VetECGiOS && window.VetECGiOS.fromNative(\(argument));", completionHandler: nil)
    }

    private func jsQuoted(_ str: String) -> String {
        let data = try? JSONSerialization.data(withJSONObject: [str], options: [.fragmentsAllowed])
        let array = data.flatMap { String(data: $0, encoding: .utf8) } ?? "[\"\"]"
        return String(array.dropFirst().dropLast())
    }

    func share(_ data: Data, filename: String) {
        let allowed = ["pdf", "png", "json"]
        let ext = (filename as NSString).pathExtension.lowercased()
        guard allowed.contains(ext) else { return }
        let leaf = filename.unicodeScalars.map { scalar -> String in
            CharacterSet.alphanumerics.contains(scalar) || scalar == "." || scalar == "_" || scalar == "-" ? String(scalar) : "_"
        }.joined()
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "_" + leaf)
        do {
            try data.write(to: dest, options: [.atomic])
            guard let windowScene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
                  let root = windowScene.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
            var presenter = root
            while let next = presenter.presentedViewController { presenter = next }
            let share = UIActivityViewController(activityItems: [dest], applicationActivities: nil)
            if let pop = share.popoverPresentationController {
                pop.sourceView = presenter.view
                pop.sourceRect = CGRect(x: presenter.view.bounds.midX, y: 80, width: 1, height: 1)
            }
            presenter.present(share, animated: true)
        } catch { importError = "Unable to prepare the exported document." }
    }
}

/// Private iPhone storage, separate metadata index for efficient History/Favorites.
@MainActor
final class ECGStudyArchive {
    private let folder: URL
    private let indexURL: URL
    private let files = FileManager.default

    init() {
        let base = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        folder = base.appendingPathComponent("VetECGStudies", isDirectory: true)
        indexURL = folder.appendingPathComponent("index.json")
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        var resource = URLResourceValues()
        resource.isExcludedFromBackup = true
        var folderURL = folder
        try? folderURL.setResourceValues(resource)
    }

    private func validID(_ value: String) -> Bool {
        !value.isEmpty && value.count < 90 && value.unicodeScalars.allSatisfy {
            CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_"
        }
    }
    private func itemURL(_ id: String) -> URL { folder.appendingPathComponent(id).appendingPathExtension("json") }

    func list() -> [[String: Any]] {
        guard let data = try? Data(contentsOf: indexURL),
              let values = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return values
    }
    private func writeIndex(_ values: [[String: Any]]) throws {
        let data = try JSONSerialization.data(withJSONObject: values, options: [.sortedKeys])
        try data.write(to: indexURL, options: [.atomic, .completeFileProtectionUnlessOpen])
    }
    func save(_ record: [String: Any]) throws {
        guard let id = record["id"] as? String, validID(id) else { throw ArchiveError.invalidID }
        let data = try JSONSerialization.data(withJSONObject: record)
        guard data.count < 30_000_000 else { throw ArchiveError.tooLarge }
        try data.write(to: itemURL(id), options: [.atomic, .completeFileProtectionUnlessOpen])
        let meta: [String: Any] = ["id": id, "title": record["title"] as? String ?? "Veterinary ECG",
            "date": record["date"] as? String ?? "", "favorite": record["favorite"] as? Bool ?? false]
        var current = list().filter { ($0["id"] as? String) != id }
        current.insert(meta, at: 0)
        try writeIndex(current)
    }
    func load(_ id: String) -> [String: Any]? {
        guard validID(id), let data = try? Data(contentsOf: itemURL(id)) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
    func favorite(_ id: String, isFavorite: Bool) throws {
        guard var record = load(id) else { throw ArchiveError.notFound }
        record["favorite"] = isFavorite
        try save(record)
    }
    func remove(_ id: String) throws {
        guard validID(id) else { throw ArchiveError.invalidID }
        if files.fileExists(atPath: itemURL(id).path) { try files.removeItem(at: itemURL(id)) }
        try writeIndex(list().filter { ($0["id"] as? String) != id })
    }
    enum ArchiveError: Error { case invalidID, tooLarge, notFound }
}

struct ECGWebRootView: View {
    @StateObject private var model = ECGWebModel()
    @State private var photo: PhotosPickerItem?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Label("VetECG", systemImage: "waveform.path.ecg")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Button { model.showPhotos = true } label: {
                    Label(model.language == "es" ? "Fotos" : "Photos", systemImage: "photo.on.rectangle")
                }
                .accessibilityIdentifier("vetECGPhotosButton")
                Button { model.showCamera = true } label: {
                    Image(systemName: "camera")
                }
                .accessibilityLabel(model.language == "es" ? "Cámara" : "Camera")
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Color(red: 0.055, green: 0.12, blue: 0.20))
            ECGWebSurface(model: model)
                .ignoresSafeArea(edges: .bottom)
        }
        .preferredColorScheme(.dark)
        .photosPicker(isPresented: $model.showPhotos, selection: $photo, matching: .images, photoLibrary: .shared())
        .onChange(of: photo) { _, picked in
            guard let picked else { return }
            Task {
                do {
                    if let imageData = try await picked.loadTransferable(type: Data.self) {
                        model.importPhoto(imageData)
                    }
                } catch { model.importError = "Could not read the selected photograph." }
                photo = nil
            }
        }
        .sheet(isPresented: $model.showCamera) {
            ECGNativeCamera { image in
                if let data = image.jpegData(compressionQuality: 0.95) { model.importPhoto(data) }
            }
            .ignoresSafeArea()
        }
        .alert("VetECG", isPresented: Binding(
            get: { model.importError != nil },
            set: { if !$0 { model.importError = nil } }
        )) { Button("OK", role: .cancel) {} }
        message: { Text(model.importError ?? "") }
    }
}

struct ECGNativeCamera: UIViewControllerRepresentable {
    let completion: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    func makeCoordinator() -> Coordinator { Coordinator(owner: self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let owner: ECGNativeCamera
        init(owner: ECGNativeCamera) { self.owner = owner }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { owner.completion(image) }
            owner.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { owner.dismiss() }
    }
}

struct ECGWebSurface: UIViewRepresentable {
    @ObservedObject var model: ECGWebModel
    func makeCoordinator() -> Coordinator { Coordinator(model: model) }
    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "ecgStore")
        let config = WKWebViewConfiguration()
        config.userContentController = controller
        config.websiteDataStore = .default()
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0.055, green: 0.12, blue: 0.20, alpha: 1)
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.allowsBackForwardNavigationGestures = false
        model.webView = web
        if let file = Bundle.main.url(forResource: "ECGWebUI", withExtension: "html") {
            web.loadFileURL(file, allowingReadAccessTo: file.deletingLastPathComponent())
        } else {
            web.loadHTMLString("<h1 style='color:white'>Missing bundled ECGWebUI.html</h1>", baseURL: nil)
        }
        return web
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        private weak var model: ECGWebModel?
        private let archive = ECGStudyArchive()
        init(model: ECGWebModel) { self.model = model }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            model?.send(["action": "list", "records": archive.list()])
        }
        func userContentController(_ contentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "ecgStore", let request = message.body as? [String: Any],
                  let action = request["action"] as? String else { return }
            do {
                switch action {
                case "list":
                    model?.send(["action": "list", "records": archive.list()])
                case "save":
                    guard let record = request["record"] as? [String: Any] else { return }
                    try archive.save(record)
                    model?.send(["action": "saved", "records": archive.list()])
                case "load":
                    guard let id = request["id"] as? String, let record = archive.load(id) else { return }
                    model?.send(["action": "load", "record": record])
                case "favorite":
                    guard let id = request["id"] as? String, let value = request["favorite"] as? Bool else { return }
                    try archive.favorite(id, isFavorite: value)
                    model?.send(["action": "saved", "records": archive.list()])
                case "delete":
                    guard let id = request["id"] as? String else { return }
                    try archive.remove(id)
                    model?.send(["action": "saved", "records": archive.list()])
                case "openPhotos":
                    model?.showPhotos = true
                case "openCamera":
                    model?.showCamera = true
                case "language":
                    if let lang = request["lang"] as? String, lang == "en" || lang == "es" {
                        model?.language = lang
                    }
                case "export":
                    guard let name = request["name"] as? String,
                          let dataURL = request["dataURL"] as? String,
                          let encoded = dataURL.split(separator: ",", maxSplits: 1).last,
                          let bytes = Data(base64Encoded: String(encoded)), bytes.count < 35_000_000 else { return }
                    model?.share(bytes, filename: name)
                default: break
                }
            } catch {
                model?.send(["action": "error", "message": "Unable to access the local ECG archive."])
            }
        }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let scheme = navigationAction.request.url?.scheme?.lowercased()
            decisionHandler(scheme == "file" || scheme == "about" || scheme == "blob" ? .allow : .cancel)
        }
    }
}
