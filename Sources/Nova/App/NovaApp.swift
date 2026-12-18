import AppKit
import Combine

@main
@MainActor
final class NovaAppDelegate: NSObject, NSApplicationDelegate {
    private var appState: AppState!
    private var permissions: PermissionsManager!
    private var menuBar: MenuBarController!
    private var orbWindow: FloatingOrbWindow!
    private var synthesizer: SpeechSynthesizer!
    private var commandRecognizer: SpeechRecognizer!
    private var settings: AnyCancellable?
    private var pending: DispatchWorkItem?
    private var pendingDraftOnly = false
    private var retry: DispatchWorkItem?
    private var retryDelay = 0.15
    private var generation = 0
    private var wakeSession = false
    private var ready = false
    private let unreadSession = MessageDelivery.UnreadSession()
    private var draft: MessageDraft?
    private var interpreting: Task<Void,Never>?
    #if (PERSONAL || NOVA_PREVIEW)
    private let writer = NovaWriter()
    #endif
    private var delivery: Task<Void, Never>?

    private func diagnostic(_ event: String) {
        guard CommandLine.arguments.contains("--diagnostics") else { return }
        FileHandle.standardError.write(Data((event + "\n").utf8))
    }

    static func main() {
        let app = NSApplication.shared
        let delegate = NovaAppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        appState = AppState()
        permissions = PermissionsManager()
        menuBar = MenuBarController(appState: appState, permissions: permissions)
        orbWindow = FloatingOrbWindow(appState: appState)
        synthesizer = SpeechSynthesizer()
        commandRecognizer = SpeechRecognizer()


        diagnostic("Accessibility: " + permissions.accessibility.rawValue)
        #if PERSONAL
        if CommandLine.arguments.contains("--verify-one-unread") {
            Task { @MainActor [weak self] in
                for _ in 0..<90 {
                    guard let self else { return }
                    if AXIsProcessTrusted(), self.enabled, self.appState.status == .standby {
                        self.activate()
                        self.receive("open kr unread message",final:true)
                        return
                    }
                    try? await Task.sleep(for:.seconds(2))
                }
                self?.diagnostic("Unread verification expired")
            }
        }
        if CommandLine.arguments.contains("--check-whatsapp") {
            Task { @MainActor [weak self] in
                for _ in 0..<60 {
                    if AXIsProcessTrusted() {
                        self?.diagnostic(MessageDelivery.controlCheck())
                        break
                    }
                    try? await Task.sleep(for:.seconds(2))
                }
            }
        }
        #endif
        #if (PERSONAL || NOVA_PREVIEW)
        if CommandLine.arguments.contains("--settings") { menuBar.settingsClicked() }
        #endif
        wireCallbacks()
        observeScreenLock()

        Task { @MainActor in
            let micOK = await permissions.requestMicrophone()
            let speechOK = await permissions.requestSpeechRecognition()
            diagnostic("Microphone granted: \(micOK), speech granted: \(speechOK)")
            if micOK && speechOK {
                ready = true
                enterStandby()
            } else {
                permissions.onVoiceReady = { [weak self] in
                    guard let self, !self.ready else { return }
                    self.ready = true
                    self.appState.errorMessage = nil
                    self.menuBar.updateIcon()
                    if self.enabled { self.enterStandby() }
                }
                appState.errorMessage = "Grant Mic & Speech permissions"
                menuBar.updateIcon()
            }
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        permissions?.refresh()
    }

    private func wireCallbacks() {
        menuBar.onToggleListen = { [weak self] in
            self?.enterActiveConversation()
        }
        menuBar.onToggleMute = { [weak self] in
            self?.toggleMute()
        }
        menuBar.onToggleOrb = { [weak self] in
            guard let self else { return }
            self.appState.isOrbVisible.toggle()
            if self.appState.isOrbVisible {
                self.orbWindow.show()
            } else {
                self.orbWindow.hide()
            }
        }

        settings = appState.$selectedLocaleIdentifier.combineLatest(appState.$offlineMode)
            .dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
                self?.listen()
            }
        commandRecognizer.onConfigChanged = { [weak self] in
            self?.restart(after: 0.25)
        }
    }

