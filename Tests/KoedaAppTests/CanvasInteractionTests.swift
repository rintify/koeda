import AppKit
import KoedaModel
import KoedaScene
import XCTest
@testable import KoedaApp
@testable import KoedaStorage

@MainActor
final class CanvasInteractionTests: XCTestCase {
    /// r ─ a, b   と、下に独立した s
    private func sample() throws -> CanvasHarness {
        try CanvasHarness { map in
            try map.addRoot(CellContent(text: "r"), at: .zero, id: "r")
            try map.addChild(CellContent(text: "a"), to: "r", id: "a")
            try map.addChild(CellContent(text: "b"), to: "r", id: "b")
            try map.addRoot(CellContent(text: "s"), at: CGPoint(x: 0, y: 200), id: "s")
            try map.addNote("メモ", at: CGPoint(x: 0, y: -150), id: "n")
        }
    }

    private func texts(_ harness: CanvasHarness, under id: ElementID) -> [String] {
        harness.map.cells[id]!.children.map { harness.map.cells[$0]!.content.text }
    }

    // MARK: キーボード

    func testBuildingATreeWithKeyboardOnly() throws {
        let harness = try sample()
        harness.controller.selection = ["s"]
        harness.grouped {
            harness.key(.tab); harness.type("one"); harness.key(.enter)
            harness.key(.enter); harness.type("two"); harness.key(.tab)
            harness.type("deep"); harness.key(.enter)
        }
        XCTAssertEqual(texts(harness, under: "s"), ["one", "two"])
        XCTAssertEqual(texts(harness, under: harness.map.cells["s"]!.children[1]), ["deep"])
    }

    func testEmptyNewCellLeavesNoTrace() throws {
        let harness = try sample()
        let before = harness.map
        harness.controller.selection = ["a"]
        harness.key(.enter)
        XCTAssertNotNil(harness.controller.session)
        harness.key(.enter)
        XCTAssertNil(harness.controller.session)
        XCTAssertEqual(harness.map, before)
        XCTAssertFalse(harness.undoManager.canUndo)
        XCTAssertEqual(harness.controller.selection, ["r"])
    }

    func testTypingOnSelectedCellReplacesItsText() throws {
        let harness = try sample()
        harness.controller.selection = ["a"]
        harness.grouped { harness.type("xyz"); harness.key(.escape) }
        XCTAssertEqual(harness.map.text(of: "a"), "xyz")
        harness.undoManager.undo()
        XCTAssertEqual(harness.map.text(of: "a"), "a")
    }

    func testAddingAndTypingIsOneUndoStep() throws {
        let harness = try sample()
        let before = harness.map
        harness.controller.selection = ["a"]
        harness.grouped { harness.key(.tab); harness.type("new"); harness.key(.enter) }
        XCTAssertEqual(texts(harness, under: "a"), ["new"])
        harness.undoManager.undo()
        XCTAssertEqual(harness.map, before)
        harness.undoManager.redo()
        XCTAssertEqual(texts(harness, under: "a"), ["new"])
    }

    func testArrowKeysFollowTheTree() throws {
        let harness = try sample()
        harness.controller.selection = ["r"]
        for (key, expected) in [(.right, "a"), (.down, "b"), (.up, "a"), (.left, "r"), (.down, "s")]
            as [(CanvasHarness.Key, ElementID)] {
            harness.key(key)
            harness.settle()
            XCTAssertEqual(harness.controller.selection, [expected], "\(key)")
        }
    }

    func testDeleteSelectsNeighbor() throws {
        let harness = try sample()
        harness.controller.selection = ["a"]
        harness.grouped { harness.key(.delete) }
        XCTAssertEqual(texts(harness, under: "r"), ["b"])
        XCTAssertEqual(harness.controller.selection, ["b"])
    }

