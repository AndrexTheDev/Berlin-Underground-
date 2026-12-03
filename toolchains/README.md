# Toolchain-Cache

Hier liegt der vorgebaute Godot-Editor dieses Projekts — **absichtlich im Repo**
und nicht nur als Download-Skript, damit ein frischer Checkout ohne Netzzugang
auf fremde Hosts sofort lauffähig ist.

| Datei | Inhalt | Größe |
|---|---|---|
| `godot-headless-4.7.2-linux-x86_64.xz` | Godot 4.7.2-stable custom build, headless-only | 57 MB |
| `wheels/*.whl` | scons 4.11.1, gdtoolkit 4.5.0 + Abhängigkeiten (Offline-`gdlint`) | 6,7 MB |

## Warum headless-only

Der Build ist bewusst konfiguriert als

```
platform=linuxbsd target=editor vulkan=no opengl3=no x11=no wayland=no
d3d12=no metal=no lto=none optimize=size debug_symbols=no
```

Er kann also `--headless` (Import, GUT-Tests, Benchmarks) — aber **kein Fenster
und keinen Framebuffer** öffnen. Für die Sichtprüfung von Assets und Welt wird
deshalb Blender/Cycles-CPU benutzt (`tools/blender/run_bpy.sh`), nicht Godot.

Wer einen Build mit Vulkan/OpenGL braucht (Spielen am eigenen Rechner), baut
selbst: `RUN_AND_OPTIMIZE.md` Abschnitt 1, oder
`tools/bootstrap_toolchain.sh --from-source`.

## Auspacken

```bash
cd toolchains
unxz godot-headless-4.7.2-linux-x86_64.xz
chmod +x godot-headless-4.7.2-linux-x86_64
./godot-headless-4.7.2-linux-x86_64 --version     # 4.7.2.stable.custom_build
```

`tools/bootstrap_toolchain.sh` macht das automatisch und legt das Binary unter
`build/toolchain/godot/godot` ab (dort greift `.gitignore`).

## Prüfsumme

```
b94b4e05e96a37e9302828f0756beb85e00a0033a2edb41f03d639a22ce944d0  godot-headless-4.7.2-linux-x86_64.xz
```

## Lizenz

Godot ist MIT-lizenziert (siehe `LICENSE` der Engine bzw.
`ASSETS_LICENSE_MANIFEST.md`). Der Build enthält den Godot-Quelltext aus
`codeload.github.com/godotengine/godot` Tag `4.7.2-stable`.

## Python-Wheels (`wheels/`)

Damit `gdlint` **ohne PyPI** läuft. Der Satz ist exakt das, was `pip freeze`
der Projekt-Umgebung ausgibt — kein Sammelsurium:

```bash
build/toolchain/py/venv/bin/pip install --no-index --find-links toolchains/wheels \
  "gdtoolkit==4.*" scons
```

Verifiziert in einer frischen `venv` ohne Netzzugang: beide Binaries
(`gdlint`, `scons`) landen korrekt.

## Was hier *nicht* liegt: bpy

**bpy 4.5.9** (Blender 4.5 LTS als Python-Modul) ist ein 373-MB-Wheel
(347 MB als xz). Das ist **zu groß für Git** — es würde das Repo bei jedem
Klon um ein Drittel Gigabyte aufblähen, für ein Werkzeug, das nur die
Sichtprüfungs- und Bake-Skripte brauchen.

Stattdessen ein **dokumentierter Maschinen-Cache**:

```bash
# einmalig, mit Netz:
pip download --no-deps -d ~/.cache/bpy-wheels bpy==4.5.9
# danach ohne Netz:
tools/bootstrap_toolchain.sh
```

`tools/bootstrap_toolchain.sh` probiert der Reihe nach:

1. `~/.cache/bpy-wheels/bpy-4.5.9-*.whl` (per `BPY_WHEEL_CACHE` übersteuerbar)
2. PyPI — und legt das Wheel danach im Cache ab, damit der Download nur
   **einmal** passiert

`--check` zeigt an, ob der Cache belegt ist.

### Prüfsumme des Wheels

```
sha256  0bca32fe0658388f5ef669631220d714…  bpy-4.5.9-cp311-cp311-manylinux_2_28_x86_64.whl
```

Die vollständige Summe steht in `ASSETS_LICENSE_MANIFEST.md` Abschnitt 4.

## Godot-Quellbaum

1,4 GB, nur für `--from-source` nötig; wird von `bootstrap_toolchain.sh`
aus `codeload.github.com` geholt.
