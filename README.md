# Conversation Companion

Version **0.10.0** separates **floating English captions** from the main window’s
sentence-separated history and settings. The movable, fixed-size subtitle window
stays above ordinary windows and shows the latest excerpt plus previous context.
There are no speaker labels in floating captions. Speaker detection stays off by
default; the v3 experiment is under Inspector → Audio settings & diagnostics.


The refreshed workspace puts session controls and conversation history first.
**Inspector** opens audio settings, timing, model usage and manual translation
without filling the conversation screen. **Try a preview** runs fictional captions
locally, without credentials or API calls. Native light/dark surfaces and a
restrained teal accent keep the main window and floating captions consistent.

This is a polished prototype, with the existing 60-second session and explicit
upload confirmation. It is not a production deployment or an accuracy claim.
To try the layout on the personal Mac mini, quit the app, then run:

```sh
git pull --ff-only
bash build.sh
open ".build/Conversation Companion.app"
```

Start with **Try a preview → Play preview**, then check the main window at a
smaller size and the floating captions beside a video. The live speech pipeline,
models, prompts and API limits are unchanged. No new dependencies are required.

Captions use the existing live translation results, with no extra model calls.
English is displayed as soon as a translation result arrives, including revised
wording. V0.9.1 removes v0.9’s three-second reading interval and its display timer.
The window and text position stay fixed, without scrolling or animated changes.
Speech recognition, translation batching and network/model response time can
still cause delay; this change does not establish real-time speaker alignment.
English may be revised, including negations. The full available English and
Mandarin remain in history. Long captions show an excerpt; **Full text** opens a
frozen copy for reading.

**Hold** freezes only the floating display. Audio/model work and charges
continue. **Resume** shows the newest pending result, without replaying a
backlog. **Stop AI** disconnects model work; the local audio meter may continue
until Stop capture. Closing the subtitle window only hides it. Closing the main
window or quitting ends the app and capture; minimizing it leaves AI running.

The user verified capture, Mandarin, live English and improved history on the
personal Mac mini. The new window has passed native build and offline checks;
its placement, readability and full-screen behavior still need mini testing.
Speaker accuracy, language quality and end-to-end delay are not established.

## Compare the two prompts with fixed Mandarin

`compare_translation.py` is a manual two-request comparison, independent of audio
capture and the native UI. It uses a short screenshot excerpt about 人工. Frozen
request payloads in `fixtures/prompt_comparison/` were exported offline from the
actual v0.9.5 and v0.9.6 Swift request builders. The script validates that only the
system prompt differs. The excerpt is a development case, not an accuracy suite.

On the personal test Mac, after `git pull --ff-only`, preview without any key
read, network access or charges:

```sh
python3 compare_translation.py
```

To inspect the entire credential-free requests, add `--show-requests`. To run:

```sh
python3 compare_translation.py --send
```

It asks before reading your existing local `.env` and sending up to **two paid
text requests**, sequentially, with no retry. Each has a 1000-token output ceiling,
not a dollar cap. A failed first request prevents the second. No audio, screen
or history is sent. Output is printed, not saved: model, provider, request ID,
finish reason, elapsed time, reported cost and validated English. A completed
response can still be wrong. Share the comparison output, never your `.env`.

Both calls otherwise use the same model, Mandarin, single-item batch schema,
reasoning-off setting and temperature zero. `--provider NAME` optionally pins
both calls to the exact OpenRouter provider name/tag you supply with fallback
disabled. Without it, routing is automatic. Different/missing reported providers
or a different reported model prevent attributing the difference solely to the
prompt. Even matching providers and settings don't guarantee identical inference.
Order is before then after, so warmup/cache/load variation can affect timing;
one pair is not a speed benchmark or evidence of general translation quality.

Review whether 人工 remains the identifiable term being explained and whether its
English gloss is understandable without invented details. Either or both prompts
may fail. This isolates a translation behaviour; it doesn't evaluate recognition,
live caption stability, prior-conversation context or end-to-end delay.

### Direct text test for the logs recognition error

If the app recognizes 日志 (logs) as 日至, replaying audio still exercises speech
recognition. To check the translator with the correct noun, use this ready-made
case in Terminal on the personal mini; no app/capture/build is involved:

```sh
python3 compare_translation.py --case data-residency --provider Fireworks
python3 compare_translation.py --case data-residency --provider Fireworks --send
```

