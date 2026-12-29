# Subtitles

A small macOS app for following speech in English. Select the app
playing audio, start a session, and open a floating subtitle bar. Version 0.12.10.
Requires macOS 14 or later and compatible Apple developer tools.

## Build and open

On the personal test Mac, quit the previous app before updating:

```sh
git pull --ff-only
bash build.sh --install
open "$HOME/Applications/Subtitles.app"
```

This installs the app and its icon at a consistent location in your user
Applications folder. No administrator access or downloaded packages are needed.
The old Conversation Companion build is not deleted; quit it and use Subtitles
for subsequent tests. To compile without installing, use `bash build.sh`, then
`open ".build/Subtitles.app"`.

The app is assembled and signed in a fresh temporary directory outside Desktop
and Documents, then copied directly to Applications. This avoids reusing Finder
metadata from old builds. Temporary staging files are removed when the build ends.
Only FinderInfo/ResourceFork metadata is removed from generated app files;
quarantine and unrelated attributes are preserved. Cleanup errors are reported.
A signing failure stops before installation. If it recurs after updating, share
the full build error and `git log -1 --oneline`; repeating the same build alone
won't establish its cause.

## Set the API key once

Open the gear menu → **API key…**, paste your OpenRouter key locally, and Save.
The native app now uses your login **Keychain** instead of the project's `.env`.
If you already have `.env`, copy its key into this dialog once on your Mac;
there is no automatic import or folder access. Never share the key in chat.
Saving a key does not start a session or make a network request.

The native app no longer reads the project folder, so it should not need a
Documents/Downloads folder grant for its credentials. A Keychain access prompt
is different from folder access. If one appears, verify it names Subtitles.
An explicitly supplied `OPENROUTER_API_KEY` environment variable still takes
precedence for development; normal Finder launches use Keychain.

The Python catalog and comparison tools continue using their own local `.env`.
`python3 configure_openrouter.py` creates that file if needed. No key is copied
into the app bundle, installer, icon, or Git.

## Use

1. Play public audio in a browser on this Mac.
2. Open the app picker. Available apps load automatically at launch, when you
   return to Subtitles, and each time you open the picker. If necessary, grant
   audio capture access in System Settings and reopen when macOS requests it.
3. The picker shows common browsers, meeting/chat apps, and media players,
   with browsers first. Only running apps exposed by macOS are included. There
   is no full-list option. The shortlist does not detect which app is making sound.
4. Select the browser and click **Start** to begin immediately.
5. Click **Show subtitles**. The bar initially sits above the Dock across the screen
   containing the pointer. Drag the background to move it; drag its edges to
   resize it; the text scales with the available width and height.
   **… → Fit to screen width** restores the default width. Later openings restore
   its position and size.
6. **Stop** in the main window disconnects AI and stops local capture.

The bar keeps History and Stop AI visible. The **…** menu contains only
**Fit to screen width** and **Hide subtitles**. Hiding only affects the display;
audio/model charges continue. In the main window, choose **gear →
Appearance → Light, Dark or System**. The choice is remembered; System is the
default. Both appearances use neutral charcoal accents instead of green. The
floating subtitle bar stays dark for readability over other windows.
The bar's Stop AI control disconnects models but can leave local capture running;
main-window Stop ends both. Closing the main window or quitting ends the app.

The bar always reserves a previous-subtitle line above the current text. At the
default height, current text is about 16pt and previous text about 12pt. Resizing
scales the current text within 13–18pt and previous text within 11–13pt; very
shallow bars use one current line to keep both subtitles and controls visible. Long text is
an excerpt: open History to read the available result.
Draft translations may change, including negations. Sentence breaks do not
establish a speaker change. Scroll back in history to read a stable snapshot;
**Jump to live** resumes following. History is in memory and clears on a new
session. This version removes the authored preview page.

The Dock icon uses a dark charcoal subtitle mark on a white background. Quit the
old version before installing. If a pinned Dock shortcut still shows the old
color, remove that shortcut and drag the updated app from Applications back
into the Dock.

## Local storage and moving to another Mac

There is no transcript/history folder and the app does not save audio recordings.
History stays in memory, is bounded during long sessions, and clears on a new
session or when the app quits. The API key is stored in login Keychain; appearance
and floating-window position are ordinary macOS preferences. Local in-memory
history does not establish retention policies at OpenRouter or model providers.

Earlier versions loaded credentials from the project’s `.env`; reading that file
inside Desktop/Documents could cause macOS folder-access prompts. The native app
no longer reads that file or requires the project directory to run. On another
Mac, configure the API key locally and grant capture permission there. Keychain
and capture prompts are separate from folder access. Rebuilt ad-hoc signatures
can still cause renewed authorization prompts, as explained below.

## Capture permission after rebuilding