    /// 編集欄と表示で折り返しや行送りが違うと、確定した瞬間に文字が動いて見える。
    func testEditorLaysOutLinesLikeTheCanvas() throws {
        let harness = try sample()
        harness.controller.zoom(by: 1.3, around: .zero)
        for text in ["日本語とABCを混ぜて折り返しまで続く長い文字。🌱も入る", "a", String(repeating: "word ", count: 30)] {
            try harness.grouped { try harness.store.edit("準備") { try $0.setText(text, of: "a") } }
            harness.controller.beginEditing("a")
            let textView = try XCTUnwrap(harness.canvas.subviews.compactMap { $0 as? NSTextView }.first)
            let layoutManager = try XCTUnwrap(textView.layoutManager)
            layoutManager.ensureLayout(for: textView.textContainer!)
            var lines: [String] = []
            layoutManager.enumerateLineFragments(forGlyphRange: layoutManager.glyphRange(for: textView.textContainer!)) {
                _, _, _, glyphs, _ in
                let range = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
                lines.append((textView.string as NSString).substring(with: range))
            }
            let item = try XCTUnwrap(harness.canvas.scene.cell("a"))
            XCTAssertEqual(lines, item.text?.lines.map(\.text))
            XCTAssertEqual(
                layoutManager.usedRect(for: textView.textContainer!).height,
                item.textFrame.height * harness.canvas.camera.zoom, accuracy: 0.5)
            harness.controller.finishEditing()
        }
    }

    // MARK: マウス

    func testDragOntoAnotherTreeMovesSubtree() throws {
        let harness = try sample()
        harness.grouped { harness.drag(from: harness.center("r"), to: harness.center("s")) }
        XCTAssertEqual(harness.map.trees.map(\.root), ["s"])
        XCTAssertEqual(texts(harness, under: "s"), ["r"])
        XCTAssertNil(harness.canvas.overlay.drag)
    }

    func testDragBetweenSiblingsReorders() throws {
        let harness = try sample()
        let target = harness.center("a")
        harness.grouped { harness.drag(from: harness.center("b"), to: CGPoint(x: target.x, y: target.y - 16)) }
        XCTAssertEqual(texts(harness, under: "r"), ["b", "a"])
    }

    func testDragToEmptySpaceMakesATreeWhereItWasDropped() throws {
        let harness = try sample()
        let start = harness.center("b")
        let before = harness.canvas.scene.frame(of: "b")!.origin
        harness.grouped { harness.drag(from: start, to: CGPoint(x: start.x + 300, y: start.y + 150)) }
        let tree = try XCTUnwrap(harness.map.trees.first { $0.root == "b" })
        XCTAssertEqual(tree.origin!.x, before.x + 300, accuracy: 0.01)
        XCTAssertEqual(tree.origin!.y, before.y + 150, accuracy: 0.01)
    }

    func testCommandDragIgnoresNearbyTrees() throws {
        let harness = try sample()
        harness.grouped {
            harness.drag(from: harness.center("s"), to: harness.center("b"), modifiers: .command)
        }
        XCTAssertTrue(harness.map.cells["s"]!.isRoot)
    }

    func testEscapeCancelsDrag() throws {
        let harness = try sample()
        let before = harness.map
        harness.press(harness.center("a"))
        harness.drag(harness.center("s"))
        XCTAssertNotNil(harness.canvas.overlay.dropHint)
        harness.key(.escape)
        harness.release(harness.center("s"))
        XCTAssertEqual(harness.map, before)
        XCTAssertNil(harness.canvas.overlay.dropHint)
    }

    func testDoubleClickCreatesRootOrEdits() throws {
        let harness = try sample()
        harness.grouped {
            harness.click(CGPoint(x: 800, y: 600), count: 2)
            harness.type("新規")
            harness.click(CGPoint(x: 900, y: 50))
        }
        XCTAssertEqual(harness.map.trees.count, 3)
        harness.click(harness.center("n"), count: 2)
        XCTAssertEqual(harness.controller.session?.id, "n")
    }

    func testMarqueeAndShiftClickSelect() throws {
        let harness = try sample()
        harness.drag(from: CGPoint(x: 250, y: 250), to: CGPoint(x: 700, y: 400))
        XCTAssertEqual(harness.controller.selection, ["r", "a", "b"])
        harness.click(harness.center("a"), modifiers: .shift)
        XCTAssertEqual(harness.controller.selection, ["r", "b"])
    }

