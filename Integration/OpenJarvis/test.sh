#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
swiftc -swift-version 6 -D PERSONAL -D OPENJARVIS -parse-as-library -module-cache-path "$PWD/.build/jarvis/modules" Sources/Nova/Audio/{WakeWordDetector,WhatsAppIntent,OpenJarvisBridge}.swift Tests/OpenJarvis.swift -o .build/jarvis/test
NOVA_PROJECT_ROOT="$PWD" .build/jarvis/test
