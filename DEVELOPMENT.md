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
The user also verified selected-application audio arriving on the real meter.
The next version adds an explicit 60-second Mandarin transcription test using
OpenRouter's realtime alpha and Scribe v2 Realtime. The meter alone stays local;
transcription requires a separate button and data/cost notice. There is no
microphone input, screen image output or recording to disk. The separate text
tab remains an authored simulation, unrelated to the real audio.

Source is built on the development machine without starting capture there.
Live API behavior must be checked on the personal test Mac. Code compiles and
offline checks pass, but no real transcription test has run on the development
Mac. English translation and end-to-end latency measurements are not implemented.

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

1. Test live Mandarin transcription on the personal mini using public browser
   playback. Catalog access and local meter input are user-verified; WebSocket
   admission, sample compatibility and recognition are not yet verified.
2. Observe partial text changes during continuous speech, then pause/resume and
   Stop. Confirm Disconnect AI and the test cap close the network connection.
   Capture covers the selected app, potentially all its tabs.
3. Add rolling English translation only after examining recognition failures.
4. Measure phrase-to-caption delay, revisions,
   negations, technical vocabulary and continuity without speaker pauses.
5. Add a small repeatable quality evaluation with bilingual review.

Use model services and device permissions appropriate to the environment.
Real customer/internal meetings require their own authorization and data handling.
Outgoing messages or speech must remain user-reviewed. Don't infer approved
access or service capabilities from the existence of an API key.
