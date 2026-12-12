import XCTest
#if canImport(PassiveOCRCore)
@testable import PassiveOCRCore
#endif

final class CoordinateMapperTests: XCTestCase {
    func testVisionFullRectMapsToRegion() {
        let region = CGRect(x: 100, y: 200, width: 400, height: 300)
        assertRect(CoordinateMapper.visionToDisplayLocal(CGRect(x: 0, y: 0, width: 1, height: 1), region: region), region)
    }

    func testVisionFlipsYAxis() {
        let region = CGRect(x: 100, y: 200, width: 400, height: 300)
        // A box in the TOP quarter of the image (Vision y is measured from the bottom) lands at the top of the region.
        let top = CoordinateMapper.visionToDisplayLocal(CGRect(x: 0.25, y: 0.75, width: 0.5, height: 0.25), region: region)
        assertRect(top, CGRect(x: 200, y: 200, width: 200, height: 75))
        let bottomHalf = CoordinateMapper.visionToDisplayLocal(CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25), region: region)
        assertRect(bottomHalf, CGRect(x: 200, y: 275, width: 200, height: 75))
    }

    func testVisionRoundTrip() {
        let region = CGRect(x: 30, y: 640, width: 1200, height: 240)
        let local = CGRect(x: 300, y: 700, width: 220, height: 36)
        let back = CoordinateMapper.visionToDisplayLocal(CoordinateMapper.displayLocalToVision(local, region: region), region: region)
        assertRect(back, local)
    }

    func testCropGeometrySnapsToPixelsOnRetina() {
        let g = CoordinateMapper.cropGeometry(region: CGRect(x: 10.3, y: 20.2, width: 100.5, height: 50.1),
                                              scale: 2, pixelSize: CGSize(width: 2880, height: 1800))
        assertRect(g.pixelRectTopLeft, CGRect(x: 20, y: 40, width: 202, height: 101))
        assertRect(g.pixelRectBottomLeft, CGRect(x: 20, y: 1659, width: 202, height: 101))
        assertRect(g.pointRegion, CGRect(x: 10, y: 20, width: 101, height: 50.5))
    }

    func testCropGeometryClampsToFrame() {
        let g = CoordinateMapper.cropGeometry(region: CGRect(x: 1400, y: 880, width: 100, height: 100),
                                              scale: 2, pixelSize: CGSize(width: 2880, height: 1800))
        XCTAssertEqual(g.pixelRectTopLeft.maxX, 2880)
        XCTAssertEqual(g.pixelRectTopLeft.maxY, 1800)
        XCTAssertEqual(g.pixelRectBottomLeft.minY, 0)
    }

    func testAppKitToDisplayLocalPrimary() {
        let frame = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let local = CoordinateMapper.appKitGlobalToDisplayLocal(CGPoint(x: 100, y: 800), screenFrame: frame)
        XCTAssertEqual(local, CGPoint(x: 100, y: 100))
    }

    func testAppKitToDisplayLocalSecondaryLeftOfPrimary() {
        let frame = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let global = CGPoint(x: -1820, y: 980)
        let local = CoordinateMapper.appKitGlobalToDisplayLocal(global, screenFrame: frame)
        XCTAssertEqual(local, CGPoint(x: 100, y: 100))
        XCTAssertEqual(CoordinateMapper.displayLocalToAppKitGlobal(local, screenFrame: frame), global)
    }

    func testAppKitToDisplayLocalSecondaryAbovePrimary() {
        let frame = CGRect(x: 0, y: 900, width: 1920, height: 1080)
        let local = CoordinateMapper.appKitGlobalToDisplayLocal(CGPoint(x: 50, y: 1900), screenFrame: frame)
        XCTAssertEqual(local, CGPoint(x: 50, y: 80))
    }

    func testQuartzConversion() {
        XCTAssertEqual(CoordinateMapper.appKitToQuartz(CGPoint(x: 100, y: 800), primaryScreenHeight: 900), CGPoint(x: 100, y: 100))
    }

    func testQuartzRectToAppKitRect() {
        let r = CoordinateMapper.quartzToAppKitRect(CGRect(x: 100, y: 50, width: 800, height: 600), primaryScreenHeight: 900)
        assertRect(r, CGRect(x: 100, y: 250, width: 800, height: 600))
    }
}
