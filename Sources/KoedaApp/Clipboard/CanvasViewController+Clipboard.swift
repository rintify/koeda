import AppKit
import KoedaAutomation
import KoedaModel
import KoedaScene
import KoedaStorage

/// 新しく加えるものの行き先。
struct Placement {
    var target: DropTarget
    /// キャンバスに置くときの中心。
    var point: CGPoint
}

// MARK: - コピーと貼り付け

extension CanvasViewController {
    var defaultPlacement: Placement {
        Placement(target: anchorCell.map { .child(of: $0, index: .max) } ?? .canvas, point: viewCenter)
    }

    /// 何も選んでいなければ全体をコピーする。
    private var copiedPackage: MindMapPackage {
        let map = store.map
        let ids = selection.isEmpty ? Set(map.cells.keys).union(map.notes.map(\.id)) : selection
        let scene = canvas.scene
        return MindMapPackage(map: map.fragment(of: ids) { scene.frame(of: $0)?.origin }, assets: store.assets)
    }

    @objc func copy(_ sender: Any?) {
        guard !store.map.isEmpty else { return }
        ClipboardWriter.write(copiedPackage, to: pasteboard)
    }

    @objc func copyAsOutline(_ sender: Any?) {
        guard !store.map.isEmpty else { return }
        ClipboardWriter.write(text: Outline.render(copiedPackage.map), to: pasteboard)
    }

    @objc func cut(_ sender: Any?) {
        guard !selection.isEmpty else { return }
        copy(sender)
        delete(sender)
    }

    @objc func paste(_ sender: Any?) {
        switch ClipboardReader.read(pasteboard) {
        case .fragment(let package): insert(package, at: defaultPlacement)
        case .images(let images): insert(images, at: defaultPlacement)
        case .text(let text): insert(MindMapPackage(map: Outline.parse(text)), at: defaultPlacement)
        case nil: NSSound.beep()
        }
    }

    /// 切り出したマップを加える。木は行き先のセルの子になり、テキストは常にキャンバスに置く。
    func insert(_ package: MindMapPackage, at placement: Placement) {
        guard !package.map.isEmpty else { return NSSound.beep() }
        store.add(package.assets)
        let scene = SceneBuilder().build(package.map)
        // 画像や箇条書きには元の位置がないので、必ず指定の点に置く。
        let keepsNearOriginal = !package.map.hasUnplacedElements
        var fragment = package.map
        fragment.pinOrigins { scene.frame(of: $0)?.origin }

        do {
            let added = try store.edit("ペースト") { map -> [ElementID] in
                guard case .child(let parent, let index) = placement.target else {
                    let offset = (keepsNearOriginal ? offsetNearOriginal(for: scene.bounds) : nil)
                        ?? CGVector(dx: placement.point.x - scene.bounds.midX, dy: placement.point.y - scene.bounds.midY)
                    return map.insert(fragment, offset: offset)
                }
                let cells = try map.insertTrees(of: fragment, under: parent, at: index)
                let notes = fragment.fragment(of: fragment.notes.map(\.id)) { fragment.note($0)?.origin }
                return cells + map.insert(notes, offset: CGVector(dx: 24, dy: 24))
            }
            selection = Set(added)
            if let first = added.first { reveal(first) }
        } catch {
            NSSound.beep()
        }
    }

    /// コピー元が見えているときは、そのすぐ下に置く。見えていなければ `nil`。
    private func offsetNearOriginal(for bounds: CGRect) -> CGVector? {
        let isVisible = canvas.camera.toCanvas(canvas.bounds).contains(bounds)
        guard isVisible, !canvas.scene.elements(in: bounds).isEmpty else { return nil }
        return CGVector(dx: 0, dy: bounds.height + canvas.scene.theme.treeGap)
    }

    /// 画像 1 枚を 1 セルにする。
    func insert(_ images: [ImageAsset], at placement: Placement) {
        guard !images.isEmpty else { return NSSound.beep() }
        images.forEach(store.add)
        var fragment = MindMap()
        for image in images { _ = try? fragment.addRoot(CellContent(image: image.reference), at: nil) }
        insert(MindMapPackage(map: fragment), at: placement)
    }
}

// MARK: - ドロップ

extension CanvasViewController {
    func dropUpdated(_ info: NSDraggingInfo, at point: CGPoint) -> NSDragOperation {
        guard ClipboardReader.hasImages(info.draggingPasteboard) else { return [] }
        let resolver = DropTargetResolver(scene: canvas.scene)
        let target = resolver.target(at: canvas.camera.toCanvas(point))
        if case .child(let parent, _) = target, let line = resolver.indicator(for: target) {
            canvas.overlay.dropHint = .init(parent: parent, line: line)
        } else {
            canvas.overlay.dropHint = nil
        }
        return .copy
    }

    func dropExited() { canvas.overlay.dropHint = nil }

    func performDrop(_ info: NSDraggingInfo, at point: CGPoint) -> Bool {
        dropExited()
        finishEditing()
        let position = canvas.camera.toCanvas(point)
        let placement = Placement(target: DropTargetResolver(scene: canvas.scene).target(at: position), point: position)
        view.window?.makeKeyAndOrderFront(nil)
        NSApp.activate()

        let images = ClipboardReader.readImages(info.draggingPasteboard)
        if !images.isEmpty {
            insert(images, at: placement)
            return true
        }
        return ClipboardReader.receivePromisedImages(info.draggingPasteboard) { [weak self] image in
            self?.insert([image], at: placement)
        }
    }
}
