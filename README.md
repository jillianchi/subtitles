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
    A[App audio] --> B[ScreenCaptureKit]
    B --> C[OpenRouter / Scribe]
    C --> D[Transcript + scheduler]
    D --> E[OpenRouter / Nemotron]
    E --> F[Subtitles + history]
```

Speech streams over WebSocket to `elevenlabs/scribe-v2-realtime`. Changed
transcript segments are translated by `nvidia/nemotron-3.5-lightning` through chat
completions, with reasoning requested off and a validated JSON response keyed by
segment ID. Text-provider routing is automatic. The client manages state and
scheduling; there is no app backend or local model server.

Separating recognition and translation makes each stage easier to inspect and
change, at the cost of another inference step before English appears.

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
