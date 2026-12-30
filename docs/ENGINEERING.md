[← Subtitles](../README.md)

# Engineering decisions and evaluation

## Where OpenRouter helped

The current implementation separates streaming speech recognition from short
English translations. OpenRouter gave us one account and API key for both. The app sends
Scribe-compatible WebSocket messages to the realtime endpoint and ordinary
chat-completion requests to the text endpoint. No separate ElevenLabs or text
hosting-provider credentials are configured in the client.

| Customer question | What we exercised | Practical value and boundary |
| --- | --- | --- |
| Why use a gateway for a two-model application? | Scribe and Nemotron are accessed through one OpenRouter account/key. | Centralizes inference credentials and account-side usage inspection. Capture, transcript state and scheduling remain application work; we did not measure integration-time savings against direct APIs. |
| Can we see which provider actually served a request? | Manual output reported DeepInfra for one request and Fireworks for another using the same model ID. | The model ID alone was insufficient to describe the experiment. Returned provider metadata made the routing difference visible; it did not explain why the router selected that host. |
| Can we control routing while testing? | The comparison script sets `provider.only` and `allow_fallbacks=false` when `--provider` is supplied. We reran the pair on Fireworks. | Keeps host choice fixed while changing the prompt. Both requests retain the same source, model, schema, reasoning setting, temperature and output ceiling. This reduces confounds without making inference deterministic. |
| Can we require features our application depends on? | Text requests use `require_parameters=true`, JSON Schema output and reasoning requested off. Local checks reject incomplete or mismatched segment maps. | Parameter-aware routing helps express the request contract. Provider compatibility does not establish semantic accuracy, so the client validates responses and reviewers still check meaning. |
| How do we explain cost and unsuccessful calls? | We inspected request IDs, finish reasons, model/provider metadata and returned usage/cost alongside OpenRouter Activity. The app also measures request duration locally. | A valid HTTP response can still be truncated or unusable and incur charges. Returned text cost is useful for comparisons, but is not a complete session bill or a speech-cost measurement. |
| Have we compared models and tested failover? | We queried the realtime catalog, exercised v2 recognition and experimental v3 speaker labels, and compared prompts on one translation model. | Catalog discovery made available options visible, but did not verify their language quality or latency. There is no systematic cross-model ranking or tested failover policy in this project. |

### A concrete provider-controlled comparison

An initial before/after prompt pair used different hosts, DeepInfra and Fireworks,
so it could not isolate the prompt change. We repeated the same short term-reference
input with Fireworks pinned and fallback disabled. The manually reviewed output
was:

| Prompt | English behavior | Request duration | Reported text cost |
| --- | --- | --- | --- |
| Original | Translated the discussed source term into “artificial,” making the explanation misleading. | 2.24 s | $0.00000675 |
| Revised | Kept the discussed Chinese term identifiable within its explanation. | 3.18 s | $0.00001208 |

These figures come from one sequential pair reported during manual testing.
They support the specific term-handling fix on that excerpt, with higher observed
duration and cost in that pair. They do not establish average performance or
general translation quality. Provider pinning removed one variable; sampling,
request order and service conditions were not fully controlled.

For a customer, the useful takeaway is that we could inspect a routing difference,
hold the host fixed and evaluate the quality/cost/duration tradeoff through the
same API path. OpenRouter did not fix the translation by itself; the prompt
change and application validation were our responsibility.

### What this does not demonstrate

The native app uses automatic text-provider routing, not the comparison tool's
pinning policy. We have not tested outage failover, established data residency,
benchmarked direct-provider overhead, or demonstrated a latency/cost advantage
over direct APIs. The realtime integration still uses Scribe-specific events;
switching to a different speech protocol would need an adapter. A new translation
model would need parameter-support checks and quality evaluation as well as a
model-ID change. Broad model access creates options; it does not replace those
engineering checks.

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

[DEVELOPMENT.md](../DEVELOPMENT.md) retains the detailed implementation history.

## Quality, latency and cost

Three separate checks matter: whether the speech transcript matches the audio,
whether the English preserves that transcript, and whether the result arrives
soon enough to read. Valid JSON only establishes the response format.

The manual comparison tool uses frozen before/after prompts and fixed input.
It previews without reading a key or sending a request:

```sh
python3 Tools/compare_translation.py
python3 Tools/compare_translation.py --case data-residency --provider Fireworks
```

Add `--send` to confirm up to two sequential paid requests. These CLI tools use
their own local `Tools/.env` (`python3 Tools/configure_openrouter.py`), independently of the
native app's Keychain entry. Provider pinning applies to this comparison, not to
normal app traffic. See [utility setup](../Tools/README.md).

The comparison reports text, model/provider, request ID, finish reason, elapsed
time and reported cost. The targeted term example showed the revised prompt
preserving the source term; both prompts preserved the key distinction in the
data-residency example. These were manual development checks, not a representative
benchmark or proof of general improvement. There is no automated quality score.
See [review cases](../TRANSLATION_QUALITY.md) and [frozen inputs](../fixtures/prompt_comparison/README.md).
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
