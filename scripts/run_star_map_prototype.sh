#!/usr/bin/env bash
# THROWAWAY PROTOTYPE LAUNCHER — Ticket #20 (Map #16)
# Usage: bash scripts/run_star_map_prototype.sh [--variant=A|B|C] [--ship=0..3] [--jury] [--phone]
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/lib/find_godot.sh
source "$REPO_ROOT/scripts/lib/find_godot.sh"

GODOT_EXE="$(find_godot_bin)" || {
  echo "Godot 4.5+ binary not found. Set GODOT_BIN or install Godot." >&2
  exit 1
}

if [[ ! -f "$REPO_ROOT/client/.godot/global_script_class_cache.cfg" ]]; then
  "$GODOT_EXE" --headless --path "$REPO_ROOT/client" --import --quit >/dev/null
fi

exec "$GODOT_EXE" --path "$REPO_ROOT/client" "res://scenes/prototype_star_map.tscn" -- "$@"
