#!/usr/bin/env bash
# Capture deterministic Web 16:9 + Mobile Landscape + Mobile Portrait comparison sheets
# and MP4/GIF showcase reels for Swarm Arena Staging Prototype Variants A, B, and C (Ticket #68).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/scripts/lib/find_godot.sh"

OUT_DIR="$ROOT_DIR/playtest-captures/swarm-proto"
FPS=24
MAX_FRAMES=290

while [[ $# -gt 0 ]]; do
  case "$1" in
    --out-dir) OUT_DIR="$2"; shift 2 ;;
    --fps) FPS="$2"; shift 2 ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

GODOT_BIN="$(find_godot_bin)"
if [[ -z "${GODOT_BIN:-}" ]]; then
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

echo "==> Step 1: Capturing Web 16:9 (1280x720) keyframes for Variants A, B, C..."
"$GODOT_BIN" --path "$CLIENT_PATH_FOR_GODOT" --rendering-driver opengl3 --audio-driver Dummy \
  --resolution 1280x720 -- --capture-keyframes="$KF_DIR_FOR_GODOT" --capture-prefix=web

echo "==> Step 2: Capturing Mobile Landscape (960x440) keyframes for Variants A, B, C..."
"$GODOT_BIN" --path "$CLIENT_PATH_FOR_GODOT" --rendering-driver opengl3 --audio-driver Dummy \
  --resolution 960x440 -- --capture-keyframes="$KF_DIR_FOR_GODOT" --capture-prefix=mobland

echo "==> Step 3: Capturing Mobile Portrait (460x840) keyframes for Variants A, B, C..."
"$GODOT_BIN" --path "$CLIENT_PATH_FOR_GODOT" --rendering-driver opengl3 --audio-driver Dummy \
  --resolution 460x840 -- --capture-keyframes="$KF_DIR_FOR_GODOT" --capture-prefix=mobport

echo "==> Step 4: Building side-by-side comparison contact sheets..."
ffmpeg -y -hide_banner -loglevel error \
  -i "$OUT_DIR/keyframes/web_variant_A_01_4v8_splash.png" \
  -i "$OUT_DIR/keyframes/web_variant_A_02_4v8_row.png" \
  -i "$OUT_DIR/keyframes/web_variant_A_03_4v8_ricochet.png" \
  -i "$OUT_DIR/keyframes/web_variant_A_04_4v8_single_lock.png" \
  -i "$OUT_DIR/keyframes/web_variant_A_05_4v8_all_aoe.png" \
  -i "$OUT_DIR/keyframes/web_variant_B_01_4v8_splash.png" \
  -i "$OUT_DIR/keyframes/web_variant_B_02_4v8_row.png" \
  -i "$OUT_DIR/keyframes/web_variant_B_03_4v8_ricochet.png" \
  -i "$OUT_DIR/keyframes/web_variant_B_04_4v8_single_lock.png" \
  -i "$OUT_DIR/keyframes/web_variant_B_05_4v8_all_aoe.png" \
  -i "$OUT_DIR/keyframes/web_variant_C_01_4v8_splash.png" \
  -i "$OUT_DIR/keyframes/web_variant_C_02_4v8_row.png" \
  -i "$OUT_DIR/keyframes/web_variant_C_03_4v8_ricochet.png" \
  -i "$OUT_DIR/keyframes/web_variant_C_04_4v8_single_lock.png" \
  -i "$OUT_DIR/keyframes/web_variant_C_05_4v8_all_aoe.png" \
  -filter_complex "\
    [0:v]scale=480:270[a0];[1:v]scale=480:270[a1];[2:v]scale=480:270[a2];[3:v]scale=480:270[a3];[4:v]scale=480:270[a4]; \
    [5:v]scale=480:270[b0];[6:v]scale=480:270[b1];[7:v]scale=480:270[b2];[8:v]scale=480:270[b3];[9:v]scale=480:270[b4]; \
    [10:v]scale=480:270[c0];[11:v]scale=480:270[c1];[12:v]scale=480:270[c2];[13:v]scale=480:270[c3];[14:v]scale=480:270[c4]; \
    [a0][a1][a2][a3][a4]hstack=inputs=5[rowA]; \
    [b0][b1][b2][b3][b4]hstack=inputs=5[rowB]; \
    [c0][c1][c2][c3][c4]hstack=inputs=5[rowC]; \
    [rowA][rowB][rowC]vstack=inputs=3[out]" \
  -map "[out]" "$OUT_DIR/swarm_variants_web_comparison.png"

