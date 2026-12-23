import XCTest
import KoedaModel
@testable import KoedaAutomation

final class OutlineTests: XCTestCase {
    private func shape(_ text: String) -> String { Outline.render(Outline.parse(text)) }

    func testBulletsAndIndentation() {
        XCTAssertEqual(shape("- A\n  - B\n    - C\n  - D\n- E"), "- A\n  - B\n    - C\n  - D\n- E")
        XCTAssertEqual(shape("A\n\tB\n\t\tC\n\tD"), "- A\n  - B\n    - C\n  - D")
        XCTAssertEqual(shape("1. 一\n2) 二\n・三\n* 四"), "- 一\n- 二\n- 三\n- 四")
    }

    func testMarkdownHeadings() {
        XCTAssertEqual(shape("# T\n## A\n- a\n  - b\n## B\n本文"), "- T\n  - A\n    - a\n      - b\n  - B\n    - 本文")
    }

    func testBlankLinesAndUnevenIndentation() {
        XCTAssertEqual(shape("\n  A\n\n     B\n   C\nD\n"), "- A\n  - B\n  - C\n- D")
        XCTAssertTrue(Outline.parse(" \n\n").isEmpty)
    }

    func testRenderWithIDsAndNotes() throws {
        var map = MindMap()
        try map.addRoot(CellContent(text: "A\nB", color: .preset(.red)), at: .zero, id: "r")
        try map.addNote("メモ", at: .zero, id: "n")
        XCTAssertEqual(Outline.render(map, showsIDs: true), "- A ⏎ B  [r red]\n\n> メモ  [n]")
    }
}
