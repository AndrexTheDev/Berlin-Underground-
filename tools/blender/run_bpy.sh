#!/usr/bin/env bash
# Fuehrt die Blender-Pipeline ueber das pip-Modul "bpy" aus (kein Blender-Binary).
#
# Warum: Blender 4.5 LTS gibt es als Wheel (bpy==4.5.9, manylinux_2_28, cp311).
# Damit laeuft die komplette bpy-Pipeline headless, ohne Display und ohne
# Installationsrechte. Es fehlen nur X11-Client-Libs (bpy linkt gegen
# libXrender/libXi/libxkbcommon/libGL/libICE/libSM), die hier durch
# selbstkompilierte Stubs ersetzt werden.
#
# Aufruf:
#   tools/blender/run_bpy.sh tools/blender_export.py -- --mode all --out assets
#   tools/blender/run_bpy.sh tools/render_shots.py -- --out docs/shots
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$HERE/../.." && pwd)"
BUILD_DIR="${BPY_BUILD_DIR:-$PROJECT_ROOT/build/bpy}"
VENV="${BPY_VENV:-$BUILD_DIR/venv}"
STUBS="$BUILD_DIR/stubs"

if [ "$#" -lt 1 ]; then
  echo "Usage: $0 <script.py> [--] [script arguments...]" >&2
  exit 2
fi
SCRIPT="$1"
shift
# Accept the `blender -P script.py -- args` convention used in the docs.
if [ "${1:-}" = "--" ]; then
  shift
fi

mkdir -p "$BUILD_DIR"
# Godot darf das venv nicht als Ressource scannen: build/bpy/venv enthaelt
# ~945 MB Blender-Python inkl. .tex/.usd-Dateien, die sonst als "Unrecognized
# binary resource" gemeldet und bei jedem --import neu geprueft werden.
touch "$PROJECT_ROOT/build/.gdignore"

if [ ! -x "$VENV/bin/python" ]; then
  echo "[bpy] erstelle venv unter $VENV"
  python3 -m venv "$VENV"
fi

if ! "$VENV/bin/python" -c "import importlib.util, sys; sys.exit(importlib.util.find_spec('bpy') is None)" >/dev/null 2>&1; then
  echo "[bpy] installiere bpy==4.5.9 (Blender 4.5 LTS als Python-Modul, ~373 MB)"
  "$VENV/bin/pip" install -q "bpy==4.5.9" || "$VENV/bin/pip" install "bpy==4.5.9"
fi

# --- X11/GL-Stubs nur bauen, wenn sie fehlen --------------------------------
# bpy muss importierbar sein, bevor die Stubs gebaut werden (make_stubs.py
# probiert den Import selbst aus und ergaenzt fehlende Symbole iterativ).
if ! "$VENV/bin/python" -c "import bpy" >/dev/null 2>&1 && [ ! -f "$STUBS/.done" ]; then
  echo "[bpy] baue X11/GL-Stubs in $STUBS"
  mkdir -p "$STUBS"
  "$VENV/bin/python" "$HERE/make_stubs.py" "$STUBS"
  touch "$STUBS/.done"
fi

if ! env LD_LIBRARY_PATH="$STUBS${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
    "$VENV/bin/python" -c "import bpy" >/dev/null 2>&1; then
  echo "[bpy] Import nach Einrichtung der X11/GL-Stubs fehlgeschlagen" >&2
  exit 1
fi

exec env LD_LIBRARY_PATH="$STUBS${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
         PYTHONPATH="$VENV/lib/python3.11/site-packages${PYTHONPATH:+:$PYTHONPATH}" \
         "$VENV/bin/python" "$SCRIPT" "$@"
