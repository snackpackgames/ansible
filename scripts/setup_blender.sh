#!/usr/bin/env bash
# Install headless Blender for the assets/ pipeline on Linux machines without the app, such as
# cloud agent sessions. Uses the official `bpy` wheel from PyPI, so no blender.org access is
# needed, and puts a `blender` command (background mode only) in ~/.local/bin.
# Safe to re-run. Does nothing when a real Blender is already on PATH.
set -euo pipefail

BPY_VERSION="5.3.1" # keep on the release named in assets/AGENTS.md: older ones can't open the .blend files
PYTHON_VERSION="3.13" # the only Python the bpy 5.3 wheels support

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PREFIX="${ANSIBLE_BLENDER_HOME:-$HOME/.local/share/ansible-blender}"
BIN_DIR="$HOME/.local/bin"
WRAPPER="$BIN_DIR/blender"
MARK="# installed by ansible scripts/setup_blender.sh"

existing="$(command -v blender || true)"
if [[ -n "$existing" ]] && ! grep -qaF "$MARK" "$existing"; then
  echo "  [OK] Blender already installed: $existing"
  exit 0
fi

if [[ "$(uname -s)-$(uname -m)" != "Linux-x86_64" ]]; then
  echo "  [SKIP] Headless bpy setup is for Linux x86_64; install the Blender $BPY_VERSION app instead" >&2
  exit 1
fi
if ! command -v uv >/dev/null 2>&1; then
  echo "  [MISSING] uv is required (https://docs.astral.sh/uv/)" >&2
  exit 1
fi

VENV="$PREFIX/bpy-$BPY_VERSION"
if ! "$VENV/bin/python" -c "import importlib.metadata as m; assert m.version('bpy') == '$BPY_VERSION'" 2>/dev/null; then
  echo "==> Installing bpy $BPY_VERSION from PyPI (~1 GB on disk)..."
  uv venv --quiet --clear --python "$PYTHON_VERSION" "$VENV"
  uv pip install --quiet --only-binary :all: --python "$VENV/bin/python" "bpy==$BPY_VERSION"
fi

# Workbench and EEVEE need a Vulkan driver. Without a GPU, use Mesa's software one (lavapipe).
if ! compgen -G "/usr/share/vulkan/icd.d/*.json" >/dev/null && [[ ! -f /opt/lavapipe/lvp_icd.json ]]; then
  echo "  [NOTE] No Vulkan driver found. Only Cycles can render until you run:"
  echo "         apt-get install -y mesa-vulkan-drivers"
fi

mkdir -p "$BIN_DIR" "$PREFIX"
cp "$ROOT_DIR/scripts/blender_headless.py" "$PREFIX/blender_headless.py"
cat >"$WRAPPER" <<EOF
#!/usr/bin/env bash
$MARK
if [[ -z "\${VK_DRIVER_FILES:-}\${VK_ICD_FILENAMES:-}" && -f /opt/lavapipe/lvp_icd.json ]] &&
  ! compgen -G "/usr/share/vulkan/icd.d/*.json" >/dev/null; then
  export VK_DRIVER_FILES=/opt/lavapipe/lvp_icd.json
fi
exec "$VENV/bin/python" "$PREFIX/blender_headless.py" "\$@"
EOF
chmod +x "$WRAPPER"

echo "  [OK] $("$WRAPPER" --version) ($WRAPPER)"
if [[ ":$PATH:" != *":$BIN_DIR:"* ]]; then
  echo "  [NOTE] Add $BIN_DIR to PATH to use it as \`blender\`"
fi
