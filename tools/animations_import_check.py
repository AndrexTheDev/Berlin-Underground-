#!/usr/bin/env python3
"""Prueft heruntergeladene Animations-GLBs gegen den Projektkatalog.

Warum das ein eigener Schritt ist: `data/animations.json` nennt 52 Clip-IDs mit
ihrem **Original-Clipnamen** aus den Quaternius-Paketen ("Walk_Loop",
"Pistol_Shoot", ...). Ein Tippfehler dort faellt im Spiel nicht auf — die
Animationssuche findet den Clip nicht und die Figur bleibt in der Ruhepose. Auf
einer Onboard-GPU sieht das aus wie "Animation ist aus", nicht wie "Name falsch".

Dieses Werkzeug liest die GLB-Dateien (JSON-Chunk, keine Binärdaten) und
vergleicht die *tatsaechlich enthaltenen* Animationsnamen mit dem Katalog.

Es wird **nichts heruntergeladen** — es prueft, was bereits in
`assets/animations/` liegt (THIN-REPO: Binaerdateien bleiben ausserhalb des
Repos, geholt von `tools/asset_fetch.py --targets animations`).

Aufruf:
    python3 tools/animations_import_check.py
    python3 tools/animations_import_check.py --animations assets/animations
    python3 tools/animations_import_check.py --json      # Maschinenlesbar

Exit-Codes (wie `build_transit_stops.py`):
    0  alles vorhanden, alle Clip-Namen stimmen
    1  Katalog- oder Aufruffehler (Datei fehlt/kaputt)
    2  Clip-Namen im Katalog, die in keiner GLB vorkommen
    3  GLB-Dateien fehlen (noch nicht heruntergeladen) — kein Fehler im
       Katalog, aber der Stand ist "prozeduraler Ersatz"
"""
from __future__ import annotations

import argparse
import json
import os
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, "data", "animations.json")
DEFAULT_DIR = os.path.join(ROOT, "assets", "animations")

# Dateinamen, die das Projekt erwartet (so heissen sie im Quaternius-Zip).
EXPECTED = {
    "quaternius_ual1": ["UAL1_Standard.glb", "UniversalAnimationLibrary.glb",
                        "universal_animation_library.glb", "UAL1.glb"],
    "quaternius_ual2": ["UAL2_Standard.glb", "UniversalAnimationLibrary2.glb",
                        "universal_animation_library_2.glb", "UAL2.glb"],
}


def read_glb_json(path: str) -> dict:
    """Liest den JSON-Chunk einer GLB. Reines Struct-Lesen, kein Parser-Dep."""
    with open(path, "rb") as f:
        header = f.read(12)
        if len(header) < 12:
            raise ValueError("Datei zu kurz fuer eine GLB: %s" % path)
        magic, version, _length = struct.unpack("<III", header)
        if magic != 0x46546C67:  # 'glTF'
            raise ValueError("keine GLB-Datei (magic fehlt): %s" % path)
        if version != 2:
            raise ValueError("GLB-Version %d, erwartet 2: %s" % (version, path))
        while True:
            chunk_len_raw = f.read(8)
            if len(chunk_len_raw) < 8:
                raise ValueError("GLB ohne JSON-Chunk: %s" % path)
            chunk_len, chunk_type = struct.unpack("<II", chunk_len_raw)
            data = f.read(chunk_len)
            if chunk_type == 0x4E4F534A:  # 'JSON'
                return json.loads(data.decode("utf-8"))
            # BIN-Chunk ueberspringen
            if len(data) < chunk_len:
                raise ValueError("GLB abgeschnitten: %s" % path)


def animations_of(path: str) -> list[str]:
    doc = read_glb_json(path)
    return [str(a.get("name", "")) for a in doc.get("animations", [])]


def find_files(directory: str) -> dict[str, str]:
    """Quelle -> gefundener Dateipfad."""
    out: dict[str, str] = {}
    if not os.path.isdir(directory):
        return out
    vorhanden = set(os.listdir(directory))
    for source, kandidaten in EXPECTED.items():
        for name in kandidaten:
            if name in vorhanden:
                out[source] = os.path.join(directory, name)
                break
    return out


