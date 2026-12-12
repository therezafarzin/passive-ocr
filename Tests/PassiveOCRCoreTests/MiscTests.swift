import XCTest
#if canImport(PassiveOCRCore)
@testable import PassiveOCRCore
#endif

final class OCRFilterTests: XCTestCase {
    private let box = CGRect(x: 0, y: 0, width: 80, height: 20)

    func testKeepsNormalText() {
        XCTAssertTrue(OCRFilter.keep(text: "Hello", rect: box, confidence: 0.9, minConfidence: 0.3))
    }
    func testDropsLowConfidence() {
        XCTAssertFalse(OCRFilter.keep(text: "Hello", rect: box, confidence: 0.1, minConfidence: 0.3))
    }
    func testDropsTinyBoxes() {
        XCTAssertFalse(OCRFilter.keep(text: "Hello", rect: CGRect(x: 0, y: 0, width: 80, height: 3), confidence: 0.9, minConfidence: 0.3))
    }
    func testDropsSymbolOnlyNoise() {
        XCTAssertFalse(OCRFilter.keep(text: "|-- ~", rect: box, confidence: 0.9, minConfidence: 0.3))
    }
    func testKeepsNumbersAndNonLatinText() {
        XCTAssertTrue(OCRFilter.keep(text: "2026", rect: box, confidence: 0.9, minConfidence: 0.3))
        XCTAssertTrue(OCRFilter.keep(text: "字幕", rect: box, confidence: 0.9, minConfidence: 0.3))
    }
}

final class PerformanceProfileTests: XCTestCase {
    func testLookupFallsBackToBalanced() {
        XCTAssertEqual(PerformanceProfile.profile(id: "nope"), .balanced)
        XCTAssertEqual(PerformanceProfile.profile(id: "battery"), .batterySaver)
    }

    func testProfilesTradeResponsivenessForPower() {
        XCTAssertGreaterThan(PerformanceProfile.batterySaver.stableDelay, PerformanceProfile.balanced.stableDelay)
        XCTAssertGreaterThan(PerformanceProfile.balanced.stableDelay, PerformanceProfile.responsive.stableDelay)
        XCTAssertLessThan(PerformanceProfile.batterySaver.captureFPS, PerformanceProfile.responsive.captureFPS)
    }

    func testSchedulerConfigFollowsProfile() {
        let c = TileScheduler.Config(profile: .responsive)
        XCTAssertEqual(c.stableDelay, PerformanceProfile.responsive.stableDelay)
        XCTAssertEqual(c.minInterval, PerformanceProfile.responsive.minInterval)
    }
}

final class RegionToolsTests: XCTestCase {
    func testSmallRegionIsNotSplit() {
        let r = CGRect(x: 0, y: 0, width: 800, height: 600)
        XCTAssertEqual(RegionSplitter.bands(for: r), [r])
    }

    func testTallRegionIsSplitIntoOverlappingBandsCoveringEverything() {
        let r = CGRect(x: 10, y: 0, width: 1000, height: 1500)
        let bands = RegionSplitter.bands(for: r)
        XCTAssertEqual(bands.count, 3)
        XCTAssertEqual(bands.first!.minY, 0)
        XCTAssertEqual(bands.last!.maxY, 1500)
        for (a, b) in zip(bands, bands.dropFirst()) { XCTAssertGreaterThan(a.maxY, b.minY, "bands must overlap") }
        XCTAssertTrue(bands.allSatisfy { $0.minX == 10 && $0.width == 1000 && $0.height <= 700 })
    }

    func testDedupeKeepsMoreConfidentOfOverlappingLines() {
        let a = makeLine("Same line", x: 100, y: 100, confidence: 0.6)
        let b = makeLine("Same line", x: 101, y: 101, confidence: 0.9)
        let c = makeLine("Other line", x: 100, y: 400, confidence: 0.5)
        let merged = LineMerger.dedupe([a, b, c])
        XCTAssertEqual(merged.count, 2)
        XCTAssertTrue(merged.contains { $0.confidence == 0.9 })
        XCTAssertTrue(merged.contains { $0.text == "Other line" })
    }
}
