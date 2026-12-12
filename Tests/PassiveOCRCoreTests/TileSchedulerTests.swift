import XCTest
#if canImport(PassiveOCRCore)
@testable import PassiveOCRCore
#endif

final class TileSchedulerTests: XCTestCase {
    private let layout = TileLayout(displaySize: CGSize(width: 640, height: 480))   // 10x8 tiles of 64pt
    private let display = CGRect(x: 0, y: 0, width: 640, height: 480)

    private func makeScheduler(stable: TimeInterval = 0.5, minInterval: TimeInterval = 1.0) -> TileScheduler {
        TileScheduler(layout: layout, config: TileScheduler.Config(stableDelay: stable, minInterval: minInterval))
    }
    private func report(_ tiles: [Int]) -> ChangeReport {
        ChangeReport(changedTiles: tiles, totalTiles: layout.tileCount, isFirstFrame: false)
    }
    private var allTiles: [Int] { Array(0..<layout.tileCount) }
    private func tile(_ col: Int, _ row: Int) -> Int { layout.tileIndex(col: col, row: row) }

    func testNothingDirtyMeansIdle() {
        var s = makeScheduler()
        let out = s.decide(now: 10)
        XCTAssertTrue(out.regions.isEmpty)
        XCTAssertNil(out.nextWake)
    }

    func testFirstFrameIsRecognizedFullScreenAfterStableDelay() {
        var s = makeScheduler()
        s.ingest(report(allTiles), now: 0)
        let early = s.decide(now: 0.2)
        XCTAssertTrue(early.regions.isEmpty)
        XCTAssertEqual(early.nextWake!, 0.5, accuracy: 1e-9)
        XCTAssertEqual(s.decide(now: 0.5).regions, [display])
        let after = s.decide(now: 0.6)
        XCTAssertTrue(after.regions.isEmpty)
        XCTAssertNil(after.nextWake)
    }

    func testContinuousMotionNeverTriggersOCR() {
        var s = makeScheduler()
        var t = 0.0
        while t <= 3.0 {
            s.ingest(report(allTiles), now: t)        // a playing video changes everything every frame
            XCTAssertTrue(s.decide(now: t).regions.isEmpty, "OCR must not run during playback (t=\(t))")
            t += 0.1
        }
        // The user pauses: no more changes. OCR runs once the picture has been still for stableDelay.
        XCTAssertTrue(s.decide(now: 3.3).regions.isEmpty)
        XCTAssertEqual(s.decide(now: 3.6).regions, [display])
    }

    func testLocalChangeProducesPaddedClampedRegion() {
        var s = makeScheduler()
        s.ingest(report(allTiles), now: 0)
        _ = s.decide(now: 0.5)                         // initial full pass
        s.ingest(report([tile(2, 6)]), now: 2.0)
        let out = s.decide(now: 2.5)
        XCTAssertEqual(out.regions.count, 1)
        // tile (128,384,64,64) padded by 48 and clamped to 640x480
        assertRect(out.regions[0], CGRect(x: 80, y: 336, width: 160, height: 144))
    }

    func testMinIntervalDelaysTheNextRound() {
        var s = makeScheduler(stable: 0.5, minInterval: 1.0)
        s.ingest(report(allTiles), now: 0)
        _ = s.decide(now: 0.5)                         // lastRun = 0.5
        s.ingest(report([tile(2, 6)]), now: 0.6)
        let early = s.decide(now: 1.2)                 // stable since 1.1 but rate-limited until 1.5
        XCTAssertTrue(early.regions.isEmpty)
        XCTAssertEqual(early.nextWake!, 1.5, accuracy: 1e-9)
        XCTAssertEqual(s.decide(now: 1.5).regions.count, 1)
    }

    func testIndependentClustersAreSeparateAndSubtitleBandComesFirst() {
        var s = makeScheduler()
        s.ingest(report([tile(0, 0), tile(9, 7)]), now: 0)
        let out = s.decide(now: 0.5)
        XCTAssertEqual(out.regions.count, 2)
        XCTAssertGreaterThan(out.regions[0].midY, out.regions[1].midY, "lower (subtitle) region must be recognized first")
    }

    func testUnstableClusterDoesNotBlockStableOne() {
        var s = makeScheduler()
        s.ingest(report([tile(0, 0), tile(9, 7)]), now: 0)
        s.ingest(report([tile(9, 7)]), now: 0.4)       // bottom-right keeps changing
        let out = s.decide(now: 0.5)
        XCTAssertEqual(out.regions.count, 1)
        XCTAssertLessThan(out.regions[0].midY, 100)    // the top-left one
        XCTAssertEqual(out.nextWake!, 0.9, accuracy: 1e-9)
    }

    func testAnimatedTileDoesNotBlockTheRestOfTheArea() {
        var s = makeScheduler()
        s.ingest(report(allTiles), now: 0)
        s.ingest(report([tile(5, 4)]), now: 0.4)         // an ad / caret keeps animating in the middle
        let out = s.decide(now: 0.5)
        XCTAssertEqual(out.regions, [display], "all other tiles must be recognized even though one tile is still moving")
        XCTAssertEqual(out.nextWake!, 0.9, accuracy: 1e-9)
        XCTAssertEqual(s.dirtyTileCount, 1)
    }

    func testAdjacentTilesFormOneCluster() {
        var s = makeScheduler()
        s.ingest(report([tile(3, 3), tile(4, 3), tile(4, 4)]), now: 0)
        XCTAssertEqual(s.decide(now: 0.5).regions.count, 1)
    }

    func testTooManyClustersCollapseToFullScreen() {
        var s = makeScheduler()
        let tiles = [tile(0, 0), tile(3, 0), tile(6, 0), tile(9, 0), tile(0, 6)]
        s.ingest(report(tiles), now: 0)
        XCTAssertEqual(s.decide(now: 0.5).regions, [display])
    }

    func testInvalidateAllRequeuesEverything() {
        var s = makeScheduler(stable: 0.5, minInterval: 0.1)
        s.ingest(report(allTiles), now: 0)
        _ = s.decide(now: 0.5)
        s.invalidateAll(now: 5)
        XCTAssertTrue(s.decide(now: 5.2).regions.isEmpty)
        XCTAssertEqual(s.decide(now: 5.5).regions, [display])
    }

    func testMergeOverlappingRects() {
        let merged = TileScheduler.mergeOverlapping([
            CGRect(x: 0, y: 0, width: 100, height: 100),
            CGRect(x: 50, y: 50, width: 100, height: 100),
            CGRect(x: 500, y: 500, width: 10, height: 10),
        ])
        XCTAssertEqual(merged.count, 2)
        XCTAssertTrue(merged.contains(CGRect(x: 0, y: 0, width: 150, height: 150)))
    }
}
