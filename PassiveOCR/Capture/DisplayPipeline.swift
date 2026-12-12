import Foundation
import CoreVideo
import CoreGraphics

/// Per-window brain: change detection → scheduling → OCR → merged TextIndex.
/// An actor so all mutable state is serialized; OCR itself runs on a detached task.
actor DisplayPipeline {
    private let layout: TileLayout
    private let scale: CGFloat
    private let frames: FrameStore
    private var detector: ChangeDetector
    private var scheduler: TileScheduler
    private var settings: RecognitionSettings
    private var index = TextIndex()
    private var stats = PipelineStats()

    private var wakeTask: Task<Void, Never>?
    private var wakeAt: TimeInterval?
    private var pending: [CGRect] = []
    private var isRecognizing = false
    private var inFlightTiles = Set<Int>()      // tiles covered by the OCR pass that is running
    private var inFlightChanged = Set<Int>()    // ...that changed while it was running
    private var stopped = false
    private var lastStatsPublish: TimeInterval = 0

    private let publishIndex: @Sendable (TextIndex) -> Void
    private let publishStats: @Sendable (PipelineStats) -> Void

    static func clock() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

    init(layout: TileLayout, scale: CGFloat, frames: FrameStore,
         settings: RecognitionSettings,
         publishIndex: @escaping @Sendable (TextIndex) -> Void,
         publishStats: @escaping @Sendable (PipelineStats) -> Void) {
        self.layout = layout
        self.scale = scale
        self.frames = frames
        self.settings = settings
        self.detector = ChangeDetector(layout: layout)
        self.scheduler = TileScheduler(layout: layout, config: TileScheduler.Config(profile: settings.profile))
        self.publishIndex = publishIndex
        self.publishStats = publishStats
    }

    // MARK: Input

    func ingest(grid: LumaGrid, now: TimeInterval) {
        guard !stopped else { return }
        stats.frames += 1
        let report = detector.compare(grid)
        if !report.changedTiles.isEmpty {
            stats.changedFrames += 1
            scheduler.ingest(report, now: now)
            if !inFlightTiles.isEmpty {
                inFlightChanged.formUnion(report.changedTiles.filter { inFlightTiles.contains($0) })
            }
        }
        evaluate(now: now)
        publishStatsIfDue(now: now)
    }

    func updateSettings(_ new: RecognitionSettings) {
        let rescan = new.languages != settings.languages || new.autoDetect != settings.autoDetect
            || new.profile.accurate != settings.profile.accurate || new.minConfidence != settings.minConfidence
        settings = new
        scheduler.config = TileScheduler.Config(profile: new.profile)
        if rescan { scheduler.invalidateAll(now: DisplayPipeline.clock()) }
        evaluate(now: DisplayPipeline.clock())
    }

    func stop() {
        stopped = true
        wakeTask?.cancel()
        wakeTask = nil
        pending.removeAll()
    }

    // MARK: Scheduling

    private func evaluate(now: TimeInterval) {
        let output = scheduler.decide(now: now)
        if !output.regions.isEmpty { enqueue(output.regions) }
        if let next = output.nextWake { scheduleWake(at: next, now: now) }
    }

    private func scheduleWake(at time: TimeInterval, now: TimeInterval) {
        // An earlier pending wake-up is enough: it will re-evaluate and re-arm.
        if let existing = wakeAt, existing > now, existing <= time { return }
        wakeTask?.cancel()
        wakeAt = time
        let delay = max(0, time - now) + 0.005
        wakeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self?.wake()
        }
    }

    private func wake() {
        wakeAt = nil
        guard !stopped else { return }
        evaluate(now: DisplayPipeline.clock())
    }

    private func enqueue(_ regions: [CGRect]) {
        for r in regions {
            pending.removeAll { $0.intersects(r) }   // older queued work covered by fresher work is obsolete
            pending.append(r)
        }
        if !isRecognizing {
            isRecognizing = true
            Task { await self.drain() }
        }
    }

    private func drain() async {
        while !stopped, !pending.isEmpty {
            let region = pending.removeFirst()
            await recognize(region: region)
        }
        isRecognizing = false
    }

    // MARK: OCR

    private func recognize(region: CGRect) async {
        guard let buffer = frames.latest else { return }
        let size = CGSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
        let snapshot = settings
        let priority: TaskPriority = snapshot.profile.accurate ? .userInitiated : .utility
        let upscale: CGFloat = scale < 1.5 ? 2 : 1          // low-DPI windows: Vision reads small glyphs better when enlarged
        let started = ProcessInfo.processInfo.systemUptime

        inFlightTiles = Set((0..<layout.tileCount).filter { layout.tileRect($0).intersects(region) })
        inFlightChanged = []
        var collected: [RecognizedLine] = []
        var covered = CGRect.null
        var failed = false

        // Tall regions are recognized in overlapping bands; Vision is more reliable on moderately sized images.
        for band in RegionSplitter.bands(for: region) {
            guard !stopped else { break }
            let crop = CoordinateMapper.cropGeometry(region: band, scale: scale, pixelSize: size)
            guard crop.pixelRectTopLeft.width >= 8, crop.pixelRectTopLeft.height >= 8,
                  let image = FrameCropper.cgImage(from: buffer, crop: crop, upscale: upscale) else { continue }
            let pointRegion = crop.pointRegion
            let lines: [RecognizedLine]? = await Task.detached(priority: priority) {
                try? OCREngine.recognize(image: image, region: pointRegion, settings: snapshot)
            }.value
            if let lines = lines {
                collected += lines
                covered = covered.union(pointRegion)
            } else {
                failed = true
            }
        }

        // A small animation (caret, ad, spinner) must not invalidate the result; only a mostly-changed region (scrolling,
        // a page switch) is obsolete. Everything else is applied now and refreshed by the scheduler when those tiles settle.
        let changedFraction = Double(inFlightChanged.count) / Double(max(1, inFlightTiles.count))
        inFlightTiles = []
        inFlightChanged = []
        guard !stopped, !failed, !covered.isNull else { return }
        stats.lastOCRMillis = (ProcessInfo.processInfo.systemUptime - started) * 1000
        stats.lastRegionCount = pending.count + 1
        if changedFraction > 0.5 {
            stats.discardedRuns += 1   // the content moved on; the scheduler has already re-queued those tiles
            return
        }
        index = index.replacing(region: covered, with: LineMerger.dedupe(collected))
        stats.ocrRuns += 1
        stats.wordsOnScreen = index.words.count
        publishIndex(index)
        publishStats(stats)
    }

    private func publishStatsIfDue(now: TimeInterval) {
        guard now - lastStatsPublish > 1.0 else { return }
        lastStatsPublish = now
        publishStats(stats)
    }
}
