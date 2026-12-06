#!/usr/bin/env bash
# Launch the interactive Staggered 2-Row Swarm Staging & Touch Ergonomics Prototype (Ticket #68).
#
# Usage:
#   bash scripts/run_swarm_prototype.sh [--swarm-variant=A|B|C] [--formation=3v1|3v3|4v5|4v6|4v8]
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

echo "==> Launching Ansible Swarm Arena Staging & Touch Ergonomics Prototype (Ticket #68)"
echo "    Controls:"
echo "      Left/Right or [ / ] or F1/F2/F3 : Switch Variant A / B / C"
echo "      F4 : Cycle Formation (3v1 / 3v3 / 4v5 / 4v6 / 4v8)"
echo "      F5 : Cycle Viewport (Web 16:9 / Mobile 19.5:9 / Mobile 9:16)"
echo "      F6 : Toggle PendingIntent Telegraphs"
echo "      1-5 : Target Modes (Single / Splash / Row / All / Ricochet)"
echo "      A/D : Cycle Target | Tab/W/S : Flip Row | Enter/Space : Fire Demo"
echo "      Q/E : Nudge Cam Yaw | T : High Tactical View | C : Reset Cam Nudge"
echo "      Mouse/Touch : Var A=Tap 3D (2-tap confirm) or Drag to Orbit Cam | Var C=Drag Arena Reticle + RMB Cam Orbit"
exec "$GODOT_BIN" \
  --path "$CLIENT_PATH" \
  --rendering-driver opengl3 \
  --resolution 1280x720 \
  -- "$@"
