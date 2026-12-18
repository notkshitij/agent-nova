#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

# Keep the user-approved build intact while iterating on unsigned development code.
case "${1:-}" in
  ""|--install|--dev|--preview) ;;
  *) echo "Usage: ./build.sh [--dev|--install|--preview]" >&2; exit 2 ;;
esac
target="Nova.app"
if [[ "${1:-}" == --preview ]]; then
  target=".build/public/Nova.app"
  NOVA_PERSONAL=0
elif [[ "${1:-}" == --dev || ( -d "$target" && "${1:-}" != --install ) ]]; then
  target=".build/Nova-Dev.app"
elif [[ -d "$target" ]]; then
  if [[ "${NOVA_REPLACE_INSTALLED:-0}" != 1 ]]; then
    echo "Installed Nova is frozen to preserve macOS approvals. Use --dev for testing."
    echo "For an intentional replacement only, set NOVA_REPLACE_INSTALLED=1. Permissions may need reapproval."
    exit 1
  fi
  if pgrep -x Nova >/dev/null; then
    echo "Quit Nova before replacing the installed copy." >&2
    exit 1
  fi
  if [[ "${NOVA_SIGN_IDENTITY:--}" == "-" ]]; then
    echo "Warning: this ad hoc update may require new macOS permissions." >&2
    if codesign -dv "$target" 2>&1 | grep 'Authority=' >/dev/null; then
      echo "Set NOVA_SIGN_IDENTITY to keep certificate signing." >&2
      exit 1
    fi
  fi
fi
echo "Building $target..."
APP_DIR="$target/Contents"
MACOS_DIR="$APP_DIR/MacOS"
mkdir -p "$MACOS_DIR"

flags=()
if [[ "$target" == ".build/public/Nova.app" ]]; then flags+=(-D NOVA_PREVIEW); fi
if [[ "${NOVA_PERSONAL:-0}" == 1 ]]; then flags+=(-D PERSONAL); fi
if [[ "$target" != ".build/public/Nova.app" && "${NOVA_OPENJARVIS:-0}" == 1 ]]; then flags+=(-D PERSONAL -D OPENJARVIS); fi
swiftc ${flags[@]+"${flags[@]}"} -module-cache-path /private/tmp/nova-swift-cache \
  -parse-as-library \
  -target arm64-apple-macosx15.0 \
  -O \
  Sources/Nova/App/*.swift \
  Sources/Nova/UI/*.swift \
  Sources/Nova/Audio/*.swift \
  Sources/Nova/Security/*.swift \
  -framework AppKit \
  -framework SwiftUI \
  -framework AVFoundation \
  -framework Speech \
  -framework ApplicationServices \
  -o "$MACOS_DIR/Nova"

cat > "$APP_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>Nova</string>
    <key>CFBundleIdentifier</key>
    <string>local.kj.nova</string>
    <key>CFBundleName</key>
    <string>Nova</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.4.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>Nova needs microphone access to listen for "Nova" and your voice commands.</string>
    <key>NSSpeechRecognitionUsageDescription</key>
    <string>Nova uses Speech Recognition to transcribe your English voice commands.</string>
</dict>
</plist>
PLIST

if [[ "$target" == ".build/public/Nova.app" ]]; then
  plutil -replace CFBundleIdentifier -string local.kj.nova.preview "$APP_DIR/Info.plist"
fi
if [[ "$target" == ".build/Nova-Dev.app" ]]; then
  plutil -replace CFBundleIdentifier -string local.kj.nova.dev "$APP_DIR/Info.plist"
  plutil -replace CFBundleName -string "Nova Dev" "$APP_DIR/Info.plist"
fi
if [[ "$target" != ".build/public/Nova.app" && ( "${NOVA_PERSONAL:-0}" == 1 || "${NOVA_OPENJARVIS:-0}" == 1 ) && -f NovaContacts.local.json ]]; then
  mkdir -p "$APP_DIR/Resources"
  cp NovaContacts.local.json "$APP_DIR/Resources/NovaContacts.json"
elif [[ -f "$APP_DIR/Resources/NovaContacts.json" ]]; then
  echo "Old private contacts in target bundle. Build in a clean directory." >&2
  exit 1
fi
codesign --force --sign "${NOVA_SIGN_IDENTITY:--}" "$target"
codesign --verify --strict "$target"
echo "Build complete: $target"
if [[ "${1:-}" == --preview ]]; then
  ditto -c -k --keepParent --norsrc "$target" frontend/Nova-preview.zip
fi
if [[ "$target" != "Nova.app" ]]; then
  echo "Nova.app was left untouched. Use ./build.sh --install only for an intentional update."
fi
