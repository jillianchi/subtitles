# Project goals and learning workflow

## Goal

Build a standalone macOS assistant for understanding Mandarin conversations in
English and preparing reviewable Mandarin replies. It should work with audio
from different applications and eventually use selected-screen context.

The immediate proof of concept is **YouTube playback in a browser -> live audio
capture -> rolling English captions**. A downloaded recording is not required.
Captions should update during continuous speech, with provisional updates
clearly distinguished from stabilized text.

## Current implementation

The user verified selected-application audio, live Mandarin transcription and
automatic English in v0.5 on the personal Mac mini. Version 0.6 added experimental
Scribe v3 Live speaker labels and timestamped, scrollable conversation history.
V2 remains an explicit baseline option. The speech test lasts 60 seconds; English
uses the existing Nemotron baseline, reasoning off, one request at a time, at
least two seconds between starts and at most 30 automatic attempts per test.

The user reports both Mandarin and English lag in v0.6. Version 0.6.1 restores
v2 as default, with v3 speaker detection explicitly optional for comparison.
Translation selects the newest pending row, then backfills history when newer
speech needs no request. Earlier rows can stay untranslated during ongoing
speech. A separate latest-caption panel retains the last successful newest-row
result while history changes; backfill doesn't replace it with old speech.
Exact-source RAM caching preserves completed English across live/commit IDs and
speaker boundary revisions. Different words/negations/punctuation aren't reused.
Delayed speaker events enrich commits; missing attribution stays Unknown.
History and the 64-entry translation cache clear for each new speech test; no
recording or transcript is saved to disk. History follows automatically, and holds a snapshot during deliberate scrollback.

V0.6.2 addresses the screenshot's one-paragraph display: latest English shows
only its last two short text sections, with expandable full English and source.
History keeps the full available translation with sentence breaks. Formatting
uses macOS NaturalLanguage locally, bounded to 220 chars per display section;
no request/scheduler/model changes. It doesn't create speaker turns or segment
word timings. V2 has no attribution, so Unknown remains correct.

Version 0.7 addresses the jumping/space-heavy UI. The main real-audio page is
fixed, with a 190px latest-English panel (up to five visible lines), a dedicated
completed-turn history scroll view taking the remaining space, and collapsed
settings/diagnostics. Provisional updates don't enter history. Upward user
scrolling holds a snapshot while the live panel continues; Jump to live or
scrolling back to the bottom refreshes history and resumes following. Only
AppKit user-scroll events may pause following; content growth doesn't. Opening
caption info holds the selected caption in a popover instead of expanding the
main layout. No model, scheduling, credential, capture or billing changes.

User tentatively reports speaker detection works but can't assess while UI
jumps; no exact label evidence or accuracy measurement supplied. Native compile
and offline protocol checks don't establish scroll-wheel/scrollbar behaviour;
personal mini must test continuous playback, held scrollback, jump-to-live,
Mandarin disclosure height and window resizing. No capture/session run here.

Speech diagnostics show first text after first audio send (including any initial
silence) and last transcript-event freshness. These are not acoustic latency
measurements. The same model/request controls and limits are retained for text.

Upstream v3 documents diarization; OpenRouter lists v3/native Scribe forwarding,
but its generic endpoint capability flag says supports_diarization=false. Treat
compatibility as unverified until a live mini test. No automatic model fallback
or retry hides a failure. Public v3 pricing metadata reports $0.22/session-hour;
actual charges and option support require checking on the test Mac.

Source is built on the development machine without capture, model calls or key
access. Offline tests use synthetic events. No live speaker detection has run
here. Accuracy and end-to-end delay remain unmeasured. The separate text tab is
an authored simulation unrelated to captured audio.

## Learn one step at a time

Explain the input, code, result, failure cases and customer relevance before
advancing. The learning goal is to build and evaluate AI applications and advise
customers on model APIs, routing, cost, latency and production tradeoffs.
Do not build a large prototype ahead of the learner's understanding.

## Working across two Macs

Use Git to transfer source changes. The test Mac builds locally; compiled
applications, secrets, recordings and transcripts are not transferred via Git.

On the test Mac, after cloning this repository:

```sh
bash build.sh
open ".build/Conversation Companion.app"
```

For subsequent changes, close the running app first, then:

```sh
git pull --ff-only
bash build.sh
open ".build/Conversation Companion.app"
```

`git pull --ff-only` stops if the histories diverge rather than unexpectedly
merging them. Initially, edit on the development Mac and test on the other Mac.
Git moves code; it does not remotely execute, install or observe the test app.

The test Mac needs Xcode or compatible Apple developer tools and SDKs. The user
has verified building and opening the text demo. Report errors and expected/actual behavior to the coding
session without sharing secrets or private meeting content.

## Next technical steps

1. On the personal mini, test v0.7 while public audio keeps playing. Confirm
   caption placement and history following, then scroll back, check held text
   while live captions continue, and Jump to live. Test resizing and disclosures.
2. Check unknown/revised labels, speech and text charges, and disconnect stopping
   requests. If v3 rejects the option, retain the safe status and test explicit v2.
3. Evaluate recognition, speaker attribution and English separately against
   bilingual references, especially overlap, negations, numbers and technical terms.
4. Measure voice-to-English delay and decide whether per-row context or another
   model/provider improves quality enough to justify added cost/latency.

Use model services and device permissions appropriate to the environment.
Real customer/internal meetings require their own authorization and data handling.
Outgoing messages or speech must remain user-reviewed. Don't infer approved
access or service capabilities from the existence of an API key.
