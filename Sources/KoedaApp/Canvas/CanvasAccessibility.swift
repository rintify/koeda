import AppKit
import KoedaModel
import KoedaScene

/// 画面上のセルとテキストを、VoiceOver や画面を操作する AI から見えるようにする。
///
/// `accessibilityIdentifier` は `document.json` の ID と同じなので、画面とファイルを対応付けられる。
@MainActor
final class CanvasAccessibility {
    private unowned let canvas: CanvasView
    private var elements: [ElementID: Element] = [:]
    private let onPress: (ElementID) -> Void

    init(canvas: CanvasView, onPress: @escaping (ElementID) -> Void) {
        (self.canvas, self.onPress) = (canvas, onPress)
    }

    /// いま見えている要素。
    func children() -> [Any] {
        let scene = canvas.scene
        let visible = canvas.camera.toCanvas(canvas.bounds)
        let cells = scene.cells.lazy.filter { $0.frame.intersects(visible) }.map { item in
            (item.id, item.frame, item.text.map(Self.plainText) ?? "画像")
        }
        let notes = scene.notes.lazy.filter { $0.frame.intersects(visible) }.map { item in
            (item.id, item.frame, Self.plainText(item.text))
        }

        var current: [ElementID: Element] = [:]
        let result = (Array(cells) + Array(notes)).map { id, frame, label in
            // 同じ要素には同じオブジェクトを返す。読み上げ位置が失われないようにするため。
            let element = elements[id] ?? makeElement(id)
            element.setAccessibilityLabel(label)
            element.setAccessibilityFrame(NSAccessibility.screenRect(fromView: canvas, rect: canvas.camera.toView(frame)))
            element.setAccessibilitySelected(canvas.overlay.selection.contains(id))
            current[id] = element
            return element
        }
        elements = current
        return result
    }

    private func makeElement(_ id: ElementID) -> Element {
        let element = Element()
        element.setAccessibilityRole(.button)
        element.setAccessibilityEnabled(true)
        element.setAccessibilityRoleDescription(canvas.scene.cell(id) == nil ? "テキスト" : "セル")
        element.setAccessibilityIdentifier(id.rawValue)
        element.setAccessibilityParent(canvas)
        element.onPress = { [onPress] in onPress(id) }
        return element
    }

    private static func plainText(_ block: TextBlock) -> String { block.lines.map(\.text).joined() }

    private final class Element: NSAccessibilityElement {
        var onPress: (() -> Void)?
        override func accessibilityPerformPress() -> Bool {
            onPress?()
            return true
        }
    }
}
