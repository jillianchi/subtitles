[← Subtitles](../README.md)

# Developer utilities

These Python tools inspect OpenRouter access and reproduce prompt comparisons.
They are optional: the Swift app does not run them, require Python, or read their
configuration. The app saves its key separately in macOS Keychain.

Use Python 3.10+; all dependencies are in the standard library. Run the following
commands from the repository root.

## Offline preview

```sh
python3 Tools/compare_translation.py
python3 Tools/compare_translation.py --case data-residency --provider Fireworks
```

Preview mode reads frozen request fixtures, prints the comparison setup, and
makes no API request or credential read. The fixtures compare historical v0.9.5
and v0.9.6 prompts; they are not the current app prompt or a representative benchmark.

## Optional API access

```sh
python3 Tools/configure_openrouter.py
```

This prompts for a hidden key and creates `Tools/.env` with owner-only access.
It refuses to overwrite an existing file. `Tools/.env.example` documents the
format; real `.env` files are ignored by Git. `OPENROUTER_API_KEY` in the process
environment takes precedence. These tools do not read the app's Keychain entry.
If you previously used a root-level `.env`, it is no longer loaded by the tools;
configure them here with a current key. Existing credential files are left alone.

Check realtime catalog access:

```sh
python3 Tools/check_realtime.py
```

Only authentication is sent. This lists accessible models, without audio or paid
inference; it does not verify live-session support, languages, latency or quality.

Run a manual prompt comparison:

```sh
python3 Tools/compare_translation.py --send --provider Fireworks
```

After confirmation, this sends the displayed text with two frozen prompts, up to
two paid requests, with no retries. Provider pinning disables fallback for this
comparison only. Results include provider, request ID, duration and reported cost;
they are printed, not saved. A person reviews meaning; there is no automatic grade.

## Offline checks

```sh
python3 -m unittest discover -s tests -v
```

Mocks cover credentials, request transport, response validation and comparison
flow. No real key, Keychain access, capture or network request is needed.

The Swift and shell files alongside these utilities generate the app icon and
prepare bundle metadata; `build.sh` invokes them automatically.