First command is an offline preview. Second asks before up to two paid calls,
using the same correct typed Mandarin with old/new prompts. Fireworks is the
provider verified in the user's previous test; availability can change, and a
rejection stops the comparison without fallback or retry. Review whether English
explicitly says **logs** still go to the US, distinct from customer data, and
retains the residency-confirmation requirement. Share BEFORE/AFTER terminal
output. A correct result narrows this example toward the recognition path; it
doesn't establish general translation accuracy. A wrong result means the text
translation also needs work. This isn't a raw-vs-corrected ASR-input comparison.
The default term-reference case and its two-request behaviour remain available.

## General translation instructions — v0.9.6

The translation prompt now asks for idiomatic English, preserving relationships,
conditions, uncertainty, negations and technical distinctions. When a speaker
explains a word/name/acronym itself, keep the source term and its English meaning
as needed to preserve the explanation. Ordinary dialogue remains English without
an added glossary. No meeting topic is preset.

This change uses context within the supplied passage. It does **not** add rolling
conversation memory or preceding-history retrieval. Batched pieces can be out
of chronological order (newest plus older history), so the prompt explicitly
avoids assuming adjacent pieces share a speaker/topic/referent. Source is still
untrusted data; unclear recognition and unfinished sentences must not be filled
in with invented content. Model, reasoning setting, schema, scheduling, limits,
capture and UI stay the same. Longer instructions add input tokens and may affect
response time; there is no quality or speed guarantee.

Compare the same public passage and the earlier two-person clip, using v2 and
automatic English. Inspect the Mandarin alongside final English; LIVE rows can
still change. Check whether explained terms remain connected to their examples,
ordinary conversation stays natural, and numbers/negations/conditions survive.
See `TRANSLATION_QUALITY.md` for a small manual review set. Offline protocol tests
do not grade live translation quality. No inference is run on the development Mac.

## Session countdown and explicit restart — v0.9.5

The test lasts 60 seconds of connection time, **including silence**. A pause does
not pause that timer. Within an active, healthy connection, new speech should
resume recognition/translation without another action. If it doesn't, inspect
the status before deciding the timer or a model caused it.

Main and floating windows now show remaining test time. Click the floating
session label for speech, automatic-English and latest translation status.
When speech remains connected but automatic English has been disabled, the
floating label says ENGLISH OFF. Connection errors/translation failures remain
visible through status; there is no automatic reconnection or paid retry.

After the test ends, the local meter may still run. **Start another test…** is
now available directly in the main window. It shows the same upload/billing
notice, then stops the old local capture and starts a new test once. If stopping
fails, it doesn't start another stream. Each test resets in-memory history and
timing counters, and may incur charges. Preview disables live controls as before.
The time/request budgets, model choices and caption layout are unchanged.

These controls make stopping/restarting explicit. They don't establish that the
user's latest interruption was the timer, or fix caption stability/latency.

## Readable phrase pair and full test budget — v0.9.4

Both previous and current phrases now use the same 20pt type in fixed-height
slots. A finished sentence no longer shrinks when the next fragment arrives.
Text can still be partial or revised; a period does not prove the speaker has
finished or the transcription is correct. There is no added reading delay,
scrolling, animation or sentence-finalization wait. Long phrases are excerpts
(up to three visible lines per slot); Full text and history retain available text.

At one-second scheduling, the old 30-attempt budget could end automatic English
about halfway through a speech test. V0.9.4 raises it to **60 attempts**, retaining
one request in flight and the **60-second speech limit**. The start notice
explicitly shows the higher budget and possible increased text charges. This is
not a dollar cap, and cancelled/failed requests may still be charged. Counters,
limit messages and copied timing summaries derive their limit from the policy.
No models, speech options, batching or credential settings change.

On the mini, compare the same public clip: check both phrase slots are readable,
and continue past 30 seconds. Stop capture when done (or let the 60s test end).
Offline checks establish scheduling/limits, not live readability or latency.

## Faster English scheduling — v0.9.3

Automatic translation can now start once per second instead of once every two
seconds. It still waits for any in-flight request, requires changed pending
input and sends up to three source pieces. V0.9.4 raises the budget to 60 attempts.
No overlapping requests, automatic retries or speech/text model changes.
The shorter interval can increase text charges within the same test duration.
In v0.9.3 its old 30-attempt limit could end English halfway; v0.9.4 aligns
the budget with the full 60s test. Reaching the budget still stops English. The start notice and copied timing summary show the new pacing.

