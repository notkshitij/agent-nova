import SwiftUI

struct FloatingOrbView: View {
    static let panelSize = CGSize(width: 96, height: 96)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { tick in
            let phase = reduceMotion ? 0 : tick.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: 4) / 4
            let lift = (1 - cos(phase * 2 * .pi)) / 2
            let blink = max(0.05, min(1, phase < 0.47
                ? (0.47 - phase) / 0.03 : (phase - 0.47) / 0.02))

            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .circular)
                    .fill(LinearGradient(
                        colors: [Color(red: 1, green: 151/255, blue: 123/255),
                                 Color(red: 1, green: 99/255, blue: 79/255)],
                        startPoint: .topLeading, endPoint: UnitPoint(x: 0.65, y: 1)
                    ))
                Capsule(style: .circular)
                    .fill(Color(red: 44/255, green: 25/255, blue: 51/255))
                    .frame(width: 52, height: 34)
                HStack(spacing: 8) {
                    Ellipse().frame(width: 8, height: 16)
                    Ellipse().frame(width: 8, height: 16)
                }
                .foregroundStyle(.white)
                .scaleEffect(x: 1, y: blink)
            }
            .frame(width: 64, height: 64)
            .rotationEffect(.degrees(-6 * lift))
            .shadow(color: .black.opacity(0.14), radius: 5, y: 4)
            .offset(y: -4 * lift)
        }
        .frame(width: Self.panelSize.width, height: Self.panelSize.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Nova")
    }
}

@MainActor
final class CommandFeedback: ObservableObject {
    enum Phase { case heard, working, done, issue }
    @Published private(set) var message = ""
    @Published private(set) var phase: Phase = .heard
    private(set) var token = UUID()
    private var expiry: Task<Void, Never>?

    func show(_ text: String, _ stage: Phase) {
        expiry?.cancel()
        token = UUID()
        phase = stage
        message = text
        expiry = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(stage == .working ? 46 : stage == .heard && text.contains("?") ? 18 : text.count > 55 ? 12 : stage == .issue ? 6 : stage == .heard ? 4 : 2.4))
                self?.clear()
            } catch { }
        }
    }

    func clear() {
        expiry?.cancel()
        token = UUID()
        message = ""
    }
}

struct CommandOverlay: View {
    @ObservedObject var feedback: CommandFeedback
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            if !feedback.message.isEmpty {
                HStack(spacing: 9) {
                    switch feedback.phase {
                    case .working: ProgressView().controlSize(.small).tint(.white)
                    case .heard: Image(systemName: "waveform").foregroundStyle(.orange)
                    case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(.mint)
                    case .issue: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
                    }
                    Text(feedback.message)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .lineLimit(8).truncationMode(.middle)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Color(red: 0.17, green: 0.10, blue: 0.20), in: RoundedRectangle(cornerRadius: 19))
                .shadow(color: .black.opacity(0.16), radius: 5, y: 3)
                .padding(.horizontal, 12)
                .transition(.opacity)
            }
        }
        .frame(width: 414, height: 178)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: feedback.message.isEmpty)
    }
}
