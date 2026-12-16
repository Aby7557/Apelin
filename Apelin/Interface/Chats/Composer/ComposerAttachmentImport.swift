import ApelinCore
import ApelinProtocol
import ImageIO
import PDFKit
import PhotosUI
import ScrubberKit
import UIKit
import UniformTypeIdentifiers

enum ComposerImportAction {
    case camera, photos, files, web, paste
    case text(String), image(UIImage), drop([NSItemProvider])
}

private struct SendableImage: @unchecked Sendable {
    let image: UIImage
}

final class ComposerAttachmentImport: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate,
    PHPickerViewControllerDelegate, UIDocumentPickerDelegate
{
    @objc private dynamic weak var presenter: UIViewController?
    private let receive: (ComposerAttachment) -> Void

    init(presenter: UIViewController, receive: @escaping (ComposerAttachment) -> Void) {
        self.presenter = presenter
        self.receive = receive
    }

    func perform(_ action: ComposerImportAction) {
        switch action {
        case .camera: camera()
        case .photos: photos()
        case .files: files()
        case .web: web()
        case .paste: paste()
        case let .text(content): importText(content)
        case let .image(image): importImage(image)
        case let .drop(providers): drop(providers)
        }
    }

    @objc dynamic func camera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            presenter?.presentNotice(title: "Camera Unavailable", message: String(localized: "This device does not have an available camera."))
            return
        }
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.image.identifier]
        picker.delegate = self
        presenter?.present(picker, animated: true)
    }

    @objc dynamic func photos() {
        var configuration = PHPickerConfiguration()
        configuration.selectionLimit = 4
        configuration.filter = .images
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        presenter?.present(picker, animated: true)
    }

    @objc dynamic func files() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data, .image, .text, .pdf, .audio])
        picker.allowsMultipleSelection = true
        picker.delegate = self
        presenter?.present(picker, animated: true)
    }

    @objc dynamic func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true)
        if let image = info[.originalImage] as? UIImage {
            importImage(image)
        }
    }

    @objc dynamic func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        for result in results {
            result.itemProvider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { [self] url, error in
                let imported = Result { () throws -> ComposerAttachment in
                    guard let url else { throw error ?? ApelinError(.badRequest, String(localized: "The selected image could not be read.")) }
                    return try Self.readAttachment(at: url, name: result.itemProvider.suggestedName ?? String(localized: "Image"))
                }
                Task { @MainActor in deliver(imported) }
            }
        }
    }

    @objc dynamic func documentPicker(_: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        Task { @MainActor [self] in
            for url in urls {
                // 文件入口也重新编码，避免 HEIC/GIF/WebP 原始字节被后续发送层标为 JPEG。
                await deliver(Task.detached(priority: .userInitiated) {
                    Result { try Self.readAttachment(at: url, name: url.lastPathComponent, securityScoped: true) }
                }.value, reencodeImages: true)
            }
        }
    }

    @objc dynamic func drop(_ providers: [NSItemProvider]) {
        for provider in providers {
            provider.loadFileRepresentation(forTypeIdentifier: UTType.item.identifier) { [self] url, error in
                let result = Result { () throws -> ComposerAttachment in
                    guard let url else { throw error ?? ApelinError(.badRequest, String(localized: "The dropped item could not be read.")) }
                    return try Self.readAttachment(at: url, name: url.lastPathComponent)
                }
                Task { @MainActor in deliver(result) }
            }
        }
    }

    private func deliver(_ result: Result<ComposerAttachment, any Error>) {
        do {
            receive(try result.get())
        } catch {
            presenter?.presentNotice(title: "Unable to Import File", message: error.readableMessage)
        }
    }

    nonisolated static func readAttachment(at url: URL, name: String, securityScoped: Bool = false) throws -> ComposerAttachment {
        let scoped = securityScoped && url.startAccessingSecurityScopedResource()
        defer {
            if scoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        guard let path = CanonicalPath.resolve(url.path) else {
            throw ApelinError(.badRequest, String(localized: "The selected file could not be read."))
        }
        let source = URL(fileURLWithPath: path)
        let values = try source.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true, let size = values.fileSize, size <= ComposerBehavior.maxAttachmentBytes else {
            throw ApelinError(.badRequest, String(localized: "Choose a regular file smaller than 32 MB."))
        }
        if let jpeg = try normalizedJPEG(at: source) {
            return ComposerAttachment(name: jpegName(for: name), data: jpeg, text: nil, isImage: true)
        }
        let data = try Data(contentsOf: source, options: .mappedIfSafe)
        guard data.count <= ComposerBehavior.maxAttachmentBytes else {
            throw ApelinError(.badRequest, String(localized: "Choose a file smaller than 32 MB."))
        }
        let text = source.pathExtension.lowercased() == "pdf" ? PDFDocument(data: data)?.string : String(data: data, encoding: .utf8)
        return ComposerAttachment(name: name, data: data, text: text, isImage: false)
    }

    private nonisolated static let maximumImageEdge = 4096

    /// Returns nil for non-images; valid image sources are always emitted as actual JPEG bytes.
    private nonisolated static func normalizedJPEG(at url: URL) throws -> Data? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options),
              CGImageSourceGetCount(source) > 0,
              let sourceType = CGImageSourceGetType(source),
              UTType(sourceType as String)?.conforms(to: .image) == true else { return nil }
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= 100_000_000 / height else {
            throw ApelinError(.badRequest, String(localized: "The image dimensions are invalid or too large."))
        }
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCache: false,
            kCGImageSourceThumbnailMaxPixelSize: maximumImageEdge,
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary),
              thumbnail.width <= maximumImageEdge, thumbnail.height <= maximumImageEdge else {
            throw ApelinError(.badRequest, String(localized: "The image could not be decoded."))
        }
        let output = NSMutableData()
        guard let jpegDestination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw ApelinError(.unavailable, String(localized: "JPEG image encoding is unavailable."))
        }
        CGImageDestinationAddImage(jpegDestination, thumbnail, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(jpegDestination), output.length <= ComposerBehavior.maxAttachmentBytes else {
            throw ApelinError(.badRequest, String(localized: "Choose an image smaller than 32 MB."))
        }
        return output as Data
    }

    private nonisolated static func jpegName(for name: String) -> String {
        let stem = (name as NSString).deletingPathExtension
        return (stem.isEmpty ? String(localized: "Image") : stem) + ".jpeg"
    }

    @objc dynamic func importImage(_ image: UIImage) {
        let box = SendableImage(image)
        Task { @MainActor [weak self, box] in
            do {
                let data = try await Task.detached(priority: .userInitiated) {
                    try Self.normalizedJPEG(from: box.image)
                }.value
                guard let self else { return }
                receive(ComposerAttachment(name: String(localized: "Image") + ".jpeg", data: data, text: nil, isImage: true))
            } catch {
                presenter?.presentNotice(title: "Unable to Import Image", message: error.readableMessage)
            }
        }
    }

    private nonisolated static func normalizedJPEG(from image: UIImage) throws -> Data {
        let scale = min(1, CGFloat(maximumImageEdge) / max(image.size.width, image.size.height))
        let size = CGSize(width: max(1, floor(image.size.width * scale)), height: max(1, floor(image.size.height * scale)))
        UIGraphicsBeginImageContextWithOptions(size, false, 1)
        defer { UIGraphicsEndImageContext() }
        image.draw(in: CGRect(origin: .zero, size: size))
        guard let thumbnail = UIGraphicsGetImageFromCurrentImageContext(),
              let data = thumbnail.jpegData(compressionQuality: 0.85), data.count <= ComposerBehavior.maxAttachmentBytes else {
            throw ApelinError(.badRequest, String(localized: "Choose an image smaller than 32 MB."))
        }
        return data
    }

    @objc dynamic func importText(_ text: String, name: String = String(localized: "Pasted Text")) {
        guard !text.isEmpty else { return }
        receive(ComposerAttachment(name: name + ".txt", data: Data(text.utf8), text: text))
    }

    @objc dynamic func paste() {
        if let image = UIPasteboard.general.image {
            importImage(image)
        } else if let text = UIPasteboard.general.string {
            importText(text)
        }
    }

    @objc dynamic func web(typed: String = "") {
        let alert = UIAlertController(title: String(localized: "Capture Web Content"), message: String(localized: "Enter the webpage address to attach its text."), preferredStyle: .alert)
        alert.addTextField {
            $0.text = typed
            $0.placeholder = "example.com"
            $0.keyboardType = .URL
            $0.autocapitalizationType = .none
            $0.autocorrectionType = .no
            $0.accessibilityLabel = String(localized: "Web Address")
        }
        alert.addAction(UIAlertAction(title: String(localized: "Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: String(localized: "Capture"), style: .default) { [self, weak alert] _ in
            let value = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard let url = WebAddress.url(from: value) else {
                presenter?.presentNotice(title: "Invalid Web Address", message: String(localized: "Enter a web address, such as example.com.")) { [weak self] in
                    guard !value.isEmpty else { return }
                    self?.web(typed: value)
                }
                return
            }
            Task { @MainActor [weak self] in
                guard let self, let presenter else { return }
                do {
                    let document: Scrubber.Document? = try await ProgressCard.run(title: String(localized: "Fetching Content"), message: url.absoluteString, cancellable: false, from: presenter) { _ in
                        await withCheckedContinuation { continuation in Scrubber.document(for: url) { continuation.resume(returning: $0) } }
                    }
                    guard let document, !document.textDocument.isEmpty else {
                        throw ApelinError(.unavailable, String(localized: "The webpage did not return readable content."))
                    }
                    importText(document.textDocument, name: document.title)
                } catch {
                    presenter.presentNotice(title: "Unable to Capture Webpage", message: error.readableMessage)
                }
            }
        })
        presenter?.present(alert, animated: true)
    }
}
