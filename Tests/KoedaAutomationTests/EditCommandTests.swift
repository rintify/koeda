import XCTest
import KoedaModel
import KoedaScene
import KoedaStorage
@testable import KoedaAutomation

final class EditCommandTests: XCTestCase {
    private func sample() throws -> MindMap {
        var map = MindMap()
        try map.addRoot(CellContent(text: "r"), at: .zero, id: "r")
        try map.addChild(CellContent(text: "a"), to: "r", id: "a")
        return map
    }

    private func apply(_ json: String, to map: inout MindMap) throws -> [ElementID] {
        try map.apply(try EditCommand.decodeList(Data(json.utf8)))
    }

    func testBatchWithNewIDsUsedByLaterOperations() throws {
        var map = try sample()
        let added = try apply(#"""
            [{"op": "add", "id": "b", "parent": "r", "index": 0, "text": "B", "color": "blue", "children": [{"text": "B1"}]},
             {"op": "move", "id": "a", "parent": "b"},
             {"op": "update", "id": "a", "text": "A!", "color": "#ff0000"},
             {"op": "addNote", "id": "n", "text": "メモ", "x": 1, "y": 2},
             {"op": "add", "text": "別の木"}]
            """#, to: &map)
        XCTAssertEqual(added.count, 3)
        XCTAssertEqual(map.cells["r"]?.children, ["b"])
        XCTAssertEqual(map.cells["b"]?.children.last, "a")
        XCTAssertEqual(map.cells["a"]?.content, CellContent(text: "A!", color: .custom(RGB(0xFF0000))))
        XCTAssertEqual(map.note("n")?.origin, CGPoint(x: 1, y: 2))
        XCTAssertEqual(map.trees.count, 2)
    }

    func testFailureChangesNothingAndSaysWhich() throws {
        var map = try sample()
        let before = map
        XCTAssertThrowsError(try apply(#"[{"op":"update","id":"a","text":"x"},{"op":"delete","id":"zzz"}]"#, to: &map)) {
            XCTAssertTrue($0.localizedDescription.contains("2 番目"))
            XCTAssertTrue($0.localizedDescription.contains("zzz"))
        }
        XCTAssertEqual(map, before)
    }

    func testMistakesAreExplained() {
        func message(_ json: String) -> String {
            do { _ = try EditCommand.decodeList(Data(json.utf8)); return "" } catch { return error.localizedDescription }
        }
        XCTAssertTrue(message(#"{"op":"remove"}"#).contains("delete"))
        XCTAssertTrue(message(#"[{"op":"move","parent":"r"}]"#).contains("id"))
        XCTAssertTrue(message(#"{"op":"add","color":"??"}"#).contains("??"))
        XCTAssertFalse(message("[").isEmpty)
    }

    func testDuplicateIDIsRejectedForCommands() throws {
        var map = try sample()
        XCTAssertThrowsError(try apply(#"{"op":"add","id":"a","parent":"r"}"#, to: &map))
    }

    func testFileUpdateIsAtomicAndPinsPositions() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).koeda")
        defer { try? FileManager.default.removeItem(at: url) }
        let file = PackageFile(url: url)
        try file.create(MindMapPackage(map: Outline.parse("- A\n- B")))
        XCTAssertThrowsError(try file.create(MindMapPackage()))

        let map = try file.read().map
        XCTAssertFalse(map.hasUnplacedElements)
        XCTAssertNotEqual(map.trees[0].origin, map.trees[1].origin)

        struct Failure: Error {}
        XCTAssertThrowsError(try file.update { package in package.map = MindMap(); throw Failure() })
        XCTAssertEqual(try file.read().map, map)
    }

    func testImageWidthRoundTripsAndResets() throws {
        var map = MindMap()
        let image = ImageReference(asset: "x.png", size: CGSize(width: 400, height: 200))
        try map.addRoot(CellContent(image: image), at: .zero, id: "p")
        try map.addRoot(CellContent(text: "文字だけ"), at: .zero, id: "t")
        try map.apply(EditCommand.decodeList(Data(#"{"op": "update", "id": "p", "imageWidth": 320}"#.utf8)))
        XCTAssertEqual(map.cells["p"]?.content.image?.displayWidth, 320)
        XCTAssertEqual(try DocumentCodec.decode(DocumentCodec.encode(map)), map)
        XCTAssertEqual(SceneBuilder().build(map).cell("p")?.image?.frame.size, CGSize(width: 320, height: 160))
        try map.apply([.update("p", text: nil, color: nil, imageWidth: 0)])
        XCTAssertNil(map.cells["p"]?.content.image?.displayWidth)
        XCTAssertThrowsError(try map.apply([.update("t", text: nil, color: nil, imageWidth: 100)]))
    }
}
