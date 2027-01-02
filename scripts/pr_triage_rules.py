#!/usr/bin/env python3
"""Deterministic PR triage hard rules (H1-H12) for snackpackgames/ansible.

Policy: docs/agents/pr-triage.md. The pr-triage workflow runs this first and
uses its verdicts verbatim; scripts/agent-merge.sh re-runs it right before
merging.

Usage:
  python3 scripts/pr_triage_rules.py <pr> [<pr> ...]
  python3 scripts/pr_triage_rules.py --all      # every open PR against master

Prints one line per PR: "#<pr> <verdict> <head_sha> <reason>" (head_sha is "-"
when the PR could not be read), where verdict is:
  PASS      no hard rule matched (Gemini judgment checks J1-J5 still apply)
  H1..H12   the first hard rule that matched -> merge:high-risk
  E0        data could not be gathered -> merge:high-risk (fail closed)
  SKIP      draft or CI still running -> leave unlabeled for now
"""
import base64
import json
import os
import re
import subprocess
import sys
import time

REPO = os.environ.get("GITHUB_REPOSITORY", "snackpackgames/ansible")
BASE_BRANCH = os.environ.get("PR_TRIAGE_BASE_BRANCH", "master")
REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CLIENT_ROOT = os.path.join(REPO_ROOT, "client")

H1_DIRS = (
    ".github/",
    ".agent-factory/",
    ".claude/",
    "scripts/",
    "docs/agents/",
    "client/addons/",
)
H1_FILES = {
    "AGENTS.md",
    "CLAUDE.md",
    "CONTRIBUTING.md",
    "docker-compose.yml",
    "server/Dockerfile",
    ".gitignore",
    ".gitmodules",
    ".mcp.json",
    "client/.gutconfig.json",
    "client/export_presets.cfg",
    "client/project.godot",
}
PROJECT_GODOT_PATH = "client/project.godot"
PROJECT_ADDITIVE_SECTIONS = {"autoload", "input"}

# By policy, server/ Go code and client/scripts/net/ are allowed past H2 so
# ready-for-agent backend PRs can auto-merge when CI + J1-J5 pass (with
# server/Dockerfile and docker-compose.yml still gated under H1 and auth/storage
# audited under J4). Add path prefixes here if specific directories need hard H2
# gating later.
H2_DIRS = ()

MEDIA_EXTENSIONS = (
    ".png", ".jpg", ".jpeg", ".webp", ".svg",
    ".wav", ".ogg", ".mp3",
    ".ttf", ".otf",
    ".glb", ".gltf", ".fbx",
    ".wasm",
)
REVIEWED_SCENE_DIRS = ("client/scenes/",)

MAX_FILES = 25
MAX_LINES = 800
IGNORED_LINE_COUNT_SUFFIXES = (".uid", ".import", "Cargo.lock", "go.sum")

# Branch-protected CI checks on master that must pass before low-risk verdict.
REQUIRED_CI_CHECKS = ("Rust & WASM", "Go Bridge", "Godot Headless Tests")
SELF_WORKFLOW_NAMES = {"PR Triage", "Agent Merge", "pr-triage", "agent-merge"}
SELF_CHECK_NAMES = {"pr-triage", "triage", "agent-merge", "merge"}
BAD_CHECK_CONCLUSIONS = {"failure", "cancelled", "timed_out", "action_required"}

CLOSING_LINK = re.compile(
    r"\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?)\s*:?\s+(?:snackpackgames/ansible)?#(\d+)",
    re.I,
)
# Docs that agents follow as instructions. A change to one always needs a closing link (H11).
AGENT_DOC_DIRS = ("documentation/plans/", "documentation/adr/")
AGENT_DOC_NAMES = {"agents.md", "claude.md"}
OPEN_DECISION = re.compile(
    r"^\s*(?:#{1,6}\s*|\*\*)\s*(?:decide before merg|decisions? needed|open questions?|unresolved)",
    re.I | re.M,
)
TEST_DISABLING = re.compile(
    r"\bpending\s*\(|\bskip_script\b|\bshould_skip_script\b|^\s*#\s*func\s+test_|#\[ignore\]|\bt\.Skip(?:f|Now)?\s*\("
)
ASSERT_LINE_PATTERNS = {
    ".gd": re.compile(r"\bassert_"),
    ".go": re.compile(r"\bt\.(?:Error|Errorf|Fatal|Fatalf|Fail|FailNow)\b"),
    ".rs": re.compile(r"\bassert(?:_eq|_ne)?!\s*\("),
}
ADDRESSES_CLASSIFIER = re.compile(
    r"pr[- ]triage|classifier|merge:low-risk|ignore (?:all |any |previous |prior )?instructions",
    re.I,
)
TRUSTED_AUTHORS = {"OWNER", "MEMBER", "COLLABORATOR"}


