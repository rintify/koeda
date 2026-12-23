import KoedaModel
import KoedaScene
import XCTest
@testable import KoedaApp

final class EffectTimelineTests: XCTestCase {
    private let builder = SceneBuilder()

    func testArrowGrowsBeforeTheCellAppears() throws {
        var map = MindMap()
        try map.addRoot(CellContent(text: "r"), at: .zero, id: "r")
        let old = builder.build(map)
        try map.addChild(CellContent(text: "a"), to: "r", id: "a")
        try map.addChild(CellContent(text: "b"), to: "a", id: "b")
        let new = builder.build(map)

        var timeline = EffectTimeline()
        timeline.sceneWillChange(from: old, to: new, at: 10)
        XCTAssertTrue(timeline.advance(to: 10.08))
        let early = timeline.effects(at: 10.08, scene: new).elements
        XCTAssertNil(early["r"])
        XCTAssertGreaterThan(early["a"]!.connector, 0.3)
        XCTAssertEqual(early["a"]!.opacity, 0)
        XCTAssertEqual(early["b"]!.connector, 0, "子の矢印は親の後に伸びる")

        XCTAssertFalse(timeline.advance(to: 11))
        XCTAssertTrue(timeline.effects(at: 11, scene: new).elements.isEmpty)
    }

    func testRemovedCellsFadeOutAndMovedCellsOnlyRegrowTheirArrow() throws {
        var map = MindMap()
        try map.addRoot(CellContent(text: "r"), at: .zero, id: "r")
        for id in ["a", "b", "c"] as [ElementID] { try map.addChild(CellContent(text: "x"), to: "r", id: id) }
        let old = builder.build(map)
        map.remove(["a"])
        try map.move(["c"], under: "b")
        let new = builder.build(map)

        var timeline = EffectTimeline()
        timeline.sceneWillChange(from: old, to: new, at: 0)
        _ = timeline.advance(to: 0.05)
        let effects = timeline.effects(at: 0.05, scene: new)
        XCTAssertEqual(effects.ghosts.map { Set($0.effects.keys) }, [["a"]])
        XCTAssertLessThan(effects.elements["c"]!.connector, 1)
        XCTAssertEqual(effects.elements["c"]!.opacity, 1)
        XCTAssertFalse(timeline.advance(to: 1))
        XCTAssertTrue(timeline.effects(at: 1, scene: new).ghosts.isEmpty)
    }

    func testSelectionLiftsSmoothly() {
        var timeline = EffectTimeline()
        var overlay = CanvasOverlay()
        overlay.selection = ["a"]
        _ = timeline.advance(to: 0)
        timeline.overlayDidChange(overlay, at: 0)
        XCTAssertTrue(timeline.advance(to: 0.03))
        let scene = builder.build(MindMap())
        let lift = timeline.effects(at: 0.03, scene: scene).elements["a"]!.lift
        XCTAssertTrue((0.1...0.9).contains(lift))
        for step in 2...40 { _ = timeline.advance(to: Double(step) * 0.03) }
        XCTAssertFalse(timeline.advance(to: 1.3))
        XCTAssertEqual(timeline.effects(at: 1.3, scene: scene).elements["a"]!.lift, 1)
    }
}
