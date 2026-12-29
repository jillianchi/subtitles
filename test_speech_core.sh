#!/bin/bash
set -euo pipefail
translator_dir="$(cd "$(dirname "$0")" && pwd)"
build_dir="$translator_dir/.build"
mkdir -p "$build_dir/module-cache"
xcrun swiftc -parse-as-library -swift-version 6 \
  -target "$(uname -m)-apple-macosx14.0" \
  -module-cache-path "$build_dir/module-cache" \
  -framework NaturalLanguage \
  -framework Security \
  "$translator_dir/Sources/SubtitlePresentation.swift" \
  "$translator_dir/Sources/CaptionLayout.swift" \
  "$translator_dir/Sources/SpeechProtocol.swift" \
  "$translator_dir/Sources/AppCredentials.swift" \
  "$translator_dir/Sources/SubtitleBarLayout.swift" \
  "$translator_dir/Sources/SpeechTiming.swift" \
  "$translator_dir/Sources/TranslationProtocol.swift" \
  "$translator_dir/Sources/ConversationHistory.swift" \
  "$translator_dir/Sources/RollingTranslationPolicy.swift" \
  "$translator_dir/Sources/RollingTranslation.swift" \
  "$translator_dir/Sources/TextTranslation.swift" \
  "$translator_dir/Sources/RealtimeTranscription.swift" \
  "$translator_dir/tests/SpeechCoreChecks.swift" \
  -o "$build_dir/speech-core-checks"
"$build_dir/speech-core-checks"
