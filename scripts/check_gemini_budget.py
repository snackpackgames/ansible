#!/usr/bin/env python3
"""Pre-flight check for the Google AI Studio monthly spending cap.

Sends a one-output-token request to the cheapest model we use. If the project is
over its spending cap, writes `available=false` to `$GITHUB_OUTPUT` and emits a
warning, so the scheduled job skips instead of failing. Nothing is remembered
between runs: work resumes on the first run after the cap resets or is raised.

Only the spending cap skips a run. Any other error (ordinary rate limit, bad key,
outage) fails open, so the real run surfaces it as a failure.

Usage:
  GEMINI_API_KEY=... python3 scripts/check_gemini_budget.py
"""

from __future__ import annotations

import json
import os
import sys
import urllib.error
import urllib.request

GEMINI_BASE_URL = os.environ.get(
    "GEMINI_API_BASE_URL", "https://generativelanguage.googleapis.com/v1beta"
)
PROBE_MODEL = "gemini-3.5-flash-lite"
SPEND_URL = "https://aistudio.google.com/spend"


def is_spending_cap_error(status: int, body: str) -> bool:
    """True for the spending-cap 429.

    Its error code (`too_many_requests`) is not specific to the cap, so the
    message text is the only thing that tells it from an ordinary rate limit.
    """
    return status == 429 and "spending cap" in body.lower()


def probe(api_key: str) -> tuple[bool, str]:
    """Return (available, detail)."""
    req = urllib.request.Request(
        f"{GEMINI_BASE_URL.rstrip('/')}/models/{PROBE_MODEL}:generateContent",
        data=json.dumps({
            "contents": [{"role": "user", "parts": [{"text": "ping"}]}],
            "generationConfig": {"maxOutputTokens": 1},
        }).encode("utf-8"),
        method="POST",
        headers={"Content-Type": "application/json", "x-goog-api-key": api_key},
    )
    try:
        with urllib.request.urlopen(req, timeout=30):
            return True, "Gemini API is available"
    except urllib.error.HTTPError as err:
        body = err.read().decode("utf-8", errors="replace")
        if is_spending_cap_error(err.code, body):
            return False, "Google AI Studio monthly spending cap reached"
        return True, f"probe got HTTP {err.code}, not the spending cap; failing open"
    except OSError as err:
        return True, f"probe failed ({err}); failing open"


def main() -> int:
    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if api_key:
        available, detail = probe(api_key)
    else:
        available, detail = True, "GEMINI_API_KEY is not set; failing open"

    if available:
        print(f"Gemini budget check: {detail}")
    else:
        message = f"{detail}. Skipping this run; raise the cap at {SPEND_URL} to resume sooner."
        print(f"::warning title=Gemini spending cap reached::{message}")
        summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
        if summary_path:
            with open(summary_path, "a", encoding="utf-8") as handle:
                handle.write(f"### Skipped: Gemini spending cap reached\n\n{message}\n")

    out_path = os.environ.get("GITHUB_OUTPUT")
    if out_path:
        with open(out_path, "a", encoding="utf-8") as handle:
            handle.write(f"available={'true' if available else 'false'}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
