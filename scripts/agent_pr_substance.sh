#!/usr/bin/env bash
# Fails when the current branch has no substantive change against its base:
# an empty diff, or a diff that only touches documentation.
#
# Guards against hollow agent PRs (see #134 and #138, where the nightly agent
# wrote no code and added a placeholder README so GitHub would accept the PR).
#
# Usage: bash scripts/agent_pr_substance.sh
#   AGENT_PR_BASE  base ref or SHA to compare against (default: origin/master)
#
# Runs in the agent sandbox before pushing, as a `verify` step re-run by
# `agent-factory check-pr`, and directly in .github/workflows/agent-pr-check.yml.
# Listed in guardrails.frozen_paths so an agent PR cannot weaken it.
set -euo pipefail

base_ref="${AGENT_PR_BASE:-origin/master}"
if ! base="$(git merge-base HEAD "$base_ref" 2>/dev/null)"; then
  echo "FAIL: cannot find a merge base between HEAD and '$base_ref'." >&2
  echo "      Fetch the base branch first (git fetch origin master)." >&2
  exit 2
fi

mapfile -t changed < <(git diff --name-only "$base" HEAD)

if [ "${#changed[@]}" -eq 0 ]; then
  echo "FAIL: no changes against $base_ref. Implement the issue before opening a PR," >&2
  echo "      or comment on the issue, unassign yourself, and stop." >&2
  exit 1
fi

substantive=()
for f in "${changed[@]}"; do
  case "$f" in
    *.md | *.txt | LICENSE* | docs/* | documentation/*) ;;
    *) substantive+=("$f") ;;
  esac
done

if [ "${#substantive[@]}" -eq 0 ]; then
  echo "FAIL: only documentation changed against $base_ref:" >&2
  printf '        %s\n' "${changed[@]}" >&2
  echo "      An implementation PR must change code, scenes, tests, or config." >&2
  echo "      Never add placeholder or 'verified' files to make a branch differ from master." >&2
  exit 1
fi

echo "OK: ${#substantive[@]} of ${#changed[@]} changed files are outside documentation."
git diff --stat "$base" HEAD -- "${substantive[@]}" | tail -n 15
