import Foundation
import KoedaAutomation
import KoedaModel
import KoedaStorage

/// 編集コマンドに共通の処理。追加した要素の ID を 1 行ずつ表示する。
private func apply(_ commands: [EditCommand], to arguments: Arguments) throws {
    let added = try arguments.file.update { package in
        let assets = package.assets
        return try package.map.apply(commands) { name in assets[name].flatMap(ImageAsset.size(of:)) }
    }
    added.forEach { print($0) }
}

enum NewCommand: Command {
    static let name = "new"
    static let usage = "<file> [--outline <path|->]"
    static let summary = "新しい書類を作る。箇条書きや Markdown の見出しから木を作れる"
    static let options: Set<String> = ["outline"]

    static func run(_ arguments: Arguments) throws {
        var map = MindMap()
        if let outline = arguments["outline"] {
            map = Outline.parse(String(decoding: try Arguments.input(outline), as: UTF8.self))
        }
        try arguments.file.create(MindMapPackage(map: map))
    }
}

enum AddCommand: Command {
    static let name = "add"
    static let usage = "<file> [--parent ID] [--index N] [--text T] [--color C] [--image PATH] [--at X,Y]"
    static let summary = "セルを加えて ID を表示する。--parent を省くと新しい木になる"
    static let options: Set<String> = ["parent", "index", "text", "color", "image", "at"]

    static func run(_ arguments: Arguments) throws {
        guard arguments["text"] != nil || arguments["image"] != nil else {
            throw UsageError(message: "--text か --image を指定してください。")
        }
        let origin = try arguments.point("at")
        var record = CellRecord(
            text: arguments["text"], color: try arguments.color("color")?.string, x: origin.map { Double($0.x) },
            y: origin.map { Double($0.y) })
        let index = try arguments.integer("index")

        let id = try arguments.file.update { package in
            if let path = arguments["image"] {
                guard let asset = ImageAsset(data: try Data(contentsOf: URL(filePath: path))) else {
                    throw EditCommandError("\(path) は画像として読めません。")
                }
                package.assets[asset.name] = asset.data
                record.image = .init(asset: asset.name, width: asset.size.width, height: asset.size.height)
            }
            return try package.map.apply([.add(record, parent: arguments.id("parent"), index: index)])
        }
        id.forEach { print($0) }
    }
}

enum NoteCommand: Command {
    static let name = "note"
    static let usage = "<file> --text T [--at X,Y]"
    static let summary = "セルではない文字をキャンバスに加えて ID を表示する"
    static let options: Set<String> = ["text", "at"]

    static func run(_ arguments: Arguments) throws {
        guard let text = arguments["text"] else { throw UsageError(message: "--text を指定してください。") }
        try apply([.addNote(text: text, origin: try arguments.point("at"), id: nil)], to: arguments)
    }
}

enum SetCommand: Command {
    static let name = "set"
    static let usage = "<file> <ID>... [--text T] [--color C] [--image-width N]"
    static let summary = "文字・色・画像の表示幅を変える。--image-width 0 なら自動の大きさに戻す"
    static let options: Set<String> = ["text", "color", "image-width"]

    static func run(_ arguments: Arguments) throws {
        let color = try arguments.color("color")
        let imageWidth = try arguments.integer("image-width").map { CGFloat($0) }
        guard arguments["text"] != nil || color != nil || imageWidth != nil else {
            throw UsageError(message: "--text、--color、--image-width のどれかを指定してください。")
        }
        try apply(
            try arguments.ids.map { .update($0, text: arguments["text"], color: color, imageWidth: imageWidth) },
            to: arguments)
    }
}

enum MoveCommand: Command {
    static let name = "move"
    static let usage = "<file> <ID> (--parent ID [--index N] | --at X,Y)"
    static let summary = "枝ごと別のセルの下へ移す。--at なら独立した木としてその位置に置く"
    static let options: Set<String> = ["parent", "index", "at"]

    static func run(_ arguments: Arguments) throws {
        let ids = try arguments.ids
        guard ids.count == 1 else { throw UsageError(message: "ID は 1 つだけ指定してください。") }
        if let parent = arguments.id("parent") {
            try apply([.move(ids[0], under: parent, index: try arguments.integer("index"))], to: arguments)
        } else if let origin = try arguments.point("at") {
            try apply([.moveToCanvas(ids[0], origin: origin)], to: arguments)
        } else {
            throw UsageError(message: "--parent か --at を指定してください。")
        }
    }
}

enum DeleteCommand: Command {
    static let name = "delete"
    static let usage = "<file> <ID>..."
    static let summary = "セルを枝ごと、またはテキストを消す"

    static func run(_ arguments: Arguments) throws {
        try apply([.delete(try arguments.ids)], to: arguments)
    }
}

enum ImportCommand: Command {
    static let name = "import"
    static let usage = "<file> [--parent ID] [--outline <path|->]"
    static let summary = "箇条書きをまとめて加える。--parent を省くと新しい木になる"
    static let options: Set<String> = ["parent", "outline"]

    static func run(_ arguments: Arguments) throws {
        let fragment = Outline.parse(String(decoding: try Arguments.input(arguments["outline"]), as: UTF8.self))
        guard !fragment.isEmpty else { throw EditCommandError("箇条書きが空です。") }
        let added = try arguments.file.update { package in
            guard let parent = arguments.id("parent") else { return package.map.insert(fragment) }
            return try package.map.insertTrees(of: fragment, under: parent)
        }
        added.forEach { print($0) }
    }
}

enum ApplyCommand: Command {
    static let name = "apply"
    static let usage = "<file> [<ops.json|->]"
    static let summary = "JSON で書いた複数の操作をまとめて行う。1 つでも失敗したら何も変えない"

    static func run(_ arguments: Arguments) throws {
        let input = try Arguments.input(arguments.positional.dropFirst().first)
        try apply(try EditCommand.decodeList(input), to: arguments)
    }
}
