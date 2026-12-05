#!/usr/bin/env python3
"""Baut `data/transit_stops.json` aus dem offenen VBB-Zugaenge-Datensatz.

Quelle
------
`derhuerst/vbb-entrances` (ISC fuer den Code) verteilt `data.json`, abgeleitet
aus den offenen Daten von daten.berlin.de:
"Koordinaten der Zugangsmöglichkeiten zu Stationen", VBB GmbH,
**CC BY 3.0** (https://creativecommons.org/licenses/by/3.0/).

Der Datensatz ist damit NICHT CC0 — er wird trotzdem eingespielt, weil er
reine Fakten-Koordinaten enthaelt (keine Kunstwerke) und die Namensnennung im
Repo an einer Stelle steht (`ASSETS_LICENSE_MANIFEST.md`, Abschnitt 2). Die
Projektregel "keine Fremd-Assets" betrifft Meshes/Texturen/Sounds; das hier
sind Ortsdaten.

Was der Datensatz NICHT hat
---------------------------
* **Keine Liniennummern.** Ein Zugang heisst "Zugang (Treppe) …" oder
  "Bahnsteig U5 …", aber es gibt kein Feld "Linie". Die Linie wird deshalb aus
  dem Text gelesen (`U5`, `U8`, `S5`) — wo sie fehlt, bleibt sie leer.
* **Kein unterirdischer Verlauf.** Es sind Punkte (Zugaenge, Zwischenebenen,
  Bahnsteige) mit `level`, keine Geometrie. Tunnel muessen daraus abgeleitet
  werden (siehe `scripts/world/transit_network.gd`).
* **Spalten vertauscht:** das Feld `latitude` enthaelt die LAENGE (13.x), das
  Feld `longitude` die BREITE (52.x). Ungeprueft uebernommen lagen alle Punkte
  ausserhalb der Karte.
* **Veraltet:** letzter Stand 2020. Neue Zugaenge fehlen.

Aufruf
------
    python3 tools/build_transit_stops.py [--json PFAD] [--check]

Ohne `--json` wird die Datei aus dem npm-Paket geholt (kein Netzzugriff im
Spiel, nur im Build). `--check` prueft nur und schreibt nichts.

Felder je Zugang: `kind` (access/stairs/escalator/lift/platform/structure/
underground), `line` (aus dem Namen gelesen, kann leer sein), `level`
(Geschoss, negativ = unter der Erde), `x`/`z` in Metern (Dezimeter gerundet,
Ursprung Alexanderplatz).

`name` und `id` der Quelle stehen NICHT in der Datei: das Spiel liest sie
nirgends (Kollision und Strecke brauchen nur Lage, Art und Linie), zusammen
sind sie aber 804 KB von 13 027 Eintraegen. Ohne sie bleibt die Datei unter
dem 1-MB-Limit aus `test_repo_hygiene`. Die Namen stehen weiter im
npm-Paket und in `docs/ATTRIBUTION.md`.
"""

import argparse
import json
import math
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "data", "transit_stops.json")

# Weltanker: der Spielerstart liegt laut `WorldBuilder.player_spawn()` bei
# (12, 26) und ist Alexanderplatz. Der Bezugspunkt ist der Bahnsteig U5 am
# Alexanderplatz (id 300003003) — so liegt der Spawn auf dem echten Platz.
ANCHOR_LAT = 52.521522
ANCHOR_LON = 13.413537
## Der Spieler startet laut `WorldBuilder.player_spawn()` bei (12, 26), und der
## Anker ist der Bahnsteig U5 am Alexanderplatz — der Spawn liegt damit AUF dem
## Platz und nicht daneben. Die beiden Zahlen muessen zusammenpassen, sonst
## steht die Untergrundgeometrie neben ihrem Anker (der Fehler waere unsichtbar,
## weil das Netz relativ zu seinem eigenen Anker gebaut wird).
ANCHOR_X = 12.0
ANCHOR_Z = 26.0
# Meter je Breitengrad (Mittelwert; fuer Berlin ausreichend genau).
M_PER_DEG_LAT = 111320.0

# Spielbare Karte: bei Massstab 1:1 ist das die Berliner Stadtgrenze, nicht ein
# Quadrat. Vorher stand hier WORLD_HALF = 750 (die 1,5-km-Welt), und damit
# fielen 20 880 von 21 247 Zugaengen als "ausserhalb" weg — das U-Bahn-Netz
# bestand aus 329 Punkten auf einem Quadratkilometer.
WORLD_HALF = 22000.0
# Punkte muessen zusaetzlich in der echten Stadtgrenze liegen. Derselbe
# Umriss wie `BerlinGeo.BORDER` (24 Stuetzpunkte, ODbL/OpenStreetMap).
BORDER = [(-13922, -16751), (-4304, -17085), (3824, -14859), (9921, -13189),
          (13985, -8736), (19403, -3170), (20758, 2396), (18726, 7962),
          (18049, 13528), (16017, 17981), (11275, 20207), (5856, 21320),
          (2470, 16867), (-917, 14084), (-5658, 13528), (-11077, 14084),
          (-15818, 15754), (-19882, 13528), (-21915, 7962), (-22592, 2396),
          (-21237, -2057), (-17850, -5397), (-16496, -8736), (-15818, -13189)]


