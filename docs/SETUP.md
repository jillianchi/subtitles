[← Subtitles](../README.md)

# Setup and development

Run the commands below from the repository root.

## Run locally

Requirements: macOS 14+, compatible Xcode Command Line Tools, an OpenRouter key
with access to the configured models, and macOS capture permission. The build
uses the host CPU architecture; it does not produce a universal binary.

```sh
git clone https://github.com/jillianchi/subtitles.git
cd subtitles
bash build.sh --install
open "$HOME/Applications/Subtitles.app"
```

Python and `.env` are not needed for the native app.

In the gear menu, choose **API key…** and save your key to login Keychain. Select
the application playing audio, grant capture access if requested, then click
**Start** and **Show subtitles**. The source list refreshes automatically on launch
and when opening the picker. It shows a shortlist of running browsers, meeting apps and media players, rather than detecting audio activity.

Drag the subtitle text area to move the floating bar; resize its edges to adjust its size and text.
History opens the main window. Its **…** menu contains Fit to screen width and
Hide subtitles; the × button also hides the bar without ending the session.
The main window supports Light, Dark and System appearance.

For known-language clips, choose **gear → Source language → Chinese** (or another
listed language) before Start. Auto is the default; the selection is remembered
and locked during capture. A hint can help recognition, but cannot guarantee it.
If English stops after a non-English response check, the main window shows the
reason. Use Stop to end speech as well; no paid retry starts automatically.

| Control | Effect |
| --- | --- |
| Start | Connects speech recognition and begins capture; translation follows automatically when enabled. |
| Stop, main window | Disconnects AI and stops local audio capture. |
| Stop, floating bar | Same action as main-window Stop: disconnects AI and stops local audio capture. |
| Hide subtitles | Hides the bar; capture and billing continue. |
| Quit / close main window | Ends the app and its connections. |

History remains visible after either Stop action. It is kept only in memory:
starting a new speech session clears it, as does quitting. No per-session history
folder or saved meeting archive is created.

Quit before updating:

```sh
git pull --ff-only
bash build.sh --install
open "$HOME/Applications/Subtitles.app"
```

## Packaging and signing

`build.sh` compiles the app and vector-drawn icon, assembles/signs in a temporary
directory, then copies to `~/Applications/Subtitles.app` with `--install`. It
removes only FinderInfo/ResourceFork metadata from generated bundles, preserves
quarantine, and verifies the signature. No key is bundled.

The app list refreshes on launch and when its picker opens, not on every window
activation. Explicit capture permission is requested at most once per launch.
macOS may still show access reminders.

Default signing is ad-hoc, so rebuilds can trigger capture or Keychain prompts.
To use an existing signing identity:

```sh
SUBTITLES_SIGNING_IDENTITY="YOUR_SIGNING_IDENTITY" bash build.sh --install
```

The build remembers a successfully supplied identity under ignored `.build` and
fails if it cannot sign with it. Consistent signing can preserve authorization;
macOS still controls permission prompts. A notarized installer, update mechanism,
managed authentication and broader device/long-session testing remain distribution work.

## Offline checks

Offline checks require no key, capture, model inference or real Keychain access:

```sh
bash test_speech_core.sh
```

They cover synthetic transcript events, batch IDs and response validation,
request pacing, bounded state, failure responses, caption layout,
and mocked credentials. Optional Python utilities have their own
[setup and offline checks](../Tools/README.md). Compilation
and signature checks do not replace live review of macOS permissions, readability,
recognition quality or meeting-length operation.
