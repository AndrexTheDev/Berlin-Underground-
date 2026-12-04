#!/usr/bin/env bash
# Selbstheilungs-Schleife: Import -> Skript-Parse -> Python -> GUT (mobile)
# -> GUT (gl_compatibility)
# Aufruf:  tools/run_tests.sh [pfad/zu/godot] [--quick]
set -uo pipefail
GODOT_BIN="${1:-${GODOT_BIN:-godot}}"
QUICK="${2:-}"
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR" || exit 1

mkdir -p build/test-results
fail=0

echo "=== [1/5] Godot: $(command -v "$GODOT_BIN" >/dev/null 2>&1 && "$GODOT_BIN" --version || echo MISSING)"
if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
  echo "Godot-Binary nicht gefunden. Siehe RUN_AND_OPTIMIZE.md (Abschnitt 'Engine-Build')."
  exit 127
fi

echo "=== [2/5] Import / Klassenregistrierung (headless)"
"$GODOT_BIN" --headless --path . --import 2>&1 | tee build/test-results/import.log | tail -n 20
if grep -qE "SCRIPT ERROR|Parse Error|Failed to load" build/test-results/import.log; then
  echo "!! Import meldet Skriptfehler"; fail=1
fi

echo "=== [3/5] Skripte: parst JEDES .gd? (gdlint uebersieht Strukturfehler)"
if "$GODOT_BIN" --headless --path . -s tools/check_scripts.gd > build/test-results/check-scripts.log 2>&1; then
  tail -n 1 build/test-results/check-scripts.log
else
  grep -E "^KAPUTT:" build/test-results/check-scripts.log | head -n 20
  echo "!! Mindestens ein Skript parst nicht (siehe oben)"
  fail=1
fi

echo "=== [4/5] Python-Werkzeuge (Clip-Namen, Geo-Pipeline)"
if command -v python3 >/dev/null 2>&1; then
  if ! python3 tests/python/test_animations_import_check.py > build/test-results/python-tools.log 2>&1; then
    tail -n 25 build/test-results/python-tools.log
    echo "!! Python-Tests fehlgeschlagen"
    fail=1
  else
    tail -n 3 build/test-results/python-tools.log
  fi
else
  echo "python3 fehlt — Python-Tests uebersprungen"
fi

run_gut() {
  local method="$1"
  local out="build/test-results/gut-${method}.log"
  echo "=== GUT (--rendering-method ${method})"
  "$GODOT_BIN" --headless --path . --rendering-method "${method}" \
    -s addons/gut/gut_cmdln.gd -gconfig=.gutconfig.json -gexit 2>&1 | tee "$out" | tail -n 40
  local rc=${PIPESTATUS[0]}
  if grep -qE "SCRIPT ERROR|Parse Error|ObjectDB instances leaked|NaN" "$out"; then
    echo "!! ${method}: Fehler im Log"; fail=1
  fi
  if [ "$rc" -ne 0 ] && [ "$rc" -ne 2 ]; then
    # GUT exit codes: 0 = alle Tests gruen, 1 = Fehler, 2 = Warnungen
    echo "!! ${method}: GUT exit code ${rc}"; fail=1
  fi
}

if [ "$QUICK" = "--quick" ]; then
  "$GODOT_BIN" --headless --path . -s addons/gut/gut_cmdln.gd -gconfig=.gutconfig.json -gexit 2>&1 | tail -n 40
else
  run_gut mobile
  run_gut gl_compatibility
fi

echo "=== [5/5] Zusammenfassung"
if [ "$fail" -eq 0 ]; then echo "ALLE TESTS GRUEN"; else echo "ES GIBT FEHLER (siehe build/test-results/)"; fi
exit "$fail"
