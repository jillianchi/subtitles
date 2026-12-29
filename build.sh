#!/bin/bash
set -euo pipefail

translator_dir="$(cd "$(dirname "$0")" && pwd)"
build_dir="$translator_dir/.build"
app_dir="$build_dir/Conversation Companion.app"
mkdir -p "$app_dir/Contents/MacOS" "$build_dir/module-cache"

xcrun swiftc \
  -parse-as-library \
  -swift-version 6 \
  -target "$(uname -m)-apple-macosx14.0" \
  -module-cache-path "$build_dir/module-cache" \
  -framework SwiftUI \
  -framework AppKit \
  -framework ScreenCaptureKit \
  -framework CoreMedia \
  -framework AudioToolbox \
  -framework NaturalLanguage \
  "$translator_dir"/Sources/*.swift \
  -o "$app_dir/Contents/MacOS/ConversationCompanion"

cp "$translator_dir/Info.plist" "$app_dir/Contents/Info.plist"
# Sign the finished bundle, including Info.plist/resources, rather than leaving
# only swiftc's linker signature on its executable. Ad-hoc signing needs no key
# or developer account; it does NOT guarantee stable TCC grants across rebuilds.
/usr/bin/codesign --force --sign - \
  --identifier local.learning.conversation-companion "$app_dir"
/usr/bin/codesign --verify --strict "$app_dir"
printf 'Built: %s\n' "$app_dir"
printf 'Open with: open "%s"\n' "$app_dir"
