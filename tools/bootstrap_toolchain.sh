#!/usr/bin/env bash
# Installiert/aktiviert alle Toolchains, die dieses Projekt braucht.
#
# Grundgedanke: die kompilierten Artefakte liegen NICHT unter build/ (gitignored),
# sondern in toolchains/ im Repo — ein frischer Checkout ist damit ohne fremde
# Downloads sofort lauffaehig. Alles Grosse/Reproduzierbare wird trotzdem nach
# build/toolchain/ entpackt, damit das Repo nicht zum Build-Verzeichnis wird.
#
# Reihenfolge der Quellen fuer Godot:
#   1. toolchains/godot-headless-*.xz        (im Repo, offline, ~57 MB)
#   2. lokal aus Quellen bauen                (--from-source, ~60-90 min)
#
#   build/toolchain/godot/godot        Godot 4.7.2 custom build (headless-only,
#                                      vulkan=no opengl3=no x11=no)
#   build/toolchain/bpy/venv           Blender 4.5 LTS als Python-Modul (bpy)
#   build/toolchain/bpy/stubs          X11-/GL-Stubs fuer den bpy-Import
#   build/toolchain/py/venv            scons, gdtoolkit (gdlint)
#
# Aufruf:
#   tools/bootstrap_toolchain.sh                 # alles, Cache bevorzugt
#   tools/bootstrap_toolchain.sh --godot-only    # nur Engine
#   tools/bootstrap_toolchain.sh --from-source   # Cache ignorieren, selbst bauen
#   tools/bootstrap_toolchain.sh --check         # nur Status ausgeben
#
# Danach:
#   export GODOT_BIN=$PWD/build/toolchain/godot/godot
#   tools/run_tests.sh "$GODOT_BIN"
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
TC="$ROOT/build/toolchain"
GODOT_DIR="$TC/godot"
GODOT_BIN="$GODOT_DIR/godot"
BPY_VENV="$TC/bpy/venv"
BPY_STUBS="$TC/bpy/stubs"
PY_VENV="$TC/py/venv"

GODOT_VERSION="4.7.2-stable"
# Vorgebauter Editor im Repo. Pruefsumme steht in toolchains/README.md.
REPO_TOOLCHAIN="$ROOT/toolchains/godot-headless-4.7.2-linux-x86_64.xz"
REPO_TOOLCHAIN_SHA256="b94b4e05e96a37e9302828f0756beb85e00a0033a2edb41f03d639a22ce944d0"
# Python-Wheels fuer gdlint/scons liegen im Repo (6,7 MB): ohne sie braucht jeder
# frische Checkout PyPI. Die Liste ist bewusst genau die, die `pip freeze`
# dieser Umgebung ausgibt — kein Sammelsurium.
REPO_WHEELS="$ROOT/toolchains/wheels"
# bpy ist mit 373 MB (347 MB als xz) zu gross fuer Git. Dieses Verzeichnis ist
# ein reiner BESCHLEUNIGER, kein Bestand: gemessen laedt PyPI das Wheel hier in
# 2,8 s, und `$HOME/.cache` faellt aus dem Snapshot. Der Cache liegt deshalb
# unter /tmp und wird nach erfolgreicher Installation GELOESCHT — sonst
# sammeln sich 373 MB pro Lauf an. Ueberstehen muss er nichts: er ist jederzeit
# in Sekunden wieder da, und die Pruefsumme wird ohnehin geprueft.
BPY_WHEEL_CACHE="${BPY_WHEEL_CACHE:-/tmp/bpy-wheels}"
# SHA256 des Wheels. Ein beschaedigter oder getauschter Download faellt damit
# auf, statt in einem kryptischen Linker-Fehler zu enden.
BPY_WHEEL_SHA256="0bca32fe0658388f5ef669631220d7147fc2544bb0103a0042603519552b6b6a"
BPY_WHEEL_NAME="bpy-4.5.9-cp311-cp311-manylinux_2_28_x86_64.whl"

MODE_FROM_SOURCE=0
MODE_CHECK=0
ONLY_GODOT=0
for arg in "$@"; do
  case "$arg" in
    --from-source) MODE_FROM_SOURCE=1 ;;
    --check) MODE_CHECK=1 ;;
    --godot-only) ONLY_GODOT=1 ;;
    -h|--help) sed -n '2,26p' "$0"; exit 0 ;;
  esac
done

