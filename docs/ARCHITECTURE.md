[← Subtitles](../README.md)

# Architecture and technical reference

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

## Technical specification

| Component | Current implementation |
| --- | --- |
| Native client | Swift 6 language mode; SwiftUI main window, AppKit floating NSPanel and history scrolling; no third-party runtime packages. |
| Capture | ScreenCaptureKit, scoped to one application, potentially including all its tabs/windows. No microphone capture or screen-image output. |
| Audio transport | 16 kHz mono PCM16 little-endian; 100 ms / 3,200-byte chunks, base64-encoded in JSON WebSocket messages. |
| Speech endpoint | `wss://openrouter.ai/api/alpha/realtime`, using the Scribe event protocol and provider voice activity detection (`commit_strategy=vad`). |
| Speech model | `elevenlabs/scribe-v2-realtime`; optional experimental `elevenlabs/scribe-v3-live` with `diarize=true`. Source language defaults to Auto (hint omitted); explicit selection sends `language_code`, e.g. `zh` for Chinese. |
| Translation endpoint | `POST https://openrouter.ai/api/v1/chat/completions`. |
| Translation model | `nvidia/nemotron-3.5-lightning`; reasoning requested off, temperature 0, `max_tokens=1000`, nonstreaming response. |
| Routing | Text provider chosen automatically with `require_parameters=true`; the native app does not pin a provider. Actual provider/model metadata is retained when returned. |
| Scheduling | At least 1 s between text-request starts; one request in flight. Each batch contains the newest pending piece and up to two oldest distinct pending pieces. |
| Input bounds | Automatic translation pieces: up to 220 characters each, up to 660 per batch. Manual snapshot path: up to 800 characters. These are character limits, not token limits. |
| Output contract | Strict JSON Schema with a translation for every requested segment ID; local validation requires exact IDs, nonempty strings and `finish_reason=stop`, followed by a conservative local non-English-output check. |
| State bounds | Up to 128 retained source segments / about 20,000 committed source characters, 256 history rows, and a 64-entry exact-source translation cache. |
| Timeouts | 15 s speech connection timeout; 8 s automatic text requests, 30 s manual text requests. No app-imposed active-session timer or request-count cap. |
| Subtitle bar | Resizable NSPanel, initially screen width minus 32 px and 96 px tall; minimum 320 × 76 px. Current text scales within 13–18 pt, previous text within 11–13 pt. Position and size are remembered. |

Model identifiers are configured in [SpeechProtocol.swift](../Sources/SpeechProtocol.swift)
and [TranslationProtocol.swift](../Sources/TranslationProtocol.swift). Access and
availability depend on the OpenRouter account and current service support. Language
detection does not imply equal accuracy across languages or reliable switching.

Each text request contains only its selected passages, not the preceding
conversation. Batches can be out of chronological order, so the prompt explicitly
forbids assuming shared speakers or references between items. This bounds request
size but limits context-sensitive translation. English can change as recognition
revises a partial transcript; the floating bar shows excerpts rather than a
guaranteed complete sentence.

Source language is remembered and can be changed only while capture/speech is
stopped. The active requested language is shown in session status and copied
diagnostics; this does not prove the service honored it. The upstream
[Scribe realtime reference](https://elevenlabs.io/docs/api-reference/speech-to-text/v-1-speech-to-text-realtime)
documents `language_code` as a language hint, not a recognition-accuracy guarantee.

Before accepting a translation, Apple's local NLLanguageRecognizer checks output
with at least 45 letter characters. A non-English hypothesis with confidence
at least 0.90 rejects the whole batch before display/cache. Short fragments and
uncertain classifications pass through; quoted source terms may remain inside
English. This heuristic can miss failures or reject valid mixed-language text.
It does not validate ASR accuracy or repair a wrong source transcript. Rejection
stops automatic translation without retry; speech can remain connected and the
main window displays the error.

## Request sequence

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
    par Continuous audio and transcript events
        loop While capture and speech connection are active
            OS-->>App: Audio samples
            App->>Speech: Serialized 100 ms PCM chunks
            Speech-->>App: Partial / committed transcript events
            App->>App: Update bounded history and pending batch
        end
    and Independent translation scheduling
        loop While automatic translation is active
            opt Changed batch, pacing allows, no text request in flight
                App->>Text: HTTPS POST: segments + instructions + JSON Schema
                Text-->>App: Complete JSON + usage / routing metadata
                App->>App: Validate response and update history and subtitle bar
            end
        end
    end
    User->>App: Stop in either window
    App->>Speech: Close socket
    App->>App: Cancel text request and automatic scheduling
    App->>OS: Stop capture
```

[Editable Mermaid source](diagrams/request-sequence.mmd)

A speech failure stops automatic translation. A text failure disables automatic
translation, but speech can remain connected. There are no automatic reconnects
or paid retries; the user decides when to restart. Local cancellation cannot
undo processing or charges already incurred at a provider.

## Transport and alternative designs

WebSocket is a persistent, bidirectional connection: the client sends audio
while the service independently sends recognition events. The current translation
path instead uses an HTTPS POST and one complete JSON response per batch. REST is
an API design style rather than the opposite of streaming; HTTP APIs can also
stream responses. The app's text path currently requests nonstreaming output.

The sequence above shows two overlapping activities, not a recording followed by
a translation phase. It abstracts scheduling: a transcript event need not produce
an immediate text request, and recognition events need not align with individual
audio chunks. Only one text request is in flight at a time.

A direct speech-translation model can accept source audio and produce English
text without a separate source-transcript request in the application. Some audio
language models can also be instructed to translate. Audio input alone does not
establish support for continuous streaming, incremental text or translation to a
particular target language; those depend on the model and endpoint. No such path
has been implemented or compared here. It could remove the explicit text stage,
but model buffering, revision behavior, accuracy, observability and billing would
still need measurement before claiming better performance.

## Data and credentials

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

## Source map

| Files | Responsibility |
| --- | --- |
| `AudioCapture.swift`, `AudioAppSuggestions.swift` | Source discovery, permissions, capture, PCM handoff and start/stop controls. |
| `RealtimeTranscription.swift`, `SpeechProtocol.swift` | WebSocket lifecycle, serialized sends and transcript event parsing. |
| `ConversationHistory.swift`, `RollingTranslation*.swift` | Segment state, exact-source reuse, batch selection and request pacing. |
| `TextTranslation.swift`, `TranslationProtocol.swift` | HTTP lifecycle, prompt/schema construction and response validation. |
| `FloatingCaptions.swift`, `Subtitle*.swift`, `FollowingHistoryView.swift`, `ConversationHistoryView.swift` | Overlay, presentation and stable history scrolling. |
| `AppCredentials.swift`, `APIKeyView.swift` | Keychain storage and local key setup. |
| `Tools/GenerateIcon.swift`, `Tools/BundleMetadata.sh`, `build.sh` | Icon generation, bundle metadata cleanup and signing. |
