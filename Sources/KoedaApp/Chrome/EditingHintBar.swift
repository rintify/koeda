import AppKit

/// 文字を入力している間だけ出る、キーの案内。
final class EditingHintBar: FloatingPanel {
    init() {
        super.init(spacing: 14, insets: 9)
        for (key, title) in [("return", "改行"), ("⌘ return", "下に追加"), ("tab", "子セルへ"), ("esc", "確定")] {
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
