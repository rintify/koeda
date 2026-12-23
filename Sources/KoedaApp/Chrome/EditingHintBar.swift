import AppKit

/// 文字を入力している間だけ出る、キーの案内。
final class EditingHintBar: FloatingPanel {
    init() {
        super.init(spacing: 14, insets: 9)
        for (key, title) in [("return", "確定"), ("⇧ return", "改行"), ("tab", "子セルへ")] {
            let text = NSMutableAttributedString(string: key, attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: CanvasOverlay.accent,
            ])
            text.append(NSAttributedString(string: "  \(title)", attributes: [
                .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor(white: 0.45, alpha: 1),
            ]))
            stack.addArrangedSubview(NSTextField(labelWithAttributedString: text))
        }
    }
}
