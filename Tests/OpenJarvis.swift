import Foundation
@main struct JarvisTests {
    static func main() async {
        let cases: [(String,VoiceCommand?)] = [
            ("open the messages which is unread 1 by one", .openUnread),
            ("how many conversations have i left unread", .unread),
            ("open kr unread message", .openUnread),
            ("could you get sam on a voice call", .call("sam",false)),
            ("send message to avery chen", .message("avery chen")),
            ("see on the screen style css", .screenQuestion),
            ("any idea why that red line in my editor is there", .screenQuestion),
            ("the popup in front of me is confusing which option should i pick", .screenQuestion),
            ("how do i resolve the warning visible in my terminal", .screenQuestion),
            ("i could use a punchy script for tomorrows instagram reel", .writeDocument),
            ("make a txt file in which you have to write a script for my next ig reel", .writeDocument),
            ("dont write a script", nil),
            ("what is css", nil),
            ("dont inspect my screen", nil),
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