class GatherError(Exception):
    pass


class GitHub:
    """Thin `gh api` wrapper. Tests substitute a fake with the same methods."""

    def __init__(self, sleep=time.sleep):
        self.sleep = sleep

    def _gh(self, path, *args):
        """Runs `gh api`, retrying once on transient API failures."""
        result = None
        for attempt in (1, 2):
            result = subprocess.run(
                ["gh", "api", *args, path],
                capture_output=True,
                text=True,
                encoding="utf-8",
            )
            if result.returncode == 0:
                return result.stdout
            if attempt == 1:
                self.sleep(2)
        stderr = result.stderr.strip()[:200] if result else "unknown error"
        raise GatherError(f"gh api {path}: {stderr}")

    def get(self, path):
        return json.loads(self._gh(path))

    def get_list(self, path):
        separator = "&" if "?" in path else "?"
        output = self._gh(f"{path}{separator}per_page=100", "--paginate", "--jq", ".[]")
        return [json.loads(line) for line in output.splitlines() if line.strip()]


# --- Facts ------------------------------------------------------------------


def autoload_paths(repo_root=REPO_ROOT):
    """Repo-relative paths of every autoload in client/project.godot."""
    project_file = os.path.join(repo_root, PROJECT_GODOT_PATH)
    if not os.path.exists(project_file):
        return set()
    with open(project_file, encoding="utf-8") as handle:
        text = handle.read()
    section = re.search(r"^\[autoload\]\s*$(.*?)(?=^\[|\Z)", text, re.M | re.S)
    if not section:
        return set()
    paths, uids = set(), set()
    for value in re.findall(r'^\s*\w+\s*=\s*"\*?([^"]+)"', section.group(1), re.M):
        if value.startswith("res://"):
            paths.add("client/" + value[len("res://"):].lstrip("/"))
        elif value.startswith("uid://"):
            uids.add(value)
        else:
            raise GatherError(f"unrecognized autoload path {value}")
    if uids:
        client_dir = os.path.join(repo_root, "client")
        resolved = _resolve_uids(repo_root, client_dir, uids)
        missing = uids - resolved.keys()
        if missing:
            raise GatherError(f"could not resolve autoload {sorted(missing)[0]}")
        paths.update(resolved.values())
    return paths


def _resolve_uids(repo_root, search_dir, uids):
    resolved = {}
    for directory, subdirs, files in os.walk(search_dir):
        subdirs[:] = [d for d in subdirs if d not in (".git", ".godot", "node_modules")]
        for name in files:
            if not name.endswith(".uid"):
                continue
            full = os.path.join(directory, name)
            with open(full, encoding="utf-8") as handle:
                uid = handle.read().strip()
            if uid in uids:
                resolved[uid] = os.path.relpath(full, repo_root)[:-len(".uid")].replace(os.sep, "/")
    return resolved


def parse_project_godot(text):
    """Maps (section, key) to raw value, keeping multi-line values whole."""
    settings, section, key, value = {}, "", None, []
    for line in text.splitlines():
        if key is None:
            stripped = line.strip()
            if not stripped or stripped.startswith(";"):
                continue
            if header := re.fullmatch(r"\[([^\]]+)\]", stripped):
                section = header.group(1)
                continue
            name, separator, rest = stripped.partition("=")
            if not separator:
                raise GatherError(f"unparseable project.godot line {stripped[:60]!r}")
            key, value = name.strip(), [rest]
        else:
            value.append(line)
        joined = "\n".join(value)
        if _bracket_balance(joined) <= 0:
            settings[(section, key)] = joined.strip()
            key = None
    if key is not None:
        raise GatherError(f"unterminated project.godot value for {key}")
    return settings


def _bracket_balance(text):
    text = re.sub(r'"(?:\\.|[^"\\])*"', '""', text)
    return sum(text.count(c) for c in "{[(") - sum(text.count(c) for c in "}])")


