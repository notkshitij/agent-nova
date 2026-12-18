import Foundation
import Combine

enum NovaStatus: Equatable {
    case standby
    case active
    case processing
    case speaking
    case muted

    var label: String {
        switch self {
        case .standby: return "STANDBY"
        case .active: return "ACTIVE"
        case .processing: return "PROCESSING"
        case .speaking: return "SPEAKING"
        case .muted: return "MUTED"
        }
    }

    var isOrbVisibleState: Bool {
        switch self {
        case .active, .processing, .speaking:
            return true
        case .standby, .muted:
            return false
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var status: NovaStatus = .standby
    @Published var audioLevel: Float = 0.0
    @Published var lastTranscript: String = ""
    @Published var lastResponse: String = ""
    @Published var errorMessage: String? = nil
    @Published var isOrbVisible: Bool = false
    @Published var isMuted: Bool = false
    @Published var isScreenLocked: Bool = false
    @Published var spokenReplies = UserDefaults.standard.bool(forKey:"spokenReplies") {
        didSet { UserDefaults.standard.set(spokenReplies,forKey:"spokenReplies") }
    }
    @Published var offlineMode = UserDefaults.standard.bool(forKey:"offlineMode") {
        didSet { UserDefaults.standard.set(offlineMode,forKey:"offlineMode") }
    }
    @Published var selectedLocaleIdentifier = UserDefaults.standard.string(forKey:"speechLocale") == "en-US" ? "en-US" : "en-IN" {
        didSet { UserDefaults.standard.set(selectedLocaleIdentifier,forKey:"speechLocale") }
    }
}