ffmpeg -y -hide_banner -loglevel error \
  -i "$OUT_DIR/keyframes/mobland_variant_A_01_4v8_splash.png" \
  -i "$OUT_DIR/keyframes/mobland_variant_B_01_4v8_splash.png" \
  -i "$OUT_DIR/keyframes/mobland_variant_C_01_4v8_splash.png" \
  -i "$OUT_DIR/keyframes/mobland_variant_A_02_4v8_row.png" \
  -i "$OUT_DIR/keyframes/mobland_variant_B_02_4v8_row.png" \
  -i "$OUT_DIR/keyframes/mobland_variant_C_02_4v8_row.png" \
  -filter_complex "\
    [0:v]scale=640:294[r00];[1:v]scale=640:294[r01];[2:v]scale=640:294[r02]; \
    [3:v]scale=640:294[r10];[4:v]scale=640:294[r11];[5:v]scale=640:294[r12]; \
    [r00][r01][r02]hstack=inputs=3[top]; \
    [r10][r11][r12]hstack=inputs=3[bot]; \
    [top][bot]vstack=inputs=2[out]" \
  -map "[out]" "$OUT_DIR/swarm_variants_mobile_landscape.png"

ffmpeg -y -hide_banner -loglevel error \
  -i "$OUT_DIR/keyframes/mobport_variant_A_01_4v8_splash.png" \
  -i "$OUT_DIR/keyframes/mobport_variant_B_01_4v8_splash.png" \
  -i "$OUT_DIR/keyframes/mobport_variant_C_01_4v8_splash.png" \
  -filter_complex "[0:v][1:v][2:v]hstack=inputs=3[out]" \
  -map "[out]" "$OUT_DIR/swarm_variants_mobile_portrait.png"

echo "==> Step 5: Recording deterministic MP4 + GIF showcase reels (Variants A, B, C)..."
for v in A B C; do
  RAW_AVI="$OUT_DIR/raw_swarm_${v}.avi"
  RAW_AVI_FOR_GODOT="$(to_godot_path "$RAW_AVI")"
  MP4_OUT="$OUT_DIR/swarm_variant_${v}.mp4"
  GIF_OUT="$OUT_DIR/swarm_variant_${v}.gif"
  "$GODOT_BIN" \
    --path "$CLIENT_PATH_FOR_GODOT" \
    --rendering-driver opengl3 \
    --audio-driver Dummy \
    --resolution 1280x720 \
    --write-movie "$RAW_AVI_FOR_GODOT" \
    --fixed-fps "$FPS" \
    --quit-after "$MAX_FRAMES" \
    -- --swarm-variant="$v" --swarm-showcase --auto-quit
  ffmpeg -y -hide_banner -loglevel error -i "$RAW_AVI" -c:v libx264 -pix_fmt yuv420p -preset fast -crf 21 -movflags +faststart "$MP4_OUT"
  ffmpeg -y -hide_banner -loglevel error -i "$MP4_OUT" -vf "fps=10,scale=640:-1:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=128[p];[s1][p]paletteuse=dither=bayer" "$GIF_OUT"
  rm -f "$RAW_AVI"
done

ls -lh "$OUT_DIR"/swarm_variants_*.png "$OUT_DIR"/swarm_variant_*.mp4 "$OUT_DIR"/swarm_variant_*.gif