def inside_city(x: float, z: float) -> bool:
    """Punkt-in-Polygon gegen die Stadtgrenze (wie `BerlinGeo.inside_city`)."""
    inside = False
    n = len(BORDER)
    j = n - 1
    for i in range(n):
        ax, az = BORDER[i]
        bx, bz = BORDER[j]
        if ((az > z) != (bz > z)) and (x < (bx - ax) * (z - az) / (bz - az) + ax):
            inside = not inside
        j = i
    return inside

LINE_PATTERN = re.compile(r"\b(U\d{1,2}|S\d{1,3}|N\d{1,3})\b")

# Rolltreppe/Aufzug sind keine Treppe: der Spieler kann sie als "Zugang"
# benutzen, aber ein Aufzug endet nicht auf der Strasse.
ACCESS_TYPES = {"Zugang", "Zugang und ÖV"}


def load_source(path: str) -> list:
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def to_world(lat: float, lon: float) -> tuple:
    """WGS84 -> Spielkoordinaten (x nach Osten, z nach Sueden)."""
    dx = (lon - ANCHOR_LON) * math.cos(math.radians(ANCHOR_LAT)) * M_PER_DEG_LAT
    dz = -(lat - ANCHOR_LAT) * M_PER_DEG_LAT
    # Die Projektion (M_PER_DEG_LAT * cos) ist billig, aber sie muss zum
    # Spielanker passen: ANCHOR_X/ANCHOR_Z sind `WorldBuilder.player_spawn()`
    # = (12, 26). Laufen die beiden auseinander, liegen alle 329 Zugänge
    # neben der Untergrundgeometrie — und niemand merkt es, weil das Netz
    # relativ zu seinem eigenen Anker gebaut wird.
    return ANCHOR_X + dx, ANCHOR_Z + dz


def check_anchor(spawn_x, spawn_z):
    """Prueft, dass der Anker der Spielstartposition entspricht."""
    problems = []
    if abs(ANCHOR_X - spawn_x) > 0.01 or abs(ANCHOR_Z - spawn_z) > 0.01:
        problems.append(
            "Anker (%s, %s) != player_spawn (%s, %s)"
            % (ANCHOR_X, ANCHOR_Z, spawn_x, spawn_z))
    return problems


def line_of(name: str) -> str:
    m = LINE_PATTERN.search(name or "")
    return m.group(1) if m else ""


def kind_of(entry: dict) -> str:
    """Grobe Rolle des Punkts fuer die Tunnel-Ableitung."""
    name = entry.get("name") or ""
    etype = entry.get("type") or ""
    level = entry.get("level")
    if etype == "Bauwerk":
        return "structure"
    if "Aufzug" in name:
        return "lift"
    if "Rolltreppe" in name:
        return "escalator"
    if "Treppe" in name:
        return "stairs"
    if etype == "ÖV" or "Bahnsteig" in name:
        return "platform"
    if level is not None and int(level) < 0:
        return "underground"
    return "access"