Compare the same public clip for 20 seconds with v2, Automatic English ON and
captions unheld. Check whether English follows current speech more closely,
then Stop capture and copy timing summary. The change reduces a scheduling wait;
it doesn't speed up speech recognition or establish word-to-caption latency.

## Diagnose Mandarin delay — v0.9.2

Open **Live history & settings → Timing check · Mandarin delay**. It includes
visible latest Mandarin and a **Copy timing summary** button. No extra requests
are made, and copying includes only timing numbers/model IDs, without transcript,
audio or credentials. Session statistics reset when starting a new speech test;
peaks, partial freshness and the last finished English request remain after Stop.

For one comparable run:

1. Keep experimental speaker labels OFF (v2) and Automatic English ON.
2. Play the public Mandarin clip, then start transcription, so initial silence
   doesn't dominate the first-partial timing. Let it play for 20–30 seconds.
3. Click **Stop capture**, then **Copy timing summary** and share those numbers.
   Also note roughly how late Mandarin looked against the spoken video.

**Ready → send start** measures from a complete PCM chunk becoming available on
the capture queue through the main-actor handoff, local queue and serialization.
It excludes the initial 100 ms chunk collection and earlier capture/OS buffering.
**Socket-send call** measures local async-send completion, which is not proof of
server receipt. **Queued audio** includes pending chunks plus the active send;
one 100 ms chunk is normal, and the peak alone isn't a sustained backlog measure.

**Changed partials**, **first partial**, **average/largest event gaps** and **time
since last partial at Stop** describe the cadence of incoming Mandarin drafts.
They include silence and local event handling; they do not measure word-to-text
latency or isolate OpenRouter, provider processing and network delay. A long gap
could be silence. No partial events is a missing result, not zero latency.
**Last finished English request** retains the duration of the last finished
success/failure, not a cancelled in-flight request. It excludes the scheduling
wait before that request. Its duration includes transport/model work and local
response handling; it is not voice-to-English latency.

High local ready-to-send or send-call times suggest investigating app/transport
backlog. Low local times with visibly late Mandarin leave capture buffering,
network, router, speech service and event handling as possibilities. These
numbers guide the next experiment; they don't establish a model as the cause.

## First try: free local layout preview

Open **Local layout preview → Play local preview**. Fictional captions arrive
every four seconds, including a correction from “need” to “do not need”. The same
floating display policy and history row layout are used, with no audio, keys,
network calls or charges. Drag the caption window beside a video, try holding and
resuming, and open History. End preview before starting live audio. Starting the
preview is disabled while capture/AI is active. Preview stays explicitly marked
until ended; the last sample remains readable after playback finishes.

## Build and open

Requires macOS 14 or later and compatible Apple developer tools. Xcode's editor
does not have to be open. Close the previous version before updating:

```sh
git pull --ff-only
bash build.sh
open ".build/Conversation Companion.app"
```

No dependencies are downloaded. The app stays in this project's `.build`
directory. If device management blocks launch, retain the error for diagnosis;
do not disable controls or strip quarantine attributes.

The build script now ad-hoc signs the completed app bundle and verifies its
signature, binding Info.plist and resources to the app's bundle identifier. This
needs no signing certificate or Apple developer account. It is a local testing
signature: macOS can still require capture permission again after code changes.

## Test on your personal Mac with public audio

1. Open a public YouTube video in Safari, Chrome or another browser. Keep the
   browser open, the video playing and its player/tab unmuted.
2. In **Live history & settings**, click **Load / refresh apps**. If capture permission
   is missing, click the separate **Grant capture access…** button. The app
   requests it at most once per launch; Load apps does not repeatedly request
   it when the permission check fails. The setting is under **System Settings →
   Privacy & Security → Screen & System Audio Recording** (wording varies by
   macOS). Quit/reopen if requested, then load apps again.
3. Select the browser, then expand Audio settings & diagnostics and click **Start local audio meter**. The buffer count should
   increase and the level should vary while sound plays.
4. Pause the video. The level should drop; resume it and the level should rise.
   Buffers can continue during silence, so a count alone does not prove speech
   was captured. This test works with any spoken language or music.
5. Click **Stop capture**. The count should stop increasing. Closing the main
   app window or quitting also ends capture.

Capture is scoped to an **application**, potentially all its tabs/windows. It
does not isolate one YouTube tab. Use a browser with only public test playback.
No microphone input, screen image output, audio recording to disk, network calls,
credentials or model API charges are involved. Apple uses a display-based
capture API and permission even though this app registers only audio output.
Raw samples are used briefly in memory to calculate their level and discarded.

