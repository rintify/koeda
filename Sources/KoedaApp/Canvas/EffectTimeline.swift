import CoreGraphics
import Foundation
import KoedaModel
import KoedaScene

/// ある瞬間の演出。`CanvasView` はこれを描くだけ。
struct CanvasEffects {
    /// 消えていく要素。もう図にはないので、消える前の図から描く。
    struct Ghost {
        var scene: Scene
        var effects: [ElementID: ElementEffect]
    }

    var elements: [ElementID: ElementEffect] = [:]
    var ghosts: [Ghost] = []
    /// 行き先を示す矢印の伸び具合。
    var dropHint: CGFloat = 1
    /// ＋ボタンの大きさ。
    var addHandle: CGFloat = 1
}

/// 図の変化と選択から、要素ごとの演出を時間に沿って作る。
///
/// 位置の移動は `CanvasAnimator` が受け持つ。分けてあるので、追加した直後に文字を打ち始めても
/// 矢印は伸び続ける。時刻は外から渡すので、画面がなくても確かめられる。
struct EffectTimeline {
    private enum Timing {
        static let connector = 0.30
        static let popDelay = 0.12
        static let pop = 0.26
        static let vanish = 0.18
        static let recolor = 0.20
        static let handle = 0.18
        static let hint = 0.22
        /// まとめて増えたとき、親から子へ順に伸びていくように見せる間隔。
        static let depthStep = 0.09
        static let siblingStep = 0.025
        static let maximumDelay = 0.7
        /// 浮き上がりが目標に近づく速さ (時定数)。
        static let lift = 0.045
    }

    /// これより多い変化は、演出せずすぐ見せる。
    private static let maximumChanges = 400

    private struct Birth {
        var start: TimeInterval
        /// 親が替わっただけのセルは、矢印だけ伸ばす。
        var connectorOnly: Bool
    }

    private struct Vanishing {
        let scene: Scene
        let ids: [ElementID]
        let start: TimeInterval
    }

    private var births: [ElementID: Birth] = [:]
    private var vanishing: [Vanishing] = []
    private var recolors: [ElementID: (from: CellStyle, start: TimeInterval)] = [:]
    private var lifts: [ElementID: CGFloat] = [:]
    private var liftTargets: [ElementID: CGFloat] = [:]
    private var hint: (value: CanvasOverlay.DropHint, start: TimeInterval)?
    private var handle: (value: ElementID, start: TimeInterval)?
    private var lastAdvance: TimeInterval = 0

    // MARK: きっかけ

    mutating func sceneWillChange(from old: Scene, to new: Scene, at now: TimeInterval) {
        var delays: [ElementID: TimeInterval] = [:]
        var siblings: [ElementID: Int] = [:]
        for item in new.cells {
            guard let previous = old.cell(item.id) else {
                // 親は必ず先に来るので、親の遅れはもう決まっている。
                let order = item.parent.map { parent in
                    defer { siblings[parent, default: 0] += 1 }
                    return siblings[parent, default: 0]
                } ?? 0
                let parentDelay = item.parent.flatMap { delays[$0] }.map { $0 + Timing.depthStep } ?? 0
                delays[item.id] = min(parentDelay + Double(order) * Timing.siblingStep, Timing.maximumDelay)
                continue
            }
            if previous.parent != item.parent, item.parent != nil {
                births[item.id] = Birth(start: now, connectorOnly: true)
            }
            if previous.style != item.style {
                recolors[item.id] = (style(of: item.id, at: now) ?? previous.style, now)
            }
        }
        for note in new.notes where old.note(note.id) == nil { delays[note.id] = 0 }
        if delays.count <= Self.maximumChanges {
            for (id, delay) in delays { births[id] = Birth(start: now + delay, connectorOnly: false) }
        }

        let removed = old.cells.map(\.id).filter { new.cell($0) == nil } + old.notes.map(\.id).filter { new.note($0) == nil }
        if !removed.isEmpty, removed.count <= Self.maximumChanges {
            vanishing.append(Vanishing(scene: old, ids: removed, start: now))
        }
    }

