#!/usr/bin/env bash
# Launch the throwaway Neon Spaghetti Western UI Theme & Shader Prototype (Ticket #31)
# directly inside BattleArena.tscn with the floating A/B/C variant switcher bar.
#
# Usage:
#   bash scripts/run_ui_prototype.sh [--variant=A|B|C] [--kit] [--modal]
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/scripts/lib/find_godot.sh"

set +e
GODOT_BIN="$(find_godot_bin)"
GODOT_RC=$?
set -e

if [[ "$GODOT_RC" -ne 0 || -z "${GODOT_BIN:-}" ]]; then
  echo "ERROR: Godot 4.5+ binary not found (set GODOT_BIN or GODOT_PATH)." >&2
  exit 1
fi

CLIENT_PATH="$ROOT_DIR/client"
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    if command -v cygpath >/dev/null 2>&1; then
      CLIENT_PATH="$(cygpath -w "$CLIENT_PATH")"
    fi
    ;;
esac

echo "==> Launching Ansible UI Prototype (Ticket #31) via: $GODOT_BIN"
echo "    Controls: Left/Right arrows or [ / ] to cycle A/B/C | K = Kit Drawer | M = Bounty Modal | A/D = Target"
exec "$GODOT_BIN" \
  --path "$CLIENT_PATH" \
  --rendering-driver opengl3 \
  --resolution 1280x720 \
  -- "$@"
