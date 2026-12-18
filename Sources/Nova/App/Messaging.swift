import AppKit
import ApplicationServices

enum WhatsAppRecipient {
    #if PERSONAL
    struct Contacts: Decodable { let aliases: [String:String]; let hints: [String] }
    static let localContacts: Contacts? = {
        #if NOVA_TEST
        return Contacts(aliases:["alexlee":"Alex Lee","alexli":"Alex Lee"],hints:[])
        #else
        guard let url = Bundle.main.url(forResource:"NovaContacts",withExtension:"json"),
              let data = try? Data(contentsOf:url) else { return nil }
        return try? JSONDecoder().decode(Contacts.self,from:data)
        #endif
    }()
    #endif
    static let ownChat = "My notes (You)"
    static let digitWords = ["zero":"0","oh":"0","one":"1","two":"2","three":"3","four":"4","five":"5","six":"6","seven":"7","eight":"8","nine":"9"]

    static func resolve(_ text: String) -> String {
        let compact = VoiceCommand.words(text).replacingOccurrences(of:" ", with:"")
        #if PERSONAL
        if let contact = localContacts?.aliases[compact] { return contact }
        #endif
        if ["me","myself","self","mynotes","myownnumber","mynumber","myownchat","mywhatsappnumber"].contains(compact) { return ownChat }
        var s = text.replacingOccurrences(of: #"^(?:(?:to |the |this |my )?(?:phone |mobile |whatsapp )?number|phone|mobile)(?: is)?(?: |$)"#, with:"", options:.regularExpression)
        let explicit = s.hasPrefix("plus ")
        if explicit { s.removeFirst(5) }
        var digits = ""
        var times = 1
        for token in s.split(separator:" ").map(String.init) {
            if token == "double" || token == "triple" {
                guard times == 1 else { return "" }
                times = token == "double" ? 2 : 3
                continue
            }
            let group = digitWords[token] ?? token
            guard group.allSatisfy({ "0123456789".contains($0) }) else {
                guard s == text, !text.contains(where: { $0.isNumber }), digits.isEmpty, times == 1 else { return "" }
                return text.capitalized
            }
            guard times == 1 || group.count == 1 else { return "" }
            digits += String(repeating:group,count:times)
            times = 1
        }
        guard times == 1 else { return "" }
        if !explicit && digits.range(of:#"^0?[6-9][0-9]{9}$"#, options:.regularExpression) != nil {
            digits = "91" + digits.suffix(10)
        }
        guard (11...15).contains(digits.count), !digits.hasPrefix("0"),
              !digits.hasPrefix("91") || digits.range(of:#"^91[6-9][0-9]{9}$"#,options:.regularExpression) != nil,
              !digits.hasPrefix("1") || digits.count == 11 else { return "" }
        return "+" + digits
    }
}

struct MessageDraft {
    enum Kind: Equatable { case message, call(video:Bool), chat }
    var kind: Kind
    var recipient = ""
    var body = ""
    let deadline = Date().addingTimeInterval(90)

    init(_ kind:Kind, _ input:String) {
        self.kind = kind
        var who = input
        if kind == .message, let split = input.range(of:#" (saying that|saying|that says|with the message) "#,options:.regularExpression) {
            body = String(input[split.upperBound...])
            who = String(input[..<split.lowerBound])
        }
        recipient = WhatsAppRecipient.resolve(who)
    }

    var prompt: String {
        if recipient.isEmpty { return "Say the contact name or full phone number, digit by digit." }
        let who = recipient == WhatsAppRecipient.ownChat ? "yourself" : recipient
        switch kind {
        case .chat: return "Opening chat with " + who
        case .call(let video): return (video ? "Video call " : "Voice call ") + who + "? Say confirm call, change recipient or cancel."
        case .message:
            if body.isEmpty { return "What should I say to " + who + "?" }
            return "To " + who + ": " + body + " — Confirm send, change message or cancel."
        }
    }

    func confirms(_ words:String) -> Bool {
        guard !recipient.isEmpty, Date() < deadline else { return false }
        switch kind {
        case .call: return ["confirm call","confirm the call","yes call","yes call now","place the call"].contains(words)
        case .message: return !body.isEmpty && ["confirm send","confirm sending","yes send it","yes send","send it"].contains(words)
        case .chat: return false
        }
    }
}

@MainActor
enum MessageDelivery {
    private static func read(_ el: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attribute as CFString, &result) == .success else { return nil }
        return result
    }

    private static func label(_ el: AXUIElement) -> String {
        for attr in [kAXDescriptionAttribute,kAXTitleAttribute,kAXValueAttribute] {
            if let value = read(el,attr) as? String, !value.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { return value }
        }
        return ""
    }

    static func rowMatches(_ label:String, name:String) -> Bool {
        let first = label.prefix { $0 != "," && !$0.isNewline }
        return !name.isEmpty && (VoiceCommand.words(label) == name || VoiceCommand.words(String(first)) == name)
    }

    private static func find(_ root: AXUIElement, id: String? = nil, name: String? = nil) -> AXUIElement? {
        // WhatsApp's application tree includes a large menu and sometimes several windows.
        let windows = read(root,kAXWindowsAttribute) as? [AXUIElement] ?? []
        var queue = windows.isEmpty ? [root] : windows
        var matches = [AXUIElement]()
        var index = 0
        while index < queue.count && index < 600 {
            let el = queue[index]
            index += 1
            let key = read(el,kAXIdentifierAttribute) as? String
            if let id, key == id { return el }
            if let name, [kAXButtonRole,kAXRadioButtonRole,kAXMenuItemRole].contains(read(el,kAXRoleAttribute) as? String ?? ""),
               rowMatches(label(el),name:name) { matches.append(el) }
            if read(el,kAXRoleAttribute) as? String == kAXMenuBarRole { continue }
            if key == "ChatMessagesTableView" || (name == nil && key == "ChatListView_TableView") { continue }
            queue += read(el,kAXChildrenAttribute) as? [AXUIElement] ?? []
        }
        return index == queue.count && matches.count == 1 ? matches.first : nil
    }

    #if PERSONAL
    // Read-only check. Never activate WhatsApp, open a chat or log its contents.
    static func controlCheck() -> String {
        guard AXIsProcessTrusted(), let app = NSRunningApplication.runningApplications(withBundleIdentifier:"net.whatsapp.WhatsApp").first else { return "WhatsApp unavailable" }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root,0.2)
        let list = find(root,id:"ChatListView_TableView")
        let voice = find(root,id:"NavigationBar_CallButton")
        let video = find(root,id:"NavigationBar_VideoCallButton")
        let input = find(root,id:"ChatBar_ComposerTextView")
        return "WhatsApp controls: list=\(list != nil) voice=\(voice != nil) video=\(video != nil) input=\(input != nil)"
    }
    #endif