    func testPinchKeepsPointUnderCursor() throws {
        let harness = try sample()
        let point = CGPoint(x: 420, y: 380)
        let before = harness.canvas.camera.toCanvas(point)
        harness.controller.zoom(by: 1.7, around: point)
        XCTAssertEqual(harness.canvas.camera.zoom, 1.7, accuracy: 0.001)
        XCTAssertEqual(harness.canvas.camera.toCanvas(point).x, before.x, accuracy: 0.001)
        XCTAssertEqual(harness.canvas.camera.toCanvas(point).y, before.y, accuracy: 0.001)
        harness.controller.scroll(by: CGSize(width: 17, height: -34))
        XCTAssertEqual(harness.canvas.camera.toCanvas(point).x, before.x - 10, accuracy: 0.001)
        XCTAssertEqual(harness.canvas.camera.toCanvas(point).y, before.y + 20, accuracy: 0.001)
    }

    func testNewCellsAreNeverHiddenBehindTheToolbar() throws {
        let harness = try sample()
        harness.controller.selection = ["s"]
        for index in 0..<12 {
            harness.grouped { harness.key(index == 0 ? .tab : .enter); harness.type("\(index)"); harness.key(.enter) }
            harness.settle()
            let id = try XCTUnwrap(harness.controller.selection.first)
            let frame = harness.canvas.camera.toView(harness.canvas.scene.frame(of: id)!)
            XCTAssertTrue(harness.controller.unobstructedArea.insetBy(dx: -1, dy: -1).contains(frame), "\(index): \(frame)")
        }
    }

    // MARK: 色と外部からの変更

    func testColorChangesCoalesceIntoOneUndo() throws {
        let harness = try sample()
        harness.controller.selection = ["a", "b"]
        harness.grouped {
            for value in [0x111111, 0x222222, 0x333333] as [UInt32] {
                harness.controller.setColor(.custom(RGB(value)), coalescing: true)
            }
        }
        XCTAssertEqual(harness.map.cells["b"]?.content.color.string, "#333333")
        harness.undoManager.undo()
        XCTAssertEqual(harness.map.cells["b"]?.content.color, .default)
    }

    func testExternalChangeWhileTypingKeepsBoth() throws {
        let harness = try sample()
        harness.controller.selection = ["a"]
        harness.grouped { harness.key(.tab); harness.type("書きかけ") }

        var external = harness.map
        try external.addChild(CellContent(text: "AIが追加"), to: "s")
        harness.grouped { harness.store.adoptExternalChange(MindMapPackage(map: external)) }
        XCTAssertNotNil(harness.controller.session)
        harness.grouped { harness.key(.enter) }
        XCTAssertEqual(texts(harness, under: "a"), ["書きかけ"])
        XCTAssertEqual(texts(harness, under: "s"), ["AIが追加"])
    }

    func testExternalDeletionEndsEditing() throws {
        let harness = try sample()
        harness.controller.beginEditing("a")
        var external = harness.map
        external.remove(["a"])
        harness.grouped { harness.store.adoptExternalChange(MindMapPackage(map: external)) }
        XCTAssertNil(harness.controller.session)
        XCTAssertFalse(harness.controller.editor.isActive)
    }

    func testAccessibilityExposesCells() throws {
        let harness = try sample()
        let elements = harness.canvas.accessibilityChildren()!.compactMap { $0 as? NSAccessibilityElement }
        XCTAssertEqual(elements.compactMap { $0.accessibilityIdentifier() }.sorted(), ["a", "b", "n", "r", "s"])
        _ = elements.first { $0.accessibilityIdentifier() == "b" }?.accessibilityPerformPress()
        XCTAssertEqual(harness.controller.selection, ["b"])
    }

    // MARK: 見た目の確認用

    /// `KOEDA_SAMPLE_DIR` を指定したときだけ、ドラッグ中と編集中の画面を書き出す。
    func testWriteSnapshots() throws {
        guard let path = ProcessInfo.processInfo.environment["KOEDA_SAMPLE_DIR"] else { throw XCTSkip() }
        let directory = URL(filePath: path)
        let harness = try sample()
        harness.controller.selection = ["s"]
        harness.press(harness.center("s"))
        let target = harness.center("b")
        harness.drag(CGPoint(x: target.x + 20, y: target.y + 14))
        try harness.snapshot()!.write(to: directory.appending(path: "drag.png"))
        harness.key(.escape)
        harness.release(target)

        harness.controller.beginEditing("a")
        harness.type("日本語とABCを混ぜて折り返しまで続く長い文字")
        try harness.snapshot()!.write(to: directory.appending(path: "edit.png"))
        harness.grouped { harness.key(.enter) }
        harness.settle()
        try harness.snapshot()!.write(to: directory.appending(path: "edited.png"))
    }
}
