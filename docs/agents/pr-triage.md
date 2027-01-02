# PR Triage & Auto-Merge Policy

This document describes the automated PR risk classifier ([`.github/workflows/pr-triage.yml`](../../.github/workflows/pr-triage.yml)) and deterministic auto-merge workflow ([`.github/workflows/agent-merge.yml`](../../.github/workflows/agent-merge.yml)) for `snackpackgames/ansible`.

Changes to this file or any file under `scripts/`, `.github/`, or `.agent-factory/` match **Rule H1** (`merge:high-risk`), so the policy cannot loosen itself.

## Architecture

1. **Deterministic hard rules first (`scripts/pr_triage_rules.py`, \$0)**: Evaluates rules `H1–H12` in fixed order against GitHub REST API facts and `client/project.godot` on `master`. Any match (`H1–H12` or `E0`) immediately produces `merge:high-risk` with **zero LLM calls**.
2. **Zero-tool structured Gemini judgment second (`scripts/pr_triage_judge.py`)**: Runs **only** on PRs returning `PASS` whose `head_sha` has not yet been triaged. Calls Gemini (`gemini-3.8-flash` by default, structured JSON output, **zero tools**—cannot run shell commands or call GitHub) to evaluate `J1–J5` and prompt-injection attempts. The model can **only escalate `PASS` → `merge:high-risk`**, never downgrade a hard-rule failure. Any API or parse error fails closed to `merge:high-risk` (`E0`), except the Google AI Studio monthly spending cap: the PR is deferred with no label, comment or status (so it can't auto-merge) and retried on later runs.
3. **Deterministic native auto-merge (`scripts/agent-merge.sh`)**: Runs after `pr-triage` succeeds (or via `workflow_dispatch`). Uses **no LLM** and never checks out or executes PR code. Re-runs `scripts/pr_triage_rules.py`, verifies the `pr-triage` commit status (`success`) on the exact current `head_sha` authored by `TRIAGE_ACTOR` (`snackpack-triage[bot]`), verifies no file overlap with `master`, and merges via GitHub's native Pull Request Merge API (`squash`) pinned to `head_sha`, honoring `master`'s branch protection (`strict: true`, requiring `Rust & WASM`, `Go Bridge`, and `Godot Headless Tests`).

## Hard Rules (`H1–H12`)

Implemented in [`scripts/pr_triage_rules.py`](../../scripts/pr_triage_rules.py) and unit-tested in [`scripts/tests/test_pr_triage_rules.py`](../../scripts/tests/test_pr_triage_rules.py).

| Rule | `merge:high-risk` when |
| :--- | :--- |
| `SKIP` | Draft PR, or any non-triage CI workflow / check run on `head_sha` is still running (labels cleared; retried next run). |
| `H1` | Policy, factory, or tooling files: `.github/`, `.agent-factory/`, `.claude/`, `scripts/`, `docs/agents/`, `client/addons/`, `AGENTS.md`, `CLAUDE.md`, `CONTRIBUTING.md`, `docker-compose.yml`, `server/Dockerfile`, `.gitignore`, `.gitmodules`, `.mcp.json`, `client/.gutconfig.json`, `client/export_presets.cfg`, `.env*`, or `client/project.godot` (except purely additive `[autoload]` / `[input]` entries). |
| `H2` | Reserved for hard-gated sensitive directories (currently empty so `ready-for-agent` `server/` and `client/scripts/net/` PRs can auto-merge when CI + `J1–J5` pass; infra files stay gated under `H1` and auth/storage permissions are audited under `J4`). |
| `H3` | Existing Godot autoload script referenced by `client/project.godot`. |
| `H4` | Binary/media assets (`.png`, `.jpg`, `.webp`, `.svg`, `.wav`, `.ogg`, `.mp3`, `.ttf`, `.otf`, `.glb`, `.gltf`, `.fbx`, `.wasm`) or scene files under `client/scenes/*.tscn`. |
| `H5` | More than `25` files or more than `800` changed lines (excluding `.uid`, `.import`, `Cargo.lock`, `go.sum`). |
| `H6` | Any workflow/check failed, or any required branch-protection check (`Rust & WASM`, `Go Bridge`, `Godot Headless Tests`) is not `success` on `head_sha`. A cancelled run is ignored if the same workflow succeeded on `head_sha` in a run created at the same time or later, as when editing a PR restarts `Agent PR Check`. |
| `E0` | GitHub API error or `mergeable` still `null` after retry (fail closed). |
| `H7` | `mergeable` is `false` or `mergeable_state` is `dirty` or `blocked`. |
| `H8` | Any reviewer's latest review is `CHANGES_REQUESTED`. |
| `H9` | Test weakening: deleted test file (`client/tests/`, `server/*_test.go`, `sim-core/tests/`, `sim-core/src/*_test.rs`), renamed GUT test out of `client/tests/test_*.gd`, net loss of assertions in any modified test file, or adding `pending(`, `skip_script`, `should_skip_script`, `#[ignore]`, `t.Skip(`, or commented-out `func test_`. |
| `H10` | Godot `.uid` hygiene under `client/`: `.gd` added/renamed without `.gd.uid`, or `.uid` deleted/modified/renamed without its source file. |
| `H11` | Missing `Closes/Fixes/Resolves #N` in PR body, unless the PR is [docs-only](#docs-only-prs); linked issue lacks `ready-for-agent`, has `ready-for-human`, or contains an open-decision heading (`Decide before merging`, `Open questions`, `Unresolved`). |
| `H12` | Untrusted author (`author_association` not `OWNER`/`MEMBER`/`COLLABORATOR`) or PR title/body addresses the classifier / attempts prompt injection. |

### Docs-Only PRs

A PR that only touches Markdown doesn't need a closing link. It often records one step of a ticket that stays open, such as glossary terms from a grilling session, so use `Refs #N` there. These still need the link, because agents follow them as instructions:

- plans under `documentation/plans/`
- ADRs under `documentation/adr/`
- any `CLAUDE.md` or `AGENTS.md`, at any depth

If the PR does have a closing link, its issue is checked as usual. A prototype write-up that needs feedback should be a draft PR, which triage skips.

## Judgment Checks (`J1–J5`, only for `PASS` PRs)

- **J1 (Scope)**: Changed files match the linked issue's scope and acceptance criteria (for a docs-only PR with no closing link, the PR's own description and the maintainer comments on issues it mentions); no out-of-scope edits or unresolved human decisions.
- **J2 (Tests)**: New/changed behavior has meaningful assertions and edge-case coverage in the matching test suite (`sim-core/`, `server/*_test.go`, `client/tests/test_*.gd`).
- **J3 (No silent regressions)**: No unintended breaking changes to deterministic `sim-core/` battle pipeline invariants, WASM ABI exports/schemas, or client/server contracts.
- **J4 (Security & safety)**: No hardcoded secrets/tokens, `PermissionRead: 0` preserved on server-owned Nakama storage records where required, no SQL/command injection or unsafe `OS.execute` calls, no unrequested autoloads or collision-layer changes.
- **J5 (Plan fidelity)**: Follows referenced ADRs, resolutions, or plans under `documentation/` / `docs/`.

## Labels, Statuses, and Repo Configuration

| Name | Kind | Purpose |
| :--- | :--- | :--- |
| `merge:low-risk` | PR label | Passed `H1–H12` and `J1–J5`; eligible for `agent-merge`. |
| `merge:high-risk` | PR label | Human review required (triage comment names the deciding rule). |
| `pr-triage` (`success`) | Commit status | Posted on exact `head_sha` only for `merge:low-risk`; required by `agent-merge`. |
| `GEMINI_API_KEY` | Repo secret | Gemini API key for `pr_triage_judge.py` (`J1–J5`). |
| `AGENT_MERGE_ENABLED` | Repo variable | `"true"` to auto-merge; anything else runs `agent-merge` in shadow mode. |
| `AGENT_MERGE_MAX` | Repo variable | Maximum PRs merged per run (default `5`). |
| `TRIAGE_ACTOR` | Repo variable | Required commit-status creator login (`snackpack-triage[bot]`). |
| `TRIAGE_APP_ID`, `TRIAGE_APP_PRIVATE_KEY` | Repo secrets | The `snackpack-triage` App (ID 5776200). `pr-triage` runs as it: it can label, comment and post statuses, but can't push. |
| `AGENT_MERGE_APP_ID`, `AGENT_MERGE_APP_PRIVATE_KEY` | Repo secrets | The `snackpack-merge` App (ID 5776197). `agent-merge` runs as it: it can merge, but can't post `pr-triage`. |

## Local Usage (Read-Only)

```bash
python3 scripts/pr_triage_rules.py --all
python3 -m unittest discover -s scripts/tests -v
bash scripts/agent-merge.sh --check <pr-number>
```
