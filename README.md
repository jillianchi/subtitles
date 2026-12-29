# Subtitles

A native macOS app that captures audio from a selected application and displays
English translations in a floating subtitle bar. Built with Swift, SwiftUI and
AppKit, with speech recognition and translation routed through OpenRouter.

**Version:** 0.12.10 · **Status:** working prototype, tested with public audio.

## Run locally

Requirements: macOS 14+, compatible Xcode Command Line Tools, an OpenRouter key
with access to the configured models, and macOS capture permission. The build
uses the host CPU architecture; it does not produce a universal binary.

```sh
git clone https://github.com/jillianchi/live-translation.git
cd live-translation
bash build.sh --install
open "$HOME/Applications/Subtitles.app"
```

In the gear menu, choose **API key…** and save your key to login Keychain. Select
the application playing audio, grant capture access if requested, then click
**Start** and **Show subtitles**. The source list refreshes automatically on launch,
when returning to the app, and when opening the picker. It shows a shortlist of
running browsers, meeting apps and media players, rather than detecting audio activity.

Drag the floating bar to move it; resize its edges to adjust its size and text.
History opens the main window. Its **…** menu contains Fit to screen width and
Hide subtitles. The main window supports Light, Dark and System appearance.

| Control | Effect |
| --- | --- |
| Start | Connects speech recognition and begins capture; translation follows automatically when enabled. |
| Stop, main window | Disconnects AI and stops local audio capture. |
| Stop AI, floating bar | Disconnects speech and translation; local capture can remain running. |
| Hide subtitles | Hides the bar; capture and billing continue. |
| Quit / close main window | Ends the app and its connections. |

Quit before updating:

```sh
git pull --ff-only
bash build.sh --install
open "$HOME/Applications/Subtitles.app"
```

## Architecture

The client owns capture, transcript state, request scheduling and presentation.
There is no application backend, local inference server or model training step.

```mermaid
flowchart LR
    A[Selected macOS app] --> B[ScreenCaptureKit audio]
    B --> C[PCM conversion and bounded send queue]
    C --> D[OpenRouter realtime / Scribe]
    D --> E[Partial and committed transcript]
    E --> F[History and translation scheduler]
    F --> G[OpenRouter chat completions / Nemotron]
    G --> H[Validated translations by segment ID]
    H --> I[Floating subtitles]
    H --> J[Scrollable history]
```

Capture runs on a serial queue. Complete audio chunks cross to the main actor,
where a single sender feeds the WebSocket. The main actor also owns transcript
state and translation scheduling. Network calls use async URLSession operations.

Speech recognition and translation are separate calls so their failures, costs
and latency can be inspected independently. The tradeoff is an additional network
and generation step between recognized speech and the English caption.

### Technical specification

| Component | Current implementation |
| --- | --- |
| Native client | Swift 6 language mode; SwiftUI main window, AppKit floating NSPanel and history scrolling; no third-party runtime packages. |
| Capture | ScreenCaptureKit, scoped to one application, potentially including all its tabs/windows. No microphone capture or screen-image output. |
| Audio transport | 16 kHz mono PCM16 little-endian; 100 ms / 3,200-byte chunks, base64-encoded in JSON WebSocket messages. |
| Speech endpoint | `wss://openrouter.ai/api/alpha/realtime`, using the Scribe event protocol and provider voice activity detection (`commit_strategy=vad`). |
| Speech model | `elevenlabs/scribe-v2-realtime`; optional experimental `elevenlabs/scribe-v3-live` with `diarize=true`. Language hint omitted for automatic detection. |
| Translation endpoint | `POST https://openrouter.ai/api/v1/chat/completions`. |
| Translation model | `nvidia/nemotron-3.5-lightning`; reasoning requested off, temperature 0, `max_tokens=1000`, nonstreaming response. |
| Routing | Text provider chosen automatically with `require_parameters=true`; the native app does not pin a provider. Actual provider/model metadata is retained when returned. |
| Scheduling | At least 1 s between text-request starts; one request in flight. Each batch contains the newest pending piece and up to two oldest distinct pending pieces. |
| Input bounds | Automatic translation pieces: up to 220 characters each, up to 660 per batch. Manual snapshot path: up to 800 characters. These are character limits, not token limits. |
| Output contract | Strict JSON Schema with a translation for every requested segment ID; local validation requires exact IDs, nonempty strings and `finish_reason=stop`. |
| State bounds | Up to 128 retained source segments / about 20,000 committed source characters, 256 history rows, and a 64-entry exact-source translation cache. |
| Timeouts | 15 s speech connection timeout; 8 s automatic text requests, 30 s manual text requests. No app-imposed active-session timer or request-count cap. |
| Subtitle bar | Resizable NSPanel, initially screen width minus 32 px and 96 px tall; minimum 320 × 76 px. Current text scales within 13–18 pt, previous text within 11–13 pt. Position and size are remembered. |

