# Native Mac interface — lesson 1

This is a **text playback simulation**, not a working translation service. It
uses three authored Mandarin/English caption pairs, delivered on a timer. It
does not access your .env, network, microphone, screen, Zoom, or meeting data.

## Build and open

The development Mac has Xcode installed; its editor does not have to be open.
The test Mac needs compatible Apple developer tools too. From this directory:

```sh
bash build.sh
open ".build/Conversation Companion.app"
```

The first compilation may take a while to create its local module cache. No
dependencies are downloaded. The app stays inside this project; it is not
installed into Applications. If device management blocks launch, retain the
error for diagnosis; do not disable controls or strip quarantine attributes.

## What to try

1. Click **Play sample**. The English and Mandarin text update before the whole
   sample is available. The early text is labelled provisional.
2. Click **Stop sample** partway through. It must remain incomplete instead of
   being silently marked settled. Click Play again to restart.
3. Click **Reset** to return to the starting state.
4. Optionally enable **Keep on top** and switch to another app. This changes
   window placement only; it grants no access to that other app.

All translations are prewritten and their accuracy is not being evaluated here.
The 1.2-second timer is artificial: it establishes no real-world latency claim.
“Settled sample” means the authored sample ended, not verified translation.

## Read the code

`Sources/TranslationDemo.swift` has three parts:

* `CaptionFrame`: the data that arrives at each simulated update.
* `CaptionPlayback`: state and cancellable asynchronous playback. It updates
  UI state on the main actor (the execution context for interface changes).
* `ContentView`: SwiftUI describes what to display for the current state.

`build.sh` invokes the Swift compiler supplied by Xcode and creates a `.app`
bundle. `Info.plist` supplies its application metadata. SwiftUI and AppKit ship
with Apple's platform; there are no additional packages.

The lesson is how an application displays incremental results without freezing
the interface. An actual service could later supply caption events, but capture,
streaming speech recognition, translation, uncertainty, cancellation and latency
measurement still need implementation and separate testing.

## Current boundary

Model integration must use a service and credentials appropriate to the runtime
environment. Verify speech capabilities and capture/privacy requirements before
real meeting use. This sample requires none of those permissions. Outgoing
responses will remain reviewable drafts, not automatically sent messages or
speech. See `DEVELOPMENT.md` for goals and the two-Mac workflow.
