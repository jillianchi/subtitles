# Subtitles

Live English subtitles for audio playing in other Mac apps. A Swift macOS client
using ScreenCaptureKit for capture and OpenRouter for speech recognition and
translation.

**Working prototype · Tested with public audio on macOS.**

## What works

- Capture audio from a selected browser, meeting app or media player.
- Follow translations in a resizable floating bar, with the previous line kept
  visible. Open history to review the source transcript and English together.
- Run continuous sessions, switch between light and dark appearance, and keep
  credentials in macOS Keychain.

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

The app keeps a WebSocket connection open to `elevenlabs/scribe-v2-realtime`,
sending 100 ms audio chunks and receiving transcript updates as speech continues.
A scheduler translates changed segments using separate HTTPS requests to
`nvidia/nemotron-3.5-lightning`. Each translation returns a complete JSON response;
the client validates it before updating captions and history. Reasoning is
requested off and text-provider routing is automatic.

Capture and transcription continue while a translation request is in flight.
There is no app backend or local model server. The
[request sequence](docs/ARCHITECTURE.md#request-sequence) shows the concurrent paths.

This two-stage design makes recognition errors and translation errors easier to
separate and lets each model be changed independently. Direct audio-to-English
is another option with suitable models, but has not been evaluated here. The
current design adds a text-generation step and carries recognition errors into
translation; it is not a demonstrated latency or quality winner. The
[architecture review](docs/ARCHITECTURE_DECISION.md) compares documented alternatives
and prices. A direct-translation comparison remains planned, subject to the
target deployment gateway’s available models and streaming interfaces.

## Why OpenRouter here

- **One account for both inference stages.** Scribe speech recognition and
  Nemotron translation use the same OpenRouter key, without separate provider
  credentials. Audio and text still need different protocols.
- **Routing we could inspect and control.** The same text model ran through
  different hosts. Returned provider metadata exposed that difference; pinning
  Fireworks in the comparison tool removed provider choice as a variable.
- **Evidence for tuning.** Request IDs, finish reasons, usage and reported cost,
  together with locally measured duration, helped compare prompt changes and
  investigate failures. OpenRouter Activity provided the account-side view.

These are benefits exercised in this build. We have not established a cheapest
model, faster inference than direct APIs, or better uptime. The
[OpenRouter integration notes](docs/ENGINEERING.md#where-openrouter-helped)
connect each benefit to the implementation and customer tradeoffs.

## Decisions that shaped the implementation

| Problem | Decision and tradeoff |
| --- | --- |
| History caught up only after speech paused. | Translate the newest pending piece alongside up to two older pieces. Use one request in flight, at least 1 s between starts, and exact-source caching. Live speech takes priority while history gets space in each batch. |
| A late caption did not reveal where the delay began. | Instrument capture handoff, socket sends, queued audio, transcript cadence and translation duration separately. These measurements help locate delay; they are not end-to-end latency scores. |
| Literal English could come from either recognition or translation. | Compare frozen prompts on identical text, optionally pinning the provider. Preserve source terms, uncertainty and incomplete speech before considering fine-tuning. |
| Growing text and moving history were hard to read. | Separate floating captions from history. Keep scrollback stable until the user returns to live updates; bound retained state and stop on failures instead of accumulating stale work. |

The build progressed from a text simulation to live audio, automatic translation,
latency diagnostics and a smaller native interface. The [engineering notes](docs/ENGINEERING.md)
record the iterations, quality checks and remaining tradeoffs.

## Results and limits

Live capture, transcription and automatic translation have been exercised with
public clips. Manual prompt comparisons showed a targeted source-term fix; both
prompts handled a separate data-residency example. This is development evidence,
not a representative accuracy benchmark. Cross-model quality/cost comparisons
and p50/p95 voice-to-caption latency remain unmeasured.

Translation sees bounded excerpts, not the preceding conversation. Drafts can
change and recognition errors carry through. Language detection and optional
speaker labels depend on service support. History is in memory, not a meeting
archive. Wider distribution still needs signing/notarization and broader testing.

## Try it

Requires macOS 14+, compatible Xcode Command Line Tools and an OpenRouter key
with access to the configured models.

```sh
git clone https://github.com/jillianchi/subtitles.git
cd subtitles
bash build.sh --install
open "$HOME/Applications/Subtitles.app"
```

Python and a `.env` file are not required to build or run the app.

Save your key under **gear → API key…**, select an audio source, grant capture
permission, then click **Start** and **Show subtitles**. If recognition uses the
wrong language, stop and set **gear → Source language** explicitly before restarting.
**Auto** remains the default.

Capture can include all tabs/windows of the selected app. Audio and transcript
excerpts go to external model services; no recordings or transcripts are saved
locally. Speech charges include connected silence. **Stop** in either window
ends capture and AI; hiding the bar does not. Work audio needs an approved
model/provider and data-processing path.

## Reference

- [Architecture, specs and request sequence](docs/ARCHITECTURE.md)
- [Engineering iterations, evaluation and cost](docs/ENGINEERING.md)
- [Setup, controls, signing and offline checks](docs/SETUP.md)

- [Optional Python utilities: catalog checks and prompt comparisons](Tools/README.md)
