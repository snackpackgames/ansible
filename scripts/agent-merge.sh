#!/usr/bin/env bash
# Deterministic auto-merge for `merge:low-risk` PRs on snackpackgames/ansible.
#
# Uses no LLM and never checks out or executes untrusted PR code. Because
# `master` has branch protection (`strict: true`, requiring Rust & WASM,
# Go Bridge, and Godot Headless Tests), merges go through GitHub's native
# Pull Request Merge API pinned to the exact triaged `head_sha`.
#
# Policy: docs/agents/pr-triage.md
#
# Usage:
#   bash scripts/agent-merge.sh --check <pr>   # evaluate one PR (read-only)
#   bash scripts/agent-merge.sh --run          # merge eligible PRs (respects AGENT_MERGE_ENABLED)
#
# Env:
#   GH_TOKEN            GitHub token with contents/pull-requests/issues write + checks/statuses read
#   GITHUB_REPOSITORY   Default: snackpackgames/ansible
#   PR_TRIAGE_BASE_BRANCH Default: master
#   TRIAGE_ACTOR        Required creator login of `pr-triage` commit status (e.g. snackpack-triage[bot])
#   AGENT_MERGE_ENABLED Must be "true" to actually merge; anything else runs in shadow mode
#   AGENT_MERGE_MAX     Maximum PRs to merge per run (default: 5)
set -euo pipefail

REPO="${GITHUB_REPOSITORY:-snackpackgames/ansible}"
BASE_BRANCH="${PR_TRIAGE_BASE_BRANCH:-master}"
TRIAGE_ACTOR="${TRIAGE_ACTOR:-}"
AGENT_MERGE_ENABLED="${AGENT_MERGE_ENABLED:-false}"
MAX_MERGES="${AGENT_MERGE_MAX:-5}"
LOW_RISK="merge:low-risk"
HIGH_RISK="merge:high-risk"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
	awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0" >&2
	exit 2
}

evaluate() {
	local number="$1" pr sha state draft base mergeable mergeable_state head_ref head_repo labels
	pr=$(gh api "repos/$REPO/pulls/$number" \
		--jq '[.head.sha, .state, (.draft|tostring), .base.ref, (.mergeable|tostring), (.mergeable_state // ""), .head.ref, (.head.repo.full_name // ""), ([.labels[].name]|join(","))] | join("|")') \
		|| { echo "SKIP could not read PR"; return; }
	IFS='|' read -r sha state draft base mergeable mergeable_state head_ref head_repo labels <<<"$pr"

	if [[ "$mergeable" == "null" && "$state" == "open" ]]; then
		sleep 5
		pr=$(gh api "repos/$REPO/pulls/$number" \
			--jq '[.head.sha, .state, (.draft|tostring), .base.ref, (.mergeable|tostring), (.mergeable_state // ""), .head.ref, (.head.repo.full_name // ""), ([.labels[].name]|join(","))] | join("|")') \
			|| { echo "SKIP could not re-read PR"; return; }
		IFS='|' read -r sha state draft base mergeable mergeable_state head_ref head_repo labels <<<"$pr"
	fi

	[[ "$state" == "open" ]] || { echo "SKIP state=$state"; return; }
	[[ "$draft" == "false" ]] || { echo "SKIP draft"; return; }
	[[ "$base" == "$BASE_BRANCH" ]] || { echo "SKIP base=$base (expected $BASE_BRANCH)"; return; }
	[[ ",$labels," == *",$LOW_RISK,"* ]] || { echo "SKIP missing $LOW_RISK label"; return; }
	[[ ",$labels," != *",$HIGH_RISK,"* ]] || { echo "SKIP has $HIGH_RISK label"; return; }

	# Re-run deterministic hard rules H1-H12 on current head SHA right before merging.
	local rules rule_pr rule rule_sha rule_reason
	rules=$(python3 "$SCRIPT_DIR/pr_triage_rules.py" "$number") \
		|| { echo "SKIP hard-rule script failed"; return; }
	read -r rule_pr rule rule_sha rule_reason <<<"$rules"
	[[ "$rule" == "PASS" ]] || { echo "SKIP rules returned $rule: $rule_reason"; return; }
	[[ "$rule_sha" == "$sha" ]] || { echo "SKIP head moved while checking ($rule_sha)"; return; }

	# Require `pr-triage` commit status == success on THIS exact head SHA.
	local triage triage_state triage_creator
	triage=$(gh api "repos/$REPO/commits/$sha/statuses?per_page=100" \
		--jq '([.[] | select(.context == "pr-triage")][0] // {}) | "\(.state // "")|\(.creator.login // "")"') \
		|| { echo "SKIP could not read commit statuses"; return; }
	IFS='|' read -r triage_state triage_creator <<<"$triage"
	[[ "$triage_state" == "success" ]] || { echo "SKIP no pr-triage success status on ${sha:0:7}"; return; }
	if [[ -n "$TRIAGE_ACTOR" && "$triage_creator" != "$TRIAGE_ACTOR" ]]; then
		echo "SKIP pr-triage status by $triage_creator, expected $TRIAGE_ACTOR"; return
	fi

	# Verify no file overlap with base branch since PR branched.
	local files base_files base_count overlap
	files=$(gh api "repos/$REPO/pulls/$number/files?per_page=100" --paginate --jq '.[].filename') \
		|| { echo "SKIP could not read PR files"; return; }
	base_files=$(gh api "repos/$REPO/compare/$sha...$BASE_BRANCH" --jq '.files[].filename') \
		|| { echo "SKIP could not compare with $BASE_BRANCH"; return; }
	base_count=$(grep -c . <<<"$base_files" || true)
	[[ "$base_count" -lt 300 ]] || { echo "SKIP branch is far behind $BASE_BRANCH (300+ files changed); update branch"; return; }
	overlap=$(grep -Fxf <(printf '%s\n' "$files") <<<"$base_files" | head -3 | paste -sd, - || true)
	[[ -z "$overlap" ]] || { echo "SKIP $BASE_BRANCH also changed: $overlap"; return; }

	[[ "$mergeable" == "true" ]] || { echo "SKIP mergeable=$mergeable mergeable_state=$mergeable_state"; return; }
	if [[ "$mergeable_state" == "behind" ]]; then
		echo "BEHIND $sha"
		return
	fi
	if [[ "$mergeable_state" != "clean" ]]; then
		echo "SKIP mergeable_state=$mergeable_state"
		return
	fi

	echo "OK $sha $head_ref $head_repo"
}