Model identifiers are configured in [SpeechProtocol.swift](Sources/SpeechProtocol.swift)
and [TranslationProtocol.swift](Sources/TranslationProtocol.swift). Access and
availability depend on the OpenRouter account and current service support. Language
detection does not imply equal accuracy across languages or reliable switching.

Each text request contains only its selected passages, not the preceding
conversation. Batches can be out of chronological order, so the prompt explicitly
forbids assuming shared speakers or references between items. This bounds request
size but limits context-sensitive translation. English can change as recognition
revises a partial transcript; the floating bar shows excerpts rather than a
guaranteed complete sentence.

### Request sequence

```mermaid
sequenceDiagram
    actor User
    participant App as Native client
    participant OS as ScreenCaptureKit
    participant Speech as OpenRouter / Scribe
    participant Text as OpenRouter / translation model
    User->>App: Select source and Start
    App->>App: Check capture permission and load local key
    App->>OS: Revalidate selected application and display
    App->>Speech: Authenticate WebSocket
    Speech-->>App: session_started
    App->>OS: Start selected-app audio capture
    loop While capture and speech connection are active
        OS-->>App: Audio samples
        App->>Speech: Serialized 100 ms PCM chunks
        Speech-->>App: Partial / committed transcript events
        App->>App: Update bounded history and pending batch
        opt Changed batch, translation enabled, pacing allows, no request in flight
            App->>Text: Transcript segments + instructions + JSON Schema
            Text-->>App: Translation map + usage / routing metadata
            App->>App: Validate IDs and completion; update history and subtitle bar
        end
    end
    User->>App: Stop in main window
    App->>Speech: Close socket
    App->>App: Cancel text request and automatic scheduling
    App->>OS: Stop capture
```

A speech failure stops automatic translation. A text failure disables automatic
translation, but speech can remain connected. There are no automatic reconnects
or paid retries; the user decides when to restart. Local cancellation cannot
undo processing or charges already incurred at a provider.

## Engineering iterations

The development sequence followed the same concerns as a small customer proof
of concept: establish a working path, locate the bottleneck, test quality changes,
then make the application usable and operable.

| Step | Problem observed | Change and rationale |
| --- | --- | --- |
| 1. Establish the integration | A text simulation could validate the UI, but not capture, recognition or live delay. | Added selected-app capture and a local audio meter, checked realtime catalog access, then connected Scribe. Catalog access was treated separately from a successful inference session. |
| 2. Automate the workflow | Translating a snapshot manually required a click for each update. | Added automatic requests from changing transcripts. Kept capture, recognition and translation as separate components to diagnose each stage. |
| 3. Control stale work | English history fell behind continuous speech and caught up after playback paused. | Prioritized current speech, batched it with older pending pieces, shortened source pieces, suppressed repeated unchanged batches and cached exact-source results. One in-flight request bounds concurrency; old drafts cannot build an unbounded request queue. |
| 4. Instrument latency | A slow caption did not identify whether capture, upload, recognition or translation was responsible. | Added handoff/send timings, queued-audio size, changed-partial cadence and text-request duration. Reduced translation start spacing from 2 s to 1 s after inspecting the pipeline. These measurements do not establish acoustic word-to-caption latency. |
| 5. Diagnose translation quality | Some explanations became literal or lost the identity of a source term; recognition errors could resemble translation errors. | Refined general instructions for idiomatic English, terminology, negation, uncertainty and incomplete speech. Added fixed-text before/after comparisons to isolate translation from ASR, with optional provider pinning to reduce routing confounds. No fine-tuning or topic-specific prompt catalog. |
| 6. Bound continuous operation | Early 60 s / request-count limits interrupted use; silent periods and failures made session state confusing. | Removed those prototype limits while retaining pacing, memory bounds and explicit failure states. Audio upload stops if roughly a second of unsent chunks accumulates rather than letting latency grow indefinitely. Sessions remain user-started, with no automatic reconnect. |
| 7. Separate live reading from review | Growing paragraphs and moving history made it difficult to follow speech. | Moved current/previous captions into a resizable floating bar. History shows drafts promptly; deliberate scrollback freezes its displayed snapshot until Jump to live. Speaker labels remain experimental and never claim Zoom identities. |
| 8. Package for repeat use | Project-file credentials caused folder-access friction; rebuilds affected permissions; the UI exposed too many controls. | Moved native credentials to Keychain, added a stable install path and optional signing identity, built bundles in fresh staging, and simplified the picker, appearance controls and floating menu. Broad distribution still needs signing/notarization and wider testing. |

[DEVELOPMENT.md](DEVELOPMENT.md) retains the detailed implementation history.

