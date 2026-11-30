#!/usr/bin/env bash
# Launch the throwaway PS1-Era Battle Camera Choreography Prototype (Ticket #9)
# directly inside BattleArena.tscn with the floating A/B/C switcher bar and cue deck.
#
# Usage:
#   bash scripts/run_camera_prototype.sh [--cam-variant=A|B|C] [--formation=3v3|4v6]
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

echo "==> Launching Ansible Battle Camera Prototype (Ticket #9) via: $GODOT_BIN"
echo "    Controls:"
echo "      Left/Right or [ / ] or F1/F2/F3 : Switch Camera Variant A / B / C"
echo "      C : Toggle Director Cue Deck    | F4 : Toggle 3v3 vs 4v6 Swarm"
echo "      H : Toggle Hit-Stop             | L  : Cycle Cinema Letterbox (AUTO/ON/OFF)"
echo "      1-4 : Select Skill              | A/D : Cycle Target | Enter/Space : Fire"
exec "$GODOT_BIN" \
  --path "$CLIENT_PATH" \
  --rendering-driver opengl3 \
  --resolution 1280x720 \
  -- "$@"
