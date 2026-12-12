import AppKit
import ScreenCaptureKit

/// Owns the single capture session for the chosen window.
@MainActor
final class CaptureCoordinator {
    private var session: CaptureSession?
    var onUnexpectedStop: ((Error) -> Void)?

    func start(target: CaptureTarget, windowSize: CGSize, settings: RecognitionSettings,
               overlays: OverlayManager,
               onStats: @escaping @MainActor (PipelineStats) -> Void) async throws {
        let session = CaptureSession(
            filter: target.filter,
            windowSize: windowSize,
            scale: target.scale,
            settings: settings,
            publishIndex: { [weak overlays] index in
                Task { @MainActor in overlays?.update(index: index) }
            },
            publishStats: { stats in
                Task { @MainActor in onStats(stats) }
            })
        session.onUnexpectedStop = { [weak self] error in
            Task { @MainActor in self?.onUnexpectedStop?(error) }
        }
        try await session.start(profile: settings.profile)
        self.session = session
    }

    func stop() async {
        guard let current = session else { return }
        session = nil
        await current.stop()
    }

    func apply(settings: RecognitionSettings) async {
        guard let session = session else { return }
        await session.pipeline.updateSettings(settings)
        await session.updateProfile(settings.profile)
    }
}