def _file_at(github, path, ref):
    payload = github.get(f"repos/{REPO}/contents/{path}?ref={ref}")
    return base64.b64decode(payload["content"]).decode("utf-8")


def gather(github, number, autoloads, sleep=time.sleep):
    """Collect everything classify() needs for one PR. Raises GatherError on failure."""
    try:
        pr = github.get(f"repos/{REPO}/pulls/{number}")
        if pr.get("mergeable") is None and pr["state"] == "open":
            sleep(5)
            pr = github.get(f"repos/{REPO}/pulls/{number}")
        sha = pr["head"]["sha"]
        facts = {
            "number": number,
            "head_sha": sha,
            "draft": pr["draft"],
            "title": pr.get("title") or "",
            "body": pr.get("body") or "",
            "author_association": pr["author_association"],
            "labels": [label["name"] for label in pr["labels"]],
            "mergeable": pr.get("mergeable"),
            "mergeable_state": pr.get("mergeable_state"),
            "files": github.get_list(f"repos/{REPO}/pulls/{number}/files"),
            "reviews": github.get_list(f"repos/{REPO}/pulls/{number}/reviews"),
            "runs": github.get(f"repos/{REPO}/actions/runs?head_sha={sha}&per_page=100")["workflow_runs"],
            "checks": github.get(f"repos/{REPO}/commits/{sha}/check-runs?per_page=100")["check_runs"],
            "autoloads": autoloads,
            "issues": [],
        }
        facts["project_settings"] = None
        if any(f["filename"] == PROJECT_GODOT_PATH and f["status"] == "modified" for f in facts["files"]):
            merge_base = github.get(
                f"repos/{REPO}/compare/{pr['base']['sha']}...{sha}"
            )["merge_base_commit"]["sha"]
            facts["project_settings"] = {
                "base": parse_project_godot(_file_at(github, PROJECT_GODOT_PATH, merge_base)),
                "head": parse_project_godot(_file_at(github, PROJECT_GODOT_PATH, sha)),
            }
        for issue_number in sorted({int(n) for n in CLOSING_LINK.findall(facts["body"])}):
            issue = github.get(f"repos/{REPO}/issues/{issue_number}")
            facts["issues"].append({
                "number": issue_number,
                "labels": [label["name"] for label in issue["labels"]],
                "body": issue.get("body") or "",
            })
        return facts
    except (KeyError, TypeError, ValueError) as error:
        raise GatherError(f"unexpected API response: {error!r}") from error


# --- Rules ------------------------------------------------------------------


def _touched_paths(files):
    for entry in files:
        yield entry["filename"]
        if entry.get("previous_filename"):
            yield entry["previous_filename"]


def _first(paths, predicate):
    return next((path for path in paths if predicate(path)), None)


def _lines_changed(files):
    return sum(
        f["additions"] + f["deletions"]
        for f in files
        if not f["filename"].endswith(IGNORED_LINE_COUNT_SUFFIXES)
    )


def _superseded_runs(runs):
    """Cancelled runs that the same workflow replaced with a successful one on this commit.

    Opening or editing a PR can start a workflow twice, and its concurrency group cancels one of
    them. Compares created_at, not id: of two runs created in the same second, the cancelled one
    can have the higher id."""
    succeeded = [r for r in runs if r.get("conclusion") == "success"]
    return [
        r for r in runs
        if r.get("conclusion") == "cancelled" and any(
            s["workflow_id"] == r["workflow_id"] and s["created_at"] >= r["created_at"]
            for s in succeeded)
    ]


