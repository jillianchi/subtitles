## Fix sequence label and expose diagram sources

Remove a semicolon that split a Mermaid sequence message into an invalid statement.
Add editable .mmd sources and PNG export/embed instructions under docs/diagrams.
Retain inline diagrams until exported assets exist. No runtime changes.

## Condense README

Replace narrative paragraphs with short bullets and tables. Remove collective
pronouns and repeated explanations; retain costs, capability limits, setup and
internal deployment checks. Documentation only.

## Explain the two-stage choice in the README

Add dated public pricing and account-catalog findings after How it works, retaining
limits on unmeasured cost/latency claims. Add short internal deployment next steps
covering on-device evaluation, gateway capability checks and managed distribution.
No internal links or implementation claims; no runtime changes.

## Defer direct-translation test pending deployment capabilities

Retain the working cascade and record direct translation as a future test after
the target gateway’s models, live-audio transport and incremental text support
are confirmed. Current deployment remains OpenRouter; no other gateway integration
is claimed. Compatibility is a deployment requirement, not evidence of superior
latency, accuracy or total cost. No runtime changes.

## Review direct speech translation alternatives

Document verified protocol restrictions, published modality-specific rates and
pending matched audio comparison in docs/ARCHITECTURE_DECISION.md. Current cascade
remains a working baseline, not a measured winner. No model/backend/runtime changes.

## Clarify the concurrent pipeline and transport choices

Replace README's linear flow with a local/external component diagram; explain
continuous bidirectional speech WebSocket and separate nonstreaming HTTPS text
requests. Link the detailed request sequence, updated with parallel speech and
translation loops. Document direct audio-to-English as an unevaluated alternative,
not a limitation of all speech APIs or a proven faster path. No runtime/model or
credential changes; no app rebuild needed.

## Separate optional Python utilities from native app setup

Move catalog checks, prompt comparison, credential setup and .env.example into
Tools/, reusing the existing build-tools directory. Document Python 3.10+, offline
preview, explicit paid comparisons and independent Tools/.env credentials there.
Update fixture paths, test imports, CLI guidance and current documentation links.
Do not relocate/read existing real .env files; native Keychain behavior is unchanged.
Root-level legacy .env is no longer a Python-tool input; configure Tools/.env if
needed. Main app setup now explicitly requires neither Python nor .env. No app
binary or version change; installed Dock copy does not need rebuilding for this.

## Remove obsolete caption controls and prototype naming — v0.13.3

Remove the unused hold/resume path from SubtitlePresentation, including pending
caption storage and counters. The UI only offers immediate display now, so the
model needs current and previous captions, same-segment replacement and duplicate
suppression. Preserve checks for corrections, previous wording and reset state;
remove checks for the retired hold behavior. Rename TranslationTestView and its
source file to ConversationHistoryView to match its current history/diagnostics
role, and SpeechTestView to SessionControlsView. No translation, credential,
capture or display-pacing changes.

Credential source review: native speech and text calls use login Keychain unless
a nonempty OPENROUTER_API_KEY process environment variable overrides it. The app
does not read .env; Python tools do. No real key or Keychain item was inspected.

## Fewer capture app-list queries — v0.13.2

Remove app discovery on every window activation and immediately after a capture
permission grant. Keep initial discovery and refresh whenever the app picker
opens; Start still validates the selected source. Returning from System Settings
or a system dialog no longer triggers another discovery automatically. The
explicit permission request remains limited to once per launch. Clarify that
macOS can still show its own access reminders.

The reported dialog has not been identified, so repeated prompts are not proven
to come from discovery. Ad-hoc rebuilds can change authorization, and per-request
Keychain access remains a separate possibility. No permission resets or signing
changes; no live capture or credential access used for verification.

## One full-session Stop action — v0.13.1

The floating Stop AI previously disconnected model transports but left local
capture running. User reasonably expected the same result as main-window Stop.
Both controls now call AudioCapture.requestStop: synchronous model disconnect,
then asynchronous capture.stop. Float enablement includes local capture state,
so it can stop a leftover meter after AI has disconnected; busy state matches
main control. Footer shows Stopping/Audio capture only instead of incorrectly
implying full stop when capture remains. OS stop failures preserve capture state
and allow retry, as before. Close/hide still affects only display.

