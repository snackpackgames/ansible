#!/usr/bin/env bash
# Stop hook: CI's rustfmt gate, when this branch changed the simulation core.
#
# When Claude tries to end its turn, this runs `cargo fmt --check` if a .rs
# file under sim-core/ changed. On a failure it exits 2: Claude Code then sends stderr back to
# Claude, which keeps working until they pass. Claude Code stops honouring the
# block after eight in a row.
#
# Clippy, go vet and the test suites are slower (and gofmt isn't a CI gate); scripts/test.sh and CI still
# run them. A missing toolchain skips its check rather than blocking.

set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$root" || exit 0
cat >/dev/null # hook input; not needed

base="$(git merge-base HEAD origin/master 2>/dev/null || git rev-parse HEAD 2>/dev/null)" || exit 0
changed="$(
	{
		git diff --name-only --diff-filter=ACMR "$base" --
		git ls-files --others --exclude-standard
	} | sort -u
)"
[ -n "$changed" ] || exit 0

failed=()

if grep -qE '^sim-core/.*\.rs$' <<<"$changed" && command -v cargo >/dev/null 2>&1; then
	cargo fmt --manifest-path sim-core/Cargo.toml --all -- --check >&2 ||
		failed+=("cargo fmt (run cargo fmt --manifest-path sim-core/Cargo.toml --all)")
fi

if [ "${#failed[@]}" -gt 0 ]; then
	echo "Not done yet: these gates fail on files this branch changed: ${failed[*]}." >&2
	echo "Fix them, then finish. bash scripts/test.sh and CI run the full suite." >&2
	exit 2
fi
exit 0
