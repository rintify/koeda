import Foundation
import KoedaModel
import KoedaStorage

/// 開いている書類の唯一の状態。変更は必ず `edit` を通り、自動的に Undo できるようになる。
@MainActor
final class MapStore {
    private(set) var map = MindMap()
    /// 読み込んだか、この起動中に加えた画像。Undo で戻せるよう、使われなくなっても残す。
    private(set) var assets: [String: Data] = [:]

    var undoManager: UndoManager?
    var onChange: (() -> Void)?
    /// Undo に積まない変更があったとき。書類を未保存にするために使う。
    var onCoalescedChange: (() -> Void)?

    private var coalescingKey: String?

    var package: MindMapPackage { MindMapPackage(map: map, assets: assets) }

    /// `coalescing` に同じ値を渡した連続する変更は、1 回の Undo でまとめて戻る。
    @discardableResult
    func edit<Result>(
        _ name: String, coalescing key: String? = nil, _ change: (inout MindMap) throws -> Result
    ) rethrows -> Result {
        var next = map
        let result = try change(&next)
        guard next != map else { return result }

        if let key, key == coalescingKey {
            map = next
            onCoalescedChange?()
            onChange?()
        } else {
            set(next, actionName: name)
            coalescingKey = key
        }
        return result
    }

    func endCoalescing() { coalescingKey = nil }

    func add(_ asset: ImageAsset) { assets[asset.name] = asset.data }

    func add(_ newAssets: [String: Data]) { assets.merge(newAssets) { current, _ in current } }

    /// ファイルを開いたとき。Undo の対象にしない。
    func load(_ package: MindMapPackage) {
        map = package.map
        assets = package.assets
        coalescingKey = nil
        onChange?()
    }

    /// AI や CLI がファイルを書き換えたとき。画面側の編集を失わないよう、取り消せるようにする。
    func adoptExternalChange(_ package: MindMapPackage) {
        add(package.assets)
        guard package.map != map else { return }
        set(package.map, actionName: "外部からの変更")
    }

    /// 位置が書かれていなかった要素を、いま表示している位置に固定する。内容は変わらないので Undo に積まない。
    func pinOrigins(_ origin: (ElementID) -> CGPoint?) { map.pinOrigins(origin) }

    private func set(_ next: MindMap, actionName: String) {
        let previous = map
        map = next
        coalescingKey = nil
        undoManager?.registerUndo(withTarget: self) { store in
            MainActor.assumeIsolated { store.set(previous, actionName: actionName) }
        }
        undoManager?.setActionName(actionName)
        onChange?()
    }
}
