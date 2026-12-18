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

## Flexible requests

Word order and speech variants such as “open the message which is unread” and “unread message open kr” are handled directly. In the personal build Apple Speech transcribes audio. Nova passes new command transcripts (including any inline dictation) to gpt-oss:20b on the local Ollama service at 127.0.0.1:11434. Pending draft replies, confirmations, stop and next controls stay in Nova. If Ollama is unavailable, Nova falls back to its built-in parser. The model can propose supported views, a specific chat, or a message or call draft. It cannot confirm a send or a call. The public ZIP has no Ollama dependency. English speech recognition remains selected.

## Unread chats one by one

Say “Nova, open all unread messages one by one.” Nova opens one visible unread chat at a time. Say “Next” for another or “Stop” to end. Opening a chat can mark it read. The sequence tracks normalized chat names for two minutes after each verified open, so identical display names may be skipped. Nova does not scroll through hidden chats.

### OpenJarvis experiment (development only)

Run from the project root on macOS with Swift, Python 3 with pip, and Ollama serving gpt-oss:20b on 127.0.0.1:11434.

```sh
bash Integration/OpenJarvis/setup.sh
bash Integration/OpenJarvis/test.sh
NOVA_OPENJARVIS=1 bash build.sh --dev
```

The test sends synthetic transcripts to OpenJarvis through Swift without opening WhatsApp. The adapter uses OpenJarvis 1.0.4's Ollama engine for intent classification. It starts a Python process per command, which adds latency. Nova handles speech, recipient checks, confirmation and WhatsApp interaction. If the adapter fails, Nova falls back to its local parser.

For live testing, quit the regular Nova first. The development app may request separate macOS permissions. Launch from the project root with the following command.

```sh
open -n --env "NOVA_PROJECT_ROOT=$PWD" "$PWD/.build/Nova-Dev.app"
```

Keep the project and its .build/jarvis environment in place. The installed and public builds do not use this adapter.
