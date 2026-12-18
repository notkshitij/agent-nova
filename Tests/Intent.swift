import Foundation
@main struct IntentTests {
    static func main() {
        let groups: [(VoiceCommand,[String])] = [
            (.openUnread,["open kr unread message","open the messages which is unread 1 by one","open all unread messages one by one","show unread chats 1 by 1","open unread messages one at a time","next unread chat","take me into the first conversation i havent looked at yet","upern kr unread message","unread message open kr","please open up the first chat I haven’t read","open the on read message","unread wala message khol do","open the message which is unread","open next unread chat"]),
            (.unread,["show all unread messages","tell me how many unread messages there are","unread chats kitne hain","open all unread messages","show me unread chats"]),
            (.unknown,["dont open unread chats one by one","open unread messages by Sam one by one","dont open unread","how do i open unread messages","unread message mat kholna","delete unread chats","never open an unread message","open unread message from Alex"]),
            (.message("alex saying open unread"),["message alex saying open unread"]),
            (.call("sam",false),["call Sam"])
        ]
        var failures = 0
        for (expected,phrases) in groups {
            for phrase in phrases {
                let actual = VoiceCommand.parse(VoiceCommand.words(phrase))
                if actual != expected { failures += 1; print("FAIL",phrase,actual) }
            }
        }
        if failures > 0 { exit(1) }
        print("PASS",groups.flatMap{$0.1}.count,"intent checks")
    }
}
