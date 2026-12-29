#!/bin/bash
set -euo pipefail

translator_dir="$(cd "$(dirname "$0")" && pwd)"
build_dir="$translator_dir/.build"
app_dir="$build_dir/Subtitles.app"
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != "--install" ) ]]; then
  printf 'Usage: bash build.sh [--install]\n' >&2
  exit 1
fi
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources" "$build_dir/module-cache"

xcrun swiftc \
  -parse-as-library \
  -swift-version 6 \
  -target "$(uname -m)-apple-macosx14.0" \
  -module-cache-path "$build_dir/module-cache" \
  -framework SwiftUI \
  -framework AppKit \
  -framework Security \
  -framework ScreenCaptureKit \
  -framework CoreMedia \
  -framework AudioToolbox \
  -framework NaturalLanguage \
  "$translator_dir"/Sources/*.swift \
  -o "$app_dir/Contents/MacOS/Subtitles"

xcrun swiftc -module-cache-path "$build_dir/module-cache" \
  -framework AppKit "$translator_dir/Tools/GenerateIcon.swift" -o "$build_dir/generate-icon"
"$build_dir/generate-icon" "$build_dir/Subtitles.iconset" "$app_dir/Contents/Resources/Subtitles.icns"
cp "$translator_dir/Info.plist" "$app_dir/Contents/Info.plist"

# Finder and Desktop syncing can attach these two metadata attributes to build
# artifacts. codesign rejects them. Remove only those attributes from generated
# bundles; preserve quarantine and all other attributes, project files and keys.
clean_bundle_metadata() {
  local bundle_path="$1"
  local attribute
  for attribute in com.apple.FinderInfo com.apple.ResourceFork; do
    # xattr returns nonzero when an attribute is absent. Any remaining metadata
    # or actual access failure will still fail the required signing/verification.
    /usr/bin/xattr -dr "$attribute" "$bundle_path" 2>/dev/null || true
  done
}
clean_bundle_metadata "$app_dir"

# Keep the existing bundle identifier through the rename. A consistent Apple
# signing identity can preserve TCC/Keychain trust; ad-hoc hashes change per build.
# Never weaken the designated requirement to an identifier-only requirement.
signing_identity="${SUBTITLES_SIGNING_IDENTITY:-}"
if [[ -z "$signing_identity" && -f "$build_dir/signing-identity" && ! -L "$build_dir/signing-identity" ]]; then
  IFS= read -r signing_identity < "$build_dir/signing-identity" || true
fi
signing_identity="${signing_identity:--}"
/usr/bin/codesign --force --sign "$signing_identity" \
  --identifier local.learning.conversation-companion "$app_dir"
/usr/bin/codesign --verify --strict "$app_dir"
# Remember only an explicitly supplied, successfully used identity (not a key).
if [[ -n "${SUBTITLES_SIGNING_IDENTITY:-}" && ! -L "$build_dir/signing-identity" ]]; then
  printf '%s\n' "$signing_identity" > "$build_dir/signing-identity"
fi
printf 'Built: %s\n' "$app_dir"
if [[ "$signing_identity" == "-" ]]; then
  printf 'Ad-hoc signed: macOS may ask for capture/Keychain access after rebuilds.\n'
  printf 'For stable signing, use SUBTITLES_SIGNING_IDENTITY with your Apple Development identity.\n'
fi
if [[ "${1:-}" == "--install" ]]; then
  # Explicit opt-in: replace only the app bundle, never config or user data.
  # Run on the personal test Mac after quitting the old app.
  installed_app="$HOME/Applications/Subtitles.app"
  mkdir -p "$HOME/Applications"
  /usr/bin/ditto "$app_dir" "$installed_app"
  clean_bundle_metadata "$installed_app"
  /usr/bin/codesign --verify --strict "$installed_app"
  printf 'Installed: %s\n' "$installed_app"
  printf 'Open with: open "%s"\n' "$installed_app"
else
  printf 'Open with: open "%s"\n' "$app_dir"
fi
