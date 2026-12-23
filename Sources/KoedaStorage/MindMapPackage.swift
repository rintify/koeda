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
    ///
    /// 保存のたびに同じ `cache` を渡すと、変わっていない画像は書き直されず、前回のファイルが使い回される。
    /// `FileWrapper` は、同じオブジェクトのままなら内容が変わっていないと判断するため。
    public func fileWrapper(reusing cache: inout [String: FileWrapper]) -> FileWrapper {
        let used = Set(map.cells.values.compactMap { $0.content.image?.asset })
        var files = [
            Self.documentName: FileWrapper(regularFileWithContents: DocumentCodec.encode(map))
        ]
        var images: [String: FileWrapper] = [:]
        for name in used {
            guard let data = assets[name] else { continue }
            let file = cache[name] ?? FileWrapper(regularFileWithContents: data)
            // ファイル名まで一致していないと使い回されない。
            file.preferredFilename = name
            file.filename = name
            cache[name] = file
            images[name] = file
        }
        if !images.isEmpty {
            let directory = FileWrapper(directoryWithFileWrappers: images)
            directory.filename = Self.assetsName
            files[Self.assetsName] = directory
        }
        return FileWrapper(directoryWithFileWrappers: files)
    }

    public func fileWrapper() -> FileWrapper {
        var cache: [String: FileWrapper] = [:]
        return fileWrapper(reusing: &cache)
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
