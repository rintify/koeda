import AppKit
import KoedaModel
import KoedaScene

/// 図・カメラ・演出を、いま見えている状態から次の状態へなめらかに移す。
@MainActor
final class CanvasAnimator: NSObject {
    private struct Transition {
        let origins: [ElementID: CGPoint]
        let scene: Scene
        /// 途中で利用者がスクロールしたら、カメラだけ動かすのをやめる。
        var camera: (from: Camera, to: Camera)?
        let start: CFTimeInterval
    }

    private static let duration: CFTimeInterval = 0.24

    private unowned let canvas: CanvasView
    private let onFrame: () -> Void
    private var transition: Transition?
    private var timeline = EffectTimeline()
    private var displayLink: CADisplayLink?

    init(canvas: CanvasView, onFrame: @escaping () -> Void) {
        self.canvas = canvas
        self.onFrame = onFrame
    }

    /// 動きが終わったあとの状態。操作の判定にはこちらを使う。
    var finalCamera: Camera { transition?.camera?.to ?? canvas.camera }

    private var canAnimate: Bool {
        canvas.window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    func show(_ scene: Scene, camera: Camera? = nil, animated: Bool) {
        let camera = camera ?? finalCamera
        guard animated, canAnimate else {
            // 演出は止めない。追加した直後に打ち始めても、矢印は最後まで伸びる。
            transition = nil
            canvas.scene = scene
            canvas.camera = camera
            onFrame()
            return
        }
        let now = CACurrentMediaTime()
        timeline.sceneWillChange(from: canvas.scene, to: scene, at: now)
        transition = Transition(
            origins: canvas.scene.origins, scene: scene, camera: (canvas.camera, camera), start: now)
        run()
    }

    /// 選択や案内が変わったとき。
    func overlayDidChange() {
        timeline.overlayDidChange(canvas.overlay, at: CACurrentMediaTime())
        if canAnimate {
            startDisplayLink()
        } else {
            timeline.finish()
            canvas.effects = timeline.effects(at: CACurrentMediaTime(), scene: canvas.scene)
        }
    }

    /// 利用者の操作でカメラを直接動かす。
    func setCamera(_ camera: Camera) {
        transition?.camera = nil
        canvas.camera = camera
        onFrame()
    }

    private func run() {
        startDisplayLink()
        tick()
    }

    private func startDisplayLink() {
        guard displayLink == nil else { return }
        // 止まっていた間の時間を、最初のコマで一気に進めない。
        _ = timeline.advance(to: CACurrentMediaTime() - 1 / 60)
        displayLink = canvas.displayLink(target: self, selector: #selector(tick))
        displayLink?.add(to: .main, forMode: .common)
    }

    /// 1 コマ進める。ふだんは画面の更新に合わせて呼ばれる。
    @objc func tick() {
        let now = CACurrentMediaTime()
        if let transition {
            let elapsed = min((now - transition.start) / Self.duration, 1)
            let progress = Ease.out(elapsed)
            canvas.scene = elapsed >= 1
                ? transition.scene : transition.scene.moved(from: transition.origins, progress: progress)
            if let camera = transition.camera {
                canvas.camera = elapsed >= 1 ? camera.to : camera.from.interpolated(to: camera.to, progress: progress)
            }
            if elapsed >= 1 { self.transition = nil }
        }
        let isActive = timeline.advance(to: now)
        canvas.effects = timeline.effects(at: now, scene: canvas.scene)
        if transition == nil, !isActive {
            displayLink?.invalidate()
            displayLink = nil
        }
        onFrame()
    }
}