## Understand the result

The meter shows dBFS: a digital audio level where 0 is full scale. This display
has a -60 dB floor. A moving meter proves an audio signal reaches our app; it
does not prove that words can be recognized or translated accurately.

- **Cannot list apps / permission error:** check the permission above and reopen
  the app if needed. A new ad-hoc-signed build may require permission again.
- **Browser missing:** make sure the browser is running on this same Mac, not
  the other computer, then refresh the list. The list includes named apps macOS
  exposes for capture, without requiring a currently visible window.
- **Zero buffers:** check the selected app, permissions and playback. Try a
  different public video or browser and report which one you used.
- **Buffers increase but meter stays at the floor:** check mute settings and
  playback. Silence and protected content can produce no useful signal.
- **Unsupported sample format:** report the message; the meter currently expects
  the 32-bit floating-point PCM supplied by ScreenCaptureKit.

### Repeated permission prompts after rebuilding

Quit Conversation Companion with Cmd-Q before building. A Settings entry with
the same app name can refer to a previous build; the name alone does not prove
the currently running executable is approved. The earlier build script left a
linker-only signature with Info.plist unbound, which is now corrected. This is
a possible contributor, not a confirmed diagnosis of every repeated prompt.

On the personal test Mac, remove the old Conversation Companion entry from
Screen & System Audio Recording using the minus control if available (or toggle
its grant off/on), then grant the rebuilt app through **Grant capture access…**.
Quit/reopen once if macOS requests it. Reopen the same build for the retry;
rebuilding again can invalidate another grant. Keep browser windows open on this
Mac and load apps again. Do not reset permissions for unrelated apps.

The current version (0.9.6) is shown at the top of Live history & settings. If there is still
a prompt or empty list, report the exact pop-up/buttons and the status message
including any error code. Do not assume it is an API or key problem: app listing
happens before a transcription connection is opened.

## Test live Mandarin transcription

First set up `.env` and check realtime catalog access as described below. Then:

1. Quit the old app with Cmd-Q, pull/build/open the new version. Use public
   Mandarin speech, ideally with reference subtitles for comparison.
2. Load apps and select the browser. If the meter is already running, click
   **Stop capture** before starting the separate transcription mode.
3. Click **Start transcription…**, read the data/cost notice, then click
   **Send audio & start**. This opens a billable connection and uploads live
   selected-app audio to OpenRouter and ElevenLabs. There are no API calls just
   from opening the app, loading apps or starting the local meter.
4. Let the video play continuously for 10–15 seconds. Watch **Audio chunks sent**
   and **Partial changes**. The grey provisional text should revise during
   speech, without requiring you to pause. The provider documents an initial
   processing threshold of about two seconds of audio; actual delay is unmeasured.
5. Pause and resume. Scribe's voice activity detection can commit segments at
   pauses; partial text is displayed before a commit. A committed segment is
   finalized by the provider, not proof of accurate recognition.
6. **Disconnect AI** closes the API connection while leaving the local meter
   active. **Stop capture** closes both. The API connection also automatically
   closes 60 seconds after session start. Closing the last window/quitting ends
   the process. Switching to the simulation tab does not stop capture or billing.

Remaining partial text stays labelled provisional when you stop; cancellation
does not silently finalize it. A new transcription clears the previous display.
The app keeps a bounded amount of transcript text in memory and writes no
recording or transcript to disk. Provider-side retention is governed by your
OpenRouter/ElevenLabs settings, not by this local no-recording behavior.

### Model, protocol and cost

The optional speaker test uses `elevenlabs/scribe-v3-live`, present in the user's earlier
realtime catalog. Upstream documents `diarize=true` for v3 only; partial words can
have unknown/revisable speaker IDs. A later `diarized_transcript` adds final word
labels to a commit, correlated by `segment_index`. `speakers_merged` corrects
earlier speaker IDs. The app handles these updates without duplicating commits
or clearing a newer partial.

**Compatibility is experimental:** OpenRouter documents native Scribe query
parameters and event relay, but its public v3 endpoint metadata currently says
`supports_diarization: false`. Upstream support alone doesn't prove OpenRouter
will admit the option. The test must establish that. A rejection stops the
session; there is no automatic retry or fallback. Stop capture, uncheck
**Speaker labels**, then explicitly start the v2 baseline if needed.

