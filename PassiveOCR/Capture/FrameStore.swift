import Foundation
import CoreVideo
import CoreImage

/// Holds the most recent frame so OCR can crop from it after the stream callback has returned.
final class FrameStore: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer: CVPixelBuffer?

    var latest: CVPixelBuffer? {
        lock.lock(); defer { lock.unlock() }
        return buffer
    }

    func set(_ newValue: CVPixelBuffer?) {
        lock.lock(); buffer = newValue; lock.unlock()
    }
}

/// Crops a region out of a captured frame (renders only the requested rectangle).
enum FrameCropper {
    private static let context = CIContext(options: [.cacheIntermediates: false])

    /// `upscale` > 1 enlarges the crop with Lanczos before OCR. Vision reports normalized boxes, so geometry is unaffected.
    static func cgImage(from buffer: CVPixelBuffer, crop: CropGeometry, upscale: CGFloat = 1) -> CGImage? {
        var image = CIImage(cvPixelBuffer: buffer).cropped(to: crop.pixelRectBottomLeft)
        if upscale > 1 {
            image = image.applyingFilter("CILanczosScaleTransform",
                                         parameters: [kCIInputScaleKey: upscale, kCIInputAspectRatioKey: 1.0])
        }
        return context.createCGImage(image, from: image.extent)
    }
}

/// Samples a coarse luma grid directly from a BGRA pixel buffer (4 samples per cell, no full-frame copy).
enum FrameSampler {
    static func lumaGrid(from buffer: CVPixelBuffer, layout: TileLayout) -> LumaGrid? {
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        let cols = layout.cellCols, rows = layout.cellRows
        guard width > 0, height > 0 else { return nil }
        let ptr = base.assumingMemoryBound(to: UInt8.self)
        var out = [UInt8](repeating: 0, count: cols * rows)
        // BGRA: B=p[0], G=p[1], R=p[2]
        func luma(_ p: UnsafePointer<UInt8>) -> Int {
            (Int(p[0]) * 29 + Int(p[1]) * 150 + Int(p[2]) * 77) >> 8
        }

        for cy in 0..<rows {
            let y0 = cy * height / rows
            let y1 = max(y0 + 1, (cy + 1) * height / rows)
            let ya = min(height - 1, y0 + (y1 - y0) / 4)
            let yb = min(height - 1, y0 + (3 * (y1 - y0)) / 4)
            for cx in 0..<cols {
                let x0 = cx * width / cols
                let x1 = max(x0 + 1, (cx + 1) * width / cols)
                let xa = min(width - 1, x0 + (x1 - x0) / 4)
                let xb = min(width - 1, x0 + (3 * (x1 - x0)) / 4)
                let r0 = ptr + ya * stride, r1 = ptr + yb * stride
                let sum = luma(r0 + xa * 4) + luma(r0 + xb * 4) + luma(r1 + xa * 4) + luma(r1 + xb * 4)
                out[cy * cols + cx] = UInt8(truncatingIfNeeded: sum / 4)
            }
        }
        return LumaGrid(cols: cols, rows: rows, pixels: out)
    }
}