    mutating func overlayDidChange(_ overlay: CanvasOverlay, at now: TimeInterval) {
        liftTargets = overlay.lifts
        if hint?.value != overlay.dropHint { hint = overlay.dropHint.map { ($0, now) } }
        if handle?.value != overlay.addHandle { handle = overlay.addHandle.map { ($0, now) } }
    }

    // MARK: 時間を進める

    /// 動いているものが残っていれば `true`。
    mutating func advance(to now: TimeInterval) -> Bool {
        let step = CGFloat(1 - exp(-min(max(now - lastAdvance, 0), 0.1) / Timing.lift))
        lastAdvance = now
        for id in Set(lifts.keys).union(liftTargets.keys) {
            let (current, target) = (lifts[id] ?? 0, liftTargets[id] ?? 0)
            let next = current + (target - current) * step
            lifts[id] = abs(target - next) < 0.01 ? (target == 0 ? nil : target) : next
        }
        births = births.filter { now < $0.value.start + max(Timing.connector, Timing.popDelay + Timing.pop) }
        vanishing.removeAll { now >= $0.start + Timing.vanish }
        recolors = recolors.filter { now < $0.value.start + Timing.recolor }
        return !births.isEmpty || !vanishing.isEmpty || !recolors.isEmpty || lifts != liftTargets
            || hint.map { now < $0.start + Timing.hint } ?? false
            || handle.map { now < $0.start + Timing.handle } ?? false
    }

    /// 動きを省き、すべて終わった状態にする。
    mutating func finish() {
        births = [:]
        vanishing = []
        recolors = [:]
        lifts = liftTargets
        hint?.start = -.infinity
        handle?.start = -.infinity
    }

    // MARK: その瞬間の見た目

    func effects(at now: TimeInterval, scene: Scene) -> CanvasEffects {
        var result = CanvasEffects()
        for (id, lift) in lifts { result.elements[id, default: .init()].lift = lift }
        for (id, birth) in births {
            let elapsed = now - birth.start
            result.elements[id, default: .init()].connector = Ease.out(elapsed / Timing.connector)
            guard !birth.connectorOnly else { continue }
            // ルートとテキストには矢印がないので、待たずに出す。
            let delay = scene.cell(id)?.parent == nil ? 0 : Timing.popDelay
            let progress = (elapsed - delay) / Timing.pop
            result.elements[id]!.scale = 0.6 + 0.4 * Ease.outBack(progress)
            result.elements[id]!.opacity = Ease.out(progress * 1.6)
        }
        for id in recolors.keys { result.elements[id, default: .init()].style = style(of: id, at: now, in: scene) }

        if !vanishing.isEmpty {
            let origins = scene.origins
            result.ghosts = vanishing.map { item in
                let progress = Ease.out((now - item.start) / Timing.vanish)
                var effect = ElementEffect()
                effect.connector = 1 - progress
                effect.opacity = 1 - progress
                effect.scale = 1 - 0.3 * progress
                // 残った親が動いても、縮む矢印が離れないようにする。
                return .init(
                    scene: item.scene.moved(from: origins, progress: 0),
                    effects: Dictionary(uniqueKeysWithValues: item.ids.map { ($0, effect) }))
            }
        }
        if let hint { result.dropHint = Ease.out((now - hint.start) / Timing.hint) }
        if let handle { result.addHandle = Ease.outBack((now - handle.start) / Timing.handle) }
        return result
    }

    private func style(of id: ElementID, at now: TimeInterval, in scene: Scene? = nil) -> CellStyle? {
        guard let recolor = recolors[id] else { return nil }
        guard let target = scene?.cell(id)?.style else { return recolor.from }
        return recolor.from.mixed(with: target, Ease.out((now - recolor.start) / Timing.recolor))
    }
}

/// 範囲外の値は両端に丸める。
enum Ease {
    static func out(_ value: Double) -> CGFloat { 1 - pow(1 - clamp(value), 3) }

    /// 少し行き過ぎてから戻る。
    static func outBack(_ value: Double) -> CGFloat {
        let (overshoot, x) = (1.9, clamp(value) - 1)
        return 1 + (overshoot + 1) * pow(x, 3) + overshoot * pow(x, 2)
    }

    private static func clamp(_ value: Double) -> Double { min(max(value, 0), 1) }
}