No persistence added: history stays after Stop and clears on the next successful
speech-session start or quit. No transcript files. This fixes the known UI/action
split; a report of new AI output after disconnect is not independently reproduced.
Live capture-stop and button behavior need user validation; no paid/model/capture
test is performed by this change.

## Source-language control, non-English response checks and overlay interaction — v0.13.0

A user-reported Chinese-only public clip produced Dutch Original text; one English
row copied the Dutch while another translated it. Root service/audio cause is
not established; code inspection confirms default auto language detection and
English target prompt. Add remembered Source language selector (Auto by default,
explicit Chinese/English and other common languages), disabled during capture.
Send language_code only for explicit selection; include requested language in
status and timing diagnostics. Verify same clip with Chinese explicitly before
claiming recognition fixed; no live inference was run during development.

Add conservative local NLLanguageRecognizer check after exact-ID validation and
before accepting/caching batch results. At least45letters and >=0.90 non-English
confidence rejects the whole batch, retaining reported cost and using existing
no-retry failure path. Short/ambiguous text can pass; false positives/mixed text
remain possible. Clarify English-only prompt. Show translation-stop reason in
main window while speech remains active; manually toggled English off has a
separate informational status. No automatic model change, retry or ASR repair.

Restore visible × (hide only), preserve minimal overflow, and overlay a native
NSView drag surface on caption text using NSWindow.performDrag. Footer controls
stay outside the drag surface; no display delay or font changes. Runtime mouse
movement/resize and capture-language behavior require user review.

## White Dock icon with charcoal lines — v0.12.10

User clarified icon polarity: white tile, dark charcoal outline and subtitle
marks. Invert the vector generator palette at all icon sizes; keep geometry and
transparent outer margins. No main-window theme, floating UI or model changes.
Build validates ICNS decoding and bundle signature. Review on the mini after
quitting/reinstalling; re-add a stale pinned Dock shortcut only if needed.

## Minimal floating menu and monochrome Dock icon — v0.12.9

Keep History and Stop AI visible; overflow contains only Fit to screen width
and Hide subtitles. Remove full-text popover/UI state and Hold/Resume action;
History remains the place to read complete available results. Session status
copy no longer refers to holding. Underlying presentation tests remain unchanged.
Icon generator retains its original vector subtitle design, replacing teal
stroke and blue-gray tile with white and neutral charcoal at every ICNS size.
No image-generation service or new asset dependency. Build generates and decodes
the icon before signing. No models, prompts, typography, capture or credential
changes. On the mini, quit before installing; if the pinned Dock shortcut keeps
its old icon, remove/re-add the updated Applications app rather than reset caches.

## Compact picker and main-window type — v0.12.8

The source button previously stretched to fill the toolbar. Constrain it to
170px with a quieter outline, smaller chevron and 11pt type. Reduce list width
260→210px and row padding, preserving fetch-on-open, loading/permission/empty
states and selection behavior. Main header 16→13pt, history English 14→12pt,
status 11→10pt; tighten header/content/card spacing. Floating caption typography,
models, prompts and capture behavior are untouched. No additional tests for
reversible visual changes; native build/signature and source checks apply.

Storage review: current native Sources do not load project files or write history;
network sessions are ephemeral. Keychain stores credentials, AppStorage stores
appearance, NSWindow autosave stores placement. Historical source before 2e9fe14
read project .env, explaining a plausible folder prompt without proving the exact
historical dialog. Document per-device setup and distinguish local retention from
external service retention. Native layout still needs personal-mini review.

## Light, dark and system appearance — v0.12.7

User clarified the goal was neutral charcoal accents on the earlier light UI,
not forcing the whole application dark. Restore semantic native window/history
surfaces, retain neutral accents, and add gear → Appearance → System/Light/Dark.
AppStorage remembers the selection; the default follows macOS. Apply the chosen
color scheme at the main window so its picker and sheets follow. The listening
dot uses primary foreground for contrast in either appearance. Floating captions
keep their independent dark scheme. No capture, model or translation changes.
Native build/signature and plist/whitespace checks are required; appearance and
menu behavior need runtime review on the personal mini.

## Quieter controls, automatic app list and charcoal theme — v0.12.6

