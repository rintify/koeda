import AppKit

/// キャンバスに浮かぶ白い丸角の板。
class FloatingPanel: NSView {
    let stack = NSStackView()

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