    static func phoneLink(_ number:String) -> URL? {
        guard number.hasPrefix("+"), WhatsAppRecipient.resolve("plus " + number.dropFirst()) == number else { return nil }
        return URL(string:"whatsapp://send?phone=" + number.dropFirst())
    }

    static func matches(_ header:String, _ recipient:String) -> Bool {
        if recipient.hasPrefix("+") {
            let trimmed = header.filter { !$0.isWhitespace && $0.unicodeScalars.first?.properties.generalCategory != .format }
            guard trimmed.first == "+", trimmed.allSatisfy({ "+0123456789-()".contains($0) }) else { return false }
            return trimmed.filter(\.isNumber) == recipient.dropFirst()
        }
        return !recipient.isEmpty && VoiceCommand.words(header) == VoiceCommand.words(recipient)
    }

    // Only report timestamps WhatsApp exposes in the list. Never play a story to inspect it.
    static func todayName(_ row:String, now:Date = Date()) -> String? {
        let parts = row.components(separatedBy:CharacterSet(charactersIn:",\n")).map { $0.trimmingCharacters(in:.whitespaces) }
        guard let name = parts.first, parts.count > 1, !name.isEmpty, name.count <= 55,
              !["my status","status","recent updates","viewed updates","updates"].contains(VoiceCommand.words(name)) else { return nil }
        for part in parts.dropFirst() {
            let stamp = VoiceCommand.words(part)
            if stamp == "today" || stamp.hasPrefix("today at ") || stamp == "just now" { return name }
            let fields = stamp.split(separator:" ")
            guard fields.count == 3, fields.last == "ago", let count = Int(fields[0]), (0...1440).contains(count) else { continue }
            let units = ["min":60,"mins":60,"minute":60,"minutes":60,"hour":3600,"hours":3600,"hr":3600,"hrs":3600]
            if let scale = units[String(fields[1])],
               Calendar.current.isDate(now, inSameDayAs:now.addingTimeInterval(-Double(count * scale))) { return name }
        }
        return nil
    }

