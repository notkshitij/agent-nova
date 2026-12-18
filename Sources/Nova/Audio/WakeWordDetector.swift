import Foundation

enum VoiceCommand: Equatable {
    case chats, calls, status, unread, openUnread, message(String), call(String, Bool), chat(String), cancel, standby, help, unknown

    static func words(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of:"’",with:"").replacingOccurrences(of:"'",with:"")
            .split { !$0.isLetter && !$0.isNumber }.joined(separator:" ")
    }

    static func afterWake(_ words:String, standby:Bool = false) -> String? {
        let tokens = words.split(separator:" ")
        let greetings: Set<Substring> = ["hey","hi","hello","okay","ok"]
        var i = 0
        var end: Int?
        while i < tokens.count {
            let word = tokens[i]
            let split = word == "no" && i+1 < tokens.count && ["va","vah","vaa"].contains(tokens[i+1])
            let name = word == "nova" || word == "novah" || word == "novaa" ||
                (word.hasPrefix("nova") && word.dropFirst(4).allSatisfy { $0 == "a" })
            if name || split {
                i += split ? 2 : 1
                end = i
            } else if greetings.contains(word) {
                i += 1
            } else if end != nil || !standby {
                break
            } else {
                i += 1
            }
        }
        guard let end else { return nil }
        return tokens.dropFirst(end).joined(separator:" ")
    }

    static func parse(_ words:String) -> Self {
        var s = words.replacingOccurrences(of:"whats app",with:"whatsapp")
        s = s.replacingOccurrences(of:#"^(?:(?:can you|could you|would you|please|whatsapp|okay|ok|just|i want to|i want you to|let me|now) )+"#,with:"",options:.regularExpression)
        for suffix in [" please"," on whatsapp"," in whatsapp"] where s.hasSuffix(suffix) { s.removeLast(suffix.count) }
        if !s.hasPrefix("send "), !s.hasPrefix("text "), !s.hasPrefix("message "),
           let unread = WhatsAppIntent.unread(s) { return unread }
        switch s {
        case "quit now","standby","stop listening","go to sleep": return .standby
        case "cancel","stop","stop everything","cancel call","cancel message","dont send","dont call","no": return .cancel
        case "open whatsapp","whatsapp","chats","open chats","show chats","show my chats","back to chats","open": return .chats
        case "show calls","recent calls","call history","show call history","open calls","show recent calls": return .calls
        case "help","what can you do": return .help
        default: break
        }
        if s.range(of:#"^(?:(?:show|open|check|view|list|read|see|tell|display)(?: me)? |what |who (?:has )?posted )?(?:all |the |my |new |recent |todays |whatsapp )*(?:status|statuses|status updates|updates)(?: today| are there today| came today| for today| for me| from today| have i got today)?$"#, options:.regularExpression) != nil { return .status }
        s = s.replacingOccurrences(of:#"^(?:sent|send) (?:me )?(?:a |the )?(?:whatsapp )?(?:message|msg|text) (?:to|too|two|for) "#,with:"message ",options:.regularExpression)
        s = s.replacingOccurrences(of:#"^(?:place|make|start) (?:a )?(?:(voice|audio|video) )?call (?:to|with) "#,with:"$1 call ",options:.regularExpression).trimmingCharacters(in:.whitespaces)
        if s.hasPrefix("give ") {
            s = s.replacingOccurrences(of:#"^give (.+?) (?:a )?(video |voice )?call$"#,with:"$2call $1",options:.regularExpression)
        }
        for prefix in ["start a video call with","make a video call to","video call","start a voice call with","make a call to","voice call","audio call","call","ring"] where s == prefix || s.hasPrefix(prefix+" ") {
            let person = String(s.dropFirst(prefix.count)).trimmingCharacters(in:.whitespaces)
            let target = person.replacingOccurrences(of:#"^(?:to|with) "#,with:"",options:.regularExpression)
            return .call(target,prefix.contains("video"))
        }
        for prefix in ["open chat with ","show chat with ","open conversation with "] where s.hasPrefix(prefix) {
            return .chat(String(s.dropFirst(prefix.count)))
        }
        for prefix in ["send a whatsapp message","send whatsapp message","send a message","send message","send a text","send text","message","text"] where s == prefix || s.hasPrefix(prefix+" ") {
            var tail = String(s.dropFirst(prefix.count)).trimmingCharacters(in:.whitespaces)
            if tail == "to" { tail = "" }
            if tail.hasPrefix("to ") { tail.removeFirst(3) }
            return .message(tail)
        }
        return .unknown
    }
}
