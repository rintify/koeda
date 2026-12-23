import CoreGraphics
import KoedaModel

/// `MindMap` を `Scene` に変える唯一の場所。
public final class SceneBuilder {
    public let theme: Theme
    private let typesetter = Typesetter()
    private let layout: LayoutEngine

    public init(theme: Theme = .standard, layout: LayoutEngine? = nil) {
        self.theme = theme
        self.layout = layout ?? RightwardTreeLayout(theme: theme)
    }

    public func build(_ map: MindMap) -> Scene {
        var sizes: [ElementID: CGSize] = [:]
        sizes.reserveCapacity(map.cells.count + map.notes.count)
        var cells: [Scene.CellItem] = []
        cells.reserveCapacity(map.cells.count)

        for id in map.cellsInOrder {
            let item = makeCell(map.cells[id]!)
            sizes[id] = item.frame.size
            cells.append(item)
        }
        var notes = map.notes.map(makeNote)
        for note in notes { sizes[note.id] = note.frame.size }

        let origins = layout.origins(for: map, sizes: sizes)
        for index in cells.indices { cells[index].frame.origin = origins[cells[index].id] ?? .zero }
        for index in notes.indices { notes[index].frame.origin = origins[notes[index].id] ?? .zero }
        return Scene(theme: theme, cells: cells, notes: notes)
    }

    private func makeCell(_ cell: Cell) -> Scene.CellItem {
        let content = cell.content
        let imageSize = content.image.map(displaySize)
        let hasText = !content.text.isEmpty || content.image == nil
        let text = hasText
            ? typesetter.typeset(content.text, style: theme.cellText, maxWidth: theme.cellMaxTextWidth) : nil

        // 上から 画像 → 文字 の順に積む。
        var size = CGSize.zero
        if let imageSize {
            size.width = imageSize.width + theme.imagePadding * 2
            size.height = imageSize.height + theme.imagePadding * 2
        }
        if let text {
            size.width = max(size.width, text.size.width + theme.cellPadding.width * 2, theme.cellMinWidth)
        }
        let textFrame = text.map { text in
            CGRect(
                x: theme.cellPadding.width, y: imageSize == nil ? theme.cellPadding.height : size.height,
                width: size.width - theme.cellPadding.width * 2, height: text.size.height)
        } ?? .zero
        if text != nil { size.height = textFrame.maxY + theme.cellPadding.height }

        let image = content.image.flatMap { reference in
            imageSize.map { imageSize in
                let x = (size.width - imageSize.width) / 2
                return (reference, CGRect(origin: CGPoint(x: x, y: theme.imagePadding), size: imageSize))
            }
        }
        return Scene.CellItem(
            id: cell.id, parent: cell.parent, frame: CGRect(origin: .zero, size: size),
            style: theme.style(for: content.color), text: text, textFrame: textFrame, image: image)
    }

    private func makeNote(_ note: Note) -> Scene.NoteItem {
        let text = typesetter.typeset(note.text, style: theme.noteText, maxWidth: theme.noteMaxWidth)
        let size = CGSize(width: max(text.size.width, theme.noteText.size), height: text.size.height)
        return Scene.NoteItem(id: note.id, frame: CGRect(origin: .zero, size: size), color: theme.noteColor, text: text)
    }

    private func displaySize(_ image: ImageReference) -> CGSize {
        guard let width = image.displayWidth, image.size.width > 0, image.size.height > 0 else { return fit(image.size) }
        let range = theme.imageWidthRange
        let clamped = min(max(width, range.lowerBound), range.upperBound)
        return CGSize(width: clamped, height: max(clamped * image.size.height / image.size.width, 1))
    }

    private func fit(_ size: CGSize) -> CGSize {
        guard size.width > 0, size.height > 0 else { return CGSize(width: 1, height: 1) }
        let scale = min(theme.imageMaxSize.width / size.width, theme.imageMaxSize.height / size.height, 1)
        return CGSize(width: max(size.width * scale, 1), height: max(size.height * scale, 1))
    }
}
