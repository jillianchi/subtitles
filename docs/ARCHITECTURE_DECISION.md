[← Subtitles](../README.md)

# Speech translation architecture review

Reviewed 30 December 2026. Status: capability and pricing review complete;
matched live-audio comparison pending. No replacement model has been validated.

## Decision so far

Keep Scribe → Nemotron as the working baseline while testing a text-output direct
model. The baseline is justified by a working integration, incremental source
transcripts, independently inspectable failures, and low published rates. It has
not been justified as the lowest-latency or highest-quality design. The initial
implementation did not compare architecture alternatives before committing to it.

One model is not automatically cheaper than two. A suitable subtitle model must
accept live audio, produce English text incrementally, keep listening through
continuous speech, and avoid unwanted spoken replies. Audio input plus text in a
catalog is insufficient evidence of that behavior.

## Capability screen

| Candidate | Verified public documentation | Disposition |
| --- | --- | --- |
| Current Scribe v2 + Nemotron | Scribe emits partial/committed source transcripts; the app separately translates bounded segments. Recognition errors propagate and text inference adds delay. | Working baseline; total speech-to-caption latency and complete session cost remain unmeasured. |
| OpenRouter `openai/gpt-realtime-2.1-mini`, OpenAI-hosted endpoint | Realtime guide documents audio input, text replies, instructions, and per-response output modalities. Caller transcription is optional and billed separately when enabled. | First direct candidate. Continuous translation fidelity, response timing and account access still require tests. It is a voice-agent API, not a guarantee of simultaneous interpretation. |
| OpenRouter Gemini 3.8 Live / 4 Live / Live 1 | Guide states audio-only replies, no output transcripts during alpha, and rejection of text-only output. | Exclude from this text-caption experiment under the current documented integration. Native Google capabilities do not imply equivalent OpenRouter support. |
| OpenAI direct `gpt-realtime-translate` | Dedicated `/v1/realtime/translations` streams translated audio and transcript deltas while source audio is arriving. Input is 24 kHz PCM16 over WebSocket. | Strong functional comparator, but OpenRouter exposure is unverified and a direct-provider account/key would be needed. Output-audio suppression is not established; ignoring audio does not imply it is free. |

The unauthenticated OpenRouter realtime catalog returned HTTP 401. Public model
pages and protocol docs establish candidates, not access for the user's key.
The public OpenRouter page for `openai/gpt-realtime-translate` returned 404; that
is not proof the model is unavailable by every route.

## Published prices, not measured bills

All prices below are USD as checked on the review date; alpha support can change.

| Path | Published price |
| --- | --- |
| Scribe v2 through OpenRouter | $0.22 per connected session-hour, including silence. |
| Nemotron 3.5 Lightning through OpenRouter | $0.05 per million input text tokens; $0.16 per million output tokens in the public models catalog. Provider-specific pricing can vary. |
| GPT Realtime 2.1 Mini through OpenRouter | $10 per million uncached input audio tokens; $0.60 per million input text tokens; $2.40 per million output text tokens. Cache and audio-output rates are separate. |
| GPT Realtime Translate, direct OpenAI | $0.034 per minute, or $2.04 per hour at that rate. |

For the baseline, with session hours H and total reported input/output text tokens
I and O, the simple uncached estimate is:

`0.22 × H + 0.05 × I / 1,000,000 + 0.16 × O / 1,000,000`

Count prompts, schemas, revised segments and every request, not only final caption
words. Include unreported/failed calls from provider billing. The app's displayed
text cost alone is not a session bill. For token-priced direct sessions, count
actual audio/text usage, repeated context and cache effects rather than converting
headline text rates to an assumed per-minute audio rate.

Illustration only: if text calls each cost $0.00001208 (one historical development
request) and ran once per second for an hour, text would cost $0.043488 and the
baseline total would be $0.263488. This is arithmetic under a hypothetical workload,
not an estimate measured from this video or a typical meeting. It shows why the
separate text stage need not dominate cost.

## Matched audio comparison

User-selected source: https://www.youtube.com/watch?v=v9wuyVvfGbc . Start with a
60-second passage at 00:00–01:00. It includes introductions, a speaker change,
code-switching and a question/answer exchange. Publisher captions provide
reference wording and approximate cue timings, not independently verified acoustic
word timings.
The 00:00–01:00 excerpt has been extracted into a disposable local directory,
along with publisher captions for review. A standalone replay probe compiles and
reuses the native baseline scheduler. No audio has been sent: the CLI test
credential is not yet accessible. No quality, latency or billed-cost result exists.

Replay the same decoded source at real-time speed for each path. Include silence
and a pause/resume boundary; reset sessions between runs and repeat to expose
variation. Hold capture format, source passage and display behavior constant;
resample to the endpoint's required rate without changing playback speed.

Record monotonic send/event times, requested and reported model/provider, request
IDs, usage and error outcomes. Measure first useful English and stable English
against annotated source-audio timestamps, reporting median/tail delay separately.
Neither first socket response nor translation-request duration alone measures
speech-to-readable-caption latency. Report input-end-to-caption delay as well so
a model that waits for pauses is visible.

Blind bilingual review should check meaning, omissions, negation, names, amounts,
terminology and mixed-language phrases. Also inspect caption revisions, continuity,
duplicated/dropped speech and resume behavior. Automatic text-only judging cannot
establish whether the transcript matched the audio or whether captions were timely.

Report actual cost per source minute, including connection time, prompt/history,
failed calls and any generated audio. Do not name a winner without the current
baseline in the comparison. Keep the design provisional until the user can assess
the quality/latency/cost tradeoff; no live accuracy or latency scores exist yet.

## Sources

- [OpenRouter realtime protocol and model-specific limitations](https://openrouter.ai/docs/guides/overview/multimodal/realtime)
- [OpenRouter Scribe v2 price and session billing](https://openrouter.ai/elevenlabs/scribe-v2-realtime)
- [OpenRouter public model catalog: Nemotron text rates](https://openrouter.ai/api/v1/models)
- [OpenRouter GPT Realtime 2.1 Mini modality-specific prices](https://openrouter.ai/openai/gpt-realtime-2.1-mini)
- [OpenRouter Gemini 4 Live output restrictions](https://openrouter.ai/google/gemini-4-live)
- [OpenAI dedicated live-translation behavior and protocol](https://developers.openai.com/api/docs/guides/realtime-translation)
- [OpenAI duration-based translation pricing](https://developers.openai.com/api/docs/pricing)
