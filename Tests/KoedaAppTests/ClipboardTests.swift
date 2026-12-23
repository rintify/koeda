import AppKit
import KoedaModel
import XCTest
@testable import KoedaApp
@testable import KoedaStorage

@MainActor
final class ClipboardTests: XCTestCase {
    private var pasteboard: NSPasteboard!

    override func setUp() async throws {
        // `withUniqueName()` は、テストを並列のプロセスで動かすと書き込みが拒否されることがある。
        pasteboard = NSPasteboard(name: .init("koeda.tests.\(UUID().uuidString)"))
    }
    override func tearDown() async throws { pasteboard.releaseGlobally() }

    private func sample() throws -> CanvasHarness {
        let harness = try CanvasHarness { map in
            try map.addRoot(CellContent(text: "親"), at: .zero, id: "r")
            try map.addChild(CellContent(text: "子", color: .preset(.blue)), to: "r", id: "a")
            try map.addRoot(CellContent(text: "別"), at: CGPoint(x: 0, y: 200), id: "s")
            try map.addNote("メモ", at: CGPoint(x: 0, y: -100), id: "n")
        }
        harness.controller.pasteboard = pasteboard
        return harness
    }

    private func png(_ color: NSColor = .red, width: Int = 40, height: Int = 20) -> Data {
        let image = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        for x in 0..<width { for y in 0..<height { image.setColor(color, atX: x, y: y) } }
        return image.representation(using: .png, properties: [:])!
    }

    // MARK: Figma

    func testCopyGivesFigmaOnlyEditableSVG() throws {
        let harness = try sample()
        harness.controller.selection = ["r"]
        harness.controller.copy(nil)

        let svg = try XCTUnwrap(pasteboard.string(forType: .string))
        XCTAssertTrue(svg.hasPrefix("<svg "))
        XCTAssertTrue(svg.contains("親") && svg.contains("子"))
        XCTAssertFalse(svg.contains("別"), "選んでいないものが混ざっている")
        XCTAssertNoThrow(try XMLDocument(xmlString: svg))
        XCTAssertEqual(pasteboard.string(forType: .init("public.svg-image")), svg)
        XCTAssertNil(pasteboard.availableType(from: [.png, .tiff, .pdf]), "画像があると Figma が 1 枚絵として貼る")
    }

    func testCopyWithoutSelectionCopiesEverything() throws {
        let harness = try sample()
        harness.controller.copy(nil)
        let svg = try XCTUnwrap(pasteboard.string(forType: .string))
        for text in ["親", "子", "別", "メモ"] { XCTAssertTrue(svg.contains(text)) }
    }

    // MARK: Koeda 同士

    func testCopyAndPasteKeepsColorsAndImages() throws {
        let harness = try sample()
        let asset = try XCTUnwrap(ImageAsset(data: png()))
        harness.grouped {
            harness.controller.insert([asset], at: Placement(target: .child(of: "a", index: 0), point: .zero))
        }
        harness.controller.selection = ["a"]
        harness.controller.copy(nil)

        let other = try CanvasHarness { try $0.addRoot(CellContent(text: "x"), at: .zero, id: "x") }
        other.controller.pasteboard = pasteboard
        other.controller.selection = ["x"]
        other.grouped { other.controller.paste(nil) }
        let pasted = try XCTUnwrap(other.map.cells["x"]?.children.first.flatMap { other.map.cells[$0] })
        XCTAssertEqual(pasted.content.color, .preset(.blue))
        let image = try XCTUnwrap(pasted.children.first.flatMap { other.map.cells[$0]?.content.image })
        XCTAssertNotNil(other.store.assets[image.asset])
    }

    func testCutThenPasteOnCanvas() throws {
        let harness = try sample()
        harness.controller.selection = ["a", "n"]
        harness.grouped { harness.controller.cut(nil) }
        XCTAssertNil(harness.map.cells["a"])
        harness.controller.selection = []
        harness.grouped { harness.controller.paste(nil) }
        XCTAssertEqual(harness.map.trees.count, 3)
        XCTAssertEqual(harness.map.notes.map(\.text), ["メモ"])
    }

