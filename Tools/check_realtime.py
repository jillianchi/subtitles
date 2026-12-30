"""Check realtime catalog access. No audio, WebSocket session or model inference."""

import json
import os
from pathlib import Path
import sys
import urllib.error
import urllib.request


CATALOG_URL = "https://openrouter.ai/api/alpha/realtime/models"
MAX_RESPONSE_BYTES = 4 * 1024 * 1024


def load_key(path: Path, environment: dict[str, str]) -> str:
    key = environment.get("OPENROUTER_API_KEY", "").strip()
    if not key:
        if path.is_symlink():
            raise ValueError(".env must be a local file, not a symbolic link.")
        try:
            lines = path.read_text(encoding="utf-8").splitlines()
        except OSError:
            raise ValueError("Cannot read .env. Run python3 Tools/configure_openrouter.py from the repository root first.") from None
        values = []
        for line in lines:
            name, separator, value = line.strip().partition("=")
            if separator and name.strip() == "OPENROUTER_API_KEY":
                value = value.strip()
                if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
                    value = value[1:-1]
                values.append(value)
        if len(values) != 1:
            raise ValueError(".env must contain exactly one OPENROUTER_API_KEY=value line.")
        key = values[0]
    if not key or not key.isascii() or any(character.isspace() or ord(character) < 32 or ord(character) == 127 for character in key):
        raise ValueError("The API key is empty or contains invalid characters. Check it locally; do not share it.")
    return key


class NoRedirects(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, file, code, message, headers, new_url):
        # Never forward the Authorization header to a redirected destination.
        return None


def fetch_catalog(key: str) -> list[dict]:
    request = urllib.request.Request(CATALOG_URL, headers={
        "Authorization": f"Bearer {key}",
        "Accept": "application/json",
        "User-Agent": "ConversationCompanion-Learning/0.2",
    })
    opener = urllib.request.build_opener(NoRedirects())
    with opener.open(request, timeout=20) as response:
        body = response.read(MAX_RESPONSE_BYTES + 1)
    if len(body) > MAX_RESPONSE_BYTES:
        raise ValueError("The catalog response was larger than expected.")
    payload = json.loads(body)
    models = payload.get("data") if isinstance(payload, dict) else None
    if not isinstance(models, list) or any(not isinstance(model, dict) or not isinstance(model.get("id"), str) for model in models):
        raise ValueError("The catalog response had an unexpected format; the alpha API may have changed.")
    return models


def http_error_message(status: int) -> str:
    return {
        401: "Key not accepted. Check locally that it is valid and has not been revoked.",
        402: "OpenRouter returned a billing/access restriction. Check your account dashboard.",
        403: "Access refused. Realtime is alpha and requires enabled access and a Global-region key. Account or workspace policies can also restrict it. Check with OpenRouter; this does not prove your key is invalid.",
        404: "The realtime catalog was not found. The alpha endpoint may have changed.",
        429: "Rate limited. Wait before trying again.",
    }.get(status, "OpenRouter could not complete the catalog request. Retry later if this is a server error.")


def main() -> int:
    try:
        key = load_key(Path(__file__).resolve().parent / ".env", dict(os.environ))
    except UnicodeError:
        print("Configuration error: .env must be UTF-8 text. Check it locally; do not share it.")
        return 1
    except ValueError as error:
        print(f"Configuration error: {error}")
        return 1
    print("Checking OpenRouter realtime catalog access with your local key.")
    print("Only authentication is sent: no audio, model inference or paid session.")
    try:
        models = fetch_catalog(key)
    except urllib.error.HTTPError as error:
        # Deliberately omit response bodies/headers, which could reflect credentials.
        print(f"HTTP {error.code}: {http_error_message(error.code)}")
        return 1
    except (urllib.error.URLError, TimeoutError, OSError):
        print("Network/TLS request failed. Check the connection and Python certificates; do not disable TLS verification.")
        return 1
    except (ValueError, UnicodeError) as error:
        # JSON parser errors can contain response data; show only our known messages.
        if isinstance(error, json.JSONDecodeError) or isinstance(error, UnicodeError):
            print("OpenRouter returned an unreadable catalog response.")
        else:
            print(error)
        return 1
    print(f"Catalog access confirmed. Available models: {len(models)}")
    for model in sorted(models, key=lambda model: model["id"]):
        # Only display the catalog ID; never print headers, credentials or raw JSON.
        identifier = "".join(character for character in model["id"] if character.isprintable())
        print("  " + identifier.replace(key, "[redacted]"))
    if not models:
        print("No realtime models were returned for this key.")
    print("This checks catalog access only. A live session, Mandarin support, latency and cost still need testing.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
