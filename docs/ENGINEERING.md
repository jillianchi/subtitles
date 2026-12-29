[← Subtitles](../README.md)

# Engineering decisions and evaluation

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
