import Foundation
@main struct JarvisTests {
    static func main() async {
        let cases: [(String,VoiceCommand?)] = [
            ("open the messages which is unread 1 by one", .openUnread),
            ("how many conversations have i left unread", .unread),
            ("open kr unread message", .openUnread),
            ("could you get sam on a voice call", .call("sam",false)),
            ("send message to avery chen", .message("avery chen")),
            ("do not call sam", nil)
        ]
        var failures = 0
        for (phrase, expected) in cases {
            let result = await WhatsAppIntent.infer(phrase)
            print(phrase, String(describing:result))
            if result != expected { failures += 1 }
        }
        if failures > 0 { exit(1) }
    }
}
