import AppKit
import KoedaModel
import KoedaScene
import KoedaStorage

/// コピーした内容をクリップボードへ書く。
///
/// 1 回のコピーで 2 つの相手に渡せるようにしている:
/// - Koeda: 専用形式。色や画像もそのまま貼り付けられる。
/// - Figma: SVG のコード。貼り付けると編集できるレイヤーになる。
///
/// 画像 (PNG) は載せない。Figma がそちらを選んで、編集できない 1 枚絵になるおそれがあるため。
enum ClipboardWriter {
    static let fragmentType = NSPasteboard.PasteboardType("io.github.rintify.koeda.fragment")
    private static let svgType = NSPasteboard.PasteboardType("public.svg-image")

    static func write(_ package: MindMapPackage, to pasteboard: NSPasteboard = .general) {
        let svg = SVGExporter().export(SceneBuilder().build(package.map)) { package.assets[$0] }
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        if let data = package.serialized { item.setData(data, forType: fragmentType) }
        item.setString(svg, forType: .string)
        item.setString(svg, forType: svgType)
        pasteboard.writeObjects([item])
    }

    static func write(text: String, to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}
