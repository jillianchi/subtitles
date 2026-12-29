# Conversation Companion — audio capture lesson

The app now has a **real audio test** and a separate **text simulation** tab.
The real test captures selected-application audio and displays its level. It
does not yet transcribe or translate. The text tab still uses authored captions
on a timer; those captions are unrelated to captured audio.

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

## Test on your personal Mac with public audio

1. Open a public YouTube video in Safari, Chrome or another browser. Keep the
   browser open, the video playing and its player/tab unmuted.
2. In **Real audio test**, click **Load / refresh apps**. macOS may ask for
   capture access. Grant it to Conversation Companion on this test Mac. The
   setting is under **System Settings → Privacy & Security → Screen & System
   Audio Recording** (wording varies by macOS). Quit and reopen if macOS requests
   it, then load apps again.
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
  the app if needed. Building a new unsigned version may require permission again.
- **Browser missing:** make sure the browser is running on this same Mac, not
  the other computer, then refresh the list. The list includes named apps macOS
  exposes for capture, without requiring a currently visible window.
- **Zero buffers:** check the selected app, permissions and playback. Try a
  different public video or browser and report which one you used.
- **Buffers increase but meter stays at the floor:** check mute settings and
  playback. Silence and protected content can produce no useful signal.
- **Unsupported sample format:** report the message; the meter currently expects
  the 32-bit floating-point PCM supplied by ScreenCaptureKit.

## Prepare an OpenRouter key for the next lesson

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

This prepares configuration only. It makes no network request or API charge;
the native app does not load the key yet and captions are not connected. The
next lesson checks realtime API access locally on this test Mac.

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
```

## Read the code

- `Sources/AudioCapture.swift`: app selection, explicit start/stop, audio-only
  stream output, RMS level calculation and the real test UI. The audio queue
  processes samples away from the UI. Only level/count updates reach the main
  actor, about ten times a second.
- `Sources/TranslationDemo.swift`: the original authored text simulation and the
  app's two-tab window. Its 1.2-second pacing is artificial, not translation latency.
- `build.sh`: compiles Swift and bundles the app using Apple's installed tools.

The next lesson connects arriving audio to speech recognition. We must verify
progressive audio-input support separately: streaming generated text does not
establish streaming audio-input support. See `DEVELOPMENT.md` for the goal and
two-Mac workflow. Real meeting use requires appropriate authorization and data
handling; outgoing replies remain a future, user-reviewed feature.
