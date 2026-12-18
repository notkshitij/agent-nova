import SwiftUI

struct SettingsView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var permissions: PermissionsManager

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            #if (PERSONAL || NOVA_PREVIEW)
            Text("Nova · WhatsApp & Screen Copilot").font(.title3.bold())
            HStack {
                Text(Bundle.main.bundleURL.lastPathComponent)
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
            }.font(.caption)
            Text("Ask “What’s on my screen?” to analyze one display locally with Ollama.").font(.caption)
            #else
            Text("Nova · WhatsApp voice control")
                .font(.title3.bold())
            #endif

            GroupBox("macOS Permissions") {
                VStack(alignment: .leading, spacing: 10) {
                    permissionRow(
                        title: "Microphone",
                        state: permissions.microphone,
                        actionTitle: "Settings"
                    ) {
                        if permissions.microphone == .denied { permissions.openPrivacySettings(pane:"Privacy_Microphone") }
                        else { Task { _ = await permissions.requestMicrophone() } }
                    }

                    permissionRow(
                        title: "Speech Recognition",
                        state: permissions.speechRecognition,
                        actionTitle: "Settings"
                    ) {
                        if permissions.speechRecognition == .denied { permissions.openPrivacySettings(pane:"Privacy_SpeechRecognition") }
                        else { Task { _ = await permissions.requestSpeechRecognition() } }
                    }

                    permissionRow(
                        title: "Accessibility (WhatsApp)",
                        state: permissions.accessibility,
                        actionTitle: "Settings"
                    ) {
                        permissions.configureAccessibility()
                    }
                    #if (PERSONAL || NOVA_PREVIEW)
                    permissionRow(title:"Screen Recording",state:permissions.screenRecording,actionTitle:"Settings") {
                        permissions.configureScreen()
                    }
                    #endif
                }
                .padding(.vertical, 4)
            }

            GroupBox("Voice & Feedback") {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Recognition", selection: $appState.selectedLocaleIdentifier) {
                        Text("English (India)").tag("en-IN")
                        Text("English (US)").tag("en-US")
                    }
                    Toggle("Speak replies", isOn: $appState.spokenReplies)
                    Toggle("Offline recognition (English only)", isOn: $appState.offlineMode)
                }
                .padding(.vertical, 4)
            }

            HStack {
                Spacer()
                Button("Refresh Permissions") {
                    permissions.refresh()
                }
            }
        }
        .padding(20)
        .frame(width: 440)
        .preferredColorScheme(.dark)
        .task {
            while !Task.isCancelled {
                permissions.refresh()
                do { try await Task.sleep(for: .seconds(2)) } catch { break }
            }
        }
    }

    @ViewBuilder
    private func permissionRow(
        title: String,
        state: PermissionState,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(state.rawValue)
                .font(.caption.bold())
                .foregroundStyle(state == .granted ? .green : (state == .denied ? .red : .orange))
            if state != .granted {
                Button(actionTitle, action: action)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
    }
}
