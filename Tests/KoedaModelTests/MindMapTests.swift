import XCTest
@testable import KoedaModel

final class MindMapTests: XCTestCase {
    /// r ─ a ─ a1, a2
    ///   └ b
    private func sample() throws -> MindMap {
        var map = MindMap()
        try map.addRoot(CellContent(text: "r"), at: .zero, id: "r")
        try map.addChild(CellContent(text: "a"), to: "r", id: "a")
        try map.addChild(CellContent(text: "b"), to: "r", id: "b")
        try map.addChild(CellContent(text: "a1"), to: "a", id: "a1")
        try map.addChild(CellContent(text: "a2"), to: "a", id: "a2")
        return map
    }

    /// 親子の相互参照が食い違っていないこと。
    private func assertConsistent(_ map: MindMap, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(Set(map.cellsInOrder), Set(map.cells.keys), "孤立したセルがある", file: file, line: line)
        XCTAssertEqual(map.cellsInOrder.count, map.cells.count, file: file, line: line)
        for cell in map.cells.values {
            for child in cell.children {
                XCTAssertEqual(map.cells[child]?.parent, cell.id, file: file, line: line)
            }
        }
        for tree in map.trees { XCTAssertNil(map.cells[tree.root]?.parent, file: file, line: line) }
    }

    func testOrderIsParentFirst() throws {
        XCTAssertEqual(try sample().cellsInOrder, ["r", "a", "a1", "a2", "b"])
    }

    func testMoveBetweenParentsKeepsSubtree() throws {
        var map = try sample()
        try map.move(["a"], under: "b")
        XCTAssertEqual(map.cellsInOrder, ["r", "b", "a", "a1", "a2"])
        assertConsistent(map)
    }

    func testMoveIndexIsCountedAfterRemoval() throws {
        var map = try sample()
        try map.move(["a"], under: "r", at: 1)
        XCTAssertEqual(map.cells["r"]?.children, ["b", "a"])
        try map.move(["a"], under: "r", at: 0)
        XCTAssertEqual(map.cells["r"]?.children, ["a", "b"])
    }

    func testMoveIntoOwnDescendantIsRejectedAndLeavesMapUntouched() throws {
        var map = try sample()
        let before = map
        XCTAssertThrowsError(try map.move(["a"], under: "a1")) {
            XCTAssertEqual($0 as? MindMapError, .cyclicMove("a"))
        }
        XCTAssertThrowsError(try map.move(["a"], under: "a"))
        XCTAssertEqual(map, before)
    }

    func testMoveWholeTreeUnderAnotherTree() throws {
        var map = try sample()
        try map.addRoot(CellContent(text: "s"), at: CGPoint(x: 9, y: 9), id: "s")
        try map.move(["r"], under: "s")
        XCTAssertEqual(map.trees.map(\.root), ["s"])
        assertConsistent(map)
    }

    func testMovingParentAndChildTogetherMovesOnce() throws {
        var map = try sample()
        try map.move(["a1", "a"], under: "b")
        XCTAssertEqual(map.cells["b"]?.children, ["a"])
        XCTAssertEqual(map.cells["a"]?.children, ["a1", "a2"])
        assertConsistent(map)
    }

    func testDetachToCanvasMakesNewTree() throws {
        var map = try sample()
        try map.moveToCanvas("a", at: CGPoint(x: 5, y: 6))
        XCTAssertEqual(map.trees.map(\.root), ["r", "a"])
        XCTAssertEqual(map.trees[1].origin, CGPoint(x: 5, y: 6))
        assertConsistent(map)
    }

    func testRemoveDeletesSubtreeAndNotes() throws {
        var map = try sample()
        try map.addNote("メモ", at: .zero, id: "n")
        map.remove(["a", "a1", "n"])
        XCTAssertEqual(Set(map.cells.keys), ["r", "b"])
        XCTAssertTrue(map.notes.isEmpty)
        assertConsistent(map)
    }

    func testDuplicateIDIsRejected() throws {
        var map = try sample()
        XCTAssertThrowsError(try map.addNote("x", at: nil, id: "a"))
        XCTAssertThrowsError(try map.addChild(CellContent(), to: "r", id: "b"))
    }

    func testDepthIsLimitedForAddMoveAndPaste() throws {
        var map = MindMap()
        var last = try map.addRoot(CellContent(), at: .zero)
        for _ in 1..<MindMap.maximumDepth { last = try map.addChild(CellContent(), to: last) }
        XCTAssertThrowsError(try map.addChild(CellContent(), to: last))
        let other = try map.addRoot(CellContent(), at: .zero)
        XCTAssertThrowsError(try map.move([other], under: last))
        let copy = map.fragment(of: [other]) { _ in .zero }
        XCTAssertThrowsError(try map.insertTrees(of: copy, under: last))
        assertConsistent(map)
    }

    func testFragmentRoundTripGetsFreshIDs() throws {
        var map = try sample()
        try map.addNote("メモ", at: CGPoint(x: 1, y: 2), id: "n")
        let fragment = map.fragment(of: ["a", "a1", "n"]) { _ in CGPoint(x: 10, y: 10) }
        XCTAssertEqual(fragment.cellsInOrder, ["a", "a1", "a2"])
        assertConsistent(fragment)

        let added = map.insert(fragment, offset: CGVector(dx: 5, dy: 0))
        XCTAssertEqual(added.count, 2)
        XCTAssertEqual(map.trees.last?.origin, CGPoint(x: 15, y: 10))
        XCTAssertEqual(map.cells.count, 8)
        assertConsistent(map)

        let children = try map.insertTrees(of: fragment, under: "b", at: 0)
        XCTAssertEqual(map.cells["b"]?.children, children)
        assertConsistent(map)
    }

    func testColorStrings() {
        XCTAssertEqual(CellColor(string: "Blue"), .preset(.blue))
        XCTAssertEqual(CellColor(string: "#ff8800")?.string, "#FF8800")
        XCTAssertNil(CellColor(string: "#ff88"))
        XCTAssertNil(CellColor(string: "なにか"))
    }
}
