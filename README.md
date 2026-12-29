# Conversation Companion — live transcription lesson

The app now has a **real audio test** and a separate **text simulation** tab.
The real tab offers a local audio meter and a separate, explicit **60-second
Mandarin transcription test** using OpenRouter and ElevenLabs Scribe v2 Realtime.
English translation is not connected. The text simulation still uses authored
captions on a timer, unrelated to captured audio. Live transcription code has
compiled and passed offline checks; live API behavior needs testing on the
personal Mac mini. The earlier audio meter was verified there by the user.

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
2. In **Real audio test**, click **Load / refresh apps**. If capture permission
   is missing, click the separate **Grant capture access…** button. The app
   requests it at most once per launch; Load apps does not repeatedly request
   it when the permission check fails. The setting is under **System Settings →
   Privacy & Security → Screen & System Audio Recording** (wording varies by
   macOS). Quit/reopen if requested, then load apps again.
3. Select the browser, then click **Start audio meter**. The buffer count should
   increase and the level should vary while sound plays.
4. Pause the video. The level should drop; resume it and the level should rise.
   Buffers can continue during silence, so a count alone does not prove speech
   was captured. This test works with any spoken language or music.
5. Click **Stop capture**. The count should stop increasing. Closing the last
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

Version 0.3.1 is shown at the bottom of the real-audio tab. If there is still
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

The first candidate is `elevenlabs/scribe-v2-realtime`, a dedicated transcription
model present in the user's 28-model realtime catalog. It is a test baseline,
not a claim that it is best. Scribe v3 Live is a newer available option; model
comparison comes after a working baseline. This integration uses Scribe's native
WebSocket events through OpenRouter, not chat-completion events.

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
the key only when you explicitly start transcription. Opening the app does not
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
- `Sources/RealtimeTranscription.swift`: authenticated WebSocket, bounded upload
  queue, incoming text, connection timeout, cancellation and test duration cap.
- `Sources/TranslationDemo.swift`: the original authored text simulation and the
  app's two-tab window. Its 1.2-second pacing is artificial, not translation latency.
- `build.sh`: compiles Swift and bundles the app using Apple's installed tools.

The next milestone is to test live Mandarin transcription on the personal mini,
then add English translation. Neither accuracy nor real-world delay has been
measured by the offline tests. See `DEVELOPMENT.md` for the goal and two-Mac
workflow. Real meeting use requires appropriate authorization and data handling;
outgoing replies remain a future, user-reviewed feature.
