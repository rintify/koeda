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
            harness.key(.tab); harness.type("one"); harness.key(.escape)
            harness.key(.enter); harness.type("two"); harness.key(.tab)
            harness.type("deep"); harness.key(.escape)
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
        harness.key(.escape)
        XCTAssertNil(harness.controller.session)
        XCTAssertEqual(harness.map, before)
        XCTAssertFalse(harness.undoManager.canUndo)
        XCTAssertEqual(harness.controller.selection, ["r"])
    }

    func testAddingAndTypingIsOneUndoStep() throws {
        let harness = try sample()
        let before = harness.map
        harness.controller.selection = ["a"]
        harness.grouped { harness.key(.tab); harness.type("new"); harness.key(.escape) }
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
        for text in ["日本語とABCを混ぜて折り返しまで続く長い文字。🌱も入る", "a", String(repeating: "word ", count: 30), "一\n\n三", "a\n"] {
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
            // 表示側の行は改行文字を含まない。末尾の空行は、TextKit では別枠になる。
            lines = lines.map { $0.trimmingCharacters(in: .newlines) }
            if text.hasSuffix("\n") { lines.append("") }
            let item = try XCTUnwrap(harness.canvas.scene.cell("a"))
            XCTAssertEqual(lines, item.text?.lines.map(\.text))
            XCTAssertEqual(
                layoutManager.usedRect(for: textView.textContainer!).height,
                item.textFrame.height * harness.canvas.camera.zoom, accuracy: 0.5)
            harness.controller.finishEditing()
        }
    }

    func testReturnInsertsNewlineWhileTyping() throws {
        let harness = try sample()
        var expected = "a"
        for modifier in [NSEvent.ModifierFlags(), .shift, .option] {
            harness.controller.selection = ["a"]
            harness.grouped {
                harness.type("x"); harness.key(.enter, modifiers: modifier); harness.type("y"); harness.key(.escape)
            }
            expected += "x\ny"
            XCTAssertEqual(harness.map.text(of: "a"), expected)
        }
        // 選んだだけの状態からでも、元の文字を残して次の行へ進む。
        harness.controller.selection = ["b"]
        harness.grouped { harness.key(.enter, modifiers: .shift); harness.type("2"); harness.key(.escape) }
        XCTAssertEqual(harness.map.text(of: "b"), "b\n2")
        // ダブルクリックで開いた直後の改行で、元の文字を消さない。
        harness.settle()
        harness.grouped {
            harness.click(harness.center("s"), count: 2)
            harness.key(.enter, modifiers: .shift); harness.type("2"); harness.key(.escape)
        }
        XCTAssertEqual(harness.map.text(of: "s"), "s\n2")
        // 書き終わりの余分な改行は残さない。
        harness.grouped {
            harness.controller.beginEditing("s"); harness.key(.enter); harness.key(.enter); harness.key(.escape)
        }
        XCTAssertEqual(harness.map.text(of: "s"), "s\n2")
    }

    /// 選んでいるだけのときの ⌘Return はメニューが受け取る。
    func testMenuShortcutsForReturn() throws {
        let items = MainMenu.make().items.compactMap(\.submenu).flatMap(\.items).filter { $0.keyEquivalent == "\r" }
        XCTAssertEqual(
            items.first { $0.keyEquivalentModifierMask == .command }?.action,
            #selector(CanvasViewController.addSiblingCell(_:)))
        XCTAssertEqual(
            items.first { $0.keyEquivalentModifierMask == [.command, .shift] }?.action,
            #selector(CanvasViewController.addRootCell(_:)))
    }

    func testTypingOnSelectionAppends() throws {
        let harness = try sample()
        harness.controller.selection = ["a"]
        harness.grouped { harness.type("bc"); harness.key(.escape) }
        XCTAssertEqual(harness.map.text(of: "a"), "abc")
    }

    func testCommandReturnAddsCellBelow() throws {
        let harness = try sample()
        harness.controller.beginEditing("a")
        harness.compose("かな")
        harness.grouped { harness.key(.enter, modifiers: .command); harness.type("next"); harness.key(.escape) }
        XCTAssertEqual(texts(harness, under: "r"), ["aかな", "next", "b"])
        // 何も書かずにもう一度押しても、空のセルは増え続けない。
        harness.grouped { harness.controller.beginEditing("b"); harness.key(.enter, modifiers: .command) }
        harness.grouped { harness.key(.enter, modifiers: .command) }
        XCTAssertNil(harness.controller.session)
        XCTAssertEqual(texts(harness, under: "r"), ["aかな", "next", "b"])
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

    func testDragSnapsToOtherElements() throws {
        let harness = try sample()
        let start = harness.center("s")
        let frame = harness.canvas.scene.frame(of: "s")!
        let target = harness.canvas.scene.frame(of: "r")!
        // 左端が r の左端から 4pt ずれる位置まで動かす。
        let end = CGPoint(x: start.x + target.minX - frame.minX + 4, y: start.y + 90)
        harness.press(start)
        harness.drag(end)
        XCTAssertEqual(harness.canvas.overlay.guides.first?.start.x, harness.canvas.overlay.guides.first?.end.x)
        XCTAssertFalse(harness.canvas.overlay.guides.isEmpty)
        harness.drag(end, modifiers: .command)
        XCTAssertTrue(harness.canvas.overlay.guides.isEmpty)
        harness.drag(end)
        harness.grouped { harness.release(end) }
        XCTAssertEqual(harness.map.trees.first { $0.root == "s" }!.origin!.x, target.minX, accuracy: 0.01)
        XCTAssertTrue(harness.canvas.overlay.guides.isEmpty)
    }

    // MARK: 画像の大きさ

    private func images() throws -> CanvasHarness {
        try CanvasHarness { map in
            let image = ImageReference(asset: "x.png", size: CGSize(width: 400, height: 200))
            try map.addRoot(CellContent(image: image), at: .zero, id: "p")
            try map.addRoot(CellContent(image: image), at: CGPoint(x: 0, y: -200), id: "q")
            try map.setImageWidth(150, of: "q")
        }
    }

    private func grip(_ harness: CanvasHarness, _ id: ElementID) -> CGPoint {
        let frame = harness.canvas.camera.toView(harness.canvas.scene.frame(of: id)!)
        return CGPoint(x: frame.maxX, y: frame.maxY)
    }

    func testDraggingCornerResizesImage() throws {
        let harness = try images()
        harness.controller.selection = ["p"]
        let start = grip(harness, "p")
        let end = CGPoint(x: start.x + 61, y: start.y + 10)
        harness.grouped { harness.drag(from: start, to: end) }
        XCTAssertEqual(harness.map.cells["p"]?.content.image?.displayWidth, 301)
        XCTAssertEqual(harness.canvas.scene.cell("p")!.image!.frame.height, 150.5, accuracy: 0.01)
        harness.undoManager.undo()
        XCTAssertNil(harness.map.cells["p"]?.content.image?.displayWidth)
        harness.settle()

        // q と同じ幅 (150) の近くでは揃う。Esc なら元のまま。
        harness.press(start)
        harness.drag(CGPoint(x: start.x - 86, y: start.y))
        XCTAssertEqual(harness.canvas.overlay.resize?.size.width, 150)
        XCTAssertEqual(harness.canvas.overlay.resize?.matches, ["q"])
        harness.key(.escape)
        harness.release(start)
        XCTAssertNil(harness.map.cells["p"]?.content.image?.displayWidth)
        XCTAssertNil(harness.controller.preview)
        XCTAssertEqual(harness.canvas.scene.cell("p")!.image!.frame.width, 240)

        harness.controller.selection = ["q"]
        harness.grouped { harness.click(grip(harness, "q"), count: 2) }
        XCTAssertNil(harness.map.cells["q"]?.content.image?.displayWidth)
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
            harness.grouped { harness.key(index == 0 ? .tab : .enter); harness.type("\(index)"); harness.key(.escape) }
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
        harness.grouped { harness.key(.escape) }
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

    // MARK: 日本語入力

    /// 変換中も、確定したあとと同じ大きさのセルに文字が収まっていなければならない。
    func testCellFollowsTextBeingConverted() throws {
        let snapshots = ProcessInfo.processInfo.environment["KOEDA_SAMPLE_DIR"].map { URL(filePath: $0) }
        let stages = ["に", "にほんごのへんかん", "日本語の変換をしている途中の長い文字列で折り返しまで続く場合", "短い"]
        for isNew in [true, false] {
            let harness = try sample()
            try harness.grouped { try harness.store.edit("準備") { try $0.updateCell("a") { $0.color = .custom(RGB(0x1E1E1E)) } } }
            harness.controller.zoom(by: 1.3, around: .zero)
            harness.controller.selection = ["a"]
            if isNew { harness.key(.tab) } else { harness.controller.beginEditing("a") }
            let textView = try XCTUnwrap(harness.canvas.subviews.compactMap { $0 as? NSTextView }.first)
            let id = try XCTUnwrap(harness.controller.session?.id)
            let before = harness.map
            let color = textView.typingAttributes[.foregroundColor] as? NSColor
            for (index, text) in stages.enumerated() {
                harness.compose(text)
                XCTAssertEqual(harness.controller.session?.text, (isNew ? "" : "a") + text)
                let layoutManager = try XCTUnwrap(textView.layoutManager)
                layoutManager.ensureLayout(for: textView.textContainer!)
                let used = layoutManager.usedRect(for: textView.textContainer!)
                    .offsetBy(dx: textView.frame.minX, dy: textView.frame.minY)
                let cell = harness.canvas.camera.toView(try XCTUnwrap(harness.canvas.scene.frame(of: id)))
                XCTAssertTrue(cell.contains(used), "\(text): \(used) が \(cell) からはみ出した")
                let attributes = textView.textStorage!.attributes(at: textView.textStorage!.length - 1, effectiveRange: nil)
                XCTAssertEqual(attributes[.foregroundColor] as? NSColor, color)
                harness.settle()
                if let snapshots {
                    try harness.snapshot()!.write(to: snapshots.appending(path: "ime-\(isNew ? "new" : "append")-\(index).png"))
                }
            }
            // 変換中は保存の対象にしない。
            XCTAssertEqual(harness.map, before)
            // 途中で拡大しても、変換は続く。
            harness.controller.zoom(by: 1.2, around: .zero)
            XCTAssertTrue(textView.hasMarkedText())
            // 取り消せばセルも縮む。
            harness.compose("")
            XCTAssertEqual(harness.controller.session?.text, isNew ? "" : "a")
        }
    }

    /// 変換中に外をクリックしても、見えていた文字を失わない。
    func testClickingOutsideKeepsTextBeingConverted() throws {
        let harness = try sample()
        harness.controller.beginEditing("a")
        harness.compose("かな")
        harness.grouped { harness.click(CGPoint(x: 900, y: 80)) }
        XCTAssertNil(harness.controller.session)
        XCTAssertEqual(harness.map.text(of: "a"), "aかな")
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
        harness.grouped { harness.key(.escape) }
        harness.settle()
        try harness.snapshot()!.write(to: directory.appending(path: "edited.png"))

        // 矢印が伸びる途中。
        harness.controller.selection = ["b"]
        let count = harness.canvas.effects.elements.count
        try harness.grouped {
            try harness.store.edit("追加") { map in
                for text in ["一", "二", "三"] {
                    let id = try map.addChild(CellContent(text: text, color: .preset(.blue)), to: "b")
                    try map.addChild(CellContent(text: "孫"), to: id)
                }
            }
        }
        XCTAssertGreaterThan(harness.canvas.effects.elements.count, count)
        for index in 0..<6 {
            harness.play(0.07)
            try harness.snapshot()!.write(to: directory.appending(path: "grow\(index).png"))
        }
        harness.settle()

        let pictures = try images()
        pictures.controller.selection = ["p"]
        pictures.settle()
        let start = grip(pictures, "p")
        pictures.press(start)
        pictures.drag(CGPoint(x: start.x - 86, y: start.y))
        pictures.settle()
        try pictures.snapshot()!.write(to: directory.appending(path: "resize.png"))
        pictures.key(.escape)

        let frame = harness.center("s")
        harness.press(frame)
        harness.drag(CGPoint(x: frame.x + 3, y: frame.y + 90))
        harness.settle()
        try harness.snapshot()!.write(to: directory.appending(path: "snap.png"))
        harness.key(.escape)
    }
}
