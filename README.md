# Nova for WhatsApp on Mac

Nova 0.3.0 listens for “Nova” in English. Use a linked WhatsApp desktop app on Apple Silicon and macOS 15 or later. Allow Microphone, Speech Recognition and Accessibility for Nova. Speech may use Apple’s online recognition unless on-device recognition is enabled.

## Voice commands

- “Nova, message Alex” → dictate up to 160 characters → “Confirm send” or “Change message”.
- “Call Sam” or “Video call Sam” → “Confirm call”.
- “How many unread messages?” counts visible WhatsApp badges. “Open the message which is unread” opens the first identifiable unread chat and may mark it read. “Show chats” returns to All.
- “Open chat with Alex”, “Show chats”, “Show call history”, “Show me today’s status updates”.
- “Cancel” clears a pending request. “Quit now” returns to standby.

Use a unique visible chat name or speak a full international number digit by digit. Nova assumes +91 for ten-digit Indian mobile numbers. When a number opens a saved name, Nova cannot verify the numeric header and stops. Status summaries use visible English timestamp labels only and never play stories. WhatsApp may require an additional click to start a call.

## Development

Use `bash build.sh --dev` and `bash Tests/flow.sh`. Tests simulate voice transcripts with no outgoing calls or messages. Use `bash build.sh --preview` to generate the website ZIP with personal aliases excluded. The app is ad hoc signed. Replacing it may invalidate macOS permissions.

The active app lives in Sources/Nova. Build the personal version with `NOVA_PERSONAL=1 bash build.sh --dev`. The website preview always excludes personal aliases.

## Checking a contact without sending

Run `bash Tests/flow.sh -D PERSONAL` for the personal command tests. These cover corrections, switching from a message to a call, and separate send and call confirmations. Say “Cancel” after the contact preview to test speech without placing a call or sending a message.

For a read-only check of the personal build, quit Nova, open WhatsApp Chats, then use `open --stderr /tmp/nova-check.log Nova.app --args --diagnostics --check-whatsapp`. The diagnostic reports the availability of the visible target row, composer and call buttons. It does not click them. If Accessibility remains denied after an update, remove the stale Nova entry and add the current Nova.app under System Settings → Privacy & Security → Accessibility.
