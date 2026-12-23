import AppKit
import KoedaModel
import KoedaScene
import XCTest
@testable import KoedaApp

/// 大きなマップでも操作が重くならないことを確かめる。上限はデバッグビルドでも余裕のある値。
@MainActor
final class PerformanceTests: XCTestCase {
    func testDrawingLargeMap() throws {
        let harness = try CanvasHarness { map in
            var ids = [try map.addRoot(CellContent(text: "ルート"), at: .zero)]
            for index in 0..<3_000 {
                let content = CellContent(text: "セル \(index)", color: .preset(CellColor.Preset.allCases[index % 10]))
                ids.append(try map.addChild(content, to: ids[index / 4]))
            }
        }
        let canvas = harness.canvas
        let context = CGContext(
            data: nil, width: 2000, height: 1400, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.translateBy(x: 0, y: 1400)
        context.scaleBy(x: 2, y: -2)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        defer { NSGraphicsContext.current = nil }

        func measure(_ label: String) -> Duration {
            canvas.draw(canvas.bounds)
            let elapsed = ContinuousClock().measure { for _ in 0..<20 { canvas.draw(canvas.bounds) } } / 20
            print("描画 \(label): \(elapsed)")
            return elapsed
        }
        XCTAssertLessThan(measure("100%"), .milliseconds(50))
        harness.controller.zoomToFitContent(animated: false)
        XCTAssertLessThan(measure("全体表示 3000 セル"), .milliseconds(150))
    }
}
