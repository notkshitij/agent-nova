import AppKit

@main struct ScreenTests {
    @MainActor static func main() async throws {
        for text in ["What's on my screen?", "Why am I getting this error?", "Explain this code", "How do I fix this error?", "Screen copilot, what should I click?", "Describe this window"] {
            precondition(ScreenCopilot.matches(text),text)
        }
        for text in ["Open unread messages","send message to Alex about this error","don't look at my screen","read the password on my screen","open whatsapp","call Alex"] {
            precondition(!ScreenCopilot.matches(text),text)
        }
        for text in ["Can you see my screen", "please look at the screen", "screen co pilot explain this", "um can you just describe my display", "tell me about my screen", "what is on my laptop screen"] {
            precondition(ScreenCopilot.matches(text), text)
        }
        for text in ["nova open whats up","hey nova can you please launch whats app","nova um open what sap"] {
            let tail = VoiceCommand.afterWake(text,standby:true)!
            precondition(VoiceCommand.parse(VoiceCommand.commandText(tail)) == .chats,text)
        }
        precondition(VoiceCommand.commandText("message alex saying open whats up") == "message alex saying open whats up")
        let question = "now tell me what error is on my screen right now"
        precondition(ScreenCopilot.matches(question))
        precondition(ScreenCopilot.matches("so could you find the issue on my screen"))
        precondition(!ScreenCopilot.matches("text alex what is on my screen"))
        let requests = [
            "Nova, explain this error and tell me how to fix it.",
            "Nova, analyze my screen and suggest UI improvements.",
            "Nova, summarize this page in simple English.",
            "Nova, look at my screen and tell me what I should do next.",
            "Nova, summarise this page in simple English",
            "Nova, analyse my screen and suggest UI improvements",
            "Nova, explain the error and tell me how to fix it",
            "Nova, have a look at my screen and tell me what to do next",
            "Nova, can you explain this coding error",
            "Nova, summarise this PDF"
        ]
        var misses = 0
        for request in requests {
            let text = VoiceCommand.words(request)
            let command = VoiceCommand.commandText(VoiceCommand.afterWake(text,standby:true)!)
            if !ScreenCopilot.matches(command) { print("MISS",command); misses += 1 }
        }
        if misses > 0 { exit(1) }
        for text in ["thats cool now can you tell me the error which has come on my screen",
                     "great thanks could you explain this error", "that worked now what is on my screen"] {
            guard ScreenCopilot.matches(text) else { print("Missed conversational question"); exit(1) }
        }
        for text in ["message alex now can you explain this error", "do not tell me whats on my screen", "that was great now open whatsapp"] {
            precondition(!ScreenCopilot.matches(text),text)
        }
        precondition(ScreenCopilot.matches("see on the screen style css"))
        print("PASS 42 voice routing checks")
        if let i = CommandLine.arguments.firstIndex(of:"--screenshot") {
            let image = try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[i+1]))
            let answer = try await ScreenCopilot.answer(CommandLine.arguments.contains("--error") ? question : "what is on my screen",jpeg:image)
            print("Screen answer returned:",answer.count,"characters")
            if CommandLine.arguments.contains("--error") {
                print("Detected shell error:",answer.lowercased().contains("event not found"))
            }
            return
        }
        guard CommandLine.arguments.contains("--vision") else { return }
        let image = NSImage(size:NSSize(width:800,height:400))
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(x:0,y:0,width:800,height:400).fill()
        ("Build failed: Error 582" as NSString).draw(at:NSPoint(x:45,y:175),withAttributes:[.font:NSFont.systemFont(ofSize:52),.foregroundColor:NSColor.black])
        image.unlockFocus()
        let jpeg = NSBitmapImageRep(data:image.tiffRepresentation!)!.representation(using:.jpeg,properties:[:])!
        let answer = try await ScreenCopilot.answer("What error number is on my screen?",jpeg:jpeg)
        print(answer)
        if !answer.contains("582") { exit(1) }
    }
}
