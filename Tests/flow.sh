#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
d=$(mktemp -d /private/tmp/NovaTest.XXXXXX)
# Skip permission prompts and live audio input. Keep real UI, speech output and launch services.
python3 - <<'PYTEST' > "$d/Test.swift"
s=open("Sources/Nova/App/NovaApp.swift").read()
s=s[:s.index('            let micOK')]+'            await self.exercise()'+s[s.index('\n        }\n    }\n\n    func applicationDidBecomeActive'):]
print(s.replace('        commandRecognizer.start(', '        if ProcessInfo.processInfo.environment["NOVA_TEST"] == "1" { return }\n        commandRecognizer.start('))
PYTEST
cat Tests/Flow.swift >> "$d/Test.swift"
swiftc -D NOVA_TEST "$@" -parse-as-library -module-cache-path /private/tmp/nova-swift-cache "$d/Test.swift" Sources/Nova/App/{AppState,Messaging}.swift Sources/Nova/{Audio,Security,UI}/*.swift -o "$d/Test"
NOVA_TEST=1 "$d/Test"
