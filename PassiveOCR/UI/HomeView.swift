import SwiftUI

/// The window you see when you open the app.
struct HomeView: View {
    @ObservedObject var controller: AppController

    init(controller: AppController) { self.controller = controller }

    var body: some View {
        VStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 88, height: 88)
            Text("Passive OCR").font(.system(size: 28, weight: .bold))
            Text("Choose a window and its text becomes selectable: video subtitles, images, PDFs, any app. Nothing is saved or sent anywhere.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Circle().fill(statusColor).frame(width: 10, height: 10)
                Text(controller.statusDescription).lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.12)))

            HStack(spacing: 10) {
                Button { controller.chooseWindow() } label: {
                    Label(controller.isRunning ? "Choose Another Window…" : "Choose Window to Analyze…", systemImage: "macwindow")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)

                if controller.isRunning {
                    Button(role: .destructive) { controller.stop() } label: {
                        Label("Stop", systemImage: "stop.fill")
                    }
                    .controlSize(.large)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                tip("1", "Click “Choose Window…” and pick the window to analyze, like Screen Recording. Only that window is captured.")
                tip("2", "Pause the video (or stop scrolling). The text becomes selectable within a moment.")
                tip("3", "Drag over the text. It is copied automatically when you release the mouse.")
                tip("⌥", "Hold Option to click through the text, e.g. to press a link.")
            }
            .font(.callout)

            HStack {
                Button("Preferences…") { SettingsWindowController.shared.show(controller: controller) }
                Spacer()
                Text("Also available from the menu bar icon").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(24)
        .frame(width: 460)
    }

    private var statusColor: Color {
        switch controller.state {
        case .active: return .red          // red = capture is running
        case .starting: return .orange
        case .needsPermission, .error: return .yellow
        case .off: return .secondary
        }
    }

    private func tip(_ badge: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(badge).font(.caption.bold()).frame(width: 18, height: 18)
                .background(Circle().fill(Color.accentColor.opacity(0.2)))
            Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
