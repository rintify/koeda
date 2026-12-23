import Foundation
import KoedaModel
import KoedaScene
import KoedaStorage

/// ディスク上の `.koeda` を安全に書き換える。
///
/// ファイルコーディネーションを使うので、アプリで開いている最中でも、
/// アプリ側の未保存の変更を先に書き出させてから読み、書いた結果はアプリに反映される。
public struct PackageFile {
    public let url: URL

    public init(url: URL) { self.url = url }

    public var exists: Bool { FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) }

    public func read() throws -> MindMapPackage {
        try coordinate { coordinator, error, run in
            coordinator.coordinate(readingItemAt: url, options: [], error: error) { url in
                run { try MindMapPackage(contentsOf: url) }
            }
        }
    }

    public func create(_ package: MindMapPackage) throws {
        guard !exists else { throw EditCommandError("\(url.lastPathComponent) はすでにあります。") }
        try coordinate { coordinator, error, run in
            coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: error) { url in
                run { try package.withPinnedOrigins().write(to: url) }
            }
        }
    }

    /// 読み込み・変更・書き込みを、ほかのプログラムに割り込まれない 1 つの処理として行う。
    public func update<Result>(_ change: (inout MindMapPackage) throws -> Result) throws -> Result {
        try withoutActuallyEscaping(change) { change in
            try coordinate { coordinator, error, run in
                coordinator.coordinate(
                    readingItemAt: url, options: [], writingItemAt: url, options: .forReplacing, error: error
                ) { readingURL, writingURL in
                    run {
                        var package = try MindMapPackage(contentsOf: readingURL)
                        let result = try change(&package)
                        try package.withPinnedOrigins().write(to: writingURL)
                        return result
                    }
                }
            }
        }
    }

    private func coordinate<Result>(
        _ body: (NSFileCoordinator, NSErrorPointer, (() throws -> Result) -> Void) -> Void
    ) throws -> Result {
        var result: Swift.Result<Result, Error>?
        var coordinationError: NSError?
        body(NSFileCoordinator(), &coordinationError) { work in result = Swift.Result(catching: work) }
        if let coordinationError { throw coordinationError }
        guard let result else { throw EditCommandError("\(url.lastPathComponent) を開けません。") }
        return try result.get()
    }
}

extension MindMapPackage {
    /// 位置を省いて追加した木とテキストを、自動配置の結果に固定する。
    func withPinnedOrigins() -> MindMapPackage {
        guard map.hasUnplacedElements else { return self }
        let origins = SceneBuilder().build(map).origins
        var result = self
        result.map.pinOrigins { origins[$0] }
        return result
    }
}