# Godot braucht diese Verzeichnisse nicht im Ressourcen-Scan; wir bauen sie
# ohnehin in build/ (von .gitignore abgedeckt), aber .gdignore schuetzt auch
# bei einem versehentlich gesetzten Importpfad. toolchains/ enthaelt nur .xz
# und README, wird aber ebenfalls ausgenommen (kein Binaer-Scan).
mkdir -p "$GODOT_DIR" "$TC/bpy" "$TC/py"
touch "$ROOT/build/.gdignore"

status() {
  printf '  %-26s ' "$1"
  shift
  if "$@" >/dev/null 2>&1; then echo "OK"; else echo "FEHLT"; fi
}

# Wie `status`, aber ein Fehlschlag ist kein Mangel: der bpy-Wheel-Cache ist
# reiner Beschleuniger und wird absichtlich nach jeder Installation geloescht.
status_optional() {
  printf '  %-26s ' "$1"
  shift
  if "$@" >/dev/null 2>&1; then echo "OK"; else echo "leer (ok, PyPI in ~3 s)"; fi
}

if [ "$MODE_CHECK" = "1" ]; then
  echo "Toolchain-Status ($TC)"
  status "Godot (entpackt)" test -x "$GODOT_BIN"
  status "Godot (Repo-Cache)" test -f "$REPO_TOOLCHAIN"
  status "bpy (venv)" test -x "$BPY_VENV/bin/python"
  status "bpy Stubs" test -f "$BPY_STUBS/.done"
  status "Repo-Wheels (offline)" test -d "$REPO_WHEELS"
  status_optional "bpy-Wheel-Cache" test -f "$BPY_WHEEL_CACHE/$BPY_WHEEL_NAME"
  status "gdlint (py venv)" test -x "$PY_VENV/bin/gdlint"
  status "scons (py venv)" test -x "$PY_VENV/bin/scons"
  status "pyproj" "$PY_VENV/bin/python" -c "import pyproj"
  status "fiona/GDAL" "$PY_VENV/bin/python" -c "import fiona"
  status "numpy<2 (py venv)" "$PY_VENV/bin/python" -c "import numpy"
  status "bpy importierbar" env LD_LIBRARY_PATH="$BPY_STUBS" \
    "$BPY_VENV/bin/python" -c "import bpy"
  if [ -x "$GODOT_BIN" ]; then
    echo "  Version: $("$GODOT_BIN" --version 2>/dev/null | tail -1)"
  fi
  exit 0
fi

# ---------------------------------------------------------------- Godot
install_godot_from_repo() {
  [ -f "$REPO_TOOLCHAIN" ] || return 1
  echo "[toolchain] Godot aus Repo-Cache: $(basename "$REPO_TOOLCHAIN")"
  local actual
  actual="$(sha256sum "$REPO_TOOLCHAIN" | cut -d' ' -f1)"
  if [ "$actual" != "$REPO_TOOLCHAIN_SHA256" ]; then
    echo "[toolchain] Pruefsumme stimmt nicht (erwartet $REPO_TOOLCHAIN_SHA256, ist $actual)" >&2
    return 1
  fi
  xz -dc "$REPO_TOOLCHAIN" > "$GODOT_BIN" || return 1
  chmod +x "$GODOT_BIN" || return 1
  return 0
}

install_godot_from_source() {
  echo "[toolchain] Godot aus Quellen bauen (dauert ~60-90 min, 1 Kern, kein LTO)"
  echo "[toolchain] Quelle: codeload.github.com (einziger erreichbarer Weg hier)"
  local src="$TC/src"
  mkdir -p "$src"
  if [ ! -d "$src/godot-$GODOT_VERSION" ]; then
    curl -fsSL "https://codeload.github.com/godotengine/godot/tar.gz/refs/tags/$GODOT_VERSION" \
      -o "$src/godot.tar.gz" || return 1
    tar -xzf "$src/godot.tar.gz" -C "$src" || return 1
  fi
  python3 -m venv "$PY_VENV" || return 1
  "$PY_VENV/bin/pip" install -q scons || return 1
  # pkg-config fehlt auf nacktem Debian -> Stub, sonst bricht detect.py ab.
  mkdir -p "$TC/bin"
  if ! command -v pkg-config >/dev/null 2>&1; then
    printf '#!/bin/sh\nexit 1\n' > "$TC/bin/pkg-config"
    chmod +x "$TC/bin/pkg-config"
  fi
  ( cd "$src/godot-$GODOT_VERSION" && \
    PATH="$TC/bin:$PATH" "$PY_VENV/bin/scons" -j2 \
      platform=linuxbsd target=editor \
      vulkan=no opengl3=no x11=no wayland=no d3d12=no metal=no \
      lto=none optimize=size debug_symbols=no \
      tests=no deprecated=no \
      "custom_modules=" ) || return 1
  cp "$src/godot-$GODOT_VERSION/bin/godot.linuxbsd.editor.x86_64" "$GODOT_BIN" || return 1
  chmod +x "$GODOT_BIN"
  return 0
}

