import AppKit
import KoedaScene

/// セルの上に重ねる文字入力欄。表示用の描画と同じフォント・行送りにして、編集の前後で文字が動かないようにする。
@MainActor
final class InlineEditor: NSObject, NSTextViewDelegate, NSLayoutManagerDelegate {
    enum Ending { case finished, addChild, addSibling }

    /// 入力欄の見た目と場所。座標はキャンバス座標。
    struct Placement {
        var textFrame: CGRect
        var elementFrame: CGRect
        var maxTextWidth: CGFloat
        var style: TextStyle
        var color: NSColor
    }

    var onTextChange: ((String) -> Void)?
    var onEnd: ((Ending) -> Void)?

    /// 行の位置を決められる TextKit 1 を使う。
    private let textView = EditorTextView(usingTextLayoutManager: false)
    private let textUndoManager = UndoManager()
    private var appliedZoom: CGFloat = 0
    private var lineHeight: CGFloat = 0
    private var baseline: CGFloat = 0

    override init() {
        super.init()
        textView.delegate = self
        textView.onMarkedTextChange = { [weak self] in self?.markedTextDidChange() }
        textView.onCommandReturn = { [weak self] in self?.onEnd?(.addSibling) }
        textView.layoutManager?.delegate = self
        textView.drawsBackground = false
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.insertionPointColor = CanvasOverlay.accent
        textView.focusRingType = .none
        textView.selectedTextAttributes = [.backgroundColor: CanvasOverlay.accent.withAlphaComponent(0.16)]
        // 書いたとおりに残す。
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.setAccessibilityIdentifier("inline-editor")
    }

    var isActive: Bool { textView.superview != nil }

    /// `replacing` に渡したキー入力は、元の文字をすべて置き換える最初の 1 文字になる。
    func begin(in view: NSView, text: String, placement: Placement, camera: Camera, replacing event: NSEvent?) {
        textUndoManager.removeAllActions()
        appliedZoom = 0
        textView.string = text
        view.addSubview(textView)
        update(placement, camera: camera)
        view.window?.makeFirstResponder(textView)
        if let event {
            // 変換を始められるよう、文字を直接入れずにキー入力として渡す。
            textView.selectAll(nil)
            textView.keyDown(with: event)
        } else {
            // 全部を選ぶと、続けて改行しただけで元の文字が消えてしまう。
            textView.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
        }
    }

    func insertNewline() { textView.insertText("\n", replacementRange: textView.selectedRange()) }

    func update(_ placement: Placement, camera: Camera) {
        guard isActive else { return }
        if appliedZoom != camera.zoom {
            appliedZoom = camera.zoom
            applyAttributes(placement, zoom: camera.zoom)
        }
        let text = camera.toView(placement.textFrame)
        let width = placement.maxTextWidth * camera.zoom + 2
        let x = placement.style.alignment == .center ? text.midX - width / 2 : text.minX
        textView.frame = CGRect(x: x, y: text.minY, width: width, height: max(text.height, 1))
        textView.clickableArea = camera.toView(placement.elementFrame)
    }

    /// 変換中の文字を、見えているまま確定する。入力を終える前に呼ぶ。
    func commitMarkedText() {
        guard isActive, textView.hasMarkedText() else { return }
        textView.unmarkText()
        textView.inputContext?.discardMarkedText()
        onTextChange?(textView.string)
    }

    private func markedTextDidChange() {
        guard isActive else { return }
        onTextChange?(textView.string)
        // セルが広がって文字の位置が動く。変換候補の窓も付いてこさせる。
        textView.inputContext?.invalidateCharacterCoordinates()
    }

    func end() {
        guard isActive else { return }
        let window = textView.window
        let canvas = textView.superview
        textView.removeFromSuperview()
        window?.makeFirstResponder(canvas)
    }

    private func applyAttributes(_ placement: Placement, zoom: CGFloat) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = placement.style.alignment == .center ? .center : .left
        paragraph.minimumLineHeight = placement.style.lineHeight * zoom
        paragraph.maximumLineHeight = placement.style.lineHeight * zoom
        let attributes: [NSAttributedString.Key: Any] = [
            .font: placement.style.font(scale: zoom) as NSFont,
            .foregroundColor: placement.color,
            .paragraphStyle: paragraph,
        ]
        lineHeight = placement.style.lineHeight * zoom
        baseline = placement.style.baseline(scale: zoom)
        textView.typingAttributes = attributes
        textView.defaultParagraphStyle = paragraph
        if let storage = textView.textStorage, storage.length > 0 {
            storage.setAttributes(attributes, range: NSRange(location: 0, length: storage.length))
        }
    }

    // MARK: NSLayoutManagerDelegate

    /// TextKit は字形によって行の高さや文字の上下位置を変える。表示側の `TextBlock` と同じ値に固定する。
    func layoutManager(
        _ layoutManager: NSLayoutManager, shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
        in textContainer: NSTextContainer, forGlyphRange glyphRange: NSRange
    ) -> Bool {
        lineFragmentRect.pointee.size.height = lineHeight
        lineFragmentUsedRect.pointee.size.height = lineHeight
        baselineOffset.pointee = baseline
        return true
    }

    // MARK: NSTextViewDelegate

    func textDidChange(_ notification: Notification) { onTextChange?(textView.string) }

    func undoManager(for view: NSTextView) -> UndoManager? { textUndoManager }

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertLineBreak(_:)),
            #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
            insertNewline()
            return true
        case #selector(NSResponder.insertTab(_:)):
            onEnd?(.addChild)
            return true
        case #selector(NSResponder.cancelOperation(_:)), #selector(NSResponder.insertBacktab(_:)):
            onEnd?(.finished)
            return true
        default:
            return false
        }
    }
}

/// セルの外側のクリックはキャンバスへ通す。
private final class EditorTextView: NSTextView {
    var clickableArea = CGRect.zero
    var onCommandReturn: (() -> Void)?
    var onMarkedTextChange: (() -> Void)?

    /// 変換中でなければ、Return は日本語入力に渡さず自分で改行する。
    /// 日本語入力によっては、Shift などの付いた Return を受け取ったまま改行を返さない。
    override func keyDown(with event: NSEvent) {
        if event.isReturn, event.modifierFlags.contains(.command) {
            onCommandReturn?()
        } else if event.isReturn, !hasMarkedText() {
            insertText("\n", replacementRange: selectedRange())
        } else {
            super.keyDown(with: event)
        }
    }

    /// ⌘Return はメニューの「新しい木」にも割り当ててある。入力中はメニューより先に受け取って、下へのセル追加にする。
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.isReturn, event.modifierFlags.contains(.command), window?.firstResponder === self else {
            return super.performKeyEquivalent(with: event)
        }
        onCommandReturn?()
        return true
    }

    /// `NSTextView` は、変換中の文字が変わっても `textDidChange` を呼ばない。
    /// 知らせないとセルが確定まで元の大きさのままになり、文字が枠からはみ出す。
    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
        onMarkedTextChange?()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        clickableArea.contains(point) ? super.hitTest(point) ?? self : nil
    }

    override func scrollWheel(with event: NSEvent) { superview?.scrollWheel(with: event) }
    override func magnify(with event: NSEvent) { superview?.magnify(with: event) }
}

private extension NSEvent {
    var isReturn: Bool {
        switch specialKey {
        case .carriageReturn, .enter, .newline: true
        default: false
        }
    }
}