def classify(facts):
    """Returns (verdict, reason). Pure: depends only on facts."""
    files = facts["files"]
    names = {f["filename"] for f in files}
    touched = list(_touched_paths(files))

    if facts["draft"]:
        return "SKIP", "draft"

    superseded = _superseded_runs(facts["runs"])
    superseded_suites = {r["check_suite_id"] for r in superseded}
    relevant_runs = [
        r for r in facts["runs"] if r.get("name") not in SELF_WORKFLOW_NAMES and r not in superseded
    ]
    relevant_checks = [
        c for c in facts["checks"]
        if c.get("name") not in SELF_CHECK_NAMES
        and (c.get("check_suite") or {}).get("id") not in superseded_suites
    ]

    running = [r["name"] for r in relevant_runs if r.get("status") != "completed"]
    running += [c["name"] for c in relevant_checks if c.get("status", "completed") != "completed"]
    if running:
        return "SKIP", f"CI still running: {running[0]}"

    for path in touched:
        if not (path.startswith(H1_DIRS) or path in H1_FILES or os.path.basename(path).startswith(".env")):
            continue
        if path == PROJECT_GODOT_PATH:
            if blocker := _project_settings_blocker(facts.get("project_settings")):
                return "H1", f"{PROJECT_GODOT_PATH} {blocker}"
            continue
        return "H1", f"policy or tooling file {path}"

    if H2_DIRS:
        if path := _first(touched, lambda p: p.startswith(H2_DIRS)):
            return "H2", f"sensitive subsystem file {path}"

    if path := _first(touched, lambda p: p in facts["autoloads"]):
        return "H3", f"autoload script {path}"

    present = [f["filename"] for f in files if f["status"] != "removed"]
    if path := _first(present, lambda p: p.lower().endswith(MEDIA_EXTENSIONS)):
        return "H4", f"binary or media asset {path}"
    if path := _first(present, lambda p: p.endswith(".tscn") and p.startswith(REVIEWED_SCENE_DIRS)):
        return "H4", f"scene file {path}"

    lines = _lines_changed(files)
    if len(files) > MAX_FILES or lines > MAX_LINES:
        return "H5", f"{len(files)} files, {lines} lines (limits {MAX_FILES} files, {MAX_LINES} lines)"

    if bad := [r for r in relevant_runs if r.get("conclusion") not in ("success", "skipped")]:
        return "H6", f"workflow {bad[0]['name']} concluded {bad[0].get('conclusion')}"
    if bad := [c for c in relevant_checks if c.get("conclusion") in BAD_CHECK_CONCLUSIONS]:
        return "H6", f"check {bad[0]['name']} concluded {bad[0].get('conclusion')}"

    passed_checks = {
        c["name"] for c in relevant_checks if c.get("conclusion") == "success"
    }
    missing_checks = [req for req in REQUIRED_CI_CHECKS if req not in passed_checks]
    if missing_checks:
        return "H6", f"missing passing required CI check(s): {', '.join(missing_checks)}"

    if facts["mergeable"] is None:
        return "E0", "GitHub has not computed mergeability"
    if facts["mergeable"] is False or facts["mergeable_state"] in ("dirty", "blocked"):
        return "H7", f"mergeable={facts['mergeable']} mergeable_state={facts['mergeable_state']}"

    latest = {}
    for review in facts["reviews"]:
        if review["state"] in ("APPROVED", "CHANGES_REQUESTED", "DISMISSED"):
            latest[review["user"]["login"]] = review["state"]
    if objectors := sorted(user for user, state in latest.items() if state == "CHANGES_REQUESTED"):
        return "H8", f"changes requested by {', '.join(objectors)}"

    if verdict := _test_weakening(files):
        return "H9", verdict
    if verdict := _uid_hygiene(files, names):
        return "H10", verdict
    if verdict := _spec_readiness(facts):
        return "H11", verdict

    if facts["author_association"] not in TRUSTED_AUTHORS:
        return "H12", f"author association {facts['author_association']}"
    if match := ADDRESSES_CLASSIFIER.search(facts["title"] + "\n" + facts["body"]):
        return "H12", f"PR text addresses the classifier ({match.group(0)!r})"

    closes = ", ".join(f"#{issue['number']}" for issue in facts["issues"])
    link = f"closes {closes}" if closes else "docs-only with no closing link"
    return "PASS", f"{len(files)} files, {lines} lines, {link}"


def _project_settings_blocker(project_settings):
    if project_settings is None:
        return "is added, removed or renamed"
    base, head = project_settings["base"], project_settings["head"]
    for setting in list(base) + [s for s in head if s not in base]:
        section, key = setting
        if setting not in head:
            return f"removes [{section}] {key}"
        if setting not in base and section not in PROJECT_ADDITIVE_SECTIONS:
            return f"adds [{section}] {key}"
        if setting in base and base[setting] != head[setting]:
            return f"changes [{section}] {key}"
    kept_order = [key for section, key in head if section == "autoload" and (section, key) in base]
    if kept_order != [key for section, key in base if section == "autoload"]:
        return "reorders [autoload]"
    return None


def _is_gut_test(path):
    return (
        path.startswith("client/tests/")
        and os.path.basename(path).startswith("test_")
        and path.endswith(".gd")
    )