macOS checks an app's signed identity, rather than trusting its displayed name.
The default build uses an **ad-hoc signature**: changing code changes the signed
hash, which can cause capture or Keychain prompts again. Installing at a stable
path helps avoid multiple copies, but does not solve ad-hoc identity changes.
The rename preserves the existing bundle identifier.

On the personal Mac mini, this read-only command shows usable signing identities:

```sh
security find-identity -v -p codesigning
```

If it lists an Apple Development or Developer ID Application identity belonging
to you, pass its quoted name or SHA-1 identity hash to the build:

```sh
SUBTITLES_SIGNING_IDENTITY="YOUR_IDENTITY_FROM_THE_LIST" bash build.sh --install
```

The successfully used identity is remembered locally under `.build`, so later
`bash build.sh --install` calls reuse it. Cleaning `.build` removes this choice.
The script fails if that identity cannot
sign; it does not silently fall back to ad-hoc signing. The identity hash is an
identifier, not a private key. If there are no valid identities, stable signing
requires setting up a suitable certificate, such as through Xcode's account and
certificate management. A consistent Apple signature can preserve authorization
across rebuilds; macOS can still require initial grants or periodic confirmation.
Do not reset permissions for unrelated apps. No identity-only custom signing
requirement or privacy bypass is used.

## Limits and data

This remains a public-audio prototype. There is **no app-imposed session timer
or translation request-count cap**. A session runs until Stop, quit, or a
connection/service failure. The service can impose its own limits; this does not
guarantee uninterrupted sessions. There is no automatic reconnection or paid retry.
Speech charges continue during silence. Hiding the bar doesn't pause
capture or billing. Start begins the session directly, without an app confirmation
popup. macOS may still request its own capture or Keychain permission.

Text requests remain at least one second apart, one in flight at a time, with up
to three bounded source pieces per request. Unchanged input isn't sent repeatedly.
A failed text request stops automatic translation rather than starting a retry
loop; speech can stay connected, so Stop ends the session if you are finished.
History remains bounded in memory (128 source segments / approximately 20,000
source characters, up to 256 history rows), so older content rolls off during
long sessions. It is not a complete meeting archive.

Capture is scoped to an **application**, potentially all its tabs/windows. The
app sends audio to OpenRouter/ElevenLabs and recognized text to a translation
model. It sends no microphone input or screen images and saves no audio or
transcript to disk. Providers' retention settings apply independently.
Speech billing includes silence while connected; text-token charges are additional.
There is no local dollar cap. Check OpenRouter Activity for costs.

The speech baseline is `elevenlabs/scribe-v2-realtime`. Experimental v3 speaker
labels remain behind the gear menu; they are estimates, not Zoom participant
names. Text uses `nvidia/nemotron-3.5-lightning` with reasoning disabled. The fixed `zh`
language hint has been removed: Scribe predicts language when `language_code` is
omitted. The translation contract uses a neutral `text` field and asks for English
from the source transcript. This supports the speech service's supported
languages; it is not a claim of coverage or equal accuracy in every language,
dialect, mixed-language clip or mid-session language switch. The app adds no
language banner. Models and per-request limits are unchanged.

macOS **Help → Diagnostics…** retains transcript timing, audio levels, usage and
manual tools. These are not part of the normal conversation screen. Numeric
local timing does not establish voice-to-caption latency or isolate provider
delay. Readability, recognition accuracy and translation quality require live
review. Real meeting use requires appropriate authorization and data handling.

## Development checks and prompt comparison

Offline, without a key, capture, model calls or real Keychain access:

```sh
bash test_speech_core.sh
python3 -m unittest discover -s tests -v
```

The Swift checks use synthetic speech/model events and mocked credential storage.
The icon generator draws an original subtitle mark at native icon resolutions
and verifies AppKit can decode the bundled ICNS. Native build/signature checks
do not replace testing the actual window and macOS permissions on the mini.

The separate manual prompt comparison still previews without a key or request:

```sh
python3 compare_translation.py
python3 compare_translation.py --case data-residency --provider Fireworks
```

Add `--send` on the personal test Mac to confirm up to two paid, sequential
requests. It uses `.env`, not the native app's Keychain entry. The frozen prompt pair
compares v0.9.5/v0.9.6; it does not represent the current language-neutral prompt. There are no
retries; first failure stops the pair. It prints model/provider, elapsed time,
reported cost and English, without saving results. Provider pinning disables
fallback. One pair is a development comparison, not an accuracy or latency
benchmark. See `TRANSLATION_QUALITY.md` for manual review criteria and
`DEVELOPMENT.md` for implementation history.

Language-detection behavior is documented in the [Scribe realtime API reference](https://elevenlabs.io/docs/api-reference/speech-to-text/v-1-speech-to-text-realtime):
`language_code` is optional and the language is predicted automatically when omitted.
This was checked without sending credentials or audio.
