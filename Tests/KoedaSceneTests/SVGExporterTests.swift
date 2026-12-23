import XCTest
import KoedaModel
@testable import KoedaScene

final class SVGExporterTests: XCTestCase {
    private func export(_ build: (inout MindMap) throws -> Void, assets: [String: Data] = [:]) throws -> XMLDocument {
        var map = MindMap()
        try build(&map)
        let svg = SVGExporter().export(SceneBuilder().build(map)) { assets[$0] }
        return try XMLDocument(xmlString: svg)
    }

    func testStructureFigmaCanRead() throws {
        let document = try export({ map in
            try map.addRoot(CellContent(text: "親 <&> \"x\"\u{1}"), at: CGPoint(x: -300, y: 900), id: "r")
            try map.addChild(CellContent(text: "同じ", color: .preset(.blue)), to: "r")
            try map.addChild(CellContent(text: "同じ"), to: "r")
            try map.addChild(
                CellContent(image: ImageReference(asset: "a.jpeg", size: CGSize(width: 480, height: 240))), to: "r")
            try map.addNote("1行目\n2行目", at: .zero)
        }, assets: ["a.jpeg": Data([1, 2, 3])])

        let root = try XCTUnwrap(document.rootElement())
        XCTAssertEqual(try document.nodes(forXPath: "//*[local-name()='rect']").count, 4)
        XCTAssertEqual(try document.nodes(forXPath: "//*[local-name()='path']").count, 3)
        XCTAssertEqual(try document.nodes(forXPath: "//*[local-name()='tspan']").count, 5)
        XCTAssertTrue(try document.nodes(forXPath: "//*[local-name()='marker' or local-name()='pattern']").isEmpty)

        let image = try XCTUnwrap(document.nodes(forXPath: "//*[local-name()='image']").first as? XMLElement)
        XCTAssertEqual(image.attribute(forName: "xlink:href")?.stringValue, "data:image/jpeg;base64,AQID")
        XCTAssertEqual(image.attribute(forName: "width")?.stringValue, "240")

        let names = try document.nodes(forXPath: "//@id").compactMap(\.stringValue)
        XCTAssertEqual(Set(names).count, names.count, "レイヤー名が重複している")
        XCTAssertTrue(names.contains("親 <&> \"x\""))

        // すべて表示範囲に収まっている。
        let height = Double(root.attribute(forName: "height")!.stringValue!)!
        for rect in try document.nodes(forXPath: "//*[local-name()='rect']").compactMap({ $0 as? XMLElement }) {
            XCTAssertGreaterThanOrEqual(Double(rect.attribute(forName: "x")!.stringValue!)!, 0)
            let bottom = Double(rect.attribute(forName: "y")!.stringValue!)!
                + Double(rect.attribute(forName: "height")!.stringValue!)!
            XCTAssertLessThanOrEqual(bottom, height)
        }
    }

    func testEmptyMapGivesEmptyString() {
        XCTAssertEqual(SVGExporter().export(SceneBuilder().build(MindMap())) { _ in nil }, "")
    }

    /// 見本を書き出して目で確かめるためのもの。`KOEDA_SAMPLE_DIR` を指定したときだけ動く。
    func testWriteSample() throws {
        guard let directory = ProcessInfo.processInfo.environment["KOEDA_SAMPLE_DIR"] else { throw XCTSkip() }
        var map = MindMap()
        try map.addRoot(CellContent(text: "新しいアプリ"), at: .zero, id: "r")
        for (index, color) in CellColor.Preset.allCases.enumerated() {
            let id = try map.addChild(CellContent(text: "項目 \(color.rawValue)", color: .preset(color)), to: "r")
            for child in 0..<(index % 3) {
                try map.addChild(CellContent(text: child == 0 ? "細かい話" : "少し長めの説明文を入れて折り返しと行間を確かめる。Wrapping works too."), to: id)
            }
        }
        try map.addNote("セルではない文字\nNote text", at: CGPoint(x: 0, y: -160))
        let scene = SceneBuilder().build(map)
        let url = URL(filePath: directory)
        try SVGExporter().export(scene) { _ in nil }.write(to: url.appending(path: "sample.svg"), atomically: true, encoding: .utf8)
        try PNGExporter().export(scene, images: ImageCache { _ in nil })!.write(to: url.appending(path: "sample.png"))
    }
}
