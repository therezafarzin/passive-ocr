import XCTest
#if canImport(PassiveOCRCore)
@testable import PassiveOCRCore
#endif

final class ChangeDetectorTests: XCTestCase {
    // 640x480 points → 80x60 cells of 8pt → 10x8 tiles of 64pt.
    private let layout = TileLayout(displaySize: CGSize(width: 640, height: 480))

    private func flat(_ value: UInt8) -> LumaGrid {
        LumaGrid(cols: layout.cellCols, rows: layout.cellRows, pixels: Array(repeating: value, count: layout.cellCols * layout.cellRows))
    }

    func testLayoutDimensions() {
        XCTAssertEqual(layout.cellCols, 80)
        XCTAssertEqual(layout.cellRows, 60)
        XCTAssertEqual(layout.tileCols, 10)
        XCTAssertEqual(layout.tileRows, 8)
        assertRect(layout.tileRect(layout.tileIndex(col: 2, row: 6)), CGRect(x: 128, y: 384, width: 64, height: 64))
    }

    func testLayoutClampsPartialEdgeTiles() {
        let l = TileLayout(displaySize: CGSize(width: 700, height: 500))
        XCTAssertEqual(l.tileCols, 11)
        assertRect(l.tileRect(l.tileIndex(col: 10, row: 0)), CGRect(x: 640, y: 0, width: 60, height: 64))
    }

    func testFirstFrameMarksEverythingChanged() {
        var d = ChangeDetector(layout: layout)
        let r = d.compare(flat(100))
        XCTAssertTrue(r.isFirstFrame)
        XCTAssertEqual(r.changedTiles.count, layout.tileCount)
    }

    func testIdenticalFramesReportNothing() {
        var d = ChangeDetector(layout: layout)
        _ = d.compare(flat(100))
        XCTAssertTrue(d.compare(flat(100)).changedTiles.isEmpty)
    }

    func testBlockChangeFlagsOnlyItsTile() {
        var d = ChangeDetector(layout: layout)
        _ = d.compare(flat(100))
        var g = flat(100)
        for cy in 8..<16 { for cx in 8..<16 { g.pixels[cy * layout.cellCols + cx] = 200 } }
        XCTAssertEqual(d.compare(g).changedTiles, [layout.tileIndex(col: 1, row: 1)])
    }

    func testSmallTextLikeChangeIsDetected() {
        var d = ChangeDetector(layout: layout)
        _ = d.compare(flat(100))
        var g = flat(100)
        for cx in 8..<14 { g.pixels[8 * layout.cellCols + cx] = 220 }   // 6 of 64 cells: thin subtitle stroke
        XCTAssertEqual(d.compare(g).changedTiles, [layout.tileIndex(col: 1, row: 1)])
    }

    func testSensorNoiseIsIgnored() {
        var d = ChangeDetector(layout: layout)
        _ = d.compare(flat(100))
        var g = flat(100)
        for i in 0..<g.pixels.count { g.pixels[i] = i % 2 == 0 ? 102 : 98 }
        XCTAssertTrue(d.compare(g).changedTiles.isEmpty)
    }

    func testSingleCellBlipIsIgnored() {
        var d = ChangeDetector(layout: layout)
        _ = d.compare(flat(100))
        var g = flat(100)
        g.pixels[8 * layout.cellCols + 8] = 200
        XCTAssertTrue(d.compare(g).changedTiles.isEmpty)
    }

    func testWrongSizedGridIsIgnoredSafely() {
        var d = ChangeDetector(layout: layout)
        let r = d.compare(LumaGrid(cols: 3, rows: 3, pixels: Array(repeating: 0, count: 9)))
        XCTAssertTrue(r.changedTiles.isEmpty)
    }

    func testChangedFraction() {
        var d = ChangeDetector(layout: layout)
        _ = d.compare(flat(0))
        XCTAssertEqual(d.compare(flat(255)).changedFraction, 1.0, accuracy: 0.0001)
    }
}