def check(catalog_path: str = CATALOG, directory: str = DEFAULT_DIR) -> dict:
    result = {
        "catalog": catalog_path,
        "directory": directory,
        "clips_im_katalog": 0,
        "dateien": {},
        "fehlende_dateien": [],
        "clips_im_katalog_nicht_in_glb": [],
        "clips_in_glb_nicht_im_katalog": [],
        "status": "",
    }
    if not os.path.isfile(catalog_path):
        result["status"] = "katalog_fehlt"
        return result
    with open(catalog_path, encoding="utf-8") as f:
        katalog = json.load(f)
    clips = katalog.get("clips", [])
    result["clips_im_katalog"] = len(clips)

    dateien = find_files(directory)
    result["dateien"] = dateien
    for source in {c.get("source") for c in clips}:
        if source in EXPECTED and source not in dateien:
            result["fehlende_dateien"].append(source)

    if not dateien:
        result["status"] = "glb_fehlt"
        return result

    # Alle Clip-Namen sammeln, die in irgendeiner vorhandenen GLB stecken.
    vorhanden: set[str] = set()
    for source, pfad in dateien.items():
        result["dateien"][source] = pfad
        try:
            vorhanden.update(n for n in animations_of(pfad) if n)
        except (ValueError, struct.error) as exc:
            result.setdefault("fehler", []).append("%s: %s" % (pfad, exc))

    for c in clips:
        name = str(c.get("clip", ""))
        if name and name not in vorhanden:
            result["clips_im_katalog_nicht_in_glb"].append(
                {"id": c.get("id"), "clip": name, "source": c.get("source")})
    bekannt = {str(c.get("clip", "")) for c in clips}
    result["clips_in_glb_nicht_im_katalog"] = sorted(vorhanden - bekannt)

    if result["clips_im_katalog_nicht_in_glb"]:
        result["status"] = "clip_namen_falsch"
    else:
        result["status"] = "ok"
    return result


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--catalog", default=CATALOG)
    ap.add_argument("--animations", default=DEFAULT_DIR)
    ap.add_argument("--json", action="store_true", help="Maschinenlesbare Ausgabe")
    args = ap.parse_args(argv)

    r = check(args.catalog, args.animations)
    status = r["status"]
    if args.json:
        print(json.dumps(r, indent=2, ensure_ascii=False))
    else:
        print("Katalog: %s (%d Clips)" % (r["catalog"], r["clips_im_katalog"]))
        if status == "katalog_fehlt":
            print("FEHLER: %s" % r["catalog"])
            return 1
        if status == "glb_fehlt":
            print("Keine Animations-GLB in %s" % r["directory"])
            print("  -> Spiel laeuft mit prozeduralem Ersatz (AnimProcedural).")
            print("  -> Holen mit: python3 tools/asset_fetch.py --targets animations --out assets")
            return 3
        for source, pfad in r["dateien"].items():
            print("  %-18s %s" % (source, os.path.basename(pfad)))
        if r.get("fehler"):
            for f in r["fehler"]:
                print("  FEHLER %s" % f)
        fehlend = r["clips_im_katalog_nicht_in_glb"]
        if fehlend:
            print("%d Clip-Namen aus dem Katalog fehlen in den GLB:" % len(fehlend))
            for e in fehlend[:20]:
                print("  %-22s -> '%s' (%s)" % (e["id"], e["clip"], e["source"]))
            if len(fehlend) > 20:
                print("  ... und %d weitere" % (len(fehlend) - 20))
            return 2
        ungenutzt = r["clips_in_glb_nicht_im_katalog"]
        print("Alle Katalog-Clips gefunden. %d Clip(s) in den GLB ungenutzt." % len(ungenutzt))
    if status == "ok":
        return 0
    if status == "glb_fehlt":
        return 3
    if status == "clip_namen_falsch":
        return 2
    return 1


if __name__ == "__main__":
    sys.exit(main())