Floating footer keeps History and Stop AI visible; fit width, full text,
Hold/Resume and Hide move to an overflow menu. Smaller two-slot typography stays.
Main window uses dark charcoal surfaces and neutral accents to match the bar.

The app list loads on view startup and application activation. Opening its
popover fetches again, showing loading, permission or empty state as appropriate.
The explicit refresh button is removed. The same running-app shortlist and
capture-time revalidation remain; refresh never selects a source or starts
capture. Existing busy/capture guards prevent list changes during capture.
Permission preflight never requests access automatically; the grant action stays
explicit. Runtime picker/menu/contrast review is still needed on the mini.

## Smaller current text and restored previous line — v0.12.5

User clarifies current subtitle must be smaller than now, plus previous line,
not “make current slightly larger”. Remove height>=130 gating: previous text
always has a reserved line. Default96px gives current16pt/previous12pt; current
bounds13–18 vs previous11–13, resized by geometry only. Below90px use one current
line so both subtitle slots/footer fit minimum76px. Existing layout checks updated
for these sizes; no caption timing/history/model changes. Native build/signature,
Swift offline suite, plist and whitespace checks pass. GUI readability still
requires mini review; no real inference, keys or capture used here.

Quality concern investigated through Git diff: natural/idiomatic English,
context-preservation, negation/uncertainty and word-reference instructions remain
identical since v0.9.6. v0.12 only changed “Mandarin” to “source”, JSON key to text,
and removed recognition language_code=zh. No preceding-conversation context was
added/removed; translator still gets bounded source excerpts. No claim which
change caused perceived regression. Ask for one original-text/English pair from
public test clip to distinguish recognition vs translation. Keep prompt/model/
automatic detection unchanged pending evidence; do not silently force Chinese.

## Direct Start — v0.12.4

User explicitly requests removing the “Send public browser audio?” confirmation.
Start now calls the same start path directly, including stopping a leftover local
capture stream and refusing restart if stop failed. No auto-start on app launch,
source selection, permission grant or error recovery. Stop still disconnects AI
and capture; continuous-session billing and OS capture/Keychain permissions are
unchanged. Remove confirmation state/alert and update user instructions. No added
tests for this reversible UI change. Native build/signature, plist and whitespace
checks pass; direct-Start interaction still needs mini verification.
No model calls, keys or audio on development Mac.

## Shortlist only — v0.12.3

User prefers no Show all apps option. Remove the toggle, its state and selected-
nonshortlist exception. Picker always uses the curated bundle-ID list. Empty
state directs users to open a browser, meeting app or media player and refresh.
No change to capture, permissions, continuous sessions or packaging. No new tests
for this reversible UI simplification. Native build/signature, plist and
whitespace checks pass; picker interaction on mini remains unverified.

## Short audio-source picker — v0.12.2

User requests fewer irrelevant source apps. Default picker filters the existing
macOS running-app list by curated bundle identifiers for browsers, meetings/chat
(including WeChat/Feishu/Tencent Meeting), and media players. Browsers first, then
meeting apps and media; alphabetical within groups. Include known browser release
channels but not arbitrary .helper prefixes. Gear → Show all apps reveals the
original list. Retain a selected nonshortlisted app when hiding the full list so
PID selection remains valid. No automatic source selection or app launching.
Empty shortlist has actionable refresh/show-all guidance. Filter is usability,
not audio activity detection or a capture-compatibility promise. Capture scope,
permissions, models, continuous-session policy and signing packaging unchanged.
No new dependencies or test infrastructure for this reversible UI preference.
Native build/signature, plist and whitespace checks pass. Actual running-app
filtering, empty-list guidance and retained selection still need mini verification.
No GUI launch, capture, model calls or credentials accessed on development Mac.

## Fresh staging for recurring metadata failure — v0.12.1

Mini confirms HEAD5460fe6: earlier exact-attribute cleanup is present but signing
still fails twice on Desktop. Don't blame missing pull. Previous best-effort
xattr suppression concealed errors; actual reason for remaining metadata/race
not established. Fix packaging: create fresh mktemp staging outside Desktop,
compile binary and generate icon into it, cp -X Info.plist to avoid copying Finder
metadata, clean exact attributes with errors visible, sign/verify, and copy
straight to ~/Applications for --install. Default build copies to .build only
after successful staging signature. Stage is deleted with exit trap. Source,
Keychain, .env, cert selection and API behavior unchanged.

