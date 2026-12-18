import Foundation
import AVFoundation
import Speech
@preconcurrency import ApplicationServices
import AppKit

enum PermissionState: String {
    case granted = "Granted"
    case denied = "Denied"
    case notDetermined = "Not Requested"
}

@MainActor
final class PermissionsManager: ObservableObject {
    @Published var microphone: PermissionState = .notDetermined
    @Published var speechRecognition: PermissionState = .notDetermined
    @Published var accessibility: PermissionState = .denied


    #if (PERSONAL || NOVA_PREVIEW)
    @Published var screenRecording: PermissionState = .notDetermined
    func configureScreen() {
        if !CGPreflightScreenCaptureAccess() && !UserDefaults.standard.bool(forKey:"screenRequested") {
            UserDefaults.standard.set(true,forKey:"screenRequested")
            CGRequestScreenCaptureAccess()
        } else {
            openPrivacySettings(pane:"Privacy_ScreenCapture")
        }
        refresh()
    }
    #endif

    init() {
        refresh()
    }

    var onVoiceReady: (() -> Void)?

    func refresh() {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: microphone = .granted
        case .denied, .restricted: microphone = .denied
        case .notDetermined: microphone = .notDetermined
        @unknown default: microphone = .notDetermined
        }

        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: speechRecognition = .granted
        case .denied, .restricted: speechRecognition = .denied
        case .notDetermined: speechRecognition = .notDetermined
        @unknown default: speechRecognition = .notDetermined
        }

        #if (PERSONAL || NOVA_PREVIEW)
        screenRecording = CGPreflightScreenCaptureAccess() ? .granted : (UserDefaults.standard.bool(forKey:"screenRequested") ? .denied : .notDetermined)
        #endif
        accessibility = AXIsProcessTrusted() ? .granted : .denied
        if microphone == .granted && speechRecognition == .granted { onVoiceReady?() }
    }

    func configureAccessibility() {
        refresh()
        if accessibility != .granted { openPrivacySettings(pane:"Privacy_Accessibility") }
    }

    func requestMicrophone() async -> Bool {
        refresh()
        guard microphone == .notDetermined else { return microphone == .granted }
        let granted = await AVCaptureDevice.requestAccess(for: .audio)
        refresh()
        return granted
    }

    func requestSpeechRecognition() async -> Bool {
        refresh()
        guard speechRecognition == .notDetermined else { return speechRecognition == .granted }
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { authStatus in
                continuation.resume(returning: authStatus)
            }
        }
        refresh()
        return status == .authorized
    }

    func openPrivacySettings(pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
