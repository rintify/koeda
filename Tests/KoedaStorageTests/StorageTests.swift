import ImageIO
import UniformTypeIdentifiers
import XCTest
import KoedaModel
@testable import KoedaStorage

final class StorageTests: XCTestCase {
    private func image(_ type: UTType, width: Int = 4, height: Int = 2) -> Data {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    func testRoundTripKeepsEverything() throws {
        var map = MindMap()
        try map.addRoot(CellContent(text: "改行\nと\"引用\"\\"), at: CGPoint(x: -10.5, y: 20), id: "r")
        try map.addChild(CellContent(text: "青", color: .preset(.blue)), to: "r", id: "a")
        try map.addChild(CellContent(color: .custom(RGB(0x123456))), to: "a", id: "b")
        try map.addChild(
            CellContent(image: ImageReference(asset: "x.png", size: CGSize(width: 3, height: 4))), to: "r", id: "c")
        try map.addNote("メモ\u{1}", at: CGPoint(x: 1, y: 2), id: "n")
        XCTAssertEqual(try DocumentCodec.decode(DocumentCodec.encode(map)), map)
    }

    func testOutputIsOneLinePerCell() throws {
        var map = MindMap()
        try map.addRoot(CellContent(text: "親"), at: .zero, id: "r")
        try map.addChild(CellContent(text: "子", color: .preset(.red)), to: "r", id: "a")
        let text = String(decoding: DocumentCodec.encode(map), as: UTF8.self)
        XCTAssertTrue(text.contains(#"    { "id": "r", "text": "親", "x": 0, "y": 0, "children": ["#), text)
        XCTAssertTrue(text.contains(#"      { "id": "a", "text": "子", "color": "red" }"#), text)
    }

    func testMinimalHandWrittenDocument() throws {
        let json = #"{ "trees": [{ "text": "A", "children": [{ "text": "B" }, {}] }] }"#
        let map = try DocumentCodec.decode(Data(json.utf8))
        XCTAssertEqual(map.cells.count, 3)
        XCTAssertNil(map.trees[0].origin)
    }

    func testDuplicatedIDsAreRepaired() throws {
        let json = #"{ "trees": [{ "id": "a", "children": [{ "id": "a" }] }], "notes": [{ "id": "a", "text": "" }] }"#
        let map = try DocumentCodec.decode(Data(json.utf8))
        XCTAssertEqual(map.cells.count, 2)
        XCTAssertNotEqual(map.notes[0].id, "a")
    }

    func testErrorsPointAtTheProblem() {
        func message(_ json: String) -> String {
            do { _ = try DocumentCodec.decode(Data(json.utf8)); return "" } catch { return error.localizedDescription }
        }
        XCTAssertTrue(message(#"{"trees":[{"children":[{"color":"はで"}]}]}"#).contains("trees[0].children[0].color"))
        XCTAssertTrue(message(#"{"trees":[{"text":3}]}"#).contains("trees[0].text"))
        XCTAssertTrue(message(#"{"version":99}"#).contains("99"))
        XCTAssertFalse(message("{").isEmpty)
    }

    func testDeepestAllowedMapCanBeReadBack() throws {
        var map = MindMap()
        var last = try map.addRoot(CellContent(), at: .zero)
        for _ in 1..<MindMap.maximumDepth { last = try map.addChild(CellContent(), to: last) }
        XCTAssertEqual(try DocumentCodec.decode(DocumentCodec.encode(map)), map)
    }

    func testPackageOnDiskDropsUnusedAssetsAndMeasuresImages() throws {
        let asset = try XCTUnwrap(ImageAsset(data: image(.png)))
        XCTAssertEqual(asset.size, CGSize(width: 4, height: 2))
        var map = MindMap()
        try map.addRoot(CellContent(image: asset.reference), at: .zero, id: "r")
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).koeda")
        defer { try? FileManager.default.removeItem(at: url) }

        try MindMapPackage(map: map, assets: [asset.name: asset.data, "unused.png": Data([1])]).write(to: url)
        let loaded = try MindMapPackage(contentsOf: url)
        XCTAssertEqual(loaded.map, map)
        XCTAssertEqual(loaded.assets, [asset.name: asset.data])

        // 大きさを書かなくても、画像ファイルから補われる。
        let json = #"{ "trees": [{ "image": { "asset": "\#(asset.name)" } }] }"#
        try Data(json.utf8).write(to: url.appending(path: MindMapPackage.documentName))
        let edited = try MindMapPackage(contentsOf: url)
        XCTAssertEqual(edited.map.cells.values.first?.content.image, asset.reference)
    }

    func testUnchangedImagesAreNotRewrittenOnSave() throws {
        let asset = try XCTUnwrap(ImageAsset(data: image(.png)))
        var map = MindMap()
        try map.addRoot(CellContent(image: asset.reference), at: .zero, id: "r")
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let (first, second) = (directory.appending(path: "1.koeda"), directory.appending(path: "2.koeda"))
        func fileNumber(_ url: URL) throws -> Int? {
            let path = url.appending(path: "assets/\(asset.name)").path(percentEncoded: false)
            return try FileManager.default.attributesOfItem(atPath: path)[.systemFileNumber] as? Int
        }

        // NSDocument の保存と同じく、前回のファイルを渡して書く。
        var cache: [String: FileWrapper] = [:]
        try MindMapPackage(map: map, assets: [asset.name: asset.data]).fileWrapper(reusing: &cache)
            .write(to: first, options: .withNameUpdating, originalContentsURL: nil)
        try map.addNote("追加", at: .zero)
        try MindMapPackage(map: map, assets: [asset.name: asset.data]).fileWrapper(reusing: &cache)
            .write(to: second, options: .withNameUpdating, originalContentsURL: first)

        XCTAssertEqual(try fileNumber(first), try fileNumber(second))
        XCTAssertEqual(try MindMapPackage(contentsOf: second).map, map)
    }

    /// 画像を消して保存し、取り消してまた保存すると、前回のファイルには画像がない。それでも書けること。
    func testImageMissingFromPreviousSaveIsWrittenAgain() throws {
        let asset = try XCTUnwrap(ImageAsset(data: image(.png)))
        var map = MindMap()
        try map.addRoot(CellContent(image: asset.reference), at: .zero, id: "r")
        let assets = [asset.name: asset.data]
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        var cache: [String: FileWrapper] = [:]
        var previous: URL?
        for (index, version) in [map, MindMap(), map].enumerated() {
            let url = directory.appending(path: "\(index).koeda")
            try MindMapPackage(map: version, assets: assets).fileWrapper(reusing: &cache)
                .write(to: url, options: .withNameUpdating, originalContentsURL: previous)
            previous = url
        }
        XCTAssertEqual(try MindMapPackage(contentsOf: XCTUnwrap(previous)).assets, assets)
    }

    func testSerializedRoundTrip() throws {
        var map = MindMap()
        try map.addNote("a", at: .zero)
        let data = try XCTUnwrap(MindMapPackage(map: map).serialized)
        XCTAssertEqual(try MindMapPackage(serialized: data).map, map)
    }

    func testOtherFormatsBecomePNGAndGarbageIsRejected() throws {
        let tiff = try XCTUnwrap(ImageAsset(data: image(.tiff)))
        XCTAssertTrue(tiff.name.hasSuffix(".png"))
        XCTAssertEqual(tiff.size, CGSize(width: 4, height: 2))
        let jpeg = image(.jpeg)
        XCTAssertEqual(ImageAsset(data: jpeg)?.data, jpeg)
        XCTAssertNil(ImageAsset(data: Data("text".utf8)))
    }
}
