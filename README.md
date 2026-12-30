# Subtitles

Live English subtitles for audio playing in other Mac apps. Built with Swift,
ScreenCaptureKit and OpenRouter.

**Working prototype · Tested with public audio on macOS.**

## Features

- Selected-app audio capture: browsers, meeting apps and media players.
- Resizable floating captions with a previous line; separate transcript history.
- Continuous sessions, light/dark appearance and API key storage in macOS Keychain.

## How it works

```mermaid
flowchart LR
    subgraph Local[Native macOS app]
        Capture[App audio capture]
        State[Transcript state + scheduler]
        Validate[Response validation]
        UI[Subtitles + history]
    end
    subgraph Remote[External model services via OpenRouter]
        Speech[Scribe speech recognition]
        Text[Nemotron translation]
    end
    Capture -->|WebSocket: audio chunks| Speech
    Speech -->|Partial and committed text| State
    State -->|HTTPS POST: selected segments| Text
    Text -->|JSON response| Validate
    Validate -->|English by segment ID| UI
    State -.->|Source transcript| UI
```

[Editable Mermaid source](docs/diagrams/how-it-works.mmd)

- **Speech:** persistent WebSocket to `elevenlabs/scribe-v2-realtime`; 100 ms audio
  chunks in, partial and committed transcripts out.
- **Translation:** separate HTTPS requests to `nvidia/nemotron-3.5-lightning`;
  complete JSON responses validated by segment ID. Reasoning requested off;
  automatic provider routing.
- **Concurrency:** capture and transcription continue during translation requests.
- **Client:** capture, scheduling and presentation run locally. No app backend or
  local model server.

[Detailed request sequence](docs/ARCHITECTURE.md#request-sequence)

## Why transcribe, then translate?

- Source transcripts make recognition and translation errors easier to distinguish.
- Either model can be replaced independently.
- Tradeoff: another inference step, with recognition errors carried into English.

Published USD rates, checked 30 December 2026:

| Component or alternative | Rate |
| --- | --- |
| Scribe v2 through OpenRouter | $0.22/session-hour, including silence. |
| Nemotron through OpenRouter | $0.05/M input tokens; $0.16/M output tokens. |
| OpenAI dedicated realtime translator, direct API | $0.034/min ($2.04/hour). |

- **Current cost:** Scribe connection time + translation tokens, including prompts
  and revisions. Full session costs have not been measured.
- **OpenRouter availability:** the tested account’s catalog included GPT Realtime
  2.1 Mini, a text-output candidate, but not OpenAI’s dedicated realtime translator.
  Continuous direct translation remains untested.
- **Gemini Live:** OpenRouter’s documented integration currently lacks output
  transcripts and rejects text-only replies.
- **Decision:** retain the working pipeline. Direct translation remains a future
  comparison, dependent on gateway capabilities. No measured latency, quality or
  total-cost advantage established.

[Pricing sources and architecture comparison](docs/ARCHITECTURE_DECISION.md)

## Why OpenRouter

- **Shared credentials:** one account/key for speech and text; different protocols.
- **Visible routing:** provider metadata identified different hosts for the same
  text model. Provider pinning isolated that variable during prompt comparisons.
- **Debugging:** request IDs, finish reasons, token usage, reported costs and
  Activity logs helped investigate failures and compare prompts.

No direct-provider latency or uptime advantage has been measured.

## Implementation choices

| Issue | Change |
| --- | --- |
| History waited for speech to pause. | Batch the newest piece with up to two older pieces; one request in flight, at least 1 s between starts. |
| Caption delay was hard to locate. | Measure audio handoff, send queue, transcript cadence and translation duration separately. |
| Literal translations lost meaning. | Compare frozen prompts on identical text, with optional provider pinning. |
| Live updates disrupted reading. | Separate floating captions from stable scrollback; bound history and cache size. |

[Engineering notes and comparison results](docs/ENGINEERING.md)

## Validation and limits

- Public clips exercised capture, transcription and automatic translation.
- Small manual prompt comparisons checked source-term handling and a data-residency
  example. No representative accuracy benchmark or p50/p95 voice-to-caption results.
- Translation receives bounded excerpts, without preceding conversation context.
  Drafts can change; language detection and speaker labels can be wrong.
- History stays in memory and clears on a new session or quit. No saved recordings
  or transcript archive.
- Capture may include every tab/window of the selected app. Audio and text go to
  external model services. Connected silence incurs speech charges.

## Before internal deployment

- Test on-device recognition/translation for required language pairs on managed Macs.
- If hosted inference is needed, verify approved gateway models, live-audio support,
  authentication and data handling. Text streaming alone does not establish audio support.
- Confirm ownership, participant notice/consent, privacy/security review and signed,
  notarized distribution through the approved managed channel.

On-device inference and internal gateway integration are not implemented.

## Run locally

Requires macOS 14+, compatible Xcode Command Line Tools and an OpenRouter key with
access to the configured models. No Python or `.env` needed for the app.

```sh
git clone https://github.com/jillianchi/subtitles.git
cd subtitles
bash build.sh --install
open "$HOME/Applications/Subtitles.app"
```

1. Save a key under **gear → API key…**.
2. Select an audio source and grant capture permission.
3. Click **Start**, then **Show subtitles**.
4. If recognition picks the wrong language, stop and set **gear → Source language**.

**Stop** ends capture and AI. Hiding the bar does not. Internal/work audio requires
an approved data-processing path.

## Reference

- [Architecture and technical specs](docs/ARCHITECTURE.md)
- [Setup, signing and offline checks](docs/SETUP.md)
- [Optional Python utilities](Tools/README.md)