Tools/BundleMetadata.sh checks generated files/directories one at a time and
removes only attributes actually present. Preserve quarantine/other xattrs; do
not follow symlinks. No blanket clearing, permission reset or signing bypass.
Native build in fresh staging, strict signature checks before/after copy, shell,
plist and whitespace validation pass. Real temporary fixtures verify both rejected
attributes removed, second cleanup with absent attributes succeeds, quarantine
and unrelated metadata preserved, spaced filenames handled and external symlink
target untouched. No Applications install, GUI, capture or credentials on dev Mac.
Mini still needs retry after publication; don't claim observed cause was cloud
sync or that real mini failure is proven fixed by local checks.

## Continuous sessions and adaptive bar — v0.12.0

User has tried other languages and requests no Mandarin-specific UI, no 60s cutoff,
less prominent diagnostics, and a thin width/height-adjustable bar with scaled
text. Existing client still forced language_code=zh and Mandarin translation prompt;
remove the hint and use language-neutral transcript instructions/text JSON keys.
Public Scribe reference checked: omitted language_code predicts automatically.
Do not claim all languages or seamless language switching have been tested.
Frozen Python prompt comparison fixtures remain v0.9.5/v0.9.6 historical examples.

Remove both active-session 60s deadline and automatic 60-attempt cap. Retain 15s
connection timeout, 1s text pacing, single flight, unchanged-input suppression,
bounded audio/backlog/history/source sizes and fail-stop on translation errors.
No retry/reconnect/fallback. Start notice explicitly authorizes continuous charges,
including silence, until Stop/quit/disconnect. Main/panel display elapsed time.
History rolls off within existing memory bounds; no recording/export added.

Help → Diagnostics replaces gear menu diagnostics; no language banner. Floating
bar starts at screen visible width minus32px, 96px high, above Dock; min320x76,
height up to300 and width no longer capped at2000. GeometryReader and native
resizing let width/height determine bounded14–32pt font, independent of caption
text. Previous context shown only at130px+ height. Horizontal-arrows button resets
to screen width. New frame autosave name resets earlier tall saved dimensions once.
No forced caption dwell, display animation or speaker identification added.

New offline fixtures exercise 3602 paced requests over synthetic clock time,
unchanged-input and overlap suppression, bounded history after400 commits,
neutral source payloads for French/Japanese/English, omitted language hints for
both models, full-width placement and resize-dependent fonts. This is not an
hour-long real session or multilingual quality test. No capture/inference/keys.
Native build/icon decode/strict signing checks pass using installed CLT and its
26.5 SDK (the default 27 SDK lacks SwiftUI macro plugins in CLT). Swift offline
checks, 14 Python tests, plist, shell and whitespace checks pass. Compiler emits
an existing weak-capture diagnostic in SubtitlesApp; no build errors. Live
multilingual detection, uninterrupted sessions and physical resizing still need
mini verification. No license accepted or toolchain installed.
Development Mac selected Xcode has an unaccepted license; per-command
DEVELOPER_DIR selects already-installed Command Line Tools instead, without
accepting a license, changing global selection or installing software.

## Finder metadata signing fix — v0.11.1

Personal mini builds from Desktop. codesign rejected generated Subtitles.app:
“resource fork, Finder information, or similar detritus not allowed”. With set -e,
install never ran, explaining the missing ~/Applications/Subtitles.app. Add scoped
recursive cleanup of only com.apple.FinderInfo/com.apple.ResourceFork on the
built bundle before signing and installed bundle before strict verification.
No quarantine removal, broad xattr clearing, permission reset or signing bypass.
Reproduced the same codesign failure using synthetic FinderInfo/ResourceFork
on generated artifacts. Fixed native rebuild and strict signature check pass;
unrelated synthetic attribute survived cleanup. No install/GUI/capture here.
No pipeline/UI/credential changes. xattr absence is tolerated; required signing
and verification still fail on actual unresolved problems. Mini must retry pull,
build --install, then open only after successful install output.

## Subtitles — v0.11.0