run_url="${GITHUB_SERVER_URL:-https://github.com}/$REPO/actions/runs/${GITHUB_RUN_ID:-local}"

case "${1:-}" in
--check)
	[[ -n "${2:-}" ]] || usage
	echo "#$2: $(evaluate "$2")"
	;;

--run)
	echo "agent-merge: scanning $REPO (base=$BASE_BRANCH, enabled=$AGENT_MERGE_ENABLED, max=$MAX_MERGES, actor=${TRIAGE_ACTOR:-any})"
	candidates=$(gh api "repos/$REPO/issues?state=open&labels=$LOW_RISK&per_page=100" --paginate \
		--jq '.[] | select(.pull_request) | .number' | sort -n)
	if [[ -z "$candidates" ]]; then
		echo "No open $LOW_RISK PRs."
		exit 0
	fi

	merged=0
	for number in $candidates; do
		if (( merged >= MAX_MERGES )); then
			echo "#$number: SKIP reached AGENT_MERGE_MAX ($MAX_MERGES)"
			continue
		fi
		verdict=$(evaluate "$number")
		echo "#$number: $verdict"

		if [[ "$verdict" == BEHIND* ]]; then
			behind_sha="${verdict#BEHIND }"
			echo "  #$number is behind $BASE_BRANCH (strict branch protection requires updating branch before merge; sha=${behind_sha:0:7})."
			continue
		fi

		[[ "$verdict" == OK* ]] || continue
		read -r _ sha head_ref head_repo <<<"$verdict"

		if [[ "$AGENT_MERGE_ENABLED" != "true" ]]; then
			echo "  [shadow mode] would squash-merge #$number at ${sha:0:7} into $BASE_BRANCH"
			continue
		fi

		if gh api -X PUT "repos/$REPO/pulls/$number/merge" \
			-f sha="$sha" \
			-f merge_method="squash" >/dev/null; then
			echo "  merged #$number at ${sha:0:7}"
			merged=$((merged + 1))

			# Delete same-repo topic branch (best-effort).
			if [[ "$head_repo" == "$REPO" && -n "$head_ref" && "$head_ref" != "$BASE_BRANCH" ]]; then
				encoded_ref=$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$head_ref")
				gh api -X DELETE "repos/$REPO/git/refs/heads/$encoded_ref" >/dev/null 2>&1 || true
			fi

			body="Merged by \`agent-merge\` at \`${sha:0:7}\` via squash merge after passing all required CI checks, hard rules (H1–H12), and PR triage (J1–J5). [Run]($run_url)"
			gh api -X POST "repos/$REPO/issues/$number/comments" -f body="$body" >/dev/null || true
		else
			echo "  merge API rejected #$number at ${sha:0:7}; leaving open for next cycle"
		fi
	done
	echo "agent-merge: merged $merged PR(s)"
	;;

*)
	usage
	;;
esac
