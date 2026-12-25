#!/usr/bin/env bash
# PreToolUse hook: keeps git worktrees out of the repository's own tree.
#
# Godot, the linters and the test runner scan every subdirectory, so a
# worktree nested inside the repo (.worktrees/, .claude/worktrees/) means
# duplicate class_name definitions, double test runs and unlinted files.
# Sibling worktrees (../<repo>-<suffix>) are fine.
#
# Exit 2 blocks the tool call and sends stderr back to Claude as the reason.
# Registered in .claude/settings.json for EnterWorktree (which always nests
# under .claude/worktrees/) and for Bash `git worktree add`.

set -uo pipefail

input="$(cat)"

json_field() { # json_field <jq path> <python expression>
	if command -v jq >/dev/null 2>&1; then
		printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null
	elif command -v python3 >/dev/null 2>&1; then
		printf '%s' "$input" | python3 -I -c "import json,sys
d=json.load(sys.stdin)
v=$2
print(v if v is not None else '')" 2>/dev/null
	fi
}

root="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
sibling="../$(basename "$root")-<suffix>"

block() {
	echo "$1" >&2
	echo "Create a sibling worktree instead: git worktree add $sibling -b <branch>" >&2
	echo "(Repository policy: no worktrees inside the repo, because Godot, the linters and the tests scan every subdirectory.)" >&2
	exit 2
}

tool="$(json_field '.tool_name' "d.get('tool_name')")"
if [ "$tool" = "EnterWorktree" ]; then
	block "EnterWorktree creates the worktree inside this repository (.claude/worktrees/)."
fi

command="$(json_field '.tool_input.command' "d.get('tool_input',{}).get('command')")"
case "$command" in
	*"worktree add"*) ;;
	*) exit 0 ;;
esac

cwd="$(json_field '.cwd' "d.get('cwd')")"
[ -n "$cwd" ] || cwd="$root"

# The path is the first argument after `worktree add` that isn't an option.
# -b, -B and --reason take a value.
read -r -a words <<<"${command#*worktree add}"
path=""
skip=false
for word in "${words[@]}"; do
	if $skip; then
		skip=false
		continue
	fi
	case "$word" in
		-b | -B | --reason) skip=true ;;
		-*) ;;
		"&&" | ";" | "||" | "|") break ;;
		*)
			path="${word%\"}"
			path="${path#\"}"
			path="${path%\'}"
			path="${path#\'}"
			break
			;;
	esac
done
[ -n "$path" ] || exit 0

case "$path" in
	/*) target="$path" ;;
	"~"*) target="$HOME${path#\~}" ;;
	*) target="$cwd/$path" ;;
esac

# Normalize without requiring the path to exist (no realpath -m on macOS).
normalize() {
	local out=() part
	IFS='/' read -r -a parts <<<"$1"
	for part in "${parts[@]}"; do
		case "$part" in
			"" | ".") ;;
			"..") [ "${#out[@]}" -gt 0 ] && unset 'out[${#out[@]}-1]' ;;
			*) out+=("$part") ;;
		esac
	done
	local IFS='/'
	echo "/${out[*]}"
}

target="$(normalize "$target")"
root_norm="$(normalize "$root")"
case "$target/" in
	"$root_norm"/*) block "git worktree add would put the worktree at $target, inside the repository." ;;
esac
exit 0
