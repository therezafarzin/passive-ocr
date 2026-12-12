import Foundation

/// Geometry of the coarse grid used for change detection.
/// A display is divided into small "cells" (sampled luma) grouped into larger "tiles" (scheduling unit).
struct TileLayout: Equatable {
    let displaySize: CGSize          // points
    let cellPoints: CGFloat
    let tileCells: Int
    let cellCols: Int
    let cellRows: Int
    let tileCols: Int
    let tileRows: Int

    init(displaySize: CGSize, cellPoints: CGFloat = 8, tileCells: Int = 8) {
        self.displaySize = displaySize
        self.cellPoints = cellPoints
        self.tileCells = tileCells
        cellCols = max(1, Int(ceil(displaySize.width / cellPoints)))
        cellRows = max(1, Int(ceil(displaySize.height / cellPoints)))
        tileCols = max(1, Int(ceil(Double(cellCols) / Double(tileCells))))
        tileRows = max(1, Int(ceil(Double(cellRows) / Double(tileCells))))
    }

    var tileCount: Int { tileCols * tileRows }
    var tilePoints: CGFloat { cellPoints * CGFloat(tileCells) }
    var displayRect: CGRect { CGRect(origin: CGPoint(x: 0, y: 0), size: displaySize) }

    func tileIndex(col: Int, row: Int) -> Int { row * tileCols + col }

    /// Tile rectangle in display-local points (top-left origin), clamped to the display.
    func tileRect(_ index: Int) -> CGRect {
        let col = index % tileCols, row = index / tileCols
        let ts = tilePoints
        let x = CGFloat(col) * ts, y = CGFloat(row) * ts
        return CGRect(origin: CGPoint(x: x, y: y),
                      size: CGSize(width: min(ts, displaySize.width - x),
                                   height: min(ts, displaySize.height - y)))
    }


    static func == (lhs: TileLayout, rhs: TileLayout) -> Bool {
        lhs.displaySize.width == rhs.displaySize.width &&
        lhs.displaySize.height == rhs.displaySize.height &&
        lhs.cellPoints == rhs.cellPoints &&
        lhs.tileCells == rhs.tileCells &&
        lhs.cellCols == rhs.cellCols &&
        lhs.cellRows == rhs.cellRows &&
        lhs.tileCols == rhs.tileCols &&
        lhs.tileRows == rhs.tileRows
    }
}

/// Downsampled luminance of a frame: one byte per cell.
struct LumaGrid: Equatable {
    let cols: Int
    let rows: Int
    var pixels: [UInt8]
}

struct ChangeReport: Equatable {
    var changedTiles: [Int]
    var totalTiles: Int
    var isFirstFrame: Bool
    var changedFraction: Double { totalTiles == 0 ? 0 : Double(changedTiles.count) / Double(totalTiles) }
}

/// Cheap frame differencing on the luma grid. A tile counts as changed when its mean luma moved noticeably OR
/// enough cells inside it changed strongly (which is what a subtitle appearing over a static background looks like).
struct ChangeDetector {
    let layout: TileLayout
    var meanThreshold: Double = 3.0
    var cellDelta: Int = 18
    var cellFraction: Double = 0.03
    private var previous: LumaGrid?

    init(layout: TileLayout) { self.layout = layout }

    mutating func reset() { previous = nil }

    mutating func compare(_ grid: LumaGrid) -> ChangeReport {
        defer { previous = grid }
        guard grid.cols == layout.cellCols, grid.rows == layout.cellRows else {
            return ChangeReport(changedTiles: [], totalTiles: layout.tileCount, isFirstFrame: false)
        }
        guard let prev = previous, prev.cols == grid.cols, prev.rows == grid.rows else {
            return ChangeReport(changedTiles: Array(0..<layout.tileCount), totalTiles: layout.tileCount, isFirstFrame: true)
        }
        let tc = layout.tileCount
        var sum = [Int](repeating: 0, count: tc)
        var big = [Int](repeating: 0, count: tc)
        var cnt = [Int](repeating: 0, count: tc)
        let cols = grid.cols
        for cy in 0..<grid.rows {
            let tileRowBase = (cy / layout.tileCells) * layout.tileCols
            let rowBase = cy * cols
            for cx in 0..<cols {
                let t = tileRowBase + cx / layout.tileCells
                let d = abs(Int(grid.pixels[rowBase + cx]) - Int(prev.pixels[rowBase + cx]))
                sum[t] += d
                if d >= cellDelta { big[t] += 1 }
                cnt[t] += 1
            }
        }
        var changed: [Int] = []
        for t in 0..<tc where cnt[t] > 0 {
            let mean = Double(sum[t]) / Double(cnt[t])
            let frac = Double(big[t]) / Double(cnt[t])
            if mean > meanThreshold || frac > cellFraction { changed.append(t) }
        }
        return ChangeReport(changedTiles: changed, totalTiles: tc, isFirstFrame: false)
    }
}
