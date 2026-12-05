#!/usr/bin/env python3
"""Erzeugt minimale X11/EGL/GL-Stubs, damit das bpy-Wheel (Blender 4.5 LTS) auf
einem nackten Debian ohne Mesa/X11-Clientlibs importierbar ist.

Hintergrund: bpy linkt hart gegen libXrender, libXfixes, libXi, libxkbcommon,
libICE, libSM, libGL und laedt libEGL zur Laufzeit. Ohne diese Libs bricht schon
`import bpy` ab — obwohl wir nie ein Fenster oeffnen (Blender laeuft im
Hintergrundmodus und rendert mit Cycles-CPU).

Loesung: Wir kompilieren Shared-Object-Stubs mit exakt den benoetigten Symbolen.
Der Loader ist zufrieden; jede echte Nutzung eines X11/GL-Aufrufs wuerde
fehlschlagen — deshalb darf dieser Pfad nur fuer Headless-Arbeit genutzt werden.

Das Skript ist idempotent und wird von tools/blender/run_bpy.sh aufgerufen.
"""
import collections
import os
import re
import subprocess
import sys

LIBS = [
    "libXrender.so.1", "libXfixes.so.3", "libXi.so.6", "libxkbcommon.so.0",
    "libICE.so.6", "libSM.so.6", "libGL.so.1", "libEGL.so.1",
]
SYMBOL_VERSION = {"libxkbcommon.so.0": "V_0.5.0"}
PREFIXES = {
    "libXrender.so.1": ("XRender",),
    "libXfixes.so.3": ("XFixes",),
    "libXi.so.6": ("X",),
    "libxkbcommon.so.0": ("xkb_", "xkb"),
    "libICE.so.6": ("Ice",),
    "libSM.so.6": ("Smc",),
    "libGL.so.1": ("gl", "X", "_Xi"),
    "libEGL.so.1": ("egl",),
}
SEED = {
    "libGL.so.1": [
        "glXGetProcAddress", "glXGetProcAddressARB", "glXMakeCurrent", "glXMakeContextCurrent",
        "glXCreateContext", "glXCreateNewContext", "glXDestroyContext", "glXSwapBuffers",
        "glXChooseFBConfig", "glXGetVisualFromFBConfig", "glXGetCurrentDisplay",
        "glXGetCurrentContext", "glXGetCurrentDrawable", "glXQueryContext", "glXCreateWindow",
        "glFinish",
    ],
    "libXfixes.so.3": ["XFixesShowCursor", "XFixesHideCursor"],
    "libXi.so.6": ["XOpenDevice", "XCloseDevice", "XFreeDeviceList", "XGetExtensionVersion",
                   "XSelectExtensionEvent", "XQueryDeviceState", "XFreeDeviceState",
                   "_XiGetDevicePresenceNotifyEvent"],
    "libxkbcommon.so.0": ["xkb_state_update_mask", "xkb_keymap_new_from_string",
                          "xkb_compose_state_reset", "xkb_state_unref", "xkb_state_new",
                          "xkb_keymap_mod_get_index", "xkb_compose_state_new",
                          "xkb_state_key_get_one_sym", "xkb_compose_state_get_status",
                          "xkb_compose_state_get_utf8", "xkb_state_serialize_mods",
                          "xkb_compose_state_unref", "xkb_compose_table_unref"],
    "libEGL.so.1": ["eglGetProcAddress", "eglGetCurrentContext", "eglGetDisplay", "eglInitialize",
                    "eglChooseConfig", "eglCreateContext", "eglMakeCurrent", "eglGetConfigAttrib",
                    "eglQueryString", "eglBindAPI", "eglCreatePbufferSurface", "eglDestroyContext",
                    "eglTerminate", "eglGetError", "eglGetCurrentDisplay", "eglQueryContext",
                    "eglGetCurrentSurface", "eglSwapBuffers"],
}


def target_lib(symbol: str):
    for lib, prefixes in PREFIXES.items():
        if symbol.startswith(tuple(prefixes)):
            return lib
    return None


def main(out_dir: str) -> int:
    os.makedirs(out_dir, exist_ok=True)
    symbols = collections.defaultdict(set)
    for lib, names in SEED.items():
        symbols[lib].update(names)

    def compile_all() -> None:
        for lib in LIBS:
            names = sorted(symbols[lib]) or ["_bpy_stub_empty"]
            src = "".join("long %s(void) { return 0; }\n" % n for n in names)
            c_path = os.path.join(out_dir, lib + ".c")
            with open(c_path, "w", encoding="utf-8") as f:
                f.write(src)
            cmd = ["gcc", "-shared", "-fPIC", "-o", os.path.join(out_dir, lib), c_path]
            if lib in SYMBOL_VERSION:
                map_path = os.path.join(out_dir, lib + ".map")
                with open(map_path, "w", encoding="utf-8") as f:
                    f.write("%s { global: *; };\n" % SYMBOL_VERSION[lib])
                cmd.insert(3, "-Wl,--version-script=%s" % map_path)
            subprocess.run(cmd, check=True)

    compile_all()

    env = dict(os.environ, LD_LIBRARY_PATH=out_dir)
    venv_python = sys.executable
    for _ in range(400):
        proc = subprocess.run(
            [venv_python, "-c", "import bpy; print('BPY_OK', bpy.app.version_string)"],
            capture_output=True, text=True, env=env, cwd=out_dir,
        )
        out = proc.stdout + proc.stderr
        if "BPY_OK" in out:
            print("[stubs] bpy import OK:", out.strip().splitlines()[-1])
            return 0
        match = re.search(r"undefined symbol: (\w+)", out)
        if not match:
            print("[stubs] unexpected failure:\n" + out.strip()[-800:], file=sys.stderr)
            return 1
        lib = target_lib(match.group(1))
        if lib is None:
            print("[stubs] unbekanntes Symbol:", match.group(1), file=sys.stderr)
            return 1
        symbols[lib].add(match.group(1))
        compile_all()
    print("[stubs] Symbolschleife nicht konvergiert", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "build/bpy/stubs"))
