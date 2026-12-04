#!/usr/bin/env python3
"""Zero-cost GitHub Actions pre-flight queue check for Agent Factory automations.

Checks whether at least one eligible open, unassigned, unblocked issue exists
before spinning up a Gemini Managed Agent interaction, so idle scheduled nights
cost $0.00.

Usage:
  python3 scripts/check_factory_queue.py --automation implement [--repo snackpackgames/ansible]
  python3 scripts/check_factory_queue.py --automation wayfinding [--repo snackpackgames/ansible]

Writes `has_work=true|false` and `eligible_count=<n>` to `$GITHUB_OUTPUT` when set.
Always exits 0 unless `--fail-on-empty` is passed; transient GitHub API errors
fail open (`has_work=true`) so temporary outages do not silently suppress runs.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from typing import Callable

IMPLEMENT_LABELS = ("ready-for-agent",)
WAYFINDING_LABELS = (
    "wayfinder:grilling",
    "wayfinder:research",
    "wayfinder:prototype",
)

CLOSING_ISSUE_RE = re.compile(
    r"\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?)\s+#(\d+)\b",
    re.IGNORECASE,
)
BRANCH_ISSUE_RE = re.compile(r"^(?:feat|fix|chore|docs|refactor)/(\d+)(?:[-_/]|$)")


def _gh_json(args: list[str]) -> object:
    proc = subprocess.run(
        ["gh", *args],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"gh {' '.join(args)} failed (exit {proc.returncode}): {proc.stderr.strip()}"
        )
    raw = proc.stdout.strip()
    if not raw:
        return []
    return json.loads(raw)


def extract_linked_pr_issues(open_prs: list[dict]) -> set[int]:
    """Return issue numbers already targeted by an open PR body or branch name."""
    linked: set[int] = set()
    for pr in open_prs:
        body = pr.get("body") or ""
        for match in CLOSING_ISSUE_RE.finditer(body):
            linked.add(int(match.group(1)))
        head_ref = pr.get("headRefName") or ""
        branch_match = BRANCH_ISSUE_RE.match(head_ref)
        if branch_match:
            linked.add(int(branch_match.group(1)))
    return linked


def is_issue_unblocked(blockers: list[dict]) -> bool:
    """Return True if every native `blocked_by` dependency is closed (or none exist)."""
    for dep in blockers:
        state = str(dep.get("state", "")).lower()
        if state != "closed":
            return False
    return True


def find_eligible_issues(
    automation: str,
    open_issues: list[dict],
    open_prs: list[dict],
    fetch_blockers: Callable[[int], list[dict]],
) -> list[int]:
    """Return sorted issue numbers eligible for the given automation."""
    if automation == "implement":
        required_labels = set(IMPLEMENT_LABELS)
        linked_pr_issues = extract_linked_pr_issues(open_prs)
    elif automation == "wayfinding":
        required_labels = set(WAYFINDING_LABELS)
        linked_pr_issues = set()
    else:
        raise ValueError(f"unsupported automation: {automation!r}")

    candidates: list[int] = []
    for issue in open_issues:
        # Ignore pull requests if returned by REST issues endpoint.
        if "pull_request" in issue:
            continue
        if str(issue.get("state", "open")).lower() != "open":
            continue
        assignees = issue.get("assignees") or []
        if len(assignees) > 0:
            continue
        label_names = {
            (lbl.get("name") if isinstance(lbl, dict) else str(lbl))
            for lbl in (issue.get("labels") or [])
        }
        if not (label_names & required_labels):
            continue
        number = int(issue["number"])
        if number in linked_pr_issues:
            continue
        candidates.append(number)

    eligible: list[int] = []
    for number in sorted(candidates):
        blockers = fetch_blockers(number)
        if is_issue_unblocked(blockers):
            eligible.append(number)
    return eligible


def _fetch_open_issues_by_labels(repo: str, labels: tuple[str, ...]) -> list[dict]:
    seen: dict[int, dict] = {}
    for label in labels:
        items = _gh_json(
            [
                "issue",
                "list",
                "-R",
                repo,
                "--state",
                "open",
                "--label",
                label,
                "--limit",
                "100",
                "--json",
                "number,state,assignees,labels",
            ]
        )
        assert isinstance(items, list)
        for item in items:
            seen[int(item["number"])] = item
    return list(seen.values())


def _fetch_open_prs(repo: str) -> list[dict]:
    items = _gh_json(
        [
            "pr",
            "list",
            "-R",
            repo,
            "--state",
            "open",
            "--limit",
            "100",
            "--json",
            "number,headRefName,body",
        ]
    )
    assert isinstance(items, list)
    return items


def _fetch_blockers(repo: str, issue_number: int) -> list[dict]:
    try:
        items = _gh_json(
            [
                "api",
                f"repos/{repo}/issues/{issue_number}/dependencies/blocked_by",
            ]
        )
        return items if isinstance(items, list) else []
    except RuntimeError as exc:
        # 404 or unsupported dependencies endpoint -> treat as unblocked (fail open).
        if "HTTP 404" in str(exc) or "Not Found" in str(exc):
            return []
        raise


def _write_github_output(has_work: bool, eligible: list[int]) -> None:
    out_path = os.environ.get("GITHUB_OUTPUT")
    if not out_path:
        return
    with open(out_path, "a", encoding="utf-8") as handle:
        handle.write(f"has_work={'true' if has_work else 'false'}\n")
        handle.write(f"eligible_count={len(eligible)}\n")
        handle.write(f"eligible_issues={','.join(str(n) for n in eligible)}\n")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--automation",
        required=True,
        choices=("implement", "wayfinding"),
        help="Automation queue to inspect",
    )
    parser.add_argument(
        "--repo",
        default=os.environ.get("GITHUB_REPOSITORY", "snackpackgames/ansible"),
        help="GitHub repository in owner/name format",
    )
    parser.add_argument(
        "--fail-on-empty",
        action="store_true",
        help="Exit non-zero when no eligible work is found",
    )
    args = parser.parse_args(argv)

    labels = IMPLEMENT_LABELS if args.automation == "implement" else WAYFINDING_LABELS
    try:
        open_issues = _fetch_open_issues_by_labels(args.repo, labels)
        open_prs = _fetch_open_prs(args.repo) if args.automation == "implement" else []
        eligible = find_eligible_issues(
            args.automation,
            open_issues,
            open_prs,
            lambda num: _fetch_blockers(args.repo, num),
        )
    except Exception as exc:  # noqa: BLE001 — fail open on transient API errors
        print(
            f"Pre-flight queue check warning ({args.automation}): {exc}; "
            "failing open (has_work=true).",
            file=sys.stderr,
        )
        _write_github_output(True, [])
        return 0

    has_work = len(eligible) > 0
    _write_github_output(has_work, eligible)
    if has_work:
        nums = ", ".join(f"#{n}" for n in eligible)
        print(
            f"Pre-flight ({args.automation}): {len(eligible)} eligible issue(s) ready: {nums}"
        )
        return 0

    print(
        f"Pre-flight ({args.automation}): 0 eligible open/unassigned/unblocked issues; "
        "skipping Gemini run ($0.00)."
    )
    return 1 if args.fail_on_empty else 0


if __name__ == "__main__":
    raise SystemExit(main())
