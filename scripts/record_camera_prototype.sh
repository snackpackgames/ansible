#!/usr/bin/env bash
# Record deterministic Godot MovieWriter playtest reels (MP4 + GIF) and keyframe
# comparison sheets for all 3 Battle Camera Choreography prototype variants (A, B, C).
#
# Usage:
#   bash scripts/record_camera_prototype.sh [--out-dir playtest-captures/cam-proto] [--fps 24]
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/scripts/lib/find_godot.sh"

OUT_DIR="$ROOT_DIR/playtest-captures/cam-proto"
FPS=24
MAX_FRAMES=360

while [[ $# -gt 0 ]]; do
  case "$1" in
    --out-dir) OUT_DIR="$2"; shift 2 ;;
    --fps) FPS="$2"; shift 2 ;;
    --max-frames) MAX_FRAMES="$2"; shift 2 ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

set +e
GODOT_BIN="$(find_godot_bin)"
GODOT_RC=$?
set -e

if [[ "$GODOT_RC" -ne 0 || -z "${GODOT_BIN:-}" ]]; then
  echo "ERROR: Godot 4.5+ binary not found." >&2
  exit 1
fi
if ! command -v ffmpeg >/dev/null 2>&1; then
  echo "ERROR: ffmpeg is required." >&2
  exit 1
fi

to_godot_path() {
  local p="$1"
  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*)
      if command -v cygpath >/dev/null 2>&1; then
        cygpath -w "$p"
        return 0
      fi
      ;;
  esac
  printf '%s\n' "$p"
}

mkdir -p "$OUT_DIR/keyframes"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"
CLIENT_PATH_FOR_GODOT="$(to_godot_path "$ROOT_DIR/client")"
KF_DIR_FOR_GODOT="$(to_godot_path "$OUT_DIR/keyframes")"

if [[ ! -f "$ROOT_DIR/client/.godot/global_script_class_cache.cfg" ]]; then
  "$GODOT_BIN" --headless --path "$CLIENT_PATH_FOR_GODOT" --import --quit
fi

echo "==> Step 1: Capturing deterministic beat keyframes across Variants A, B, C..."
"$GODOT_BIN" \
  --path "$CLIENT_PATH_FOR_GODOT" \
  --rendering-driver opengl3 \
  --audio-driver Dummy \
  --resolution 1280x720 \
  -- --capture-keyframes="$KF_DIR_FOR_GODOT"

echo "==> Step 2: Recording deterministic 13s choreography showcase reels (A, B, C)..."
for v in A B C; do
  RAW_AVI="$OUT_DIR/raw_variant_${v}.avi"
  RAW_AVI_FOR_GODOT="$(to_godot_path "$RAW_AVI")"
  MP4_OUT="$OUT_DIR/camera_variant_${v}.mp4"
  GIF_OUT="$OUT_DIR/camera_variant_${v}.gif"

  echo "  -> Variant $v (${FPS}fps, max ${MAX_FRAMES} frames)..."
  "$GODOT_BIN" \
    --path "$CLIENT_PATH_FOR_GODOT" \
    --rendering-driver opengl3 \
    --audio-driver Dummy \
    --resolution 1280x720 \
    --write-movie "$RAW_AVI_FOR_GODOT" \
    --fixed-fps "$FPS" \
    --quit-after "$MAX_FRAMES" \
    -- --cam-variant="$v" --cam-showcase --auto-quit

  ffmpeg -y -hide_banner -loglevel error \
    -i "$RAW_AVI" \
    -c:v libx264 -pix_fmt yuv420p -preset fast -crf 21 \
    -movflags +faststart "$MP4_OUT"

  ffmpeg -y -hide_banner -loglevel error \
    -i "$MP4_OUT" \
    -vf "fps=10,scale=640:-1:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=128[p];[s1][p]paletteuse=dither=bayer" \
    "$GIF_OUT"

  rm -f "$RAW_AVI"
done

echo "==> Step 3: Building side-by-side comparison contact sheet..."
# Rows = A, B, C; Columns = Command 3v3, Target Lock, CRIT Cut-In, Impact, 4v6 Swarm, Victory
ffmpeg -y -hide_banner -loglevel error \
  -i "$OUT_DIR/keyframes/variant_A_01_command_3v3.png" \
  -i "$OUT_DIR/keyframes/variant_A_02_target_lock.png" \
  -i "$OUT_DIR/keyframes/variant_A_03_crit_cutin.png" \
  -i "$OUT_DIR/keyframes/variant_A_04_impact.png" \
  -i "$OUT_DIR/keyframes/variant_A_05_swarm_4v6.png" \
  -i "$OUT_DIR/keyframes/variant_A_06_victory.png" \
  -i "$OUT_DIR/keyframes/variant_B_01_command_3v3.png" \
  -i "$OUT_DIR/keyframes/variant_B_02_target_lock.png" \
  -i "$OUT_DIR/keyframes/variant_B_03_crit_cutin.png" \
  -i "$OUT_DIR/keyframes/variant_B_04_impact.png" \
  -i "$OUT_DIR/keyframes/variant_B_05_swarm_4v6.png" \
  -i "$OUT_DIR/keyframes/variant_B_06_victory.png" \
  -i "$OUT_DIR/keyframes/variant_C_01_command_3v3.png" \
  -i "$OUT_DIR/keyframes/variant_C_02_target_lock.png" \
  -i "$OUT_DIR/keyframes/variant_C_03_crit_cutin.png" \
  -i "$OUT_DIR/keyframes/variant_C_04_impact.png" \
  -i "$OUT_DIR/keyframes/variant_C_05_swarm_4v6.png" \
  -i "$OUT_DIR/keyframes/variant_C_06_victory.png" \
  -filter_complex "\
    [0:v]scale=426:240[a0];[1:v]scale=426:240[a1];[2:v]scale=426:240[a2];[3:v]scale=426:240[a3];[4:v]scale=426:240[a4];[5:v]scale=426:240[a5]; \
    [6:v]scale=426:240[b0];[7:v]scale=426:240[b1];[8:v]scale=426:240[b2];[9:v]scale=426:240[b3];[10:v]scale=426:240[b4];[11:v]scale=426:240[b5]; \
    [12:v]scale=426:240[c0];[13:v]scale=426:240[c1];[14:v]scale=426:240[c2];[15:v]scale=426:240[c3];[16:v]scale=426:240[c4];[17:v]scale=426:240[c5]; \
    [a0][a1][a2][a3][a4][a5]hstack=inputs=6[rowA]; \
    [b0][b1][b2][b3][b4][b5]hstack=inputs=6[rowB]; \
    [c0][c1][c2][c3][c4][c5]hstack=inputs=6[rowC]; \
    [rowA][rowB][rowC]vstack=inputs=3[out]" \
  -map "[out]" "$OUT_DIR/camera_variants_comparison.png"

echo ""
echo "Camera Prototype capture complete:"
ls -lh "$OUT_DIR"/camera_variant_*.mp4 "$OUT_DIR"/camera_variant_*.gif "$OUT_DIR/camera_variants_comparison.png"
