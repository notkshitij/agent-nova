import Foundation
@main struct OllamaTests {
    static func main() async {
        let cases:[(String,VoiceCommand)] = [
            ("open the messages which is unread 1 by one",.openUnread),
            ("take me into the first conversation i havent looked at yet",.openUnread),
            ("which chats still need my attention",.unread),
            ("could you get sam on a voice call",.call("sam",false)),
            ("pull up my recent calls",.calls),
            ("show me who posted stories today",.status),
            ("please dont open unread messages",.unknown),
            ("confirm send",.unknown)
        ]
        var failed = 0
        for (phrase,expected) in cases {
            let result = await WhatsAppIntent.resolve(phrase,fallback:VoiceCommand.parse(phrase))
            print(phrase, result)
            if result != expected { failed += 1 }
        }
        if failed > 0 { exit(1) }
    }
}
