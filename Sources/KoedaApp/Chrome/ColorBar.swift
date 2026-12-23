import AppKit
import KoedaModel
import KoedaScene

/// セルを選んでいる間だけ出る色の一覧。セルが密に並ぶので、隣を隠さないようツールバーの上に固定する。
final class ColorBar: FloatingPanel {
    var onPick: ((CellColor) -> Void)?
    var onCustom: (() -> Void)?

    /// 選んだセルに共通の色。ばらばらなら `nil`。
    var current: CellColor? {
        didSet {
            guard current != oldValue else { return }
            for swatch in swatches { swatch.isCurrent = swatch.color == current }
            if case .custom = current { customSwatch.isCurrent = true } else { customSwatch.isCurrent = false }
        }
    }

    private var swatches: [Swatch] = []
    private lazy var customSwatch = Swatch(color: nil) { [weak self] in self?.onCustom?() }

    init(theme: Theme = .standard) {
        super.init(spacing: 5, insets: 7)
        swatches = CellColor.Preset.allCases.map { preset in
            let color = CellColor.preset(preset)
            let swatch = Swatch(color: color, style: theme.style(for: color)) { [weak self] in self?.onPick?(color) }
            swatch.toolTip = preset.title
            swatch.setAccessibilityLabel("色: \(preset.title)")
            return swatch
        }
        customSwatch.toolTip = "ほかの色…"
        customSwatch.setAccessibilityLabel("ほかの色")
        (swatches + [customSwatch]).forEach(stack.addArrangedSubview)
    }
}

/// 丸い色見本。`color` が `nil` なら、自由に選ぶための虹色になる。
private final class Swatch: NSButton {
    let color: CellColor?
    var isCurrent = false { didSet { needsDisplay = true } }
    private let style: CellStyle?
    private let onClick: () -> Void

    init(color: CellColor?, style: CellStyle? = nil, onClick: @escaping () -> Void) {
        (self.color, self.style, self.onClick) = (color, style, onClick)
        super.init(frame: .zero)
        title = ""
        isBordered = false
        focusRingType = .none
        target = self
        action = #selector(click)
        widthAnchor.constraint(equalToConstant: 24).isActive = true
        heightAnchor.constraint(equalToConstant: 24).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) は使わない") }

    @objc private func click() { onClick() }

    override func draw(_ dirtyRect: NSRect) {
        let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: 3.5, dy: 3.5))
        if let style {
            NSColor(cgColor: style.fill.cgColor)?.setFill()
            circle.fill()
            NSColor(cgColor: style.stroke.cgColor)?.setStroke()
            circle.lineWidth = 1
            circle.stroke()
        } else {
            drawHueWheel(in: circle.bounds)
        }
        if isCurrent {
            let check = NSBezierPath()
            let center = CGPoint(x: bounds.midX, y: bounds.midY)
            let down: CGFloat = isFlipped ? 1 : -1
            check.move(to: CGPoint(x: center.x - 3.5, y: center.y))
            check.line(to: CGPoint(x: center.x - 1, y: center.y + 2.5 * down))
            check.line(to: CGPoint(x: center.x + 3.5, y: center.y - 2.5 * down))
            check.lineWidth = 2
            check.lineCapStyle = .round
            check.lineJoinStyle = .round
            CanvasOverlay.accent.setStroke()
            check.stroke()
        }
    }

    private func drawHueWheel(in rect: CGRect) {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let steps = 24
        for step in 0..<steps {
            let wedge = NSBezierPath()
            wedge.move(to: center)
            // 継ぎ目が見えないよう、次の色と少し重ねる。
            wedge.appendArc(
                withCenter: center, radius: rect.width / 2,
                startAngle: CGFloat(step) * 360 / CGFloat(steps), endAngle: CGFloat(step + 1) * 360 / CGFloat(steps) + 1)
            wedge.close()
            NSColor(hue: CGFloat(step) / CGFloat(steps), saturation: 0.6, brightness: 1, alpha: 1).setFill()
            wedge.fill()
        }
    }
}