    private static func statusSummary(_ root:AXUIElement) -> String {
        var queue = [root], names = [String]()
        var i = 0
        while i < queue.count && i < 240 && !Task.isCancelled {
            let el = queue[i]
            i += 1
            let key = read(el,kAXIdentifierAttribute) as? String ?? ""
            let role = read(el,kAXRoleAttribute) as? String ?? ""
            if ["ChatMessagesTableView","ChatListView_TableView","NavigationBar_HeaderViewButton"].contains(key) || role == kAXMenuBarRole { continue }
            if [kAXButtonRole,kAXRowRole,kAXCellRole].contains(role),
               let name = todayName(label(el)), !names.contains(name) { names.append(name) }
            queue += read(el,kAXChildrenAttribute) as? [AXUIElement] ?? []
        }
        guard !names.isEmpty else { return "Check Status in WhatsApp. I couldn’t verify today’s timestamps." }
        return "Visible today (" + String(names.count) + "): " + names.prefix(5).joined(separator:", ") + (names.count > 5 ? " and more." : ".")
    }

    // One count per conversation. Never infer a message total from the number of chats.
    static func unreadCount(_ text:String, badge:Bool = false) -> Int? {
        let clean = VoiceCommand.words(text)
        if badge, let n = Int(clean), n > 0, n < 1000000, !text.contains("+") { return n }
        let parts = clean.split(separator:" ")
        for (i,part) in parts.enumerated() where part == "unread" {
            let next = parts.indices.contains(i+1) ? parts[i+1] : ""
            guard ["message","messages","msg","msgs",""].contains(next) else { continue }
            if i > 0, let n = Int(parts[i-1]), n > 0, n < 1000000, !text.contains("\(n)+") { return n }
            if badge, let n = parts.last.flatMap({Int($0)}), n > 0, n < 1000000 { return n }
        }
        return nil
    }

    static func unreadSummary(_ counts:[Int?], names:[String]) -> String {
        guard !counts.isEmpty else { return "No unread badges detected in the visible list. Check WhatsApp’s Unread filter." }
        let total = counts.compactMap { $0 }.reduce(0,+)
        let chats = "\(counts.count) visible unread chat" + (counts.count == 1 ? "" : "s")
        let result = counts.contains(where: { $0 == nil }) ? chats + ". Message total unavailable." :
            "\(total) unread message" + (total == 1 ? "" : "s") + " in " + chats + "."
        return names.isEmpty ? result : result + " " + names.prefix(4).joined(separator:", ") + (names.count > 4 ? "…" : "")
    }