## Quality, latency and cost

Three separate checks matter: whether the speech transcript matches the audio,
whether the English preserves that transcript, and whether the result arrives
soon enough to read. Valid JSON only establishes the response format.

The manual comparison tool uses frozen before/after prompts and fixed input.
It previews without reading a key or sending a request:

```sh
python3 compare_translation.py
python3 compare_translation.py --case data-residency --provider Fireworks
```

Add `--send` to confirm up to two sequential paid requests. These CLI tools use
their own local `.env` (`python3 configure_openrouter.py`), independently of the
native app's Keychain entry. Provider pinning applies to this comparison, not to
normal app traffic.

The comparison reports text, model/provider, request ID, finish reason, elapsed
time and reported cost. The targeted term example showed the revised prompt
preserving the source term; both prompts preserved the key distinction in the
data-residency example. These were manual development checks, not a representative
benchmark or proof of general improvement. There is no automated quality score.
See [review cases](TRANSLATION_QUALITY.md) and [frozen inputs](fixtures/prompt_comparison/README.md).
Temperature zero still does not guarantee identical output across runs.

**Help → Diagnostics…** exposes audio levels, send timings, transcript cadence,
text-request duration and returned usage metadata. Socket-send completion does
not prove server receipt. First transcript timing includes preceding silence;
OS buffering before chunk creation is unmeasured. No p50/p95 end-to-end latency
or cross-model accuracy result has been established.

Speech-session charges include connected silence. Text-token charges are
additional. The displayed text-cost sum includes only returned usage, excludes
speech, and may omit cancelled/failed requests. There is no local dollar cap;
OpenRouter Activity is the place to reconcile usage.

## Data, credentials and packaging

Audio is sent to OpenRouter/Scribe; selected recognized text is sent through
OpenRouter to the translation provider. Transcript content is marked as untrusted
data in the prompt. That instruction and schema validation are useful controls,
not a guarantee against incorrect translations or prompt injection.

The app writes no audio recordings or transcript-history files. History stays
in memory, rolls off within its bounds, and clears on a new session or quit.
Keychain holds the API key; macOS preferences hold appearance and window position.
An explicitly supplied `OPENROUTER_API_KEY` environment variable overrides Keychain.
Local storage behavior does not establish OpenRouter/provider retention policies.

On another Mac, configure credentials and grant capture permission there. The
native app no longer reads the project's `.env` or needs that folder to run.
The app is intended for public-audio testing; work-meeting use needs an approved
data-processing and model/provider path.

`build.sh` compiles the app and vector-drawn icon, assembles/signs in a temporary
directory, then copies to `~/Applications/Subtitles.app` with `--install`. It
removes only FinderInfo/ResourceFork metadata from generated bundles, preserves
quarantine, and verifies the signature. No key is bundled.

Default signing is ad-hoc, so rebuilds can trigger capture or Keychain prompts.
To use an existing signing identity:

```sh
SUBTITLES_SIGNING_IDENTITY="YOUR_SIGNING_IDENTITY" bash build.sh --install
```

The build remembers a successfully supplied identity under ignored `.build` and
fails if it cannot sign with it. Consistent signing can preserve authorization;
macOS still controls permission prompts. A notarized installer, update mechanism,
managed authentication and broader device/long-session testing remain distribution work.

## Source and checks

| Files | Responsibility |
| --- | --- |
| `AudioCapture.swift`, `AudioAppSuggestions.swift` | Source discovery, permissions, capture, PCM handoff and start/stop controls. |
| `RealtimeTranscription.swift`, `SpeechProtocol.swift` | WebSocket lifecycle, serialized sends and transcript event parsing. |
| `ConversationHistory.swift`, `RollingTranslation*.swift` | Segment state, exact-source reuse, batch selection and request pacing. |
| `TextTranslation.swift`, `TranslationProtocol.swift` | HTTP lifecycle, prompt/schema construction and response validation. |
| `FloatingCaptions.swift`, `Subtitle*.swift`, `FollowingHistoryView.swift` | Overlay, presentation and stable history scrolling. |
| `AppCredentials.swift`, `APIKeyView.swift` | Keychain storage and local key setup. |
| `Tools/GenerateIcon.swift`, `Tools/BundleMetadata.sh`, `build.sh` | Icon generation, bundle metadata cleanup and signing. |

Offline checks require no key, capture, model inference or real Keychain access:

```sh
bash test_speech_core.sh
python3 -m unittest discover -s tests -v
```

They cover synthetic transcript events, batch IDs and response validation,
request pacing, bounded state, failure responses, caption layout,
mocked credentials, catalog checks and comparison-tool transport. Compilation
and signature checks do not replace live review of macOS permissions, readability,
recognition quality or meeting-length operation.
