import AppKit
import KoedaModel
import KoedaScene
import KoedaStorage
import UniformTypeIdentifiers

/// メニュー・キーボード・ツールバーから呼ばれる命令。
extension CanvasViewController: NSMenuItemValidation {
    private var selectedCells: [ElementID] { store.map.topmostCells(in: selection) }

    /// 追加や貼り付けの基準になるセル。1 つだけ選んでいるときに限る。
    var anchorCell: ElementID? {
        selection.count == 1 ? selection.first.flatMap { store.map.cells[$0]?.id } : nil
    }

    var viewCenter: CGPoint {
        canvas.camera.toCanvas(CGPoint(x: canvas.bounds.midX, y: canvas.bounds.midY))
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(addChildCell), #selector(addSiblingCell):
            return anchorCell != nil
        case #selector(editSelection):
            return selection.count == 1
        case #selector(moveSelectionUp), #selector(moveSelectionDown):
            return anchorCell.flatMap { store.map.siblingIndex(of: $0) } != nil
        case #selector(cut), #selector(delete), #selector(duplicateSelection):
            return !selection.isEmpty
        case #selector(copy(_:)), #selector(copyAsOutline):
            return !store.map.isEmpty
        case #selector(applyPresetColor), #selector(showColorPanel):
            if let name = item.representedObject as? String {
                let colors = Set(selection.compactMap { store.map.cells[$0]?.content.color.string })
                item.state = colors == [name] ? .on : .off
            }
            return !selectedCells.isEmpty
        case #selector(enlargeImage), #selector(shrinkImage), #selector(resetImageSize(_:)):
            return !selectedImages.isEmpty
        default:
            return true
        }
    }

    // MARK: 追加

    func addChild(to parent: ElementID) {
        beginInserting("子セルを追加") { map, id in try map.addChild(CellContent(), to: parent, id: id) }
    }

    func addRoot(centeredAt point: CGPoint) {
        let theme = canvas.scene.theme
        let height = theme.cellText.lineHeight + theme.cellPadding.height * 2
        let origin = CGPoint(x: point.x - theme.cellMinWidth / 2, y: point.y - height / 2)
        beginInserting("セルを追加") { map, id in try map.addRoot(CellContent(), at: origin, id: id) }
    }

    func addNote(at point: CGPoint) {
        let origin = CGPoint(x: point.x, y: point.y - canvas.scene.theme.noteText.lineHeight / 2)
        beginInserting("テキストを追加") { map, id in try map.addNote("", at: origin, id: id) }
    }

    @objc func addRootCell(_ sender: Any?) {
        finishEditing()
        // 画面の中央が埋まっていれば、重ならないところまで下へずらす。
        var point = viewCenter
        while canvas.scene.element(at: point) != nil { point.y += canvas.scene.theme.treeGap }
        addRoot(centeredAt: point)
    }

    @objc func addChildCell(_ sender: Any?) {
        guard let anchorCell else { return NSSound.beep() }
        addChild(to: anchorCell)
    }

    /// ルートには兄弟がないので、子を加える。
    @objc func addSiblingCell(_ sender: Any?) {
        guard let anchorCell else { return NSSound.beep() }
        guard let parent = store.map.cells[anchorCell]?.parent, let index = store.map.siblingIndex(of: anchorCell)
        else { return addChild(to: anchorCell) }
        beginInserting("セルを追加") { map, id in
            try map.addChild(CellContent(), to: parent, at: index + 1, id: id)
        }
    }

    @objc func activateTextTool(_ sender: Any?) {
        finishEditing()
        tool = tool == .text ? .select : .text
        updateAddHandle()
    }

    @objc func chooseImage(_ sender: Any?) {
        finishEditing()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        guard let window = view.window else { return }
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let self else { return }
            let images = panel.urls.compactMap { try? Data(contentsOf: $0) }.compactMap(ImageAsset.init(data:))
            self.insert(images, at: self.defaultPlacement)
        }
    }

    // MARK: 編集

    @objc func editSelection(_ sender: Any?) {
        if let id = selection.first, selection.count == 1 { beginEditing(id) }
    }

    @objc func delete(_ sender: Any?) {
        guard !selection.isEmpty else { return }
        let next = selectionAfterDeleting()
        store.edit("削除") { $0.remove(selection) }
        selection = next.map { [$0] } ?? []
    }

    /// 続けてキーボードで操作できるよう、削除後は隣の兄弟か親を選ぶ。
    private func selectionAfterDeleting() -> ElementID? {
        guard let last = selectedCells.last, let parent = store.map.cells[last]?.parent else { return nil }
        let siblings = store.map.cells[parent]!.children
        let remaining = siblings.filter { !selection.contains($0) }
        guard let index = siblings.firstIndex(of: last), !remaining.isEmpty else { return parent }
        return siblings[index...].first(where: remaining.contains) ?? remaining.last
    }

    override func selectAll(_ sender: Any?) {
        selection = Set(store.map.cells.keys).union(store.map.notes.map(\.id))
    }

    @objc func duplicateSelection(_ sender: Any?) {
        guard !selection.isEmpty else { return }
        let scene = canvas.scene
        let added = store.edit("複製") { map -> [ElementID] in
            var added: [ElementID] = []
            for id in selectedCells {
                let copy = map.fragment(of: [id]) { scene.frame(of: $0)?.origin }
                if let parent = map.cells[id]?.parent, let index = map.siblingIndex(of: id) {
                    added += (try? map.insertTrees(of: copy, under: parent, at: index + 1)) ?? []
                } else {
                    let height = map.subtree(of: id).compactMap(scene.frame).reduce(CGRect.null) { $0.union($1) }.height
                    added += map.insert(copy, offset: CGVector(dx: 0, dy: height + scene.theme.treeGap))
                }
            }
            let notes = map.fragment(of: map.notes.map(\.id).filter(selection.contains)) { scene.frame(of: $0)?.origin }
            return added + map.insert(notes, offset: CGVector(dx: 24, dy: 24))
        }
        selection = Set(added)
    }

    @objc func moveSelectionUp(_ sender: Any?) { moveSelection(by: -1) }
    @objc func moveSelectionDown(_ sender: Any?) { moveSelection(by: 1) }

    private func moveSelection(by step: Int) {
        guard let anchorCell, let parent = store.map.cells[anchorCell]?.parent,
            let index = store.map.siblingIndex(of: anchorCell), index + step >= 0
        else { return }
        try? store.edit("並べ替え") { try $0.move([anchorCell], under: parent, at: index + step) }
    }

    // MARK: 画像の大きさ

    private var selectedImages: [ElementID] { selection.filter { store.map.cells[$0]?.content.image != nil } }

    @objc func enlargeImage(_ sender: Any?) { scaleImages(by: 1.25) }
    @objc func shrinkImage(_ sender: Any?) { scaleImages(by: 0.8) }
    @objc func resetImageSize(_ sender: Any?) { resetImageSize(of: selectedImages) }

    func resetImageSize(of ids: [ElementID]) {
        try? store.edit("画像の大きさ") { map in try ids.forEach { try map.setImageWidth(nil, of: $0) } }
    }

    private func scaleImages(by factor: CGFloat) {
        let range = canvas.scene.theme.imageWidthRange
        try? store.edit("画像の大きさ") { map in
            for id in selectedImages {
                guard let width = canvas.scene.cell(id)?.image?.frame.width else { continue }
                try map.setImageWidth(min(max((width * factor).rounded(), range.lowerBound), range.upperBound), of: id)
            }
        }
    }

    // MARK: 色

    func setColor(_ color: CellColor, coalescing: Bool = false) {
        let cells = selection.filter { store.map.cells[$0] != nil }
        try? store.edit("色の変更", coalescing: coalescing ? "color" : nil) { map in
            for id in cells { try map.updateCell(id) { $0.color = color } }
        }
        layoutFloatingViews()
    }

    @objc func applyPresetColor(_ sender: NSMenuItem) {
        if let name = sender.representedObject as? String, let color = CellColor(string: name) { setColor(color) }
    }

    @objc func showColorPanel(_ sender: Any?) {
        guard let first = selectedCells.first, let color = store.map.cells[first]?.content.color else { return }
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.setTarget(nil)
        panel.color = NSColor(cgColor: canvas.scene.theme.style(for: color).fill.cgColor) ?? .white
        panel.setTarget(self)
        panel.setAction(#selector(colorPanelDidChange(_:)))
        panel.orderFront(nil)
    }

    @objc private func colorPanelDidChange(_ panel: NSColorPanel) {
        guard let color = panel.color.usingColorSpace(.sRGB) else { return }
        func byte(_ value: CGFloat) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
        let rgb = RGB(red: byte(color.redComponent), green: byte(color.greenComponent), blue: byte(color.blueComponent))
        setColor(.custom(rgb), coalescing: true)
    }

    // MARK: 表示

    @objc func zoomIn(_ sender: Any?) { zoomAroundCenter(by: 1.25) }
    @objc func zoomOut(_ sender: Any?) { zoomAroundCenter(by: 0.8) }
    @objc func zoomToActualSize(_ sender: Any?) { zoomAroundCenter { _ in 1 } }
    @objc func zoomToFit(_ sender: Any?) { zoomToFitContent(animated: true) }

    private func zoomAroundCenter(by factor: CGFloat) {
        zoomAroundCenter { $0 * factor }
    }

    private func zoomAroundCenter(_ zoom: (CGFloat) -> CGFloat) {
        let center = CGPoint(x: canvas.bounds.midX, y: canvas.bounds.midY)
        moveCamera { $0.zoom(to: zoom($0.zoom), around: center) }
    }

    func contextMenu(at point: CGPoint) -> NSMenu? {
        finishEditing()
        if let id = canvas.scene.element(at: canvas.camera.toCanvas(point)) {
            if !selection.contains(id) { selection = [id] }
        } else {
            selection = []
        }
        let menu = NSMenu()
        menu.addItem(withTitle: "コピー (Figma に貼り付け可)", action: #selector(copy(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "箇条書きとしてコピー", action: #selector(copyAsOutline), keyEquivalent: "")
        menu.addItem(withTitle: "ペースト", action: #selector(paste(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "文字を編集", action: #selector(editSelection), keyEquivalent: "")
        if !selectedImages.isEmpty {
            menu.addItem(withTitle: "画像の大きさを元に戻す", action: #selector(resetImageSize(_:)), keyEquivalent: "")
        }
        menu.addItem(withTitle: "複製", action: #selector(duplicateSelection), keyEquivalent: "")
        menu.addItem(withTitle: "削除", action: #selector(delete(_:)), keyEquivalent: "")
        return menu
    }
}
