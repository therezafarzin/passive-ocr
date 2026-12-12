import Foundation
import ScreenCaptureKit
import CoreMedia
import CoreVideo

/// One ScreenCaptureKit stream for the single chosen window. Frames are reduced to a luma grid on the capture queue and
/// handed to the pipeline through a bounded AsyncStream (a slow consumer drops frames instead of piling them up).
final class CaptureSession: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let pipeline: DisplayPipeline

    private let filter: SCContentFilter
    private let windowSize: CGSize
    private let scale: CGFloat
    private let layout: TileLayout
    private let frames: FrameStore
    private let queue = DispatchQueue(label: "PassiveOCR.capture", qos: .userInitiated)
    private var stream: SCStream?
    private var continuation: AsyncStream<(LumaGrid, TimeInterval)>.Continuation?
    private var consumer: Task<Void, Never>?

    var onUnexpectedStop: (@Sendable (Error) -> Void)?

    init(filter: SCContentFilter, windowSize: CGSize, scale: CGFloat, settings: RecognitionSettings,
         publishIndex: @escaping @Sendable (TextIndex) -> Void,
         publishStats: @escaping @Sendable (PipelineStats) -> Void) {
        let store = FrameStore()
        let tileLayout = TileLayout(displaySize: windowSize)
        self.filter = filter
        self.windowSize = windowSize
        self.scale = scale
        self.layout = tileLayout
        self.frames = store
        self.pipeline = DisplayPipeline(layout: tileLayout, scale: scale, frames: store, settings: settings,
                                        publishIndex: publishIndex, publishStats: publishStats)
        super.init()
    }

    private func makeConfiguration(profile: PerformanceProfile) -> SCStreamConfiguration {
        let config = SCStreamConfiguration()
        config.width = max(16, Int((windowSize.width * scale).rounded()))
        config.height = max(16, Int((windowSize.height * scale).rounded()))
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(1, profile.captureFPS)))
        config.queueDepth = 5
        config.showsCursor = false
        config.capturesAudio = false
        config.scalesToFit = false
        config.ignoreShadowsSingleWindow = true     // the image must be exactly the window frame
        config.captureResolution = .best
        return config
    }

    func start(profile: PerformanceProfile) async throws {
        let stream = SCStream(filter: filter, configuration: makeConfiguration(profile: profile), delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)

        let (grids, continuation) = AsyncStream<(LumaGrid, TimeInterval)>.makeStream(bufferingPolicy: .bufferingNewest(2))
        self.continuation = continuation
        let pipeline = self.pipeline
        consumer = Task.detached {
            for await (grid, time) in grids { await pipeline.ingest(grid: grid, now: time) }
        }
        try await stream.startCapture()
        self.stream = stream
    }

    func updateProfile(_ profile: PerformanceProfile) async {
        try? await stream?.updateConfiguration(makeConfiguration(profile: profile))
    }

    func stop() async {
        continuation?.finish()
        continuation = nil
        consumer?.cancel()
        consumer = nil
        if let stream = stream {
            try? await stream.stopCapture()
            try? stream.removeStreamOutput(self, type: .screen)
        }
        stream = nil
        await pipeline.stop()
        frames.set(nil)
    }

    // MARK: SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid else { return }
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let info = attachments.first,
              let rawStatus = info[.status] as? Int,
              SCFrameStatus(rawValue: rawStatus) == .complete,
              let pixelBuffer = sampleBuffer.imageBuffer else { return }
        frames.set(pixelBuffer)
        guard let grid = FrameSampler.lumaGrid(from: pixelBuffer, layout: layout) else { return }
        continuation?.yield((grid, ProcessInfo.processInfo.systemUptime))
    }

    // MARK: SCStreamDelegate

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        onUnexpectedStop?(error)
    }
}