User rejects oversized branding, preview/inspector prominence and repeated labels.
Rename display name, executable and .app to Subtitles; preserve the original
bundle identifier to avoid needlessly replacing identity. Main screen is compact
source/refresh/Start/Stop/history, with settings behind a gear. Diagnostics remain
an optional menu item. Remove preview code and page. Smaller English history text,
no language-direction banner or promotional empty-state copy. Main Stop now
explicitly disconnects AI and stops capture; overlay Stop AI retains its prior
semantics. Confirmation still explains upload scope, providers and charges.

Floating panel is 840x136 initially, dark and translucent, with one previous line,
two current lines and an icon footer. Native resizing (420px minimum width), drag
by background, per-frame autosave, first placement above Dock on pointer screen,
and offscreen-restoration fallback. Long text is still an excerpt. No artificial
reading interval, scrolling caption animation, model or pipeline changes.

Native key loader now uses login Keychain (or explicitly supplied environment),
never project .env. One-time local API-key dialog saves/replaces the key without
reading it back or making requests. Existing Python tools keep .env. No automatic
credential migration, folder enumeration or copied key. Mock backend regression
covers missing/invalid/denied storage. No real Keychain access during development.
This removes project-folder credential access, but exact historical folder popup
was not independently observed. Capture/Keychain trust across changed ad-hoc
builds still needs consistent Apple signing. Optional SUBTITLES_SIGNING_IDENTITY
uses the supplied identity, remembers it under ignored .build after successful
signing, and fails on error; never weaken designated signing
requirements. --install explicitly copies the signed bundle to ~/Applications
on the personal mini, not during managed-machine development. User isn't sure
whether mini has an Apple certificate; provide read-only security find-identity
command. OS reminders may remain even with consistent signing.

Original geometric icon generated locally by Swift/AppKit at all standard sizes,
packaged as PNG ICNS chunks and decode-checked before signing. No new packages,
external images or fonts. System iconutil rejected the otherwise correctly sized
iconset in the development environment; deterministic ICNS assembly avoids that
converter. Native build and strict signature verification pass, along with Swift synthetic
pipeline, mock-credential, placement checks and 14 Python tests. Plist, shell and
whitespace validation pass. UI/Keychain/TCC/multi-monitor behavior still needs
mini runtime review. No install, capture, inference or real credentials here.

## Workspace refresh — v0.10.0

User prioritizes a presentable demo and daily-use UI. The main window now has a
branded header, conversation/fictional-preview navigation, grouped session
controls, cleaner sentence cards and a dedicated inspector sheet. Floating
captions retain equal-sized fixed phrase slots with quieter previous context,
a divider and shorter labelled controls. Semantic native surfaces support
light/dark appearance. No dependencies, capture, model or request-policy changes.
Source app picker hides process IDs while retaining PID identity internally.
Draft labels distinguish provisional wording; “Speech segment” avoids implying
that a provider commit establishes translation correctness. Stop AI and capture
remain separate and explicit. History still freezes on deliberate scrollback.

Native build/signature verification, Swift offline checks, 14 Python tests,
plist validation and whitespace checks pass. These validate compilation and
pipeline regressions; visual
layout, accessibility, permissions, full-screen overlay and live interaction
must be reviewed on the personal Mac mini. First exercise: local preview at
small/default window sizes, Hold/Resume, End preview, then a public-audio session.
No model calls, keys, audio capture or GUI launch on the development Mac.

# Project goals and learning workflow

## Goal

Build a standalone macOS assistant for understanding Mandarin conversations in
English and preparing reviewable Mandarin replies. It should work with audio
from different applications and eventually use selected-screen context.

The immediate proof of concept is **YouTube playback in a browser -> live audio
capture -> rolling English captions**. A downloaded recording is not required.
Captions should update during continuous speech, with provisional updates
clearly distinguished from stabilized text.

## Direct logs test after recognition error

User ran initial term-reference pair with different providers, then pinned both
to Fireworks: Before “Artificial means manual”, After retains 人工. Same requested
model both, pinned pair elapsed2.24/3.18s cost0.00000675/0.00001208 USD. Target
behaviour improved on this case; no overall accuracy or latency conclusion.
Work-style test in native app lost 日志->日至 (user pasted exact recognized text),
English substituted ambiguous “it”. Compared to intended supplied test, recognition
lost the logs noun. Original spoken audio not independently checked. Another
screenshot still shows audio-path result; previous instruction to test correct
text lacked an executable case. Explain this clearly, don't ask to replay again.

