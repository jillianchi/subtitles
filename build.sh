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
  "$translator_dir"/Sources/*.swift \
  -o "$app_dir/Contents/MacOS/ConversationCompanion"

cp "$translator_dir/Info.plist" "$app_dir/Contents/Info.plist"
printf 'Built: %s\n' "$app_dir"
printf 'Open with: open "%s"\n' "$app_dir"
