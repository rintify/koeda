import AppKit
import KoedaModel
import KoedaScene

/// 画像セルの角をつかんで大きさを変える。縦横比は保つ。
final class ResizeImageInteraction: MouseInteraction {
    let autoscrolls = false

    private static let snapDistance: CGFloat = 7

    private unowned let host: InteractionHost
    private let id: ElementID
    private let startX: CGFloat
    private let startWidth: CGFloat
    /// 吸い付く幅と、その幅の画像。元画像の大きさにも吸い付く。
    private let candidates: [CGFloat: Set<ElementID>]
    private var width: CGFloat?
    private var wasSnapped = false

    /// 画像のないセルでは `nil`。
    init?(host: InteractionHost, id: ElementID, start: CGPoint) {
        let scene = host.canvas.scene
        guard let image = scene.cell(id)?.image else { return nil }
        self.host = host
        self.id = id
        startX = host.canvas.camera.toCanvas(start).x
        startWidth = image.frame.width
        var candidates: [CGFloat: Set<ElementID>] = [image.reference.size.width: []]
        for item in scene.cells where item.id != id {
            if let other = item.image { candidates[other.frame.width, default: []].insert(item.id) }
        }
        self.candidates = candidates
        host.canvas.cursor = .resizeLeftRight
    }

    func dragged(to point: CGPoint, modifiers: NSEvent.ModifierFlags) {
        let camera = host.canvas.camera
        let range = host.canvas.scene.theme.imageWidthRange
        var width = min(max(startWidth + camera.toCanvas(point).x - startX, range.lowerBound), range.upperBound)
        var matches: Set<ElementID>?
        if !modifiers.contains(.command),
            let nearest = candidates.keys.min(by: { abs($0 - width) < abs($1 - width) }),
            range.contains(nearest), abs(nearest - width) * camera.zoom <= Self.snapDistance {
            width = nearest
            matches = candidates[nearest]
        }
        if matches == nil { width = width.rounded() }
        if matches != nil, !wasSnapped { Haptics.align() }
        wasSnapped = matches != nil

        self.width = width
        host.preview = { [id] in try $0.setImageWidth(width, of: id) }
        host.refresh(animated: false)
        let size = host.canvas.scene.cell(id)?.image?.frame.size ?? .zero
        host.canvas.overlay.resize = .init(id: id, size: size, matches: matches ?? [])
    }

    func ended() {
        let width = width
        cancelled()
        guard let width else { return }
        try? host.store.edit("画像の大きさ") { try $0.setImageWidth(width, of: id) }
    }

    func cancelled() {
        host.preview = nil
        host.canvas.overlay.resize = nil
        host.refresh(animated: false)
    }
}

/// トラックパッドに返す手応え。
enum Haptics {
    static func align() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .drawCompleted)
    }
}
