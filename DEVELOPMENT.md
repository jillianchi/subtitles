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

The SwiftUI app only replays authored text using a timer. It demonstrates a
native panel and cancellable incremental updates. It does not capture audio or
screens, transcribe, translate, connect to a model, or measure real latency.
The app compiled on the development machine; user testing is still pending.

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

The test Mac needs Xcode or compatible Apple developer tools and SDKs. Its setup
has not been verified. Report errors and expected/actual behavior to the coding
session without sharing secrets or private meeting content.

## Next technical steps

1. Verify build and launch on the test Mac.
2. Implement explicit selection and capture of browser audio, beginning with
   public, nonconfidential playback and no automatic recording to disk.
3. Verify a service supports progressively arriving audio; streaming generated
   text is not evidence of streaming audio input support.
4. Display rolling translation and measure phrase-to-caption delay, revisions,
   negations, technical vocabulary and continuity without speaker pauses.
5. Add a small repeatable quality evaluation with bilingual review.

Use model services and device permissions appropriate to the environment.
Real customer/internal meetings require their own authorization and data handling.
Outgoing messages or speech must remain user-reviewed. Don't infer approved
access or service capabilities from the existence of an API key.