    private func observeScreenLock() {
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.handleScreenLocked()
            }
        }
        dnc.addObserver(forName: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.handleScreenUnlocked()
            }
        }
    }

    private func handleScreenLocked() {
        draft = nil
        unreadSession.reset()
        interpreting?.cancel()
        delivery?.cancel()
        #if (PERSONAL || NOVA_PREVIEW)
        writer.stop()
        #endif
        appState.isScreenLocked = true
        orbWindow.hide()
        stopAllAudio()
    }

    private func handleScreenUnlocked() {
        appState.isScreenLocked = false
        guard !appState.isMuted else { return }
        if appState.status == .active || appState.status == .processing || appState.status == .speaking {
            enterActiveConversation()
        } else {
            enterStandby()
        }
    }

    private var enabled: Bool { ready && !appState.isMuted && !appState.isScreenLocked }

    private func stopAllAudio() {
        generation += 1
        pending?.cancel()
        pendingDraftOnly = false
        retry?.cancel()
        commandRecognizer.stop()
        synthesizer.stopImmediately()
    }

    private func enterStandby() {
        draft = nil
        unreadSession.reset()
        interpreting?.cancel()
        delivery?.cancel()
        #if (PERSONAL || NOVA_PREVIEW)
        writer.stop()
        #endif
        appState.status = .standby
        appState.isOrbVisible = false
        orbWindow.hide()
        listen()
    }

    private func enterActiveConversation() {
        guard enabled else { return }
        activate()
        listen()
    }

    private func activate() {
        appState.status = .active
        appState.isOrbVisible = true
        orbWindow.show()
    }

    private func listen() {
        stopAllAudio()
        guard enabled else { return }
        if appState.status == .speaking { appState.status = .active }
        let id = generation
        let locale = appState.selectedLocaleIdentifier
        wakeSession = appState.status == .standby
        var heardVoice = false
        var transcribed = false
        commandRecognizer.start(
            localeIdentifier: locale,
            offlineOnly: appState.offlineMode,
            standby: wakeSession,
            onAudioLevel: { [weak self] level in
                guard !heardVoice, level > 0.05 else { return }
                heardVoice = true
                self?.diagnostic("Microphone signal received")
            },
            onTranscript: { [weak self] text, final in
                guard let self, self.generation == id else { return }
                if !transcribed { self.diagnostic("Speech recognized"); transcribed = true }
                self.retryDelay = 0.15
                self.receive(text, final: final)
            },
            onSessionEnded: { [weak self] error in
                guard let self, self.generation == id else { return }
                self.diagnostic(error == nil ? "Session finished" : "Recognition failed")
                // A session can end before a valid partial transcript reaches its debounce timer.
                // Only recover a draft prompt. Never run a confirmation or external action here.
                if self.pendingDraftOnly, let item = self.pending, !item.isCancelled {
                    self.pendingDraftOnly = false
                    item.perform()
                    if self.generation != id { return }
                }
                self.appState.errorMessage = error
                self.menuBar.updateIcon()
                self.restart(after: error == nil ? 0.05 : self.retryDelay)
                self.retryDelay = min(2, self.retryDelay * 2)
            })
        if commandRecognizer.isRunning {
            diagnostic("Audio running: \(appState.status.label) (\(locale))")
            appState.errorMessage = nil
            menuBar.updateIcon()
        }
    }

    private func restart(after delay: Double) {
        stopAllAudio()
        let id = generation
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.generation == id, self.enabled else { return }
            self.listen()
        }
        retry = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func receive(_ text:String, final:Bool) {
        guard enabled else { return }
        let words = VoiceCommand.words(text.replacingOccurrences(of:#"\+(?=\s*[0-9])"#,with:" plus ",options:.regularExpression))
        let tail = VoiceCommand.afterWake(words,standby:wakeSession || appState.status == .standby)
        if appState.status == .standby {
            guard tail != nil else { return }
            diagnostic("Wake word detected")
            activate()
            menuBar.updateIcon()
            orbWindow.feedback.show("Listening…",.heard)
        }
        guard appState.status == .active else { return }
        pending?.cancel()
        pendingDraftOnly = false
        let spoken = tail ?? words
        let phrase = draft == nil ? VoiceCommand.commandText(spoken) : spoken
        guard !phrase.isEmpty else { return }
        interpreting?.cancel()
        let action = VoiceCommand.parse(phrase)
        let id = generation
        if !phrase.contains("password") && !phrase.contains("pass word") {
            orbWindow.feedback.show("“" + String(phrase.prefix(150)) + "”",.heard)
        }
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.enabled, self.generation == id, self.appState.status == .active else { return }
            self.interpret(action,phrase:phrase,raw:tail == nil ? text : phrase)
        }
        pending = item
        if final { item.perform(); return }
        switch action {
        case .message, .call: pendingDraftOnly = draft == nil
        default: pendingDraftOnly = false
        }
        // Let longer questions finish before committing an incomplete transcript.
        let delay = draft == nil ? (action == .unknown ? 1.85 : 1.25) : 1.7
        DispatchQueue.main.asyncAfter(deadline:.now()+delay,execute:item)
    }

    private func reply(_ text:String, _ phase:CommandFeedback.Phase = .heard) {
        orbWindow.feedback.show(text,phase)
        speak(text)
    }

    private func interpret(_ local:VoiceCommand, phrase:String, raw:String) {
        #if (PERSONAL || NOVA_PREVIEW)
        if draft == nil && (local == .writeDocument || VoiceCommand.writingRequest(phrase)) {
            unreadSession.reset()
            writer.start(phrase)
            listen()
            return
        }
        if local == .cancel || local == .standby { writer.stop() }
        if draft == nil && (local == .screenQuestion || (local == .unknown && ScreenCopilot.matches(phrase))) {
            unreadSession.reset()
            listen()
            let feedback = orbWindow.feedback
            feedback.show("Looking at your screen…",.working)
            let token = feedback.token
            interpreting = Task { @MainActor [weak self] in
                let result: (String, CommandFeedback.Phase)
                do {
                    let jpeg = try await ScreenCopilot.snapshot()
                    try Task.checkCancellation()
                    result = (try await ScreenCopilot.answer(phrase,jpeg:jpeg),.done)
                } catch let failure as ScreenCopilot.Failure {
                    result = (failure.rawValue,.issue)
                } catch let error as URLError {
                    result = (error.code == .timedOut ? "Vision timed out. Try again." : ScreenCopilot.Failure.service.rawValue,.issue)
                } catch {
                    result = (ScreenCopilot.Failure.capture.rawValue,.issue)
                }
                guard let self, self.enabled, !Task.isCancelled, feedback.token == token else { return }
                self.reply(result.0,result.1)
            }
            return
        }
        #endif
        #if (PERSONAL || NOVA_PREVIEW) && !NOVA_TEST
        // Never let model output authorize an external action or interpret dictated draft text.
        if draft == nil && local != .cancel && local != .standby && local != .help &&
            !["next","next one","next message","next chat","open next","open next one","open the next one","another one"].contains(phrase) {
            guard !WhatsAppIntent.blocked(phrase) || (local == .unknown && WhatsAppIntent.mayInspect(phrase)) else {
                route(.unknown,phrase:phrase,raw:raw)
                return
            }
            // Explicit commands already resolved locally need no model round trip.
            if local != .unknown && phrase != "open" {
                route(local,phrase:phrase,raw:raw)
                return
            }
            let continuing = unreadSession.active
            listen()
            let feedback = orbWindow.feedback
            #if OPENJARVIS
            let engine = "OpenJarvis"
            #else
            let engine = "Ollama"
            #endif
            feedback.show(engine + " · Understanding “" + String(phrase.prefix(72)) + "”…",.working)
            let token = feedback.token
            diagnostic("Interpreting voice request")
            interpreting = Task { @MainActor [weak self] in
                let action = await WhatsAppIntent.resolve(phrase,fallback:local,continuing:continuing)
                guard let self, self.enabled, self.appState.status == .active, self.draft == nil,
                      !Task.isCancelled, feedback.token == token else { return }
                if action == .screenQuestion || action == .writeDocument {
                    self.interpret(action,phrase:phrase,raw:raw)
                    return
                }
                self.route(action,phrase:phrase,raw:raw)
            }
            return
        }
        #endif
        route(local,phrase:phrase,raw:raw)
    }

    private func route(_ action:VoiceCommand, phrase:String, raw:String) {
        if draft == nil && ["next","next one","next message","next chat","open next","open next one","open the next one","another one"].contains(phrase) {
            guard unreadSession.active else { reply("Say Open first unread chat to start.",.issue); return }
            perform(tab:"first unread")
            return
        }
        if action != .openUnread { unreadSession.reset() }
        if action == .standby { enterStandby(); return }
        if action == .cancel { draft = nil; reply("Cancelled.",.done); return }
        if let old = draft, Date() >= old.deadline { draft = nil }
        switch action {
        case .message(let target), .call(let target,_), .chat(let target):
            if !target.isEmpty { draft = nil }
        default: break
        }
        if var value = draft {
            if value.confirms(phrase) {
                draft = nil
                perform(value)
                return
            }
            if ["confirm call","confirm send","confirm sending","yes send it","yes send","yes call","send it","confirm"].contains(phrase) {
                review(value)
                return
            }
            if phrase == "change message" { value.body = "" }
            else if phrase == "change recipient" { value.recipient = "" }
            else if phrase.hasPrefix("change recipient to ") {
                value.recipient = WhatsAppRecipient.resolve(String(phrase.dropFirst(20)))
            } else if !["confirm call","confirm send","send","send it","yes"].contains(phrase) {
                if value.recipient.isEmpty { value.recipient = WhatsAppRecipient.resolve(phrase) }
                else if value.kind == .message && value.body.isEmpty {
                    value.body = raw.trimmingCharacters(in:.whitespacesAndNewlines)
                }
            }
            review(value)
            return
        }
        switch action {
        case .message(let target): review(MessageDraft(.message,target))
        case .call(let target,let video): review(MessageDraft(.call(video:video),target))
        case .chat(let target): review(MessageDraft(.chat,target))
        case .unread: perform(tab:"unread")
        case .openUnread: perform(tab:"first unread")
        case .chats: perform()
        case .calls: perform(tab:"calls")
        case .status: perform(tab:"status")
        case .help: reply("Try “How many unread messages?”, “Open first unread chat” or “Show status”.")
        #if (PERSONAL || NOVA_PREVIEW)
        case .screenQuestion, .writeDocument: return // handled before WhatsApp routing
        #endif
        case .unknown:
            // Keep the live transcript visible without interrupting with a spoken tutorial.
            if phrase.contains("password") || phrase.contains("pass word") {
                orbWindow.feedback.clear()
            } else {
                #if (PERSONAL || NOVA_PREVIEW)
                let hint = "Try “Open WhatsApp” or “Describe my screen”."
                #else
                let hint = "Try “Open WhatsApp”."
                #endif
                orbWindow.feedback.show("I heard “" + String(phrase.prefix(90)) + "”. " + hint,.issue)
            }
            diagnostic("Unmatched command")
            listen()
        case .standby, .cancel: return
        }
    }

    private func review(_ value:MessageDraft) {
        if value.kind == .chat && !value.recipient.isEmpty { draft = nil; perform(value); return }
        guard value.body.count <= 160 else {
            var retry = value
            retry.body = ""
            draft = retry
            reply("Message too long to review. Dictate up to 160 characters.",.issue)
            return
        }
        draft = value
        diagnostic(value.recipient.isEmpty ? "Waiting for recipient" : value.kind == .message && value.body.isEmpty ? "Waiting for message" : "Waiting for confirmation")
        reply(value.prompt)
    }

    private func perform(_ request:MessageDraft? = nil, tab:String = "chats") {
        stopAllAudio()
        appState.status = .processing
        let id = generation
        let feedback = orbWindow.feedback
        diagnostic("WhatsApp action: " + (request == nil ? tab : "chat request"))
        let progress = tab == "unread" ? "Counting unread WhatsApp messages…" : tab == "first unread" ? "Finding the first unread chat…" : "Opening WhatsApp " + tab + "…"
        feedback.show(request.map { "Checking chat with " + $0.recipient + "…" } ?? progress,.working)
        delivery = Task { @MainActor [weak self] in
            guard let self, self.enabled, self.generation == id, !Task.isCancelled else { return }
            let (message,ok) = await MessageDelivery.run(request,tab:tab,session:self.unreadSession)
            guard self.enabled, self.generation == id, !Task.isCancelled else { return }
            self.diagnostic(ok ? "WhatsApp completed" : "WhatsApp stopped: " + message)
            self.reply(message,ok ? .done : .issue)
        }
    }

    private func speak(_ text: String) {
        guard appState.spokenReplies else {
            if appState.status == .processing { appState.status = .active }
            listen()
            return
        }
        stopAllAudio()
        appState.status = .speaking
        let id = generation
        synthesizer.speak(text, locale: appState.selectedLocaleIdentifier) { [weak self] in
            guard let self, self.generation == id else { return }
            self.restart(after: 0.12)
        }
    }

    private func toggleMute() {
        draft = nil
        unreadSession.reset()
        interpreting?.cancel()
        delivery?.cancel()
        #if (PERSONAL || NOVA_PREVIEW)
        writer.stop()
        #endif
        appState.isMuted.toggle()
        menuBar.updateIcon()
        if appState.isMuted {
            stopAllAudio()
            appState.status = .muted
            orbWindow.hide()
        } else {
            enterStandby()
        }
    }
}
