import AppKit
import KoedaStorage
import UniformTypeIdentifiers

/// 貼り付けやドロップで受け取れるもの。
enum ClipboardContent {
    case fragment(MindMapPackage)
    case images([ImageAsset])
    case text(String)
}

enum ClipboardReader {
    private static let imageTypes: [NSPasteboard.PasteboardType] = [
        .png, .init(UTType.jpeg.identifier), .init(UTType.gif.identifier), .init(UTType.webP.identifier),
        .init(UTType.heic.identifier), .tiff,
    ]

    static var draggedTypes: [NSPasteboard.PasteboardType] {
        [.fileURL] + imageTypes + NSFilePromiseReceiver.readableDraggedTypes.map { .init($0) }
    }

    static func read(_ pasteboard: NSPasteboard) -> ClipboardContent? {
        if let data = pasteboard.data(forType: ClipboardWriter.fragmentType),
            let package = try? MindMapPackage(serialized: data) {
            return .fragment(package)
        }
        let files = imageFiles(in: pasteboard)
        if !files.isEmpty { return .images(files) }

        // 表計算やワープロは、文字と一緒にその見た目の画像も載せる。先に載っている方が本来の内容。
        let types = pasteboard.types ?? []
        let imageIndex = types.firstIndex(where: imageTypes.contains)
        let textIndex = types.firstIndex(of: .string)
        if let imageIndex, imageIndex < textIndex ?? .max, let image = image(in: pasteboard) { return .images([image]) }
        if let text = pasteboard.string(forType: .string), !text.isEmpty { return .text(text) }
        return image(in: pasteboard).map { .images([$0]) }
    }

    /// ドロップされた画像だけを読む。まだファイルになっていないもの (写真アプリなど) は `receivePromisedImages` で受け取る。
    static func readImages(_ pasteboard: NSPasteboard) -> [ImageAsset] {
        let files = imageFiles(in: pasteboard)
        return files.isEmpty ? [image(in: pasteboard)].compactMap { $0 } : files
    }

    static func hasImages(_ pasteboard: NSPasteboard) -> Bool {
        pasteboard.canReadObject(forClasses: [NSURL.self], options: imageFileOptions)
            || pasteboard.availableType(from: imageTypes) != nil
            || pasteboard.canReadObject(forClasses: [NSFilePromiseReceiver.self])
    }

    static func receivePromisedImages(
        _ pasteboard: NSPasteboard, completion: @escaping @MainActor (ImageAsset) -> Void
    ) -> Bool {
        let receivers = pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver] ?? []
        guard !receivers.isEmpty else { return false }
        let directory = FileManager.default.temporaryDirectory.appending(path: "Koeda-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            return false
        }

        // 1 枚ごとに渡す。件数は受け取り終えるまで確定しないため、全体の完了は待たない。
        for receiver in receivers {
            receiver.receivePromisedFiles(atDestination: directory, operationQueue: .main) { url, error in
                defer { try? FileManager.default.removeItem(at: url) }
                guard error == nil, let image = (try? Data(contentsOf: url)).flatMap(asset) else { return }
                MainActor.assumeIsolated { completion(image) }
            }
        }
        return true
    }

    private static var imageFileOptions: [NSPasteboard.ReadingOptionKey: Any] {
        [.urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: [UTType.image.identifier]]
    }

    private static func imageFiles(in pasteboard: NSPasteboard) -> [ImageAsset] {
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: imageFileOptions) as? [URL] ?? []
        return urls.compactMap { url in (try? Data(contentsOf: url)).flatMap(asset) }
    }

    private static func image(in pasteboard: NSPasteboard) -> ImageAsset? {
        pasteboard.availableType(from: imageTypes).flatMap(pasteboard.data(forType:)).flatMap(asset)
    }

    /// ImageIO で読めない形式 (SVG や PDF) は、AppKit に描かせてから取り込む。
    private static func asset(from data: Data) -> ImageAsset? {
        ImageAsset(data: data) ?? NSImage(data: data)?.tiffRepresentation.flatMap(ImageAsset.init(data:))
    }
}
