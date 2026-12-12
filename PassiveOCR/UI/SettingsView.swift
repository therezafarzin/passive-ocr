import SwiftUI

struct SettingsView: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject var controller: AppController

    @State private var postGranted = Permissions.postEventGranted
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var loginMessage: String?
    private let refresh = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    init(prefs: Preferences, controller: AppController) {
        self.prefs = prefs
        self.controller = controller
    }

    var body: some View {
        Form {
            Section("Status") {
                HStack {
                    Circle().fill(controller.isRunning ? Color.red : Color.secondary).frame(width: 9, height: 9)
                    Text(controller.statusDescription)
                    Spacer()
                    Button(controller.isRunning ? "Stop" : "Choose Window…") { controller.toggle() }
                }
                Text("Only the window you choose is captured, and it is recognized locally on this Mac. Nothing is saved or sent anywhere.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Selection") {
                Toggle("Copy selected text automatically", isOn: $prefs.autoCopy)
                Toggle("Show “Copied” confirmation", isOn: $prefs.showToast)
                Toggle("Join wrapped lines with spaces instead of line breaks", isOn: $prefs.joinLinesWithSpace)
                Toggle("Forward plain clicks to the app underneath", isOn: $prefs.forwardClicks)
                Text("Hold ⌥ (Option) to click through recognized text at any time. Forwarding plain clicks (for example click-to-pause on a subtitle) needs the optional permission below.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Recognition") {
                Toggle("Detect language automatically", isOn: $prefs.autoDetectLanguage)
                DisclosureGroup("Preferred languages") {
                    ForEach(OCREngine.supportedLanguages(), id: \.self) { code in
                        Toggle(Locale.current.localizedString(forIdentifier: code) ?? code, isOn: languageBinding(code))
                    }
                }
                HStack {
                    Text("Minimum confidence")
                    Slider(value: Binding(get: { Double(prefs.minConfidence) },
                                          set: { prefs.minConfidence = Float($0) }), in: 0...0.9)
                    Text(String(format: "%.0f%%", prefs.minConfidence * 100)).monospacedDigit().frame(width: 40)
                }
            }

            Section("Performance") {
                Picker("Profile", selection: $prefs.profileID) {
                    ForEach(PerformanceProfile.all, id: \.id) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.segmented)
                Text(prefs.profile.detail).font(.caption).foregroundStyle(.secondary)
            }

            Section("General") {
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { on in
                        loginMessage = LoginItem.set(on)
                        launchAtLogin = LoginItem.isEnabled
                        if on && LoginItem.requiresApproval {
                            loginMessage = "Approve Passive OCR in System Settings ▸ General ▸ Login Items."
                        }
                    }))
                if let loginMessage { Text(loginMessage).font(.caption).foregroundStyle(.orange) }
            }

            Section("Permissions") {
                Text("Window access is granted per window through the system picker, like Screen Recording in QuickTime. No blanket Screen Recording permission is needed.")
                    .font(.caption).foregroundStyle(.secondary)
                permissionRow("Click forwarding (optional)", granted: postGranted,
                              request: { Permissions.requestPostEvent() },
                              open: Permissions.openAccessibilitySettings)
            }

            Section("Diagnostics") {
                Toggle("Show text outlines (debug)", isOn: $prefs.showOutlines)
                LabeledContent("Frames seen / changed", value: "\(controller.stats.frames) / \(controller.stats.changedFrames)")
                LabeledContent("OCR runs / discarded", value: "\(controller.stats.ocrRuns) / \(controller.stats.discardedRuns)")
                LabeledContent("Last OCR", value: String(format: "%.0f ms", controller.stats.lastOCRMillis))
                LabeledContent("Words on screen", value: "\(controller.stats.wordsOnScreen)")
            }
        }
        .formStyle(.grouped)
        .frame(width: 540, height: 680)
        .onReceive(refresh) { _ in
            postGranted = Permissions.postEventGranted
        }
    }

    private func languageBinding(_ code: String) -> Binding<Bool> {
        Binding(
            get: { prefs.languages.contains(code) },
            set: { on in
                var list = prefs.languages
                if on { if !list.contains(code) { list.append(code) } } else { list.removeAll { $0 == code } }
                if list.isEmpty { list = ["en-US"] }
                prefs.languages = list
            })
    }

    @ViewBuilder
    private func permissionRow(_ title: String, granted: Bool, request: @escaping () -> Void, open: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle")
                .foregroundStyle(granted ? Color.green : Color.orange)
            Text(title)
            Spacer()
            if !granted { Button("Request", action: request) }
            Button("Open Settings", action: open)
        }
    }
}
