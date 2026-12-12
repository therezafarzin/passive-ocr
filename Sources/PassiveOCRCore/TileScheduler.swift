import Foundation

struct SchedulerOutput: Equatable {
    var regions: [CGRect]
    var nextWake: TimeInterval?

    static func == (lhs: SchedulerOutput, rhs: SchedulerOutput) -> Bool {
        lhs.regions.count == rhs.regions.count &&
        zip(lhs.regions, rhs.regions).allSatisfy {
            $0.0.origin.x == $0.1.origin.x &&
            $0.0.origin.y == $0.1.origin.y &&
            $0.0.size.width == $0.1.size.width &&
            $0.0.size.height == $0.1.size.height
        } &&
        lhs.nextWake == rhs.nextWake
    }
}

struct TileScheduler {
    struct Config: Equatable {
        var stableDelay: TimeInterval
        var minInterval: TimeInterval
        var regionPadding: CGFloat = 48
        var maxRegions: Int = 4
        var fullScreenAreaFraction: CGFloat = 0.6
        var subtitleBandStart: CGFloat = 0.65

        init(profile: PerformanceProfile) {
            stableDelay = profile.stableDelay
            minInterval = profile.minInterval
        }

        init(stableDelay: TimeInterval, minInterval: TimeInterval) {
            self.stableDelay = stableDelay
            self.minInterval = minInterval
        }
    }

    let layout: TileLayout
    var config: Config
    private var lastChange: [TimeInterval]
    private var dirty: [Bool]
    private var lastRun: TimeInterval = -.infinity

    init(layout: TileLayout, config: Config) {
        self.layout = layout
        self.config = config
        lastChange = Array(repeating: -.infinity, count: layout.tileCount)
        dirty = Array(repeating: false, count: layout.tileCount)
    }

    var dirtyTileCount: Int { dirty.filter { $0 }.count }

    mutating func ingest(_ report: ChangeReport, now: TimeInterval) {
        for t in report.changedTiles where t >= 0 && t < dirty.count {
            dirty[t] = true
            lastChange[t] = now
        }
    }

    mutating func invalidateAll(now: TimeInterval) {
        for t in 0..<dirty.count {
            dirty[t] = true
            lastChange[t] = now
        }
    }

    mutating func decide(now: TimeInterval) -> SchedulerOutput {
        let dirtyTiles = dirty.indices.filter { dirty[$0] }
        if dirtyTiles.isEmpty {
            return SchedulerOutput(regions: [], nextWake: nil)
        }

        var readyTiles: [Int] = []
        var earliestPending: TimeInterval? = nil

        for t in dirtyTiles {
            let readyAt = lastChange[t] + config.stableDelay
            if now >= readyAt {
                readyTiles.append(t)
            } else {
                earliestPending = min(earliestPending ?? readyAt, readyAt)
            }
        }

        if readyTiles.isEmpty {
            return SchedulerOutput(regions: [], nextWake: earliestPending)
        }

        let allowedAt = lastRun + config.minInterval
        if now < allowedAt {
            return SchedulerOutput(regions: [], nextWake: allowedAt)
        }

        let readyClusters = clusters(of: readyTiles)
        var rects = readyClusters.map { padded(boundingRect(of: $0)) }
        rects = TileScheduler.mergeOverlapping(rects)

        let display = layout.displayRect
        let totalArea = rects.reduce(CGFloat.zero) { partial, rect in
            partial + rect.size.width * rect.size.height
        }

        let displayArea = display.size.width * display.size.height
        if rects.count > config.maxRegions ||
            totalArea > config.fullScreenAreaFraction * displayArea {
            rects = [display]
        }

        let bandY = display.origin.y + display.size.height * config.subtitleBandStart
        rects.sort(by: { (a: CGRect, b: CGRect) -> Bool in
            let aLow = a.origin.y + a.size.height / 2 >= bandY
            let bLow = b.origin.y + b.size.height / 2 >= bandY
            if aLow != bLow { return aLow }
            let aArea = a.size.width * a.size.height
            let bArea = b.size.width * b.size.height
            return aArea < bArea
        })

        for t in readyTiles { dirty[t] = false }
        lastRun = now
        return SchedulerOutput(regions: rects, nextWake: earliestPending)
    }

    private func boundingRect(of cluster: [Int]) -> CGRect {
        var result = layout.tileRect(cluster[0])
        for tile in cluster.dropFirst() {
            result = Self.boundingUnion(result, layout.tileRect(tile))
        }
        return result
    }

    private func padded(_ rect: CGRect) -> CGRect {
        let display = layout.displayRect
        let left = max(display.origin.x, rect.origin.x - config.regionPadding)
        let top = max(display.origin.y, rect.origin.y - config.regionPadding)
        let right = min(
            display.origin.x + display.size.width,
            rect.origin.x + rect.size.width + config.regionPadding
        )
        let bottom = min(
            display.origin.y + display.size.height,
            rect.origin.y + rect.size.height + config.regionPadding
        )

        return CGRect(
            origin: CGPoint(x: left, y: top),
            size: CGSize(width: max(0, right - left), height: max(0, bottom - top))
        )
    }

    private func clusters(of tiles: [Int]) -> [[Int]] {
        var remaining = Set(tiles)
        var result: [[Int]] = []

        while let seed = remaining.first {
            remaining.remove(seed)
            var queue = [seed]
            var cluster: [Int] = []

            while let tile = queue.popLast() {
                cluster.append(tile)
                let col = tile % layout.tileCols
                let row = tile / layout.tileCols

                for dr in -1...1 {
                    for dc in -1...1 where dr != 0 || dc != 0 {
                        let c = col + dc
                        let r = row + dr
                        guard c >= 0, c < layout.tileCols,
                              r >= 0, r < layout.tileRows else { continue }

                        let neighbor = layout.tileIndex(col: c, row: r)
                        if remaining.remove(neighbor) != nil {
                            queue.append(neighbor)
                        }
                    }
                }
            }
            result.append(cluster)
        }
        return result
    }

    private static func boundingUnion(_ a: CGRect, _ b: CGRect) -> CGRect {
        let left = min(a.origin.x, b.origin.x)
        let top = min(a.origin.y, b.origin.y)
        let right = max(a.origin.x + a.size.width, b.origin.x + b.size.width)
        let bottom = max(a.origin.y + a.size.height, b.origin.y + b.size.height)

        return CGRect(
            origin: CGPoint(x: left, y: top),
            size: CGSize(width: right - left, height: bottom - top)
        )
    }

    private static func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
        a.origin.x < b.origin.x + b.size.width &&
        a.origin.x + a.size.width > b.origin.x &&
        a.origin.y < b.origin.y + b.size.height &&
        a.origin.y + a.size.height > b.origin.y
    }

    static func mergeOverlapping(_ input: [CGRect]) -> [CGRect] {
        var rects = input
        var merged = true

        while merged {
            merged = false

            outer: for i in 0..<rects.count {
                for j in (i + 1)..<rects.count {
                    if overlaps(rects[i], rects[j]) {
                        rects[i] = boundingUnion(rects[i], rects[j])
                        rects.remove(at: j)
                        merged = true
                        break outer
                    }
                }
            }
        }
        return rects
    }
}
