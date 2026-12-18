#if (PERSONAL || NOVA_PREVIEW)
import SwiftUI
import AppKit

@MainActor
final class NovaWriter: NSObject, ObservableObject, NSWindowDelegate {
    @Published var text = ""
    @Published var status = ""
    @Published var file: URL?
    @Published var busy = false
    private var window: NSWindow?
    private var task: Task<Void,Never>?
    private var prompt = ""

    func start(_ request:String) {
        if window == nil {
            let w = NSWindow(contentRect:NSRect(x:0,y:0,width:610,height:560),
                             styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
            w.title = "Nova Writer"
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.contentView = NSHostingView(rootView:WriterView(writer:self))
            w.center()
            window = w
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        guard !busy else { return }
        prompt = request
        text = ""
        file = nil
        busy = true
        status = "Preparing your draft…"
        task = Task {
            do {
                try await Self.generate(request) { fragment in
                    self.status = "Writing…"
                    self.text += fragment
                }
                try Task.checkCancellation()
                self.file = try Self.save(self.text, request:request)
                self.status = "Saved in ~/Nova Drafts"
            } catch {
                guard !Task.isCancelled else { return }
                self.status = error is DraftError ? "Incomplete reply · Try again" :
                    (error as NSError).domain == NSCocoaErrorDomain ? "Couldn’t save · Copy the draft" : "Check Ollama and gpt-oss:20b"
            }
            self.busy = false
        }
    }
    func retry() { start(prompt) }
    func stop() {
        guard busy else { return }
        task?.cancel()
        busy = false
        status = "Stopped · Not saved"
    }
    func windowWillClose(_ notification: Notification) { stop() }

    enum DraftError: Error { case incomplete }
    struct Chunk: Decodable {
        struct Message: Decodable { let content:String? }
        let message:Message?
        let done:Bool?
        let done_reason:String?
    }
    private final class Local: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
    static func generate(_ prompt:String, append:(String)->Void) async throws {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 150
        config.connectionProxyDictionary = [:]
        let session = URLSession(configuration:config,delegate:Local(),delegateQueue:nil)
        defer { session.invalidateAndCancel() }
        let instruction = """
        Write the requested original document directly as plain text. No preface, Markdown fences or claims about actions or saving. Use English unless another language is requested. For Instagram reels include a short title, timed shots, spoken hook, concrete demo or story, and a closing call to action. Default to 30 seconds. If a reel has no topic, demonstrate Nova on Mac turning a voice request into a live draft. Nova saves a .txt automatically and offers Copy, Show in Finder and Open in TextEdit for editing. No direct posting. Avoid bold markers. Respect any supplied topic. Keep it concise.
        """
        var req = URLRequest(url:URL(string:"http://127.0.0.1:11434/api/chat")!)
        req.httpMethod = "POST"
        req.setValue("application/json",forHTTPHeaderField:"Content-Type")
        let body:[String:Any] = ["model":"gpt-oss:20b","stream":true,"think":"low","options":["num_predict":1800],
            "messages":[["role":"system","content":instruction],["role":"user","content":prompt]]]
        req.httpBody = try JSONSerialization.data(withJSONObject:body)
        let (bytes,response) = try await session.bytes(for:req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let decoder = JSONDecoder()
        var hasText = false
        for try await line in bytes.lines {
            try Task.checkCancellation()
            let chunk = try decoder.decode(Chunk.self,from:Data(line.utf8))
            if let part = chunk.message?.content, !part.isEmpty {
                append(part)
                if !part.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { hasText = true }
            }
            if chunk.done == true {
                guard hasText, chunk.done_reason != "length" else { throw DraftError.incomplete }
                return
            }
        }
        throw DraftError.incomplete
    }
    static func save(_ text:String, request:String, directory:URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Nova Drafts")) throws -> URL {
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let title = request.contains("reel") ? "Reel Script" : "Nova Draft"
        let stamp = Date().ISO8601Format().replacingOccurrences(of:":",with:"-")
        let url = directory.appendingPathComponent("\(title) \(stamp) \(UUID().uuidString.prefix(6)).txt")
        try Data(text.utf8).write(to:url,options:.withoutOverwriting)
        return url
    }
}

private struct WriterView: View {
    @ObservedObject var writer:NovaWriter
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Image(systemName:"pencil.line").foregroundStyle(.orange)
                Text(writer.status).font(.headline)
                Spacer()
                if writer.busy {
                    ProgressView().controlSize(.small)
                    Button("Stop") { writer.stop() }
                } else if writer.file == nil {
                    Button("Retry") { writer.retry() }
                }
            }
            Divider()
            ScrollViewReader { reader in
                ScrollView {
                    Text(writer.text).font(.system(size:17)).lineSpacing(5).textSelection(.enabled)
                        .frame(maxWidth:.infinity,alignment:.leading)
                    Color.clear.frame(height:1).id("end")
                }.onChange(of:writer.text) { _,_ in reader.scrollTo("end") }
            }
            Divider()
            HStack {
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(writer.text,forType:.string)
                }.disabled(writer.text.isEmpty)
                Spacer()
                if let file = writer.file {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                    Button("Open in TextEdit") {
                        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.TextEdit") {
                            NSWorkspace.shared.open([file],withApplicationAt:app,configuration:.init())
                        } else { NSWorkspace.shared.open(file) }
                    }.buttonStyle(.borderedProminent)
                }
            }
        }.padding(24).frame(minWidth:460,minHeight:340).tint(.orange)
    }
}
#endif
