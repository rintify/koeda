import AppKit

/// 画面下の道具箱。押した結果はレスポンダチェーンで `CanvasViewController` か書類に届く。
final class CanvasToolbar: FloatingPanel {
    private let textButton = ToolButton(
        symbol: "textformat", help: "テキストを追加 (T)", action: #selector(CanvasViewController.activateTextTool(_:)))
    private let zoomButton = ToolButton(
        title: "100%", help: "実際のサイズに戻す (⌘0)", action: #selector(CanvasViewController.zoomToActualSize(_:)))

    var isTextToolActive = false { didSet { textButton.isOn = isTextToolActive } }

    var zoom: CGFloat = 1 {
        didSet { if zoom != oldValue { zoomButton.title = "\(Int((zoom * 100).rounded()))%" } }
    }

    init() {
        super.init(spacing: 2, insets: 6)
        let separators = [NSBox(), NSBox()]
        separators.forEach { $0.boxType = .separator }
        let views: [NSView] = [
            ToolButton(
                symbol: "plus.rectangle", help: "セルを追加 (ダブルクリック)",
                action: #selector(CanvasViewController.addRootCell(_:))),
            textButton,
            ToolButton(symbol: "photo", help: "画像を追加", action: #selector(CanvasViewController.chooseImage(_:))),
            separators[0],
            ToolButton(symbol: "minus", help: "縮小 (⌘-)", action: #selector(CanvasViewController.zoomOut(_:))),
            zoomButton,
            ToolButton(symbol: "plus", help: "拡大 (⌘+)", action: #selector(CanvasViewController.zoomIn(_:))),
            ToolButton(
                symbol: "arrow.up.left.and.arrow.down.right", help: "全体を表示 (⌘1)",
                action: #selector(CanvasViewController.zoomToFit(_:))),
            separators[1],
            ToolButton(symbol: "sparkles", help: "AI で編集 (⇧⌘A)", action: #selector(MindMapDocument.editWithAI(_:))),
        ]
        views.forEach(stack.addArrangedSubview)
        separators.forEach { $0.heightAnchor.constraint(equalToConstant: 20).isActive = true }
        zoomButton.widthAnchor.constraint(equalToConstant: 52).isActive = true
    }
}

/// 指すと薄く色が付く、枠のないボタン。
private final class ToolButton: NSButton {
    var isOn = false { didSet { updateColors() } }
    private var isHovered = false { didSet { updateColors() } }

    convenience init(symbol: String, help: String, action: Selector) {
        self.init(help: help, action: action)
        let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: help)?.withSymbolConfiguration(configuration)
        imagePosition = .imageOnly
        widthAnchor.constraint(equalToConstant: 34).isActive = true
    }

    convenience init(title: String, help: String, action: Selector) {
        self.init(help: help, action: action)
        self.title = title
        font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    }

    private init(help: String, action: Selector) {
        super.init(frame: .zero)
        self.action = action
        toolTip = help
        setAccessibilityLabel(help)
        isBordered = false
        focusRingType = .none
        wantsLayer = true
        layer?.cornerRadius = 7
        heightAnchor.constraint(equalToConstant: 30).isActive = true
        updateColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) は使わない") }

    private func updateColors() {
        contentTintColor = isOn ? .white : NSColor(white: 0.12, alpha: 1)
        layer?.backgroundColor = isOn ? CanvasOverlay.accent.cgColor : CGColor(gray: 0, alpha: isHovered ? 0.06 : 0)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.activeInKeyWindow, .mouseEnteredAndExited], owner: self))
    }

    /// 標準の送り先は最前面のウインドウになる。設定画面などが前にあっても、必ず自分の書類へ届ける。
    override func sendAction(_ action: Selector?, to target: Any?) -> Bool {
        guard let action, target == nil else { return super.sendAction(action, to: target) }
        var responder = nextResponder
        while let current = responder {
            if current.responds(to: action) { return super.sendAction(action, to: current) }
            responder = current.nextResponder
        }
        if let document = window?.windowController?.document as? NSDocument, document.responds(to: action) {
            return super.sendAction(action, to: document)
        }
        return super.sendAction(action, to: nil)
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }
}
