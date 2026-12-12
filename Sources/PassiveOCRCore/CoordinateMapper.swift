import Foundation

/// Pixel/point crop computed for one OCR region of a captured frame.
struct CropGeometry: Equatable {
    var pixelRectTopLeft: CGRect
    var pixelRectBottomLeft: CGRect
    var pointRegion: CGRect

    static func == (lhs: CropGeometry, rhs: CropGeometry) -> Bool {
        func same(_ a: CGRect, _ b: CGRect) -> Bool {
            a.origin.x == b.origin.x &&
            a.origin.y == b.origin.y &&
            a.size.width == b.size.width &&
            a.size.height == b.size.height
        }
        return same(lhs.pixelRectTopLeft, rhs.pixelRectTopLeft) &&
               same(lhs.pixelRectBottomLeft, rhs.pixelRectBottomLeft) &&
               same(lhs.pointRegion, rhs.pointRegion)
    }
}

/// All coordinate-space conversions live here so they can be unit tested.
enum CoordinateMapper {

    /// Vision normalized rect (bottom-left origin) → display-local points (top-left origin).
    static func visionToDisplayLocal(_ n: CGRect, region: CGRect) -> CGRect {
        let x = region.origin.x + n.origin.x * region.size.width
        let y = region.origin.y + (1 - n.origin.y - n.size.height) * region.size.height
        let width = n.size.width * region.size.width
        let height = n.size.height * region.size.height
        return CGRect(origin: CGPoint(x: x, y: y),
                      size: CGSize(width: width, height: height))
    }

    /// Display-local rect → normalized Vision rect relative to region.
    static func displayLocalToVision(_ r: CGRect, region: CGRect) -> CGRect {
        let rw = region.size.width
        let rh = region.size.height
        guard rw > 0, rh > 0 else {
            return CGRect(origin: CGPoint(x: 0, y: 0),
                          size: CGSize(width: 0, height: 0))
        }

        let x = (r.origin.x - region.origin.x) / rw
        let y = 1 - ((r.origin.y + r.size.height - region.origin.y) / rh)
        let width = r.size.width / rw
        let height = r.size.height / rh
        return CGRect(origin: CGPoint(x: x, y: y),
                      size: CGSize(width: width, height: height))
    }

    /// Snaps a display-local point region to whole pixels of a captured frame.
    static func cropGeometry(region: CGRect, scale: CGFloat, pixelSize: CGSize) -> CropGeometry {
        guard scale > 0 else {
            let zero = CGRect(origin: CGPoint(x: 0, y: 0),
                              size: CGSize(width: 0, height: 0))
            return CropGeometry(pixelRectTopLeft: zero,
                                pixelRectBottomLeft: zero,
                                pointRegion: zero)
        }

        let x0 = max(0, (region.origin.x * scale).rounded(.down))
        let y0 = max(0, (region.origin.y * scale).rounded(.down))
        let x1 = min(pixelSize.width, ((region.origin.x + region.size.width) * scale).rounded(.up))
        let y1 = min(pixelSize.height, ((region.origin.y + region.size.height) * scale).rounded(.up))

        let width = max(0, x1 - x0)
        let height = max(0, y1 - y0)

        let topLeft = CGRect(origin: CGPoint(x: x0, y: y0),
                             size: CGSize(width: width, height: height))
        let bottomLeft = CGRect(origin: CGPoint(x: x0, y: pixelSize.height - y0 - height),
                                size: CGSize(width: width, height: height))
        let points = CGRect(origin: CGPoint(x: x0 / scale, y: y0 / scale),
                            size: CGSize(width: width / scale, height: height / scale))

        return CropGeometry(pixelRectTopLeft: topLeft,
                            pixelRectBottomLeft: bottomLeft,
                            pointRegion: points)
    }

    /// AppKit global point (bottom-left origin) → display-local point (top-left origin).
    static func appKitGlobalToDisplayLocal(_ p: CGPoint, screenFrame: CGRect) -> CGPoint {
        CGPoint(x: p.x - screenFrame.origin.x,
                y: screenFrame.origin.y + screenFrame.size.height - p.y)
    }

    /// Display-local point → AppKit global point.
    static func displayLocalToAppKitGlobal(_ p: CGPoint, screenFrame: CGRect) -> CGPoint {
        CGPoint(x: p.x + screenFrame.origin.x,
                y: screenFrame.origin.y + screenFrame.size.height - p.y)
    }

    /// AppKit global point → Quartz global point (used for posting CGEvents).
    static func appKitToQuartz(_ p: CGPoint, primaryScreenHeight: CGFloat) -> CGPoint {
        CGPoint(x: p.x, y: primaryScreenHeight - p.y)
    }

    /// Quartz global rect (top-left origin) → AppKit global rect (bottom-left origin).
    static func quartzToAppKitRect(_ r: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(origin: CGPoint(x: r.origin.x,
                               y: primaryScreenHeight - r.origin.y - r.size.height),
               size: CGSize(width: r.size.width, height: r.size.height))
    }
}
