import AppKit

final class CanvasWindowController: NSWindowController {
    init(store: MapStore) {
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 1200, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: true)
        // キャンバスが常に白なので、ウインドウもダークモードに合わせない。
        window.appearance = NSAppearance(named: .aqua)
        window.backgroundColor = .white
        window.titlebarAppearsTransparent = true
        window.minSize = CGSize(width: 480, height: 320)
        super.init(window: window)

        let canvas = CanvasViewController(store: store)
        window.contentViewController = canvas
        window.setContentSize(CGSize(width: 1200, height: 800))
        window.center()
        window.initialFirstResponder = canvas.canvas
        shouldCascadeWindows = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) は使わない") }
}
