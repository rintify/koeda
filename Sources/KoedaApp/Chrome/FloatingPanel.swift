import AppKit

/// キャンバスに浮かぶ白い丸角の板。
class FloatingPanel: NSView {
    let stack = NSStackView()

    /// 出し入れを動きで見せる。
    var isShown = true {
        didSet {
            guard isShown != oldValue else { return }
            let appearing = isShown
            if appearing { isHidden = false }
            let isInstant = window == nil || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            NSAnimationContext.runAnimationGroup { context in
                context.duration = isInstant ? 0 : appearing ? 0.16 : 0.1
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                animator().alphaValue = appearing ? 1 : 0
            } completionHandler: { [weak self] in
                // 消えている途中でまた出すことになったら、隠さない。
                MainActor.assumeIsolated {
                    if let self, !self.isShown { self.isHidden = true }
                }
            }
        }
    }

    // 消えていく途中の板で、クリックを受け取らない。
    override func hitTest(_ point: NSPoint) -> NSView? { isShown ? super.hitTest(point) : nil }

    init(spacing: CGFloat, insets: CGFloat) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = .white
        layer?.cornerRadius = 12
        layer?.borderWidth = 1
        layer?.borderColor = CGColor(gray: 0, alpha: 0.08)
        shadow = NSShadow()
        layer?.shadowColor = .black
        layer?.shadowOpacity = 0.14
        layer?.shadowRadius = 8
        layer?.shadowOffset = CGSize(width: 0, height: -2)

        stack.spacing = spacing
        stack.edgeInsets = NSEdgeInsets(top: insets, left: insets, bottom: insets, right: insets)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) は使わない") }

    // 板の上での操作がキャンバスに伝わらないようにする。
    override func mouseDown(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}
    override func resetCursorRects() { addCursorRect(bounds, cursor: .arrow) }
}