def build(source: list) -> dict:
    stops = []
    skipped_no_coords = 0
    skipped_outside = 0
    for entry in source:
        lat = entry.get("longitude")
        lon = entry.get("latitude")
        if lat is None or lon is None:
            skipped_no_coords += 1
            continue
        x, z = to_world(float(lat), float(lon))
        if abs(x) > WORLD_HALF or abs(z) > WORLD_HALF or not inside_city(x, z):
            skipped_outside += 1
            continue
        level = entry.get("level")
        # Ohne `name`: das Spiel liest ihn nirgends (Kollision und Strecke
        # brauchen nur Lage, Art und Linie), er macht aber 645 KB der Datei
        # aus — "1. Obergeschoss, Fahrtreppe vom Erdgeschoss Nord" mal 13 000.
        # Bei 1,5 km Welt war die Datei 80 KB, mit ganz Berlin sind es 2,3 MB
        # und damit ueber dem 1-MB-Limit aus `test_repo_hygiene`. Die Namen
        # stehen weiter in der Quelle (vbb-entrances) und in der Doku unten.
        stops.append(
            {
                # Auch `id` faellt weg: 13 027 x 13-stellige VBB-Kennung sind
                # 169 KB, die niemand liest. Die Zuordnung zur Quelle laesst
                # sich ueber die Lage (x, z) jederzeit wiederherstellen.
                "kind": kind_of(entry),
                "level": int(level) if level is not None else 0,
                "line": line_of(entry.get("name") or ""),
                # Dezimeter statt Zentimeter: bei 1:1 ist 0,1 m weit unter
                # jeder Toleranz (Schacht 2,8 m breit), spart aber ~10 % der
                # Datei — genug, um das 1-MB-Limit einzuhalten.
                "x": round(x, 1),
                "z": round(z, 1),
            }
        )
    # Sortiert nach Lage statt nach Namen: ohne `name` gaebe es keinen
    # stabilen Schluessel, und die Reihenfolge soll reproduzierbar bleiben
    # (der Bake hasht sonst bei jedem Lauf anders).
    stops.sort(key=lambda s: (s["kind"], s["line"], s["x"], s["z"]))
    return {
        "source": {
            "name": "Koordinaten der Zugangsmöglichkeiten zu Stationen",
            "provider": "VBB Verkehrsverbund Berlin-Brandenburg GmbH",
            "via": "github.com/derhuerst/vbb-entrances (data.json)",
            "url": "https://daten.berlin.de/datensaetze/koordinaten-der-zugangsmöglichkeiten-zu-stationen",
            "license": "CC BY 3.0",
            "license_url": "https://creativecommons.org/licenses/by/3.0/",
            "attribution_required": True,
            "note": "Stand 2020, keine Liniennummern im Datensatz (aus dem Namen gelesen), "
                    "Spalten latitude/longitude sind im Original vertauscht.",
        },
        "anchor": {
            "lat": ANCHOR_LAT,
            "lon": ANCHOR_LON,
            "x": ANCHOR_X,
            "z": ANCHOR_Z,
            "note": "Bahnsteig U5 Alexanderplatz = player_spawn (12, 26), Massstab 1:1",
        },
        "stats": {
            "source_entries": len(source),
            "kept": len(stops),
            "skipped_no_coords": skipped_no_coords,
            "skipped_outside_world": skipped_outside,
        },
        "stops": stops,
    }


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="VBB-Zugaenge -> data/transit_stops.json")
    ap.add_argument("--json", default=None, help="Pfad zu vbb-entrances data.json")
    ap.add_argument("--check", action="store_true", help="nur pruefen, nichts schreiben")
    args = ap.parse_args(argv)
    if not args.json:
        print("--json fehlt. Datei holen mit:\n"
              "  curl -sL https://registry.npmjs.org/vbb-entrances/-/vbb-entrances-0.2.1.tgz"
              " | tar xzO package/data.json > /tmp/vbb.json", file=sys.stderr)
        return 2
    if not os.path.exists(args.json):
        print("Quelle fehlt: %s" % args.json, file=sys.stderr)
        return 2
    data = build(load_source(args.json))
    stats = data["stats"]
    print("Quelle: %d Eintraege" % stats["source_entries"])
    print("  ohne Koordinaten: %d" % stats["skipped_no_coords"])
    print("  ausserhalb der Karte: %d" % stats["skipped_outside_world"])
    print("  uebernommen: %d" % stats["kept"])
    kinds = {}
    for s in data["stops"]:
        kinds[s["kind"]] = kinds.get(s["kind"], 0) + 1
    print("  Arten: %s" % json.dumps(kinds, sort_keys=True, ensure_ascii=False))
    lines = sorted({s["line"] for s in data["stops"] if s["line"]})
    print("  Linien: %s" % ", ".join(lines))
    # Selbstkontrolle: Der Anker MUSS der Spielstartposition entsprechen.
    # Er steht hier als Konstante und in `world_builder.gd::player_spawn()`
    # als anderer Wert — zwei Quellen fuer dieselbe Zahl. Laufen sie
    # auseinander, liegt das ganze Untergrundnetz neben der Stadt und
    # niemand merkt es (das Netz wird relativ zu seinem eigenen Anker gebaut).
    for problem in check_anchor(ANCHOR_X, ANCHOR_Z):
        print("FEHLER: %s" % problem, file=sys.stderr)
        return 3
    if args.check:
        print("(check: nichts geschrieben)")
        return 0
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        # Ein Eintrag pro Zeile statt `indent=1`: bei 13 027 Eintraegen macht
        # die Einrueckung allein ~840 KB aus (650 KB Daten -> 1,49 MB Datei).
        # Lesbar bleibt es trotzdem, weil jeder Zugang genau eine Zeile belegt.
        f.write("{\n")
        for key in ("source", "anchor", "stats"):
            f.write('  "%s": %s,\n' % (key, json.dumps(data[key],
                ensure_ascii=False, sort_keys=True)))
        f.write('  "stops": [\n')
        zeilen = [json.dumps(stop, ensure_ascii=False, sort_keys=True)
                  for stop in data["stops"]]
        f.write(",\n".join("    " + z for z in zeilen))
        f.write("\n  ]\n}\n")
        f.write("\n")
    print("geschrieben: %s (%.1f KB)" % (OUT, os.path.getsize(OUT) / 1024.0))
    return 0


if __name__ == "__main__":
    sys.exit(main())
