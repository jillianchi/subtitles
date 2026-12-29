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

The user built and opened the text simulation on the personal test Mac.
The user verified selected-application audio and live Mandarin transcription,
with a slight unmeasured lag. It uses OpenRouter's realtime alpha and Scribe v2
Realtime, with a 60-second speech test cap. The user reported the manual English
button in version 0.4 did not flow; version 0.5 connects it to incoming speech
using the earlier Nemotron model as a baseline. It keeps the latest pending
snapshot, starts at most one request every two seconds, permits one in flight
and caps auto attempts at 30 per speech test. Reported cost and missing-cost
counts are shown. Previous English stays visible with its source while updating;
Mandarin details are collapsed so English is primary. The meter alone stays local;
transcription and translation have explicit actions/data/cost notices. There is no
microphone input, screen image output or recording to disk. The separate text
tab remains an authored simulation, unrelated to the real audio.

Source is built on the development machine without starting capture there.
New API behavior must be checked on the personal test Mac. Code compiles and
offline checks pass, but no real transcription/translation call has run on the
development Mac. Live English quality and end-to-end latency are unmeasured.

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

1. Test automatic English on the personal mini with continuous public Mandarin
   speech. Check updates without pauses/clicks, source/result lag, cost counters
   and that disconnect stops attempts.
2. Evaluate both recognition and translation failures using known references,
   especially negations, numbers, technical vocabulary and incomplete speech.
3. Improve rolling translation after examining the result: measure latency,
   evaluate revisions/negations and compare models against labelled references.
4. Measure phrase-to-caption delay, revisions,
   negations, technical vocabulary and continuity without speaker pauses.
5. Add a small repeatable quality evaluation with bilingual review.

Use model services and device permissions appropriate to the environment.
Real customer/internal meetings require their own authorization and data handling.
Outgoing messages or speech must remain user-reviewed. Don't infer approved
access or service capabilities from the existence of an API key.