Add --case data-residency to existing manual comparison: replace source in both
frozen prompt envelopes with correct typed Mandarin (includes 日志) and show
case-specific review criterion. Same internal ID/schema/settings; before/after
still differ only in prompt. Preview prints exact next send command, preserving
case/provider. Optional provider Fireworks is user-verified from prior pair.
No native app changes/version bump, no new model/provider, no ASR repair, no
inference/dependencies on development machine. Existing confirmation/two-call/
fail-stop/secret handling unchanged. Regression verifies correct noun, same
source, prompt-only difference and no key/transport for preview or decline.
Next mini: pull -> --case data-residency --provider Fireworks (preview) then --send,
share terminal output. Translator receives typed logs word, bypassing speech.
The ambiguous-input uncertainty test remains future work, not implied by this.

## Fixed-input manual comparison

User's v0.9.6 screenshot still says “Artificial means manual”; check-in rendering
changed but recognized source and segmentation changed too. Source split at
“we need to contact” / “customer service”, a separate boundary issue. No claim
prompt update solved term-reference behaviour. User authorizes next step: fixed
Mandarin old/new prompt comparison, same model/settings, paid only when confirmed
on the personal mini. No package installs or inference on managed development Mac.

`compare_translation.py` previews by default without loading keys. `--send` asks
before up to two sequential calls with local key via existing configuration
helper, redirect refusal, bounded responses, timeout and no retries. First error
stops remaining work, unfinished/malformed results preserve available cost and
metadata. Validate same exact-ID schema as app; format success isn't quality.
Printed strings redact the active key and terminal controls; no raw HTTP bodies
or result files. Provider pin optional/no fallback, otherwise flag route mismatch.
Prompt-only equality validated before both preview/live; request snapshots were
exported offline from Swift bodies at ca7adac and2fc957d. Model/shape/parameters
match app snapshot, with a single source-item envelope and screenshot excerpt.
No native app changes/version bump. Tests mock transport/keys/confirmation; no
real .env. This is a manual API comparison, not an automated judge or formal
model-evaluation run. Single pair targeted development evidence, not a speed or
general accuracy ranking. Reference wording still needs bilingual validation.
Next mini: pull -> python3 compare_translation.py -> --send -> share two outputs;
inspect term-retention/naturalness, reported models/providers/cost/finish. Distinct
provider effects/order/cache/sampling can confound this pair. No live result yet.

## General translation prompt — v0.9.6

User shares a single-speaker vocabulary lesson. Source already includes the
explanation and examples of a Chinese term in one passage; missing preceding
context isn't the sole diagnosis. English substitutes different senses of the
term, losing the connection. Flight/check-in example still needs audio reference
to distinguish ASR vs translation. LIVE second row is an earlier-wording result,
not a finalized source pair. User asks whether every topic must be anticipated;
authorizes general rules with same models/timing, no fine-tuning or topic switch.

Update only translation instructions: idiomatic meaning/relationships, retain a
source term when it is being discussed, preserve conditions/uncertainty/negation,
use supplied context consistently without forcing one gloss across senses, and
no invented continuation or repairs to uncertain recognition. Batched items can
be newest-first plus unrelated older pieces, so forbid assuming their order is
chronological or their referents shared. Existing source-as-data, exact-ID schema,
atomic validation and unclear markers remain. No actual prior-history context
or glossary feature added; don't imply these exist. Longer prompt costs input
tokens. Model quality/generalization/latency remains a live evaluation question.
Manual cross-topic review cases in TRANSLATION_QUALITY.md, not model-run results.
Next mini: same lesson plus two-person clip; compare source/final English for
term-reference preservation and ordinary conversational meaning. Don't mark
improved until observed and reviewed, don't treat model-proposed gloss as gold.

## Visible test lifecycle — v0.9.5

