import Foundation
@main struct WriterTests {
    @MainActor static func main() async throws {
        let request = "make a txt file in which you have to write a script for me for my next ig reel"
        precondition(VoiceCommand.writingRequest(request))
        precondition(VoiceCommand.writingRequest("write a script for my instagram reel about a coffee shop"))
        for s in ["message alex write a script", "dont write a script", "open my text file", "send a script to alex"] {
            precondition(!VoiceCommand.writingRequest(s))
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let one = try NovaWriter.save("first",request:request,directory:dir)
        let two = try NovaWriter.save("second",request:request,directory:dir)
        let before = try String(contentsOf:one,encoding:.utf8)
        precondition(one != two && before == "first")
        print("PASS writing command and separate file checks")
        guard CommandLine.arguments.contains("--live") else { return }
        var output = "", pieces = 0
        try await NovaWriter.generate(request) { output += $0; pieces += 1 }
        let url = try NovaWriter.save(output,request:request,directory:dir)
        let saved = try String(contentsOf:url,encoding:.utf8)
        precondition(pieces > 1 && saved == output && saved.count > 100)
        print("PASS",pieces,"chunks",saved.count,"characters")
        if CommandLine.arguments.contains("--sample") {
            print(try NovaWriter.save(output,request:request).path)
        }
    }
}
