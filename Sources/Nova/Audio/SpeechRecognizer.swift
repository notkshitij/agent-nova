import Foundation
import AVFoundation
import Speech

@MainActor
final class SpeechRecognizer {
    private var audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var speechRecognizer: SFSpeechRecognizer?
    private var currentSessionID = UUID()
    private var watchdog: Task<Void,Never>?
    private var lastBuffer = Date()
    private var lastResult = Date()
    private var voiceSamples = 0
    private var configObserver: NSObjectProtocol?

    private(set) var isRunning = false

    init() {
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: audioEngine,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isRunning else { return }
                self.stop()
                self.onConfigChanged?()
            }
        }
    }

    deinit {
        if let configObserver {
            NotificationCenter.default.removeObserver(configObserver)
        }
    }

    var onConfigChanged: (() -> Void)?

    func start(
        localeIdentifier: String = "en-IN",
        offlineOnly: Bool = false,
        standby: Bool = false,
        onAudioLevel: @escaping @MainActor (Float) -> Void,
        onTranscript: @escaping @MainActor (String, Bool) -> Void,
        onSessionEnded: @escaping @MainActor (String?) -> Void
    ) {
        stop()

        let sessionID = UUID()
        self.currentSessionID = sessionID

        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeIdentifier))
            ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        guard let recognizer, recognizer.isAvailable else {
            onSessionEnded("Speech recognizer unavailable for \(localeIdentifier)")
            return
        }

        if offlineOnly {
            guard recognizer.supportsOnDeviceRecognition else {
                onSessionEnded("On-device speech recognition unavailable for \(localeIdentifier)")
                return
            }
        }

        self.speechRecognizer = recognizer

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        request.contextualStrings = ["Nova","Hey Nova","WhatsApp","open WhatsApp","show chats","how many unread messages","open the first unread chat","unread messages","show status updates","call history","voice call","video call","confirm call","confirm send","message","send a message to","change recipient","change message","myself","phone number","cancel","quit now"]
        #if PERSONAL
        request.contextualStrings += WhatsAppRecipient.localContacts?.hints ?? []
        #endif
        #if (PERSONAL || NOVA_PREVIEW)
        request.contextualStrings += ["write a script","Instagram reel","IG reel","make a text file","TXT file","screen copilot", "what is on my screen", "what do you see on my screen", "explain this error", "describe my screen", "read my screen", "summarize this page"]
        #endif
        if standby {
            request.taskHint = .search
            request.contextualStrings += ["Nova Nova", "Nova open WhatsApp", "Nova message", "Nova call", "Nova show status"]
        }
        if offlineOnly || (standby && recognizer.supportsOnDeviceRecognition) {
            request.requiresOnDeviceRecognition = true
        }
        self.recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        guard recordingFormat.sampleRate > 0, recordingFormat.channelCount > 0 else {
            onSessionEnded("Microphone input format unavailable")
            return
        }

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
            request.append(buffer)
            let level = Self.computeRMS(buffer: buffer)
            Task { @MainActor [weak self] in
                guard let self, self.currentSessionID == sessionID, self.isRunning else { return }
                self.lastBuffer = Date()
                if level > 0.05 { self.voiceSamples += 1 }
                onAudioLevel(level)
            }
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
            isRunning = true
        } catch {
            stop()
            onSessionEnded("Audio engine failed: \(error.localizedDescription)")
            return
        }

        lastBuffer = Date()
        lastResult = lastBuffer
        voiceSamples = 0
        watchdog = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for:.seconds(2)) } catch { return }
                guard let self, self.currentSessionID == sessionID, self.isRunning else { return }
                let missingAudio = Date().timeIntervalSince(self.lastBuffer) > 4
                let noWords = Date().timeIntervalSince(self.lastResult) > 9 && self.voiceSamples > 35
                if missingAudio || noWords || !self.audioEngine.isRunning {
                    self.stop()
                    onSessionEnded(missingAudio ? "No microphone buffers" : "Speech stream stalled")
                    return
                }
            }
        }
        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self, self.currentSessionID == sessionID, self.isRunning else { return }

                if let result {
                    self.lastResult = Date()
                    self.voiceSamples = 0
                    var text = result.bestTranscription.formattedString
                    if standby && VoiceCommand.afterWake(VoiceCommand.words(text),standby:true) == nil,
                       result.transcriptions.dropFirst().prefix(2).contains(where: {
                           VoiceCommand.afterWake(VoiceCommand.words($0.formattedString)) == ""
                       }) {
                        // An alternative can wake Nova, never supply an action.
                        text = "Nova"
                    }
                    let isFinal = result.isFinal
                    onTranscript(text, isFinal)
                    guard self.currentSessionID == sessionID else { return }
                    if isFinal {
                        self.stop()
                        onSessionEnded(nil)
                        return
                    }
                }

                if let error {
                    self.stop()
                    onSessionEnded(error.localizedDescription)
                }
            }
        }
    }

    func stop() {
        watchdog?.cancel()
        watchdog = nil
        currentSessionID = UUID()
        isRunning = false
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }

    nonisolated private static func computeRMS(buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData?[0] else { return 0 }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<frameLength {
            let sample = channelData[i]
            sum += sample * sample
        }
        let rms = sqrt(sum / Float(frameLength))
        return min(1.0, rms * 10.0)
    }
}
