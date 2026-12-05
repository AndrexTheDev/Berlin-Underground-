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

# Dateinamen, die das Projekt erwartet. Quaternius liefert die Bibliothek als
# `.gltf` + externe `.bin` (nicht als selbsttragende `.glb`); Godot importiert
# beide Formen. Die Reihenfolge ist die Vorzugswahl.
EXPECTED = {
    "quaternius_ual1": ["AnimationLibrary_Godot_Standard.gltf",
                        "UAL1_Standard.glb", "UniversalAnimationLibrary.glb",
                        "universal_animation_library.glb", "UAL1.glb"],
    "quaternius_ual2": ["UAL2_Standard.glb", "UniversalAnimationLibrary2.glb",
                        "universal_animation_library_2.glb", "UAL2.glb"],
}


def godot_clip_name(raw: str) -> str:
    """Wie Godot einen Clip-Namen beim glTF-Import umschreibt.

    Gemessen (Godot 4.7.2, `--import` + Probe): aus `Walk_Loop` wird `Walk`.
    Der Importer entfernt die Endung `_Loop` / `_loop`, weil er sie als
    Schleifen-Marker liest. Der Katalog in `data/animations.json` fuehrt aber
    die **Originalnamen** — ohne diese Umschreibung meldet der Pruefer 21 von
    31 Clips als "fehlt", obwohl alle 31 in der Datei stehen.
    """
    for suffix in ("_Loop", "_loop"):
        if raw.endswith(suffix) and len(raw) > len(suffix):
            return raw[: -len(suffix)]
    return raw


def read_glb_json(path: str) -> dict:
    """Liest den JSON-Teil einer `.glb` **oder** einer `.gltf`.

    Quaternius liefert `.gltf` (reiner JSON-Text) mit externer `.bin`. Frueher
    konnte dieses Werkzeug nur `.glb` — die Datei lag im Ordner und der Pruefer
    meldete trotzdem "keine Animations-GLB" (Exit 3), also "nichts vorhanden",
    obwohl 46 Clips da waren.
    """
    if path.lower().endswith((".gltf", ".json")):
        with open(path, "rb") as f:
            return json.loads(f.read().decode("utf-8"))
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


def joints_of(path: str) -> list[str]:
    """Knochennamen des ersten Skins (Reihenfolge wie im Skin)."""
    doc = read_glb_json(path)
    nodes = doc.get("nodes", [])
    for skin in doc.get("skins", []):
        names = []
        for idx in skin.get("joints", []):
            if 0 <= int(idx) < len(nodes):
                names.append(str(nodes[int(idx)].get("name", "")))
        if names:
            return names
    return []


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

    # Clips einer Quelle, deren Datei GAR NICHT da ist, sind kein Namensfehler:
    # das ist ein fehlendes optionales Paket. Frueher zaehlten sie mit, und ein
    # vollstaendig richtiger Katalog meldete "clip_namen_falsch", sobald nur das
    # zweite Paket (UAL2) fehlte — der Pruefer konnte "falscher Name" und
    # "Paket nicht geholt" nicht unterscheiden.
    fehlende_quellen = set(result["fehlende_dateien"])
    for c in clips:
        name = str(c.get("clip", ""))
        if not name:
            continue
        eintrag = {"id": c.get("id"), "clip": name, "source": c.get("source")}
        if name in vorhanden:
            continue
        if str(c.get("source")) in fehlende_quellen:
            result.setdefault("clips_aus_fehlendem_paket", []).append(eintrag)
        else:
            result["clips_im_katalog_nicht_in_glb"].append(eintrag)
    # Godot strippt beim Import die Endung `_Loop` (`Walk_Loop` -> `Walk`).
    bekannt = set()
    for c in clips:
        roh = str(c.get("clip", ""))
        bekannt.add(roh)
        bekannt.add(godot_clip_name(roh))
    result["clips_in_glb_nicht_im_katalog"] = sorted(
        n for n in vorhanden if n not in bekannt)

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
        aus_paket = r.get("clips_aus_fehlendem_paket", [])
        if aus_paket:
            quellen = sorted({e["source"] for e in aus_paket})
            print("Alle Clips der vorhandenen Pakete gefunden.")
            print("  Optionales Paket fehlt: %s (%d Clips im Katalog) — kein Fehler."
                  % (", ".join(quellen), len(aus_paket)))
            print("  Holen mit: python3 tools/animations_import_check.py --paket %s"
                  % quellen[0])
        else:
            print("Alle Katalog-Clips gefunden.")
        print("  %d Clip(s) in den GLB ungenutzt." % len(ungenutzt))
    if status == "ok":
        return 0
    if status == "glb_fehlt":
        return 3
    if status == "clip_namen_falsch":
        return 2
    return 1


if __name__ == "__main__":
    sys.exit(main())
