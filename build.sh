#!/bin/bash
set -euo pipefail

translator_dir="$(cd "$(dirname "$0")" && pwd)"
build_dir="$translator_dir/.build"
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != "--install" ) ]]; then
  printf 'Usage: bash build.sh [--install]\n' >&2
  exit 1
fi
# Assemble/sign in a fresh, private temporary directory outside Desktop or
# Documents. Finder/cloud metadata on an old .build bundle cannot leak into it.
staging_dir="$(/usr/bin/mktemp -d "${TMPDIR:-/private/tmp}/subtitles-build.XXXXXX")"
trap '/bin/rm -rf "$staging_dir"' EXIT
app_dir="$staging_dir/Subtitles.app"
source "$translator_dir/Tools/BundleMetadata.sh"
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
"$build_dir/generate-icon" "$staging_dir/Subtitles.iconset" "$app_dir/Contents/Resources/Subtitles.icns"
/bin/cp -X "$translator_dir/Info.plist" "$app_dir/Contents/Info.plist"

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
if [[ "$signing_identity" == "-" ]]; then
  printf 'Ad-hoc signed: macOS may ask for capture/Keychain access after rebuilds.\n'
  printf 'For stable signing, use SUBTITLES_SIGNING_IDENTITY with your Apple Development identity.\n'
fi
if [[ "${1:-}" == "--install" ]]; then
  # Copy the already-signed app directly from staging, never through Desktop.
  destination="$HOME/Applications/Subtitles.app"
  mkdir -p "$HOME/Applications"
else
  destination="$build_dir/Subtitles.app"
fi
/usr/bin/ditto "$app_dir" "$destination"
clean_bundle_metadata "$destination"
/usr/bin/codesign --verify --strict "$destination"
if [[ "${1:-}" == "--install" ]]; then
  printf 'Installed: %s\n' "$destination"
else
  printf 'Built: %s\n' "$destination"
fi
printf 'Open with: open "%s"\n' "$destination"
