extension NovaAppDelegate {
    func exercise() async {
        precondition(MessageDelivery.chatName("2 unread messages, Alex, 12:30") == "Alex")
        precondition(MessageDelivery.chatName("Pinned, Team chat, 9 unread messages") == "Team chat")
        precondition(MessageDelivery.isChatsTab("Chats, 16 unread messages"))
        precondition(MessageDelivery.isChatsTab("Chats, 7"))
        precondition(!MessageDelivery.isChatsTab("Archived Chats"))
        precondition(VoiceCommand.parse("open kr unread message") == .openUnread)
        let sequence = MessageDelivery.UnreadSession()
        precondition(!sequence.active)
        sequence.remember("Alex")
        precondition(sequence.skip("alex") && !sequence.skip("Sam"))
        sequence.remember("Sam")
        precondition(sequence.skip("Alex") && sequence.skip("Sam"))
        sequence.reset()
        precondition(!sequence.active && !sequence.skip("Alex"))
        ready = true
        enterStandby()
        func say(_ phrase:String) { receive(phrase,final:true) }
        for phrase in ["Nova","Novaa","No va","Nova Nova Novaa Nova","some earlier speech Nova Nova","Hey Nova"] {
            say(phrase)
            precondition(appState.status == .active && draft == nil && delivery == nil)
            say("quit now")
        }
        for phrase in ["November","supernova","Friday","no","innovation"] {
            say(phrase)
            precondition(appState.status == .standby)
        }
        receive("earlier speech Nova",final:false)
        say("earlier speech Nova Nova message Alex")
        precondition(draft?.recipient == "Alex")
        say("cancel")
        say("quit now")
        print("PASS: single and repeated Nova, stretched and split names, preceding speech and follow-up")
        say("call Alex")
        precondition(draft == nil && appState.status == .standby)
        say("Nova message Alex")
        precondition(draft?.recipient == "Alex")
        say("I'll be there in ten.")
        precondition(draft?.body == "I'll be there in ten.")
        say("confirm call")
        precondition(delivery == nil && draft?.confirms("confirm send") == true)
        say("change message")
        say("hello")
        precondition(draft?.body == "hello")
        say("cancel")
        say("call plus one two zero two five five five zero one four seven")
        precondition(draft?.recipient == "+12025550147")
        say("confirm send")
        precondition(delivery == nil && draft?.confirms("confirm call") == true)
        say("cancel")
        say("video call Sam")
        precondition(draft?.kind == .call(video:true))
        say("change recipient to Alex")
        precondition(draft?.recipient == "Alex")
        handleScreenLocked()
        precondition(draft == nil)
        handleScreenUnlocked()
        enterActiveConversation()
        for phrase in ["open Chrome","send an email to Alex","shutdown","confirm send","take screenshot","play music","confirm call","open settings"] {
            say(phrase)
            precondition(delivery == nil && draft == nil && orbWindow.feedback.phase == .issue)
            precondition(!orbWindow.feedback.message.contains("WhatsApp only"))
        }
        for phrase in ["see status","let me see status","can you please show me all status for today","show me today’s status updates","show status","status updates","open status","show whatsapp status"] {
            precondition(VoiceCommand.parse(VoiceCommand.words(phrase)) == .status)
        }
        precondition(VoiceCommand.parse("show chats") == .chats)
        precondition(VoiceCommand.parse("show call history") == .calls)
        precondition(MessageDelivery.matches("+1 (202) 555-0147","+12025550147"))
        precondition(!MessageDelivery.matches("Sam","+12025550147"))
        precondition(!MessageDelivery.matches("Sam Lee","Sam"))
        precondition(MessageDelivery.phoneLink("+12025550147")?.absoluteString == "whatsapp://send?phone=12025550147")
        precondition(MessageDelivery.phoneLink("+123") == nil)
        #if PERSONAL
        precondition(WhatsAppRecipient.resolve("kshitij jain") == WhatsAppRecipient.ownChat)
        for phrase in ["send message to baby chowmin","send a message to baby chow mein","sent message too baby chow mean","Nova message baby chao min"] {
            say(phrase)
            precondition(draft?.kind == .message && draft?.recipient == "Babyy Chowmin" && draft?.body == "")
            say("hello")
            precondition(draft?.body == "hello" && draft?.confirms("confirm send") == true)
            say("cancel")
        }
        receive("send message to baby chowmin",final:false)
        precondition(pendingDraftOnly)
        pending?.perform()
        precondition(draft?.recipient == "Babyy Chowmin")
        receive("confirm send",final:false)
        precondition(!pendingDraftOnly)
        say("cancel")
        say("send message to baby chowmin")
        for phrase in ["call Baby Chowmin","give baby chow mein a call","make a voice call to baby chowmin","call to baby chow min"] {
            say(phrase)
            precondition(draft?.kind == .call(video:false) && draft?.recipient == "Babyy Chowmin" && draft?.confirms("confirm call") == true)
            precondition(draft?.confirms("confirm send") == false)
        }
        say("video call baby chowmin")
        precondition(draft?.kind == .call(video:true) && draft?.recipient == "Babyy Chowmin")
        say("cancel")
        precondition(MessageDelivery.rowMatches("‎Babyy Chowmin 🤍, 2 unread messages",name:"babyy chowmin"))
        precondition(!MessageDelivery.rowMatches("Babyy Chowmin Family, 2 unread messages",name:"babyy chowmin"))
        precondition(MessageDelivery.matches("‎Babyy Chowmin 🤍","Babyy Chowmin"))
        print("PASS: personal name, emoji, speech variants, message to call switch, voice/video confirmation")
        #else
        precondition(WhatsAppRecipient.resolve("kshitij jain") == "Kshitij Jain")
        #endif
        for phrase in ["can you please tell me how many on read messages","let me see unread chats","tell me all unread message how many there are", "how many unread messages do I have", "show all un read messages", "list my unread chats", "show unread messages on WhatsApp"] {
            precondition(VoiceCommand.parse(VoiceCommand.words(phrase)) == .unread)
        }
        for phrase in ["upern kr unread message","unread message open kr","please open up the first chat I haven’t read","open the on read message","unread wala message khol do","open the message which is unread", "open first unread chat", "open the next unread message", "open unread", "open the chat that is unread"] {
            precondition(VoiceCommand.parse(VoiceCommand.words(phrase)) == .openUnread)
        }
        for phrase in ["unread message mat kholna","how do i open unread messages","dont open the unread message","do not open unread", "mark unread", "delete unread chats", "open all unread messages", "message Alex saying open unread"] {
            precondition(VoiceCommand.parse(phrase) != .openUnread)
        }
        precondition(MessageDelivery.unreadCount("Sam, 3 unread messages") == 3)
        precondition(MessageDelivery.unreadCount("1 unread message") == 1)
        precondition(MessageDelivery.unreadCount("10:45") == nil)
        precondition(MessageDelivery.unreadCount("99+",badge:true) == nil)
        precondition(MessageDelivery.unreadCount("12",badge:true) == 12)
        precondition(MessageDelivery.unreadSummary([2,5],names:["A","B"]).hasPrefix("7 unread messages in 2 visible unread chats"))
        precondition(MessageDelivery.unreadSummary([nil,2],names:[]).contains("unavailable"))
        print("PASS: unread questions, opening intent, unknown counts, badge totals and no unintended open")
        let noon = Calendar.current.startOfDay(for:Date()).addingTimeInterval(12*3600)
        precondition(MessageDelivery.todayName("Sam, Today at 9:40 AM",now:noon) == "Sam")
        precondition(MessageDelivery.todayName("Alex, 5 minutes ago",now:noon) == "Alex")
        precondition(MessageDelivery.todayName("Sam, 18 hours ago",now:noon) == nil)
        precondition(MessageDelivery.todayName("Sam, Yesterday",now:noon) == nil)
        say("quit now")
        precondition(appState.status == .standby)
        print("PASS: WhatsApp only, message review, call confirmation, number matching, status routing, lock and cancellation. No external actions.")
        exit(0)
    }
}
