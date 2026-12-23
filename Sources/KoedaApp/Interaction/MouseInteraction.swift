import AppKit
import KoedaModel

/// マウスを押してから離すまでの 1 つの操作。種類ごとに型を分け、`CanvasViewController` に分岐を溜めない。
@MainActor
protocol MouseInteraction: AnyObject {
    /// 端まで来たとき、キャンバスを自動で送るか。
    var autoscrolls: Bool { get }
    func dragged(to point: CGPoint, modifiers: NSEvent.ModifierFlags)
    func ended()
    func cancelled()
}

/// 操作からキャンバスへできること。
@MainActor
protocol InteractionHost: AnyObject {
    var canvas: CanvasView { get }
    var store: MapStore { get }
    var selection: Set<ElementID> { get set }
    /// 確定するまで `store` に書かない、操作中だけの変更。
    var preview: ((inout MindMap) throws -> Void)? { get set }
    func setCamera(_ camera: Camera)
    /// 図を最新の内容で作り直す。
    func refresh(animated: Bool)
}

/// キャンバスをつかんで動かす。
final class PanInteraction: MouseInteraction {
    let autoscrolls = false
    private unowned let host: InteractionHost
    private var last: CGPoint

    init(host: InteractionHost, start: CGPoint) {
        (self.host, last) = (host, start)
        host.canvas.cursor = .closedHand
    }

    func dragged(to point: CGPoint, modifiers: NSEvent.ModifierFlags) {
        var camera = host.canvas.camera
        camera.pan(by: CGSize(width: point.x - last.x, height: point.y - last.y))
        last = point
        host.setCamera(camera)
    }

    func ended() {}
    func cancelled() {}
}

/// 何もない場所からドラッグして囲んだものを選ぶ。
final class MarqueeInteraction: MouseInteraction {
    let autoscrolls = true
    private unowned let host: InteractionHost
    private let start: CGPoint
    private let initialSelection: Set<ElementID>

    init(host: InteractionHost, start: CGPoint) {
        self.host = host
        self.start = host.canvas.camera.toCanvas(start)
        initialSelection = host.selection
    }

    func dragged(to point: CGPoint, modifiers: NSEvent.ModifierFlags) {
        let end = host.canvas.camera.toCanvas(point)
        let rect = CGRect(x: start.x, y: start.y, width: end.x - start.x, height: end.y - start.y).standardized
        host.canvas.overlay.marquee = rect
        host.selection = initialSelection.union(host.canvas.scene.elements(in: rect))
    }

    func ended() { host.canvas.overlay.marquee = nil }

    func cancelled() {
        host.selection = initialSelection
        ended()
    }
}