ScreenCaptureKit supplies 16 kHz mono Float32 samples in this mode. The app
converts them to signed 16-bit little-endian PCM and sends 100ms chunks. It
receives `partial_transcript` revisions and `committed_transcript` segments,
using `language_code=zh`, `audio_format=pcm_16000` and `commit_strategy=vad`.
Chunk duration is not an end-to-end latency claim.

OpenRouter documents Scribe billing by **session-hour, including silence**.
Public endpoint metadata reported $0.22/session-hour on 2026-12-29 (about
$0.0037/minute); rates can change and actual cost should be checked in Activity.
OpenRouter can also place a balance hold at connection time; a hold is separate
from the usage charge. This version does not display a measured cost.

The upload queue is bounded to about one second; falling behind closes the
connection instead of growing delay. Connection attempts time out after 15s.
There are no automatic reconnects or retries that could unexpectedly restart
billing or replay audio. Network and provider failures remain visible; the local
meter may continue, so an active meter alone does not prove AI is connected.

References checked for this lesson:

- [OpenRouter realtime alpha: Scribe, access and billing](https://openrouter.ai/docs/guides/overview/multimodal/realtime#elevenlabs-scribe)
- [Scribe realtime event protocol](https://elevenlabs.io/docs/api-reference/speech-to-text/v-1-speech-to-text-realtime)
- [Partial transcripts and commit strategies](https://elevenlabs.io/docs/eleven-api/guides/how-to/speech-to-text/realtime/transcripts-and-commit-strategies)
- [Language options](https://elevenlabs.io/docs/eleven-api/guides/how-to/speech-to-text/realtime/language-options)

### If transcription fails

- **Cannot read .env:** keep the app under this repository's `.build` folder.
  It finds `.env` in the project above that folder; it is not bundled with the
  app. Run the setup command on the same personal Mac if needed.
- **HTTP 402/403:** catalog access does not guarantee session admission. Check
  balance/holds, alpha access, region and applicable account policies in OpenRouter.
- **Chunks sent but no words:** verify Mandarin speech is audible and the meter
  moves. Try a 10–15s segment and report the status/counters, without sharing keys.
- **Input/settings error or disconnected:** retain the status and check OpenRouter
  Activity. Do not assume silence or a moving meter means recognition succeeded.
- **Revisions only after a pause:** record that failure. The application's goal
  requires useful partial updates during continuous speech; do not treat a final
  transcript as proof of that capability.

## Automatic English during speech

Keep **Automatic English** checked, open floating captions, select the
browser and click **Start transcription…**. The start notice covers both audio
upload and repeated text-model requests. Test a public Mandarin conversation
with two distinct voices for 20–30 seconds.

## Timestamped conversation history

Each row shows a timestamp, sentence-separated English and expandable Mandarin
source. Default v2 rows have no speaker label. If the optional v3 experiment
provides a label, the row shows **Voice [ID] · experimental**. Labels are voice
estimates, not participant names. There is no name inference or connection to Zoom's participant list.
Overlapping/similar voices can be mislabelled; provisional labels and even
previous IDs can change. Provider commits alone are not speaker changes, and a
single commit may contain several voices. Missing word metadata stays Unknown.
If word metadata doesn't reconstruct the complete source, preserve the full
source as Unknown rather than making an attribution.

Audio word timestamps are relative to the session; **~** means approximate
receipt time when audio timing isn't available. Long rows are split into at
most 220-character source pieces without silently dropping their beginning. Earlier
entries are retained in memory for the test (bounded to 128 source segments /
20,000 source characters and 256 displayed rows), not saved to disk. Starting
a new speech test clears history. The current caption stays in a fixed area,
separate from provisional and committed history. History automatically follows new turns;
scrolling up holds a snapshot while live captions continue. **Jump to live**
loads the latest history and resumes following. Scrolling back to the bottom
also resumes following. There is no manual Follow latest checkbox.

V0.8 removes two causes of history appearing only after a pause: v0.7 hid
provisional rows until the provider committed them, and newest-only translation
could starve older history. History now includes **LIVE · MAY CHANGE** rows as
soon as transcript/English arrive, without waiting for a silence-based commit.
Draft words, English and speaker labels can all be revised.

Each automatic request contains up to **three distinct source pieces**: newest
pending speech first, then up to two oldest pending pieces. Repeated identical
text shares one translation. This gives older history capacity even during
continuous speech. Short source pieces (<=220 characters, preferring sentence
boundaries when available) bound the total batch source to <=660 characters,
within the existing 800-character request ceiling. It still permits one request
in flight, starts >=1s apart, at most 60 automatic attempts per 60s speech test (v0.9.4).
No additional history worker, retries or speech-model changes were added.

Automatic translation now requests strict JSON Schema: a translations map from
exact source IDs to English strings. The complete returned ID set and nonempty
string values are checked before any batch is displayed. Missing/extra IDs,
malformed output or an unfinished response stop automatic translation without
retry; reported usage is retained. IDs prevent positional row mixups, not
semantic translation errors. This requires a compatible structured-output
provider, filtered by `require_parameters`; live interoperability still needs
a test. Manual single-snapshot translation retains its plain-text protocol.

A batch may use more tokens and take longer than one short piece. The attempt
cap is unchanged, but that is not a cost cap or a guarantee of cheaper/faster
requests. Throughput can improve by translating several pieces per round trip;
network/model speed, recognition quality and sustained backlog remain unmeasured.
The pending-row count in diagnostics helps identify whether capacity is keeping
up. This does not guarantee complete history under every speaking rate.

The separate floating caption window keeps the last successful newest-row English
visible across live-to-commit changes. Older backfill responses do not replace
it. It has no speaker labels and can lag or be revised. V0.9.1 displays returned
English immediately without an artificial reading interval; upstream speech and
translation delay remain.

Up to 64 successful translations are cached by exact source text in memory for
this test. Exact-source reuse survives live-to-commit IDs and corrected speaker
boundaries without another model request. Changed words, negations or even
punctuation do not match; no prefix/approximate matching is used. Labels still
come from the audio service. Cached text is not a durable transcript and clears
on a new test. The model translates each supplied piece separately; there is no additional
context retrieval or long-term meeting memory.

Previous live English stays visible with its original source and attribution
while an update is pending. A late result transfers to a different row only
when the source text matches exactly, never by assuming it is the next speaker.
Translations still return as whole responses, not word-by-word streaming. On
disconnect, untranslated rows stay marked as unavailable rather than silently
completing more paid requests.

### Readable captions without inventing speakers

History shows every sentence of each available translation with visible breaks.
The floating window shows the last short section, with equally sized previous
context above it and no scrolling. Long text may be truncated on the overlay;
Full text opens a frozen English copy, while history holds source disclosures.
A provider commit can still contain more than one sentence or person.

Formatting uses macOS's built-in NaturalLanguage sentence tokenizer locally,
with a 220-character display-section bound for unpunctuated speech. Decimal
numbers and the original source/English are preserved; it adds no model calls
and doesn't change the request schedule or speech model. Display sections have
no separate timestamps, speaker identities or inferred Mandarin/English word
alignment. The source disclosure covers the whole original translated chunk.

Sentence boundaries are not speaker turns. V2 supplies no voice labels, so
history has no speaker badge by default. Only the optional v3 test can supply estimated speaker
identities; its latency and compatibility remain to be established. Formatting
cannot recover that information from the screenshot's text alone.

### Hands-free live view

The main page no longer scrolls. The dedicated conversation-history pane gets
the remaining window space; captions live in their separate floating window. V0.8 shows both provisional and committed speech in the pane; changing words
updates the existing draft row. A commit is a provider segment, not necessarily
a sentence or speaker boundary. The speech models and limits are unchanged;
v0.8 changes translation scheduling/output to bounded batches.

While following, the history viewport stays at the bottom as completed turns
and their translations arrive. Draft rows update in place.
A deliberate upward wheel/trackpad scroll or scrollbar drag holds the current
history snapshot and shows **Jump to live**; incoming English still updates the
floating caption. This prevents late translations and speaker corrections from
moving the text being read. Jump to live, or scrolling to the bottom, refreshes
the snapshot and resumes hands-free following. A new speech test resets it.

**Audio settings & diagnostics** and **Translation diagnostics & manual tools**
are collapsed by default. Experimental speaker labels are inside audio settings;
automatic English, source selection, start/disconnect/stop and billing remain visible.
Reading history does not pause capture, transcription, translation or billing.
Only Disconnect AI / Stop capture / the existing test limit closes AI work.

This uses native AppKit scroll events for macOS 14 compatibility. Native build
and offline protocol tests don't verify actual trackpad/scrollbar handling.
Test continuously on the personal mini: hands off while several turns arrive;
then scroll back while audio keeps playing; confirm text holds while the live
caption updates; click Jump to live and confirm automatic following resumes.
Also open/close a Mandarin disclosure and resize the window. Model latency and
speaker attribution accuracy require separate evaluation.

### Compare speech delay separately

Since the user also observes delayed Mandarin, scheduling alone cannot explain
or fix the whole problem. V2 is now the default; speaker labels remain an
explicit v3 option. Test the same public clip twice: v2 first, then stop capture
and enable v3 speaker labels. Compare both Mandarin arrival and floating English, allowing for the local display interval.
The models/translation parameters, throttle, test duration and attempt cap are
otherwise unchanged.

**First text after first audio send** measures time until a nonempty transcript
event, including silence before playback and network/model delay. **Last text
event** shows event freshness, not the timestamp of the spoken words. These
help isolate stages but do not measure acoustic word-to-caption latency. The
existing text-request time measures only translation. Do not add these numbers
and claim a measured end-to-end caption delay.

Automatic mode is enabled by default but sends nothing until an explicit speech
test starts. The 60s speech cap, disconnect, Stop capture, speech connection
failure or unchecking Automatic English stops automatic calls and cancels an
automatic request in flight. Cancellation may still incur provider charges.
Turning off automatic English does not stop speech billing. Auto requests time
out after 8s; failures disable auto without retry. Off/on can explicitly retry
but cannot reset cooldown or the per-test attempt limit. A new speech test resets
counts. Manual translation remains available when automatic mode isn't running.

**Reported text cost** sums returned costs for automatic attempts in this test.
It excludes speech, manual requests and attempts with missing costs. The UI
counts unreported attempts (including cancellations), so this sum is not a full
bill. The attempt cap is not a dollar cap. Per-request details show the latest
response's provider/tokens/cost/time. Mandarin/audio counters are in a collapsed
section so English is the primary view.

Test continuous speech, then Disconnect AI and check that Automatic attempts
stops increasing. Use a reference to judge accuracy: a moving English display
does not prove a correct translation.

## Optional manual snapshot translation

This lesson connects the text output of speech recognition to a text model:

```text
Browser audio → Scribe → Mandarin transcript → manual snapshot → English
```

To isolate one manual request in version 0.9, expand **Translation diagnostics & manual tools**:

1. Start transcription and play 10–15 seconds of public Mandarin speech.
2. Click **Disconnect AI** to stop the time-based speech connection. Its text
   remains available. This is useful for isolating translation cost in the test.
3. Expand **Manual snapshot controls** and click **Translate current text**. The notice above the button explains the
   text upload and token charges. One click sends one request with up to the
   latest 800 Mandarin characters. No new audio is sent by the translation call.
4. Read the English alongside **Mandarin snapshot used for this translation**.
   If the source included interim words, the English is also labelled provisional.
   If older context was clipped, the app says so. Speech can keep changing while
   translating; the result always corresponds to the frozen snapshot shown.
5. Check reported cost and request time. Expand **Translation request details**
   to see model, provider, input/output/reasoning tokens, finish reason and ID.

You can also translate during speech; the button takes a snapshot without
waiting for a pause or provider commit, after turning automatic mode off.
Repeated manual clicks each make another billable
request. There is at most one translation request in flight, a 30s timeout and
no automatic retry. **Cancel translation** cancels locally; the provider may
already have processed it and charged. **Disconnect AI** and **Stop capture**
also cancel any in-flight translation. The 60s timer applies to the speech
connection; an already sent manual request has its own timeout. Automatic
requests in flight are cancelled when the speech connection ends.

### Translation model and failure cases

This reuses the user's earlier `nvidia/nemotron-3.5-lightning` as a baseline, with
`reasoning.enabled=false`, `max_tokens=1000` and automatic provider routing
requiring those controls. Public endpoint metadata was checked on 2026-12-29.
This is not a claim that it is the best Mandarin translation model or that a
request control is always honored; reported reasoning usage is shown when
available. No model quality evaluation has run for this translation prompt.

The prompt treats the transcript as data, asks for faithful English including
negations/numbers/names, and forbids inventing the end of unfinished speech. The
model gets no tools or credentials in its messages. These instructions do not
prove semantic correctness or immunity to misleading source content. A hearing
error can become a fluent but wrong translation. Compare against a reference
and test negations, numbers and technical vocabulary before relying on output.

Empty or unfinished (`length`, etc.) completions are not displayed as completed
translations. Reported usage remains visible even for those failures. Missing
cost is shown as unreported rather than zero. HTTP/network failures do not
expose raw bodies, headers or keys. A cancelled/failed request may still cost
money. Displayed time measures this text request, not speech-to-English delay.
Glossary/context memory, model comparison and end-to-end latency measurements
remain later lessons. Automatic translation now covers up to three bounded
source pieces per request; the model sees only that batch, without additional
context retrieval or long-term meeting memory.

## Prepare an OpenRouter key

On your personal test Mac, inside this repository:

```sh
python3 configure_openrouter.py
```

Paste your key at the hidden Terminal prompt and press Return. Nothing will
appear while you type or paste. This creates `live-translation/.env` with
owner-only permissions. The key is plaintext on disk; Git ignores `.env`, so it
is not copied from your other computer or uploaded. The script refuses to
overwrite existing configuration. `.env.example` is an empty template only.

Files starting with a dot are normally hidden in Finder. You do not need to
make the file visible or paste the key into source code or chat.

The setup command makes no network request or API charge. The native app reads
the key when you explicitly start transcription or translate text. Opening the app does not
connect to OpenRouter. Environment variables override `.env` when present.

## Check realtime access (no audio sent)

After saving the key on your personal test Mac:

```sh
python3 check_realtime.py
```

This reads the `.env` beside the script, regardless of the current Terminal
folder. An existing `OPENROUTER_API_KEY` environment variable takes precedence.
No additional Python packages are needed. It sends the key only to OpenRouter's
HTTPS catalog endpoint, not audio or transcripts, and does not open a WebSocket
session or perform model inference. It never prints the key or raw error bodies.

Success lists model IDs available to your key. It does not prove Mandarin
accuracy, continuous partial updates, session admission or low latency. HTTP 403
can mean missing alpha access, a region restriction or account/workspace policy;
ordinary chat access does not establish realtime access. Share the printed
status/model IDs for the next lesson, without sharing `.env`.

Offline checks use fictional keys and mocked catalog responses:

```sh
python3 -m unittest discover -s tests -v
bash test_speech_core.sh
```

## Read the code

- `Sources/AudioCapture.swift`: app selection, explicit start/stop, audio-only
  output, level calculation and the real test UI. It sends every audio sample
  in transcription mode, while updating the meter about ten times a second.
- `Sources/SpeechProtocol.swift`: local config parsing, PCM16 encoding, Scribe
  event shapes and transcript revisions. Offline checks use fictional keys and
  synthetic samples; no real `.env` or network access is needed.
- `Sources/FollowingHistoryView.swift` and `Sources/HistoryFollowPolicy.swift`:
  native user-scroll detection, held history snapshots and jump-to-live handling.
- `Sources/CaptionLayout.swift`: local sentence sections and bounded latest
  preview, with no speaker inference or additional model requests.
- `Sources/ConversationHistory.swift`: speaker turns, source/result alignment,
  timestamps, revision handling and bounded in-memory history.
- `Sources/SpeechTiming.swift` and `Sources/SpeechTimingView.swift`: numeric,
  in-memory upload/partial-event timing and a transcript-free copy summary.
- `Sources/RealtimeTranscription.swift`: authenticated WebSocket, bounded upload
  queue, incoming text, connection timeout, cancellation and test duration cap.
- `Sources/TranslationProtocol.swift`: bounded source snapshots, translation
  prompt/request, response parsing and completion checks.
- `Sources/TextTranslation.swift` and `Sources/TranslationTestView.swift`: one
  cancellable request at a time, source/result pairing and reported usage.
- `Sources/RollingTranslationPolicy.swift` and `Sources/RollingTranslation.swift`:
  pending-row selection, throttling, attempt cap, cost counters and lifecycle.
  Deterministic checks use synthetic continuous updates, with no inference.
- `Sources/TranslationDemo.swift`: shared pipeline ownership, history/settings tab
  and local preview tab, with no duplicate model session.
- `Sources/FloatingCaptions.swift`: dedicated NSPanel, history navigation,
  hold/stop controls and authored four-second preview (not measured latency).
- `Sources/SubtitlePresentation.swift`: immediate display updates,
  bounded pending replacement and correction/hold policy.
- `build.sh`: compiles Swift and bundles the app using Apple's installed tools.

The next milestone is to judge v0.9's floating layout using the local preview,
then public continuous speech on the personal mini. Readability, live latency,
speaker accuracy and translation quality need runtime evaluation; offline tests
do not establish these. See `DEVELOPMENT.md` for the goal and two-Mac workflow.
Real meeting use requires appropriate authorization and data handling; outgoing
replies remain a future, user-reviewed feature.
