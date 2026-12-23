import Foundation
import KoedaAutomation
import KoedaModel
import KoedaScene
import KoedaStorage

enum ShowCommand: Command {
    static let name = "show"
    static let usage = "<file> [--json]"
    static let summary = "内容を箇条書きで表示する。[ ] の中が ID と色。--json で保存形式のまま表示する"
    static let flags: Set<String> = ["json"]

    static func run(_ arguments: Arguments) throws {
        let map = try arguments.file.read().map
        if arguments.has("json") {
            print(String(decoding: DocumentCodec.encode(map), as: UTF8.self), terminator: "")
        } else {
            print(Outline.render(map, showsIDs: true))
        }
    }
}

enum ExportCommand: Command {
    static let name = "export"
    static let usage = "<file> --output <path.svg|png|md> [--id ID]"
    static let summary = "画像や箇条書きに書き出す。SVG は Figma に読み込める。--id で一部の枝だけにできる"
    static let options: Set<String> = ["output", "id"]

    static func run(_ arguments: Arguments) throws {
        guard let path = arguments["output"] else { throw UsageError(message: "--output を指定してください。") }
        let package = try arguments.file.read()
        var map = package.map
        if let id = arguments.id("id") {
            guard map.contains(id) else { throw MindMapError.notFound(id) }
            map = map.fragment(of: [id]) { _ in .zero }
        }

        let url = URL(filePath: path)
        let scene = SceneBuilder().build(map)
        let data: Data?
        switch url.pathExtension.lowercased() {
        case "svg": data = Data(SVGExporter().export(scene) { package.assets[$0] }.utf8)
        case "png": data = PNGExporter().export(scene, images: ImageCache { package.assets[$0] })
        case "md", "txt": data = Data((Outline.render(map) + "\n").utf8)
        default: throw UsageError(message: "書き出せるのは .svg .png .md です。")
        }
        guard let data, !data.isEmpty else { throw EditCommandError("書き出す内容がありません。") }
        try data.write(to: url)
        print(url.path(percentEncoded: false))
    }
}

enum ValidateCommand: Command {
    static let name = "validate"
    static let usage = "<file>"
    static let summary = "document.json を直接編集したあと、正しく読めるか確かめる"

    static func run(_ arguments: Arguments) throws {
        let package = try arguments.file.read()
        let missing = Set(package.map.cells.values.compactMap { $0.content.image?.asset })
            .subtracting(package.assets.keys).sorted()
        guard missing.isEmpty else {
            throw EditCommandError("assets/ に画像がありません: \(missing.joined(separator: ", "))")
        }
        let map = package.map
        print("OK: 木 \(map.trees.count)、セル \(map.cells.count)、テキスト \(map.notes.count)、画像 \(package.assets.count)")
    }
}