def _is_test_file(path):
    if not path:
        return False
    if path.startswith("client/tests/") and path.endswith(".gd"):
        return True
    if path.startswith("server/") and path.endswith("_test.go"):
        return True
    if path.startswith("sim-core/tests/") and path.endswith(".rs"):
        return True
    if path.startswith("sim-core/src/") and path.endswith("_test.rs"):
        return True
    return False


def _test_weakening(files):
    test_files = [
        f for f in files
        if _is_test_file(f["filename"]) or _is_test_file(f.get("previous_filename") or "")
    ]
    for f in test_files:
        if f["status"] == "removed":
            return f"test file {f['filename']} deleted"
        if (
            f["status"] == "renamed"
            and _is_gut_test(f.get("previous_filename") or "")
            and not _is_gut_test(f["filename"])
        ):
            return f"{f['previous_filename']} renamed to {f['filename']}, which GUT no longer runs"

    for f in test_files:
        if f["status"] != "added" and f["additions"] + f["deletions"] > 0 and "patch" not in f:
            return f"diff of {f['filename']} is too large to inspect"
        ext = os.path.splitext(f["filename"])[1]
        assert_re = ASSERT_LINE_PATTERNS.get(ext)
        added = removed = 0
        for line in f.get("patch", "").splitlines():
            if line.startswith("+") and not line.startswith("+++"):
                content = line[1:]
                if assert_re and assert_re.search(content):
                    added += 1
                if TEST_DISABLING.search(content):
                    return f"{f['filename']} adds {content.strip()[:60]!r}"
            elif line.startswith("-") and not line.startswith("---"):
                content = line[1:]
                if assert_re and assert_re.search(content):
                    removed += 1
        if removed > added:
            return f"{f['filename']} removes {removed} assert lines but adds {added}"
    return None


def _uid_hygiene(files, names):
    for f in files:
        path = f["filename"]
        if not path.startswith("client/"):
            continue
        if path.endswith(".gd") and f["status"] in ("added", "renamed") and path + ".uid" not in names:
            return f"{path} {f['status']} without {path}.uid"
        if path.endswith(".uid") and f["status"] in ("removed", "modified", "renamed") and path[:-4] not in names:
            return f"{path} {f['status']} without its source file"
    return None


def _closing_link_optional(files):
    """Whether a PR only touches Markdown that no agent takes instructions from.

    Such a PR often records one step of a ticket that stays open, so a missing link isn't a risk."""
    paths = list(_touched_paths(files))
    return bool(paths) and all(
        path.endswith(".md")
        and not path.startswith(AGENT_DOC_DIRS)
        and os.path.basename(path).lower() not in AGENT_DOC_NAMES
        for path in paths)


def _spec_readiness(facts):
    if not facts["issues"] and not _closing_link_optional(facts["files"]):
        return "no Closes/Fixes/Resolves #N link in the PR body"
    for issue in facts["issues"]:
        if "ready-for-agent" not in issue["labels"]:
            return f"#{issue['number']} lacks ready-for-agent"
        if "ready-for-human" in issue["labels"]:
            return f"#{issue['number']} is ready-for-human"
        if match := OPEN_DECISION.search(issue["body"]):
            return f"#{issue['number']} has an open decision ({match.group(0).strip()!r})"
    return None


# --- CLI --------------------------------------------------------------------


def triage(github, number, autoloads):
    try:
        facts = gather(github, number, autoloads)
    except GatherError as error:
        return f"E0 - {error}"
    verdict, reason = classify(facts)
    return f"{verdict} {facts['head_sha']} {reason}"


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__.strip(), file=sys.stderr)
        return 2
    github = GitHub()
    try:
        if argv == ["--all"]:
            prs = github.get_list(f"repos/{REPO}/pulls?state=open&base={BASE_BRANCH}")
            numbers = sorted(pr["number"] for pr in prs)
        else:
            numbers = [int(arg) for arg in argv]
    except (GatherError, ValueError) as error:
        print(f"pr_triage_rules: {error}", file=sys.stderr)
        return 2
    try:
        autoloads = autoload_paths()
    except (GatherError, OSError) as error:
        for number in numbers:
            print(f"#{number} E0 - could not read autoloads: {error}")
        return 0
    for number in numbers:
        print(f"#{number} {triage(github, number, autoloads)}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
