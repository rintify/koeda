import XCTest
import KoedaModel
@testable import KoedaScene

final class DropTargetTests: XCTestCase {
    private var map = MindMap()
    private var scene: Scene!

    override func setUpWithError() throws {
        map = MindMap()
        try map.addRoot(CellContent(text: "r"), at: .zero, id: "r")
        for id in ["a", "b", "c"] { try map.addChild(CellContent(text: id), to: "r", id: ElementID(id)) }
        try map.addRoot(CellContent(text: "s"), at: CGPoint(x: 0, y: 400), id: "s")
        scene = SceneBuilder().build(map)
    }

    private func point(_ id: ElementID, x: CGFloat = 0.5, y: CGFloat) -> CGPoint {
        let frame = scene.frame(of: id)!
        return CGPoint(x: frame.minX + frame.width * x, y: frame.minY + frame.height * y)
    }

    func testCenterOfCellMeansChild() {
        let resolver = DropTargetResolver(scene: scene)
        XCTAssertEqual(resolver.target(at: point("a", y: 0.5)), .child(of: "a", index: 0))
        XCTAssertEqual(resolver.target(at: point("r", y: 0.5)), .child(of: "r", index: 3))
        XCTAssertEqual(resolver.target(at: point("s", y: 0.1)), .child(of: "s", index: 0))
    }

    func testEdgesOfCellMeanSiblings() {
        let resolver = DropTargetResolver(scene: scene)
        XCTAssertEqual(resolver.target(at: point("b", y: 0.1)), .child(of: "r", index: 1))
        XCTAssertEqual(resolver.target(at: point("b", y: 0.9)), .child(of: "r", index: 2))
    }

    func testGapBetweenSiblings() {
        let resolver = DropTargetResolver(scene: scene)
        let gap = CGPoint(x: scene.frame(of: "a")!.midX, y: scene.frame(of: "a")!.maxY + scene.theme.siblingGap / 2)
        XCTAssertEqual(resolver.target(at: gap), .child(of: "r", index: 1))
    }

    func testDraggedCellsAreNotCounted() throws {
        let resolver = DropTargetResolver(scene: scene, dragging: ["a"])
        let target = resolver.target(at: point("c", y: 0.9))
        XCTAssertEqual(target, .child(of: "r", index: 2))
        guard case .child(let parent, let index) = target else { return XCTFail() }
        try map.move(["a"], under: parent, at: index)
        XCTAssertEqual(map.cells["r"]?.children, ["b", "c", "a"])
    }

    func testRightOfLeafMeansChildAndFarAwayMeansCanvas() {
        let resolver = DropTargetResolver(scene: scene)
        let right = CGPoint(x: scene.frame(of: "s")!.maxX + 30, y: scene.frame(of: "s")!.midY)
        XCTAssertEqual(resolver.target(at: right), .child(of: "s", index: 0))
        XCTAssertEqual(resolver.target(at: CGPoint(x: -500, y: -500)), .canvas)
        XCTAssertNil(resolver.indicator(for: .canvas))
        XCTAssertNotNil(resolver.indicator(for: .child(of: "s", index: 0)))
    }
}