    private static func children(_ el:AXUIElement) -> [AXUIElement] {
        read(el,kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private static func filterButton(_ table:AXUIElement, _ name:String) -> AXUIElement? {
        var nodes = [(table,false)]
        var i = 0
        while i < nodes.count && i < 140 {
            let (el,inside) = nodes[i]
            i += 1
            let key = read(el,kAXIdentifierAttribute) as? String ?? ""
            if key == "ChatListFilterAction_" + name { return el }
            let chip = inside || key == "ChatListView_chipButtonsCell"
            if chip && VoiceCommand.words(label(el)) == name.lowercased() { return el }
            if chip || i < 30 { nodes += children(el).map { ($0,chip) } }
        }
        return nil
    }

    static func chatName(_ title:String) -> String {
        for field in title.components(separatedBy:CharacterSet(charactersIn:",\n")) {
            let name = field.trimmingCharacters(in:.whitespacesAndNewlines)
            let words = VoiceCommand.words(name)
            if words.isEmpty || ["pinned","pinned chat","muted","unread","group","chat","verified","unread messages"].contains(words) || unreadCount(name) != nil { continue }
            if name.count <= 100 { return name }
        }
        return ""
    }

    private static func unreadRow(_ row:AXUIElement) -> (button:AXUIElement?,count:Int?,name:String)? {
        let key = read(row,kAXIdentifierAttribute) as? String ?? ""
        if key.hasPrefix("ChatListView_") { return nil }
        var queue = [row]
        var button: AXUIElement?
        var count:Int?
        var flagged = false
        var name = ""
        var i = 0
        while i < queue.count && i < 30 {
            let el = queue[i]
            i += 1
            let id = read(el,kAXIdentifierAttribute) as? String ?? ""
            if id.hasPrefix("ChatListView_") || id.hasPrefix("ChatListFilterAction_") { return nil }
            let role = read(el,kAXRoleAttribute) as? String
            let badge = id == "ChatList_UnreadBadgeLabel"
            if badge { flagged = true }
            if badge || role == kAXButtonRole || i == 1 {
                let title = label(el)
                let value = read(el,kAXValueAttribute)
                let values = [title, value as? String ?? "", (value as? NSNumber)?.stringValue ?? ""]
                for text in values where !text.isEmpty {
                    if let n = unreadCount(text,badge:badge) { count = n; flagged = true }
                    if ["unread","unread messages"].contains(VoiceCommand.words(text)) { flagged = true }
                }
                if !badge && role == kAXButtonRole && button == nil {
                    let candidate = chatName(title)
                    let normalized = VoiceCommand.words(candidate)
                    if !candidate.isEmpty && !["profile picture","avatar","more","menu","open profile","mark as read"].contains(normalized) {
                        button = el
                        name = candidate
                    }
                }
            }
            queue += children(el)
        }
        guard flagged else { return nil }
        return (button,count,name)
    }

    private static func opened(_ root:AXUIElement, name:String) -> Bool {
        let key = VoiceCommand.words(name)
        guard !key.isEmpty else { return false }
        if let header = find(root,id:"NavigationBar_HeaderViewButton") {
            for attr in [kAXTitleAttribute,kAXDescriptionAttribute,kAXValueAttribute] {
                guard let text = read(header,attr) as? String else { continue }
                if matches(text,name) || VoiceCommand.words(chatName(text)) == key { return true }
            }
        }
        if let table = find(root,id:"ChatMessagesTableView") {
            let title = VoiceCommand.words(label(table))
            if title == "messages in chat with " + key || title == "messages in " + key { return true }
        }
        return false
    }

    final class UnreadSession {
        private var seen = Set<String>()
        private var deadline = Date.distantPast
        var active:Bool { Date() < deadline && !seen.isEmpty }
        func remember(_ name:String) {
            if !active { seen.removeAll() }
            seen.insert(VoiceCommand.words(name))
            deadline = Date().addingTimeInterval(120)
        }
        func skip(_ name:String) -> Bool { active && seen.contains(VoiceCommand.words(name)) }
        func reset() { seen.removeAll(); deadline = .distantPast }
    }

    static func isChatsTab(_ value:String) -> Bool {
        let title = VoiceCommand.words(value)
        return title.range(of:#"^chats(?: [0-9]+)?(?: (?:unread|new)(?: messages?| chats?)?)?(?: tab)?$"#,options:.regularExpression) != nil
    }

    private static func chatList(_ root:AXUIElement) -> AXUIElement? {
        if let list = find(root,id:"ChatListView_TableView") { return list }
        // Some releases expose the parent table only via the chat filters or badge.
        for key in ["ChatListView_chipButtonsCell","ChatList_UnreadBadgeLabel","ChatListFilterAction_All"] {
            guard var element = find(root,id:key) else { continue }
            for _ in 0..<10 {
                guard let parent = read(element,kAXParentAttribute), CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
                element = parent as! AXUIElement
                if read(element,kAXRoleAttribute) as? String == kAXTableRole { return element }
            }
        }
        return nil
    }

    private static func unread(_ root:AXUIElement, table:AXUIElement, app:NSRunningApplication, open:Bool, session:UnreadSession?) async -> (String,Bool) {

        if session?.active != true, let filter = filterButton(table,"Unread"), app.isActive, !Task.isCancelled,
           read(filter,kAXSelectedAttribute) as? Bool != true, read(filter,kAXValueAttribute) as? Bool != true,
           AXUIElementPerformAction(filter,kAXPressAction as CFString) == .success {
            try? await Task.sleep(for:.milliseconds(450))
        }
        guard app.isActive, !Task.isCancelled else { return ("WhatsApp was interrupted.",false) }
        let list = chatList(root) ?? table
        let rows = (read(list,kAXVisibleRowsAttribute) as? [AXUIElement]).flatMap { $0.isEmpty ? nil : $0 } ?? children(list)
        var counts = [Int?](), names = [String]()
        for row in rows.prefix(80) {
            guard app.isActive, !Task.isCancelled else { return ("WhatsApp was interrupted.",false) }
            guard let info = unreadRow(row) else { continue }
            if open {
                if session?.skip(info.name) == true { continue }
                let previousHeader = find(root,id:"NavigationBar_HeaderViewButton").map { VoiceCommand.words(label($0)) }
                let previousTable = find(root,id:"ChatMessagesTableView").map { VoiceCommand.words(label($0)) }
                guard let button = info.button, !info.name.isEmpty, unreadRow(row)?.name == info.name,
                      app.isActive, !Task.isCancelled, AXUIElementPerformAction(button,kAXPressAction as CFString) == .success else {
                    return ("I found an unread chat but couldn’t verify its button.",false)
                }
                for _ in 0..<14 {
                    try? await Task.sleep(for:.milliseconds(150))
                    guard app.isActive, !Task.isCancelled else { break }
                    let selected = read(row,kAXSelectedAttribute) as? Bool == true && chatName(label(button)) == info.name
                    let header = find(root,id:"NavigationBar_HeaderViewButton").map { VoiceCommand.words(label($0)) }
                    let messages = find(root,id:"ChatMessagesTableView").map { VoiceCommand.words(label($0)) }
                    let changed = header != nil && header != previousHeader && messages != nil && messages != previousTable
                    let rowRead = unreadRow(row) == nil
                    if opened(root,name:info.name) || (selected && messages != nil) || (changed && rowRead) {
                        session?.remember(info.name)
                        return ("Opened an unread chat. Say Next or Stop.",true)
                    }
                }
                return ("WhatsApp didn’t confirm this chat. Check the open conversation.",false)
            }
            counts.append(info.count)
            if !info.name.isEmpty { names.append(info.name) }
        }
        if open { session?.reset(); return ("No more visible unread chats. Check the Unread filter.",false) }
        return (unreadSummary(counts,names:names),!counts.isEmpty)
    }

    static func run(_ draft:MessageDraft? = nil, tab:String = "chats", session:UnreadSession? = nil) async -> (String,Bool) {
        guard !Task.isCancelled, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"net.whatsapp.WhatsApp"),
              let app = try? await NSWorkspace.shared.openApplication(at:url,configuration:.init()) else { return ("Couldn't open WhatsApp.",false) }
        if let number = draft?.recipient, number.hasPrefix("+") {
            guard let link = phoneLink(number), !Task.isCancelled,
                  (try? await NSWorkspace.shared.open([link],withApplicationAt:url,configuration:.init())) != nil else { return ("Couldn't open that number.",false) }
        }
        guard AXIsProcessTrusted() else {
            return draft == nil && tab == "chats" ? ("Opened WhatsApp.",true) : ("Enable Accessibility for Nova. No message or call made.",false)
        }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root,0.35)
        func press(_ el:AXUIElement) -> Bool {
            !Task.isCancelled && app.isActive && AXUIElementPerformAction(el,kAXPressAction as CFString) == .success
        }
        func switchTab(_ tab:String) -> Bool {
            let names = tab == "status" ? ["status","updates","status updates"] : [tab]
            var queue = [root]
            var i = 0
            while i < queue.count && i < 220 {
                let el = queue[i]
                i += 1
                let role = read(el,kAXRoleAttribute) as? String ?? ""
                let key = read(el,kAXIdentifierAttribute) as? String ?? ""
                if ["ChatMessagesTableView","ChatListView_TableView","NavigationBar_HeaderViewButton"].contains(key) || role == kAXMenuBarRole { continue }
                if [kAXButtonRole,kAXRadioButtonRole,"AXTab",kAXRowRole,kAXCheckBoxRole].contains(role) {
                    let values = [label(el),read(el,kAXHelpAttribute) as? String ?? "",read(el,kAXTitleAttribute) as? String ?? ""]
                    if tab == "chats", values.contains(where:isChatsTab), press(el) { return true }
                    if values.contains(where:{ names.contains(VoiceCommand.words($0).replacingOccurrences(of:#" (?:[0-9]+ )?(?:unread chats|unread messages|new updates|unread updates|missed calls)$"#,with:"",options:.regularExpression)) }) { return press(el) }
                }
                queue += read(el,kAXChildrenAttribute) as? [AXUIElement] ?? []
            }
            return false
        }
        try? await Task.sleep(for:.milliseconds(450))
        guard app.isActive, !Task.isCancelled else { return ("WhatsApp was interrupted.",false) }
        guard let draft else {
            if tab == "unread" || tab == "first unread" {
                var selectedChats = false
                for attempt in 0..<9 {
                    guard app.isActive, !Task.isCancelled else { return ("WhatsApp lost focus.",false) }
                    if let table = chatList(root) {
                        return await unread(root,table:table,app:app,open:tab == "first unread",session:session)
                    }
                    if !selectedChats && attempt % 3 == 0 { selectedChats = switchTab("chats") }
                    try? await Task.sleep(for:.milliseconds(300))
                }
                return (selectedChats ? "Chats selected but the list didn't load." : "WhatsApp didn't expose its Chats sidebar. Check for an open dialog or locked window.",false)
            }
            if tab == "chats", let list = find(root,id:"ChatListView_TableView") {
                if let all = filterButton(list,"All") { _ = press(all) }
                return ("Chats open.",true)
            }
            if switchTab(tab) {
                if tab == "status" {
                    try? await Task.sleep(for:.milliseconds(500))
                    guard app.isActive, !Task.isCancelled else { return ("Status interrupted.",false) }
                    return (statusSummary(root),true)
                }
                return ("Selected " + tab + ".",true)
            }
            return ("Open " + tab.capitalized + " in WhatsApp. Its control wasn’t available.",false)
        }
        let recipient = draft.recipient
        guard !recipient.isEmpty else { return ("No recipient.",false) }
        func current() -> Bool {
            guard !Task.isCancelled, app.isActive, let header = find(root,id:"NavigationBar_HeaderViewButton"),
                  matches(label(header),recipient) else { return false }
            if recipient == WhatsAppRecipient.ownChat {
                guard let chat = find(root,id:"ChatMessagesTableView") else { return false }
                return VoiceCommand.words(label(chat)) == "messages in chat with you"
            }
            return true
        }
        if !current() {
            if !recipient.hasPrefix("+") {
                if find(root,id:"ChatListView_TableView") == nil && switchTab("chats") { try? await Task.sleep(for:.milliseconds(400)) }
                if let list = find(root,id:"ChatListView_TableView"), let all = filterButton(list,"All"), press(all) {
                    try? await Task.sleep(for:.milliseconds(400))
                }
                guard let list = find(root,id:"ChatListView_TableView"), let row = find(list,name:VoiceCommand.words(recipient)), press(row) else {
                    return ("Open the exact chat in WhatsApp and try again.",false)
                }
            }
            for _ in 0..<14 {
                try? await Task.sleep(for:.milliseconds(160))
                if Task.isCancelled || current() { break }
            }
        }
        guard current() else { return ("Couldn’t verify the chat. Nothing sent or dialed. Check WhatsApp.",false) }
        switch draft.kind {
        case .chat: return ("Opened " + recipient,true)
        case .call(let video):
            let identifiers = video ? ["NavigationBar_VideoCallButton"] : ["NavigationBar_CallButton","NavigationBar_AudioCallButton","NavigationBar_VoiceCallButton"]
            let labels = video ? ["video call","start video call"] : ["voice call","audio call","start voice call"]
            var control: AXUIElement?
            for key in identifiers where control == nil { control = find(root,id:key) }
            if control == nil {
                for name in labels where control == nil { control = find(root,name:name) }
            }
            guard let button = control, current(), press(button) else { return ("Call button unavailable. Check WhatsApp.",false) }
            return ("Pressed the call button. Check WhatsApp for confirmation.",true)
        case .message: break
        }
        guard !draft.body.isEmpty, let box = find(root,id:"ChatBar_ComposerTextView"),
              (read(box,kAXValueAttribute) as? String ?? "").isEmpty, find(root,id:"ChatBar_SendButton") == nil,
              current(), AXUIElementSetAttributeValue(box,kAXValueAttribute as CFString,draft.body as CFString) == .success else {
            return ("Check the chat and existing draft. Nothing sent.",false)
        }
        try? await Task.sleep(for:.milliseconds(350))
        guard current(), read(box,kAXValueAttribute) as? String == draft.body,
              let send = find(root,id:"ChatBar_SendButton"), current(), press(send) else {
            return ("Couldn’t verify the draft. Check WhatsApp.",false)
        }
        return ("Pressed Send in WhatsApp.",true)
    }
}