if [ -x "$GODOT_BIN" ]; then
  echo "[toolchain] Godot vorhanden: $("$GODOT_BIN" --version 2>/dev/null | tail -1)"
elif [ "$MODE_FROM_SOURCE" = "0" ] && install_godot_from_repo; then
  echo "[toolchain] Godot bereit: $("$GODOT_BIN" --version 2>/dev/null | tail -1)"
else
  install_godot_from_source || { echo "[toolchain] Godot-Bau fehlgeschlagen"; exit 1; }
fi

if [ "$ONLY_GODOT" = "1" ]; then
  echo "[toolchain] fertig (nur Godot)"
  exit 0
fi

# ------------------------------------------------------------------ bpy
# bpy wird mit `--no-deps` installiert: seine Abhaengigkeiten (cython, numpy,
# ...) gehoeren nicht in den 373-MB-Wheel-Cache, der nach der Installation
# geloescht wird. Fehlten sie danach, brach der Import mit
# "numpy.core.multiarray failed to import". numpy liegt deshalb als einziges
# echtes Laufzeit-Paket in `toolchains/wheels/` (18,3 MB). numpy MUSS < 2 sein:
# bpy 4.5.9 ist gegen die 1.x-C-ABI gebaut und bricht mit numpy 2.x mitten in
# `foreach_get` ("numpy.core.multiarray failed to import", gemessen).
install_bpy_deps_offline() {
  if "$BPY_VENV/bin/python" -c "import numpy" >/dev/null 2>&1; then
    return 0
  fi
  if [ -d "$REPO_WHEELS" ] && "$BPY_VENV/bin/pip" install -q --no-index \
      --find-links "$REPO_WHEELS" "numpy<2"; then
    echo "[toolchain] numpy<2 aus Repo-Wheels"
  else
    echo "[toolchain] numpy<2 von PyPI (Repo-Wheel fehlt)"
    "$BPY_VENV/bin/pip" install -q "numpy<2" || exit 1
  fi
}

echo "[toolchain] Blender 4.5 LTS als Python-Modul (bpy)"
if [ ! -x "$BPY_VENV/bin/python" ]; then
  python3 -m venv "$BPY_VENV" || exit 1
fi
if ! "$BPY_VENV/bin/python" -c "import bpy" >/dev/null 2>&1; then
  # Reihenfolge: lokaler Wheel-Cache > PyPI. Im Sandbox-Alltag ist Netzzugang
  # die Ausnahme, der Cache der Normalfall.
  if [ -f "$BPY_WHEEL_CACHE/$BPY_WHEEL_NAME" ]; then
    echo "[toolchain] bpy aus Wheel-Cache: $BPY_WHEEL_CACHE"
    "$BPY_VENV/bin/pip" install -q --no-index --no-deps \
      --find-links "$BPY_WHEEL_CACHE" "bpy==4.5.9" || exit 1
    install_bpy_deps_offline
  else
    echo "[toolchain] bpy von PyPI (373 MB, hier gemessen 2,8 s)"
    mkdir -p "$BPY_WHEEL_CACHE"
    "$BPY_VENV/bin/pip" download --no-deps -q -d "$BPY_WHEEL_CACHE" \
      "bpy==4.5.9" || exit 1
    if command -v sha256sum >/dev/null 2>&1; then
      echo "$BPY_WHEEL_SHA256  $BPY_WHEEL_CACHE/$BPY_WHEEL_NAME" | sha256sum -c - \
        || { echo "[toolchain] Pruefsumme falsch — Download verworfen"; \
             rm -f "$BPY_WHEEL_CACHE/$BPY_WHEEL_NAME"; exit 1; }
    fi
    "$BPY_VENV/bin/pip" install -q --no-index --no-deps \
      --find-links "$BPY_WHEEL_CACHE" "bpy==4.5.9" || exit 1
    install_bpy_deps_offline
    # Cache raeumen: 373 MB pro Lauf waeren Verschwendung, und der naechste
    # Lauf laedt in Sekunden nach.
    rm -f "$BPY_WHEEL_CACHE/$BPY_WHEEL_NAME"
    echo "[toolchain] Wheel-Cache nach Installation geraeumt"
  fi