User reports caption readability still unsatisfactory and speech does not resume
after a pause. Exact stop status unknown; user says timer plausible. Do not
record it as confirmed. Code review: no silence timeout in app scheduler; active
session waits for changed source. Explicit60s deadline includes silence. Local
meter can outlive speech, and old Start disabled while isCapturing, requiring
manual Stop capture to restart. This is a confirmed restart usability problem.

Publish sessionEndsAt on connection start, clear on stop; main/panel countdown
uses it for display only (existing async60s deadline still enforces limit).
Panel session label opens safe speech/rolling/request statuses, and English OFF
is visible when auto disabled. Main Start enabled when no speech connection even
if local capture remains; after explicit existing upload notice it stops the
old stream once and starts a test only if stop succeeded. No automatic retry,
reconnection, duration/budget extension or changed caption layout/model. New test
resets existing in-memory history/counters. Idle scheduler regression confirms
new source after10s silence is eligible without new policy/session. No network,
keys, capture or GUI runtime test on development Mac. Next mini: pause/resume
within first30s, observe countdown through60s, inspect stop status and explicit
restart. Upstream silence behavior and full UI flow still require real testing.

Caption quality needs a focused stable-phrase/draft experiment or measured
streaming speech/translation comparison; don't imply lifecycle UI solves it.

## Phrase readability and budget correction — v0.9.4

User reports current phrase jumps before completion while previous phrase is
readable, plus English stops at the attempt limit. The overlay previously put
last sentence section in22pt and previous in15pt; a newly started sentence could
promote a tiny fragment while shrinking the finished thought. Both slots now
use20pt/three lines/fixed88px heights. This preserves equal reading prominence
without delaying returned English. No sentence-final or speaker inference;
provisional wording and clipped excerpts still possible. Long text/history tools
remain. Physical readability still requires mini verification.

Raise RollingTranslationPolicy.limit30->60 to cover one-second cadence through
the existing60s test. One-in-flight, request interval, batching, models and speech
cap remain. Notice explicitly names higher allowance/cost; status/counter/summary
use policy limit. Existing offline scheduling fixture runs through the full
budget, verifies no overlap/unchanged retry and exhaustion. This is a deliberate
budget increase, not a dollar cap or unlimited session. No live inference here.
Next mini check: same clip, read both slots, continue past30s, stop by60s and
inspect attempt count/status. No claim that underlying speech latency is fixed.

## One-second translation pacing — v0.9.3

User's v0.9.2 test reports ready-to-send peak30ms, handoff28ms, send call peak33ms,
peakqueued audio100ms (one chunk), 320 sends, 28 changed partials with avg0.96s /
max1.05s gaps, firstpartial2.35s, ageatstop3.73s and lastEnglishrequest0.63s.
This suggests no growing local upload queue during that run. Event cadence is
not word latency, lastrequest isn't a latency distribution, and network/router/
speech/capture-beforechunkready aren't isolated. No measured model speed ranking.

User authorizes a single-variable change: RollingTranslationPolicy.interval2->1s.
All models, batching, one-in-flight, unchanged-input suppression, fail-stop,
30attempt and 60s speech limits remain. More frequent calls can raise text cost
and exhaust30attempts in roughly30s rather than covering60s. Start notice and
copied timing summary derive interval from policy, avoiding stale hardcoding.
Existing scheduler checks now test newest-source selection just below1s and at1s,
no overlap, unchanged-input suppression and budget exhaustion at faster cadence.
Next: same publicclip20s, v2/automaticEnglish/captionsunheld; compare English
responsiveness, copy timing summary afterStop. No live calls in development.

## Speech timing lesson — v0.9.2

User confirms Mandarin also lags with v2, experimental speakers OFF. Add numeric
stage measurements before selecting a new model. Audio chunks get a monotonic
readyAt timestamp on the audio capture queue, before the main-actor hop. Measure
handoff peak, ready-to-send latest/peak (including serialization), socket-send
await latest/peak and PCM duration of pending + in-flight data. Keep existing
100 ms framing, queue limit, request flow, models and billing controls unchanged.

Count only changed, nonempty partial events compared with current partial state.
Capture first partial after first send-start, average/largest consecutive gaps
and terminal partial age frozen at stop, so a later stall isn't hidden by earlier
fast updates. Capture/OS latency before chunk-ready, server receive timestamps
and word-aligned latency aren't available. Network/router/provider/event handling
remain confounded. Silence affects partial metrics. Local send completion is not
a server acknowledgement. Don't label these measurements model latency.

