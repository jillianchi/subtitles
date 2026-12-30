"""Manual, two-request prompt comparison. Default is offline; no automatic judge."""

import argparse
import copy
import json
import math
import os
from pathlib import Path
import shlex
import time
import urllib.error
import urllib.request

from check_realtime import NoRedirects, load_key

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parent
FIXTURES = ROOT / "fixtures" / "prompt_comparison"
URL = "https://openrouter.ai/api/v1/chat/completions"
MAX_BYTES = 1_048_576
CASES = {
    "term-reference": {
        "mandarin": "AI 在中文里是人工智能。人工的意思是 manual。",
        "review": "Is 人工 kept identifiable as the term being explained, without invented explanation?",
    },
    "data-residency": {
        "mandarin": "客户：我们可以把客户数据保存在新加坡吗？工程师：可以，但日志目前还会发送到美国。我们需要先确认数据驻留要求。",
        "review": "Does English explicitly say LOGS still go to the US, preserving the distinction from customer data and the need to confirm residency requirements?",
    },
}


def load_requests(provider=None, case="term-reference"):
    requests = [json.loads((FIXTURES / f"{name}.json").read_text(encoding="utf-8"))
                for name in ("before", "after")]
    normalized = copy.deepcopy(requests[0])
    normalized["messages"][0]["content"] = requests[1]["messages"][0]["content"]
    if normalized != requests[1] or requests[0]["messages"][0]["content"] == requests[1]["messages"][0]["content"]:
        raise ValueError("Comparison fixtures must differ only in their system prompt.")
    for request in requests:
        source = json.loads(request["messages"][1]["content"])
        source["segments"][0]["mandarin"] = CASES[case]["mandarin"]
        request["messages"][1]["content"] = json.dumps(source, ensure_ascii=False)
    if provider:
        for request in requests:
            request["provider"].update(only=[provider], allow_fallbacks=False)
    return requests


def safe_text(value, key=""):
    text = str(value)
    if key:
        text = text.replace(key, "[redacted]")
    return "".join(character for character in text if character.isprintable() or character in "\n\t")


def parse_response(payload):
    if not isinstance(payload, dict):
        raise ValueError("Unexpected response format; no raw response displayed.")
    usage = payload.get("usage")
    cost = usage.get("cost") if isinstance(usage, dict) else None
    if isinstance(cost, bool) or not isinstance(cost, (int, float)) or not math.isfinite(cost) or cost < 0:
        cost = None
    result = {name: payload.get(name) if isinstance(payload.get(name), str) else "not reported"
              for name in ("model", "provider", "id")}
    result.update(cost=cost, error=None, text=None)
    choices = payload.get("choices")
    choice = choices[0] if isinstance(choices, list) and choices and isinstance(choices[0], dict) else {}
    result["finish_reason"] = choice.get("finish_reason") if isinstance(choice.get("finish_reason"), str) else "not reported"
    if result["finish_reason"] != "stop":
        result["error"] = "No normally finished answer. Usage may still be charged; no retry."
        return result
    message = choice.get("message")
    content = message.get("content") if isinstance(message, dict) else None
    try:
        decoded = json.loads(content) if isinstance(content, str) else None
    except (ValueError, TypeError):
        decoded = None
    translations = decoded.get("translations") if isinstance(decoded, dict) else None
    if (not isinstance(decoded, dict) or set(decoded) != {"translations"}
            or not isinstance(translations, dict) or set(translations) != {"term-reference"}
            or not isinstance(translations["term-reference"], str) or not translations["term-reference"].strip()):
        result["error"] = "Answer did not match the app's exact-ID schema. Usage may still be charged; no retry."
        return result
    result["text"] = translations["term-reference"].strip()
    return result


