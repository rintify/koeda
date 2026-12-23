import XCTest
import KoedaModel
@testable import KoedaScene

final class LayoutTests: XCTestCase {
    private let builder = SceneBuilder()

    private func randomMap(cells: Int, trees: Int = 3) throws -> MindMap {
        var generator = SplitMix(seed: 7)
        var map = MindMap()
        var ids: [ElementID] = []
        for index in 0..<trees {
            ids.append(try map.addRoot(CellContent(text: "ルート\(index)"), at: nil, id: ElementID("r\(index)")))
        }
        for index in 0..<cells {
            let text = String(repeating: "文字 word ", count: Int.random(in: 1...12, using: &generator))
            let parent = ids.randomElement(using: &generator)!
            ids.append(try map.addChild(CellContent(text: text), to: parent, id: ElementID("c\(index)")))
        }
        return map
    }

    func testCellsNeverOverlapAndChildrenAreToTheRight() throws {
        let scene = builder.build(try randomMap(cells: 200))
        for (index, item) in scene.cells.enumerated() {
            for other in scene.cells[(index + 1)...] {
                XCTAssertFalse(item.frame.intersects(other.frame), "\(item.id) と \(other.id) が重なる")
            }
            if let parent = item.parent.flatMap(scene.cell) {
                XCTAssertEqual(item.frame.minX, parent.frame.maxX + scene.theme.levelGap, accuracy: 0.01)
            }
        }
    }

    func testRootStaysWhereItWasPlaced() throws {
        var map = MindMap()
        try map.addRoot(CellContent(text: "r"), at: CGPoint(x: 100, y: 50), id: "r")
        for _ in 0..<5 { try map.addChild(CellContent(text: "x"), to: "r") }
        XCTAssertEqual(builder.build(map).cell("r")?.frame.origin, CGPoint(x: 100, y: 50))
    }

    func testOnlyChildLinesUpWithParent() throws {
        var map = MindMap()
        try map.addRoot(CellContent(text: "r"), at: .zero, id: "r")
        try map.addChild(CellContent(text: "長い文字".padding(toLength: 80, withPad: "長", startingAt: 0)), to: "r", id: "a")
        let scene = builder.build(map)
        XCTAssertEqual(scene.cell("r")!.frame.midY, scene.cell("a")!.frame.midY, accuracy: 0.01)
    }

    func testTextWrapsWithinMaximumWidth() throws {
        let theme = Theme.standard
        for text in [String(repeating: "あ", count: 200), String(repeating: "W", count: 200), "a\n\nb"] {
            let block = Typesetter().typeset(text, style: theme.cellText, maxWidth: theme.cellMaxTextWidth)
            XCTAssertLessThanOrEqual(block.size.width, theme.cellMaxTextWidth + 1)
            XCTAssertEqual(block.lines.map(\.text).joined(), text.replacingOccurrences(of: "\n", with: ""))
        }
        XCTAssertEqual(Typesetter().typeset("a\n\nb", style: theme.cellText, maxWidth: 100).lines.count, 3)
        XCTAssertEqual(Typesetter().typeset("", style: theme.cellText, maxWidth: 100).lines.count, 1)
    }

    /// Figma の日本語フォントは全角幅。こちらが狭いと、貼り付けたとき枠からはみ出す。
    func testJapaneseIsMeasuredFullWidth() {
        let style = Theme.standard.cellText
        let block = Typesetter().typeset("折り返しと行間", style: style, maxWidth: 500)
        XCTAssertEqual(block.lines[0].width, style.size * 7, accuracy: 1)
    }

    func testLargeMapBuildsQuickly() throws {
        let map = try randomMap(cells: 5_000)
        _ = builder.build(map)
        let clock = ContinuousClock()
        let elapsed = clock.measure { for _ in 0..<10 { _ = builder.build(map) } } / 10
        print("5000 セルの再レイアウト: \(elapsed)")
        XCTAssertLessThan(elapsed, .milliseconds(200))
    }
}

struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