fi
if [ ! -f "$BPY_STUBS/.done" ]; then
  BPY_VENV="$BPY_VENV" "$BPY_VENV/bin/python" "$HERE/blender/make_stubs.py" "$BPY_STUBS" || exit 1
  touch "$BPY_STUBS/.done"
fi
if LD_LIBRARY_PATH="$BPY_STUBS" "$BPY_VENV/bin/python" -c "import bpy" >/dev/null 2>&1; then
  echo "[toolchain] bpy bereit"
else
  echo "[toolchain] bpy-Import fehlgeschlagen"; exit 1
fi

# --------------------------------------------------------------- Python
echo "[toolchain] Python-Werkzeuge (scons, gdtoolkit)"
if [ ! -x "$PY_VENV/bin/python" ]; then
  python3 -m venv "$PY_VENV" || exit 1
fi
if ! "$PY_VENV/bin/python" -c "import gdtoolkit" >/dev/null 2>&1; then
  if [ -d "$REPO_WHEELS" ] && ls "$REPO_WHEELS"/*.whl >/dev/null 2>&1; then
    echo "[toolchain] Python-Werkzeuge aus Repo-Wheels (offline)"
    "$PY_VENV/bin/pip" install -q --no-index --find-links "$REPO_WHEELS" \
      "gdtoolkit==4.*" scons || exit 1
  else
    "$PY_VENV/bin/pip" install -q scons "gdtoolkit==4.*" || exit 1
  fi
fi
# pyproj braucht nur `tools/lod2_reproject.py` (Umprojektion der LoD2-Daten
# nach EPSG:25833). Eigener Block, weil es unabhaengig von gdtoolkit fehlen
# kann — nach einem kalten Bootstrap fehlte es hier tatsaechlich.
if ! "$PY_VENV/bin/python" -c "import pyproj" >/dev/null 2>&1; then
  if [ -d "$REPO_WHEELS" ]; then
    echo "[toolchain] pyproj aus Repo-Wheels (offline)"
    "$PY_VENV/bin/pip" install -q --no-index --find-links "$REPO_WHEELS" pyproj \
      || echo "[toolchain] Hinweis: pyproj nicht installiert (nur LoD2-Umprojektion)"
  else
    "$PY_VENV/bin/pip" install -q pyproj \
      || echo "[toolchain] Hinweis: pyproj nicht installiert (nur LoD2-Umprojektion)"
  fi
fi
# numpy auch hier, nicht nur im bpy-venv: `tools/gore_mask.py` braucht es und
# laeuft ausdruecklich OHNE Blender ("kein Blender, keine GPU").
if ! "$PY_VENV/bin/python" -c "import numpy" >/dev/null 2>&1; then
  "$PY_VENV/bin/pip" install -q --no-index --find-links "$REPO_WHEELS" "numpy<2" \
    || echo "[toolchain] Hinweis: numpy fehlt in der py-venv (nur gore_mask.py)"
fi
# fiona (mit gebuendeltem GDAL 3.9.2) ist der Alternativpfad in
# `tools/lod2_convert.py` — GML/GPKG lesen, wo der Regex-Parser nicht reicht.
# Verifiziert: liest die 2355 LoD2-Grundrisse, GML- und GeoJSON-Treiber da.
if ! "$PY_VENV/bin/python" -c "import fiona" >/dev/null 2>&1; then
  if [ -d "$REPO_WHEELS" ]; then
    echo "[toolchain] fiona aus Repo-Wheels (offline)"
    "$PY_VENV/bin/pip" install -q --no-index --find-links "$REPO_WHEELS" fiona \
      || echo "[toolchain] Hinweis: fiona nicht installiert (nur GML-Alternativpfad)"
  else
    "$PY_VENV/bin/pip" install -q fiona \
      || echo "[toolchain] Hinweis: fiona nicht installiert (nur GML-Alternativpfad)"
  fi
fi
echo "[toolchain] bereit. Nutzung:"
echo "  export GODOT_BIN=$GODOT_BIN"
echo "  tools/run_tests.sh \"\$GODOT_BIN\""
echo "  tools/blender/run_bpy.sh tools/render_shots.py -- --out docs/shots"
echo "  $PY_VENV/bin/gdlint scripts/ tests/"
