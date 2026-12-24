import SwiftUI
import WebKit
import PhotosUI
import UIKit

/// iPhone-native shell for the self-contained, offline VetECG waveform editor.
/// The ECG image and clinical annotations never leave the device unless exported.
struct ECGWebAppView: View {
    var body: some View {
        ECGWebView()
            .background(Color(red: 0.045, green: 0.082, blue: 0.145))
            .ignoresSafeArea(edges: .bottom)
    }
}

struct ECGWebView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.allowsInlineMediaPlayback = true
        config.userContentController.add(context.coordinator, name: "ecgStore")

        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0.045, green: 0.082, blue: 0.145, alpha: 1)
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.uiDelegate = context.coordinator
        web.navigationDelegate = context.coordinator
        context.coordinator.webView = web

        if let page = Bundle.main.url(forResource: "Editor", withExtension: "html") {
            web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        } else {
            web.loadHTMLString(
                "<html><body style='font:16px -apple-system;padding:30px'>VetECG Editor.html is missing from the application bundle.</body></html>",
                baseURL: nil
            )
        }
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "ecgStore")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKUIDelegate,
                             WKNavigationDelegate, PHPickerViewControllerDelegate,
                             UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        weak var webView: WKWebView?
        private let storage = LocalECGStudyStore()

        private var presenter: UIViewController? {
            guard var top = webView?.window?.rootViewController else { return nil }
            while let next = top.presentedViewController { top = next }
            return top
        }

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard let request = message.body as? [String: Any],
                  let action = request["action"] as? String else { return }
            switch action {
            case "list":
                send(["action": "list", "records": storage.list()])
            case "save":
                guard let record = request["record"] as? [String: Any] else { return }
                do {
                    try storage.save(record)
                    send(["action": "saved", "records": storage.list()])
                } catch {
                    sendError(error)
                }
            case "load":
                guard let id = request["id"] as? String else { return }
                do {
                    let record = try storage.load(id)
                    send(["action": "load", "record": record])
                } catch {
                    sendError(error)
                }
            case "favorite":
                guard let id = request["id"] as? String,
                      let favorite = request["favorite"] as? Bool else { return }
                do {
                    try storage.setFavorite(id, favorite)
                    send(["action": "saved", "records": storage.list()])
                } catch {
                    sendError(error)
                }
            case "delete":
                guard let id = request["id"] as? String else { return }
                do {
                    try storage.remove(id)
                    send(["action": "saved", "records": storage.list()])
                } catch {
                    sendError(error)
                }
            case "openPhotos":
                openPhotos()
            case "openCamera":
                openCamera()
            case "export":
                guard let name = request["name"] as? String,
                      let dataURL = request["dataURL"] as? String else { return }
                export(name: name, dataURL: dataURL)
            default:
                break
            }
        }

        private func send(_ payload: [String: Any]) {
            guard JSONSerialization.isValidJSONObject(payload),
                  let data = try? JSONSerialization.data(withJSONObject: payload),
                  let json = String(data: data, encoding: .utf8) else { return }
            webView?.evaluateJavaScript("window.VetECGiOS?.fromNative(\(json));", completionHandler: nil)
        }

        private func sendError(_ error: Error) {
            send(["action": "error", "message": error.localizedDescription])
        }

        private func openPhotos() {
            guard let presenter else { return }
            var configuration = PHPickerConfiguration(photoLibrary: .shared())
            configuration.filter = .images
            configuration.selectionLimit = 1
            let picker = PHPickerViewController(configuration: configuration)
            picker.delegate = self
            presenter.present(picker, animated: true)
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider,
                  provider.canLoadObject(ofClass: UIImage.self) else { return }
            provider.loadObject(ofClass: UIImage.self) { [weak self] object, error in
                guard let image = object as? UIImage else {
                    if let error {
                        DispatchQueue.main.async { self?.sendError(error) }
                    }
                    return
                }
                DispatchQueue.main.async { self?.sendImage(image) }
            }
        }

        private func openCamera() {
            guard let presenter else { return }
            guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                send(["action": "error", "message": "Camera not available on this device."])
                return
            }
            let picker = UIImagePickerController()
            picker.sourceType = .camera
            picker.cameraCaptureMode = .photo
            picker.delegate = self
            presenter.present(picker, animated: true)
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            picker.dismiss(animated: true)
            guard let image = info[.originalImage] as? UIImage else { return }
            sendImage(image)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }

        private func sendImage(_ original: UIImage) {
            // Preserve sufficient ECG grid detail while avoiding oversized JS messages.
            let maxEdge: CGFloat = 6000
            let pixelWidth = original.size.width * original.scale
            let pixelHeight = original.size.height * original.scale
            let scale = min(1.0, maxEdge / max(pixelWidth, pixelHeight))
            let size = CGSize(width: max(1, pixelWidth * scale),
                              height: max(1, pixelHeight * scale))
            let renderer = UIGraphicsImageRenderer(size: size)
            let normalized = renderer.image { _ in
                original.draw(in: CGRect(origin: .zero, size: size))
            }
            guard let data = normalized.jpegData(compressionQuality: 0.94) else { return }
            let url = "data:image/jpeg;base64," + data.base64EncodedString()
            // JSON-escaped argument prevents special characters from breaking JavaScript.
            guard let json = try? JSONSerialization.data(withJSONObject: [url]),
                  var literal = String(data: json, encoding: .utf8) else { return }
            literal.removeFirst()
            literal.removeLast()
            webView?.evaluateJavaScript("window.VetECGiOS?.importImage(\(literal));", completionHandler: nil)
        }

        private func export(name: String, dataURL: String) {
            guard let comma = dataURL.firstIndex(of: ","),
                  let bytes = Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...])) else {
                send(["action": "error", "message": "Cannot decode exported file."])
                return
            }
            let safeName = name.filter { $0.isLetter || $0.isNumber || "._-".contains($0) }
            let outputName = safeName.isEmpty ? "VetECG_export.pdf" : safeName
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("VetECGExports", isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let file = folder.appendingPathComponent(UUID().uuidString + "_" + outputName)
                try bytes.write(to: file, options: .atomic)
                let controller = UIActivityViewController(activityItems: [file], applicationActivities: nil)
                presenter?.present(controller, animated: true)
            } catch {
                sendError(error)
            }
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            guard let presenter else { completionHandler(); return }
            let dialog = UIAlertController(title: "VetECG Analyzer", message: message, preferredStyle: .alert)
            dialog.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
            presenter.present(dialog, animated: true)
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            guard let presenter else { completionHandler(false); return }
            let dialog = UIAlertController(title: "VetECG Analyzer", message: message, preferredStyle: .alert)
            dialog.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
            dialog.addAction(UIAlertAction(title: "Confirm", style: .default) { _ in completionHandler(true) })
            presenter.present(dialog, animated: true)
        }
    }
}