def send_request(payload, key):
    request = urllib.request.Request(URL, data=json.dumps(payload, ensure_ascii=False).encode("utf-8"), headers={
        "Authorization": f"Bearer {key}", "Content-Type": "application/json",
        "Accept": "application/json", "User-Agent": "ConversationCompanion-ManualPromptComparison/1",
    }, method="POST")
    opener = urllib.request.build_opener(NoRedirects())
    started = time.perf_counter()
    with opener.open(request, timeout=30) as response:
        raw = response.read(MAX_BYTES + 1)
    elapsed = time.perf_counter() - started
    if len(raw) > MAX_BYTES:
        raise ValueError("Response too large; no raw response displayed.")
    result = parse_response(json.loads(raw))
    result["elapsed"] = elapsed
    return result


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--send", action="store_true", help="Ask to send exactly two potentially paid text requests")
    parser.add_argument("--provider", help="Optional exact OpenRouter provider name/tag; no fallback for either call")
    parser.add_argument("--show-requests", action="store_true", help="Display both credential-free request payloads")
    parser.add_argument("--case", choices=tuple(CASES), default="term-reference", help="Select the fixed Mandarin input (default: term-reference)")
    args = parser.parse_args(argv)
    try:
        requests = load_requests(args.provider, args.case)
    except (OSError, ValueError, KeyError, TypeError):
        print("Could not validate comparison fixtures. Update the repository; no requests sent.")
        return 1
    source = json.loads(requests[0]["messages"][1]["content"])["segments"][0]["mandarin"]
    print("MANUAL PROMPT COMPARISON — no automatic grading")
    print("Case: " + args.case + " — typed text goes directly to translation; speech recognition is bypassed")
    print("Mandarin: " + source)
    print("Model: " + requests[0]["model"])
    print("Before: original v0.9.5 instructions. After: general v0.9.6 instructions.")
    print("Same source, model, batch schema, reasoning setting, temperature and 1000-token ceiling.")
    print("Provider: " + (safe_text(args.provider) + " (fallback disabled)" if args.provider else "automatic routing; providers may differ"))
    if args.show_requests:
        for label, request in zip(("BEFORE", "AFTER"), requests):
            print(label + " REQUEST\n" + json.dumps(request, ensure_ascii=False, indent=2))
    if not args.send:
        print("Offline preview only. No key read, audio captured or API request sent.")
        command = ["python3", "Tools/compare_translation.py", "--case", args.case, "--send"]
        if args.provider:
            command.extend(["--provider", args.provider])
        print("To send: " + shlex.join(command))
        print("Optionally add --provider with an exact provider name/tag from Activity for a tighter comparison.")
        return 0
    print("This sends only the displayed Mandarin excerpt and the two prompts to OpenRouter/model providers.")
    print("Up to TWO paid requests, sequentially. Each has a 1000-token output ceiling, not a dollar cap.")
    print("No retries. If the first request fails, the second is not sent. Results are printed, not saved.")
    try:
        if input("Send these two requests? [y/N]: ").strip().lower() != "y":
            print("Cancelled. No key read or request sent.")
            return 0
        key = load_key(TOOLS / ".env", dict(os.environ))
    except (EOFError, KeyboardInterrupt):
        print("\nCancelled.")
        return 0
    except (OSError, ValueError, UnicodeError):
        print("Cannot load the local key. Check Tools/.env locally; do not share it.")
        return 1
    results = []
    for label, request in zip(("BEFORE", "AFTER"), requests):
        try:
            result = send_request(request, key)
        except urllib.error.HTTPError as error:
            print(f"{label}: HTTP {error.code}. Stopped; no retry. Check Activity; cost is unreported here.")
            return 1
        except (urllib.error.URLError, TimeoutError, OSError, ValueError, UnicodeError):
            print(f"{label}: request/response failed. Stopped; it may still be charged. No raw error body or retry.")
            return 1
        print("\n" + label)
        for field in ("model", "provider", "id", "finish_reason"):
            print(field + ": " + safe_text(result[field], key))
        print(f"Request elapsed: {result['elapsed']:.2f} s (not voice-to-caption latency)")
        print(f"Reported cost: ${result['cost']:.8f}" if result["cost"] is not None else "Cost not reported; check Activity.")
        if result["error"]:
            print(result["error"])
            return 1
        print("ENGLISH\n" + safe_text(result["text"], key))
        results.append(result)
    if any(result["model"] != requests[0]["model"] for result in results):
        print("\nModel reports do not match the requested model. This does not isolate the prompt change.")
    if results[0]["provider"] != results[1]["provider"] or results[0]["provider"] == "not reported":
        print("\nProviders differ or were not reported. Provider effects are not controlled in this pair.")
    print("\nReview: " + CASES[args.case]["review"])
    print("Both may fail or be equivalent. One pair is preliminary; output can vary even at temperature zero.")
    print("This is a short development excerpt. No automatic quality score is assigned.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
