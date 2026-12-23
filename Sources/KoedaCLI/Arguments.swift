import CoreGraphics
import Foundation
import KoedaAutomation
import KoedaModel

/// `koeda` に渡された引数。
struct Arguments {
    private(set) var positional: [String] = []
    private var values: [String: String] = [:]
    private var flags: Set<String> = []

    init(_ raw: some Sequence<String>, options: Set<String>, flags allowedFlags: Set<String>) throws {
        var iterator = raw.makeIterator()
        while let argument = iterator.next() {
            guard argument.hasPrefix("--") else {
                positional.append(argument)
                continue
            }
            let parts = argument.dropFirst(2).split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let name = String(parts[0])
            if allowedFlags.contains(name) {
                flags.insert(name)
            } else if options.contains(name) {
                guard let value = parts.count == 2 ? String(parts[1]) : iterator.next() else {
                    throw UsageError(message: "--\(name) の値がありません。")
                }
                values[name] = value
            } else {
                throw UsageError(message: "--\(name) は使えません。")
            }
        }
    }

    func has(_ flag: String) -> Bool { flags.contains(flag) }

    subscript(_ option: String) -> String? { values[option] }

    func id(_ option: String) -> ElementID? { values[option].map { ElementID($0) } }

    func integer(_ option: String) throws -> Int? {
        try values[option].map { value in
            guard let number = Int(value) else { throw UsageError(message: "--\(option) は整数で指定してください。") }
            return number
        }
    }

    /// `x,y` 形式の位置。
    func point(_ option: String) throws -> CGPoint? {
        try values[option].map { value in
            let parts = value.split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) }
            guard parts.count == 2, let x = parts[0], let y = parts[1], x.isFinite, y.isFinite else {
                throw UsageError(message: "--\(option) は「100,200」の形で指定してください。")
            }
            return CGPoint(x: x, y: y)
        }
    }

    func color(_ option: String) throws -> CellColor? {
        try values[option].map { value in
            guard let color = CellColor(string: value) else { throw UsageError(message: "色「\(value)」は使えません。") }
            return color
        }
    }

    /// 最初の引数で指定された書類。
    var file: PackageFile {
        get throws {
            guard let path = positional.first else { throw UsageError(message: "ファイルを指定してください。") }
            return PackageFile(url: URL(filePath: path))
        }
    }

    /// 書類に続けて指定された ID。
    var ids: [ElementID] {
        get throws {
            guard positional.count > 1 else { throw UsageError(message: "ID を指定してください。") }
            return positional.dropFirst().map { ElementID($0) }
        }
    }

    /// ファイルの中身。`-` か省略なら標準入力。
    static func input(_ path: String?) throws -> Data {
        guard let path, path != "-" else { return FileHandle.standardInput.readDataToEndOfFile() }
        return try Data(contentsOf: URL(filePath: path))
    }
}