/// Each ECG study is saved as a JSON document in the app's local Documents directory.
/// No cloud synchronization, developer server, or external database is used.
private final class LocalECGStudyStore {
    private let folder: URL

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        folder = documents.appendingPathComponent("VetECGStudies", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func url(for id: String) throws -> URL {
        guard !id.isEmpty, id.count <= 120,
              id.allSatisfy({ $0.isLetter || $0.isNumber || "-_".contains($0) }) else {
            throw NSError(domain: "VetECG", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Invalid study identifier"])
        }
        return folder.appendingPathComponent(id).appendingPathExtension("json")
    }

    func save(_ record: [String: Any]) throws {
        guard let id = record["id"] as? String,
              JSONSerialization.isValidJSONObject(record) else {
            throw NSError(domain: "VetECG", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "Invalid ECG study"])
        }
        let bytes = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
        try bytes.write(to: url(for: id), options: .atomic)
    }

    func load(_ id: String) throws -> [String: Any] {
        let bytes = try Data(contentsOf: url(for: id))
        guard let record = try JSONSerialization.jsonObject(with: bytes) as? [String: Any] else {
            throw NSError(domain: "VetECG", code: 3,
                          userInfo: [NSLocalizedDescriptionKey: "Cannot decode saved ECG study"])
        }
        return record
    }

    func setFavorite(_ id: String, _ favorite: Bool) throws {
        var record = try load(id)
        record["favorite"] = favorite
        try save(record)
    }

    func remove(_ id: String) throws {
        try FileManager.default.removeItem(at: url(for: id))
    }

    func list() -> [[String: Any]] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let entries = urls.filter { $0.pathExtension == "json" }.compactMap { file -> [String: Any]? in
            guard let bytes = try? Data(contentsOf: file),
                  let record = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
                  let id = record["id"] as? String else { return nil }
            return [
                "id": id,
                "title": record["title"] as? String ?? "Veterinary ECG",
                "date": record["date"] as? String ?? "",
                "favorite": record["favorite"] as? Bool ?? false
            ]
        }
        return entries.sorted { ($0["date"] as? String ?? "") > ($1["date"] as? String ?? "") }
    }
}