    // MARK: 画像と文字

    func testPastedImageBecomesChildOfSelectedCell() throws {
        let harness = try sample()
        pasteboard.clearContents()
        pasteboard.setData(png(), forType: .png)
        harness.controller.selection = ["s"]
        harness.grouped { harness.controller.paste(nil) }
        let child = try XCTUnwrap(harness.map.cells["s"]?.children.first)
        XCTAssertEqual(harness.map.cells[child]?.content.image?.size, CGSize(width: 40, height: 20))
        XCTAssertEqual(harness.controller.selection, [child])
    }

    func testPastedOutlineBecomesTree() throws {
        let harness = try sample()
        pasteboard.clearContents()
        pasteboard.setString("- A\n  - B\n  - C\n- D", forType: .string)
        harness.controller.selection = ["s"]
        harness.grouped { harness.controller.paste(nil) }
        let children = harness.map.cells["s"]!.children
        XCTAssertEqual(children.map { harness.map.cells[$0]!.content.text }, ["A", "D"])
        XCTAssertEqual(harness.map.cells[children[0]]!.children.count, 2)
    }

    // MARK: ドロップ

    func testDroppedFilesBecomeCells() throws {
        let harness = try sample()
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).png")
        try png().write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        pasteboard.clearContents()
        pasteboard.writeObjects([url as NSURL])

        // セルの上なら子になり、案内も出る。
        let onCell = DraggingInfo(pasteboard: pasteboard)
        XCTAssertEqual(harness.controller.dropUpdated(onCell, at: harness.center("s")), .copy)
        XCTAssertEqual(harness.canvas.overlay.dropHint?.parent, "s")
        harness.grouped { XCTAssertTrue(harness.controller.performDrop(onCell, at: harness.center("s"))) }
        XCTAssertEqual(harness.map.cells["s"]?.children.count, 1)
        XCTAssertNil(harness.canvas.overlay.dropHint)
        harness.settle()

        // 何もない場所なら、そこに独立したセルを置く。
        let point = CGPoint(x: 850, y: 120)
        harness.grouped { XCTAssertTrue(harness.controller.performDrop(onCell, at: point)) }
        harness.settle()
        let root = try XCTUnwrap(harness.map.trees.last?.root)
        XCTAssertNotNil(harness.map.cells[root]?.content.image)
        XCTAssertEqual(harness.center(root).x, point.x, accuracy: 1)
        XCTAssertEqual(harness.center(root).y, point.y, accuracy: 1)
    }

    func testNonImageFilesAreRefused() throws {
        let harness = try sample()
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).txt")
        try Data("x".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        pasteboard.clearContents()
        pasteboard.writeObjects([url as NSURL])
        XCTAssertEqual(harness.controller.dropUpdated(DraggingInfo(pasteboard: pasteboard), at: .zero), [])
    }
}

private final class DraggingInfo: NSObject, NSDraggingInfo {
    let draggingPasteboard: NSPasteboard
    init(pasteboard: NSPasteboard) { draggingPasteboard = pasteboard }

    var draggingDestinationWindow: NSWindow? { nil }
    var draggingSourceOperationMask: NSDragOperation { .copy }
    var draggingLocation: NSPoint { .zero }
    var draggedImageLocation: NSPoint { .zero }
    var draggedImage: NSImage? { nil }
    var draggingSource: Any? { nil }
    var draggingSequenceNumber: Int { 0 }
    var draggingFormation: NSDraggingFormation = .default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }
    func slideDraggedImage(to screenPoint: NSPoint) {}
    func resetSpringLoading() {}
    func enumerateDraggingItems(
        options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
        searchOptions: [NSPasteboard.ReadingOptionKey: Any], using block: @escaping (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {}
}
