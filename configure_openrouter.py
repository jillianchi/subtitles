"""Save a personal test key locally. No network requests or audio capture."""

import getpass
import os
from pathlib import Path
import sys
import warnings


def save_key(path: Path, key: str) -> None:
    if not key or any(character.isspace() for character in key):
        raise ValueError("The key must be nonempty and contain no whitespace.")
    # Exclusive creation also refuses symlinks and preserves any existing config.
    descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(descriptor, "w", encoding="utf-8") as config:
        config.write("# Local personal test credential. Never commit this file.\n")
        config.write(f"OPENROUTER_API_KEY={key}\n")


def main() -> int:
    path = Path(__file__).resolve().parent / ".env"
    if path.exists() or path.is_symlink():
        print("A .env file already exists here; it was left unchanged.")
        print("Edit it locally if needed. Do not paste its contents into chat.")
        return 1
    print("This saves your key in live-translation/.env as plaintext, readable only")
    print("by your macOS user. Git ignores this file; it stays on this computer.")
    print("This setup sends no audio or network request. The app reads the key only")
    print("when you explicitly start transcription or request translation.")
    try:
        # Refuse environments where getpass cannot hide keyboard input.
        with warnings.catch_warnings():
            warnings.simplefilter("error", getpass.GetPassWarning)
            key = getpass.getpass("OpenRouter API key (hidden): ").strip()
        save_key(path, key)
    except getpass.GetPassWarning:
        print("Cannot hide input here. Run this script in Terminal on your personal Mac.")
        return 1
    except (EOFError, KeyboardInterrupt):
        print("\nCancelled.")
        return 1
    except FileExistsError:
        print("A .env file appeared during setup; it was left unchanged.")
        return 1
    except ValueError as error:
        print(error)
        return 1
    except OSError:
        print("Could not save .env. Check that this project folder is writable.")
        return 1
    print("Saved .env with owner-only access. Your key was not displayed.")
    print("Setup only: this command does not start transcription or send audio.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