A separate collapsed Timing check shows latest Mandarin and a user-clicked
Copy timing summary (numbers/model ID only). Speech stats remain after Stop,
reset on next connect. TextTranslation retains the last finished response duration
(success/failure) separately from the current request, and clears it on reset.
No disk logs, added inference calls, key access or capture on development Mac.
Next exercise: mini same public clip, playing before start, v2/auto-English,
20–30s then Stop capture and copy stats. Offline tests use synthetic clocks.

## Floating caption lesson — v0.9

User approved a separate floating subtitle window and sentence-separated history,
with no speaker labels by default. `CompanionView` owns one capture pipeline and
one `FloatingCaptions` controller; the NSPanel consumes existing latest-caption
results. It never starts a model request. Main history no longer duplicates the
latest-English card. Optional experimental speaker controls move into diagnostics.

V0.9.1 responds to the user reporting captions too late to connect to the current
speaker: remove the artificial three-second dwell and 250ms display timer.
`SubtitlePresentation.offer` applies returned English synchronously unless held;
`setHeld(false)` applies the newest pending caption synchronously without replay.
Same-ID revisions replace current text, leaving previous context in place; new
IDs advance previous context. While held, corrected previous wording survives a
newer pending caption. Duplicates do not advance context. There is no animation
or scrolling on the overlay. The API pipeline/scheduling/models are unchanged.

This removes a known local source of delay but does not establish real-time
speaker alignment. Audio recognition, the >=1s request-start interval, batching
and network/model responses still take time. Provider source IDs can change
across commits, so the generic “may change” warning remains necessary. The panel
shows excerpts, with frozen full text and available history for review.

The authored local preview exercises the same display policy and history rows,
including a negation correction. It is blocked during capture or model work and
live controls are disabled during preview. No credential or network access.
Closing the panel hides it, closing the registered main window quits, and Hold
only affects display. Stop AI uses the existing disconnect method. All old speech,
translation, batching, usage and session limits remain unchanged.

Build and offline tests are development evidence only. The mini must verify
window placement/full-screen behavior, correction visibility, reading stability,
Hold/Resume, history navigation and Stop AI before judging usability. No capture,
model session or real `.env` access on the development Mac.

## Current implementation

The user verified selected-application audio, live Mandarin transcription and
automatic English in v0.5 on the personal Mac mini. Version 0.6 added experimental
Scribe v3 Live speaker labels and timestamped, scrollable conversation history.
V2 remains an explicit baseline option. The speech test lasts 60 seconds; English
uses the existing Nemotron baseline, reasoning off, one request at a time, at
least one second between starts and at most 60 automatic attempts per test (v0.9.4).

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

Version 0.7 introduced the fixed caption/history layout. The user now confirms
Latest English updates during playback while history waits for a pause. Code
confirms v0.7 hid provisional rows and newest-only scheduling starved backfill.

Version 0.8 shows provisional history immediately, labelled LIVE / MAY CHANGE,
and translates up to three short source pieces per request: newest plus two
oldest untranslated pieces. Source chunks are <=220 chars, batch <=660 chars;
one-in-flight, 30-attempt and 60s limits remain; v0.9.3 shortens start pacing from >=2s to >=1s.
Strict JSON Schema maps exact IDs to English; missing/extra/empty/bad results
fail before the entire batch is applied. Text usage is counted once per request.
Per-request tokens/time may increase; live latency, cost and model output quality
are unverified. Manual single-snapshot translation stays plain text.

The main view remains fixed, with compact latest English, independently scrolling
history, held scrollback snapshots and Jump to live. Drafts now appear in the
history too. Speech models, experimental voice attribution and privacy scope
are unchanged. Source-only cache reuse preserves exact text, not guessed
speaker identities or paraphrases. No capture or live model call here.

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

1. On the personal mini, first test v0.9 Local layout preview, then 20–30s uninterrupted public speech.
   Confirm LIVE English rows appear before a pause, older rows receive English
   while new speech continues, and pending count does not grow without bound.
   Inspect finish reason/usage and test scrollback/Jump to live as before.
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
