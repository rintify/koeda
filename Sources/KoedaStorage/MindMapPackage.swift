import Foundation
import KoedaModel

/// `.koeda` パッケージ (Finder では 1 ファイルに見えるフォルダ)。
///
///     Sample.koeda/
///       document.json   … マップ本体
///       assets/         … 画像。ファイル名は内容のハッシュ
public struct MindMapPackage: Sendable {
    public static let fileExtension = "koeda"
    public static let typeIdentifier = "io.github.rintify.koeda.mindmap"
    public static let documentName = "document.json"
    public static let assetsName = "assets"

    public var map: MindMap
    public var assets: [String: Data]

    public init(map: MindMap = MindMap(), assets: [String: Data] = [:]) {
        self.map = map
        self.assets = assets
    }

    // MARK: FileWrapper

    public init(fileWrapper: FileWrapper) throws {
        guard fileWrapper.isDirectory, let files = fileWrapper.fileWrappers,
            let document = files[Self.documentName]?.regularFileContents
        else { throw DocumentError.missingDocument }

        let assets = (files[Self.assetsName]?.fileWrappers ?? [:]).compactMapValues { file in
            file.isRegularFile ? file.regularFileContents : nil
        }
        self.assets = assets
        map = try DocumentCodec.decode(document) { name in assets[name].flatMap(ImageAsset.size(of:)) }
    }

    /// マップから参照されている画像だけを含める。
    public func fileWrapper() -> FileWrapper {
        let used = Set(map.cells.values.compactMap { $0.content.image?.asset })
        var files = [
            Self.documentName: FileWrapper(regularFileWithContents: DocumentCodec.encode(map))
        ]
        let images = assets.filter { used.contains($0.key) }
        if !images.isEmpty {
            files[Self.assetsName] = FileWrapper(
                directoryWithFileWrappers: images.mapValues(FileWrapper.init(regularFileWithContents:)))
        }
        return FileWrapper(directoryWithFileWrappers: files)
    }

    // MARK: ファイル

    public init(contentsOf url: URL) throws {
        try self.init(fileWrapper: FileWrapper(url: url, options: .immediate))
    }

    public func write(to url: URL) throws {
        try fileWrapper().write(to: url, options: .atomic, originalContentsURL: nil)
    }

    // MARK: 1 つのデータとして (クリップボード用)

    public init(serialized data: Data) throws {
        guard let wrapper = FileWrapper(serializedRepresentation: data) else { throw DocumentError.missingDocument }
        try self.init(fileWrapper: wrapper)
    }

    public var serialized: Data? { fileWrapper().serializedRepresentation }
}
