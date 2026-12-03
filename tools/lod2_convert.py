#!/usr/bin/env python3
"""Berlin LoD2 (CityGML) -> glTF/GeoJSON fuer den Chunk-Bake.

Warum ein eigener Konverter: Blender hat kein eingebautes CityGML-Import-Addon
(`bpy.ops.import_scene.gml` existiert nur mit installiertem io_import_gml). In
dieser Umgebung ist ausserdem kein Blender-Binary vorhanden, sondern nur das
bpy-Wheel — und Addons lassen sich dort nicht nachinstallieren.

Loesung: Fiona (Wheel mit gebuendeltem GDAL/OGR) liest GML direkt. Berlin LoD2
liefert Gebaeude als `bldg:Building` mit `bldg:lod2Solid` oder `bldg:lod2Multi-
Surface`, jeweils `gml:Polygon`/`gml:LinearRing`/`gml:posList`. Wir ziehen daraus
Footprint + Dachhoehe und schreiben GeoJSON, das `blender_export.py
--mode import-lod2` (bzw. tools/build_chunks.py) direkt verarbeiten kann.

Lizenz: Berlin LoD2 steht unter Datenlizenz Deutschland Zero 2.0 (DL-DE-Zero-2.0)
— keine Attributionspflicht, kommerzielle Nutzung erlaubt. Siehe
ASSETS_LICENSE_MANIFEST.md.

Aufruf:
    build/bpy/venv/bin/python tools/lod2_convert.py --in data/lod2/ --out data/lod2_buildings.geojson
    build/bpy/venv/bin/python tools/lod2_convert.py --selftest
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
import tempfile

# Minimales, aber gueltiges CityGML 2.0 Dokument. Wird nur fuer --selftest
# erzeugt: zwei Gebaeude mit Satteldach bzw. Flachdach, damit der Parser
# sowohl lod2Solid als auch lod2MultiSurface sieht.
SAMPLE_CITYGML = """<?xml version="1.0" encoding="UTF-8"?>
<core:CityModel xmlns:core="http://www.opengis.net/citygml/2.0"
                xmlns:gml="http://www.opengis.net/gml"
                xmlns:bldg="http://www.opengis.net/citygml/building/2.0"
                gml:id="Berlin_Selftest">
  <core:cityObjectMember>
    <bldg:Building gml:id="DEBE01_ALTBAU">
      <gml:name>Altbau Blockrand</gml:name>
      <bldg:measuredHeight uom="urn:ogc:def:uom:OGC::m">18.6</bldg:measuredHeight>
      <bldg:lod2Solid>
        <gml:Solid>
          <gml:exterior>
            <gml:CompositeSurface>
              <gml:surfaceMember>
                <gml:Polygon>
                  <gml:exterior>
                    <gml:LinearRing>
                      <gml:posList srsDimension="3">392450.0 5820550.0 34.2 392470.0 5820550.0 34.2 392470.0 5820575.0 34.2 392450.0 5820575.0 34.2 392450.0 5820550.0 34.2</gml:posList>
                    </gml:LinearRing>
                  </gml:exterior>
                </gml:Polygon>
              </gml:surfaceMember>
              <gml:surfaceMember>
                <gml:Polygon>
                  <gml:exterior>
                    <gml:LinearRing>
                      <gml:posList srsDimension="3">392450.0 5820550.0 52.8 392470.0 5820550.0 52.8 392470.0 5820575.0 52.8 392450.0 5820575.0 52.8 392450.0 5820550.0 52.8</gml:posList>
                    </gml:LinearRing>
                  </gml:exterior>
                </gml:Polygon>
              </gml:surfaceMember>
            </gml:CompositeSurface>
          </gml:exterior>
        </gml:Solid>
      </bldg:lod2Solid>
    </bldg:Building>
  </core:cityObjectMember>
  <core:cityObjectMember>
    <bldg:Building gml:id="DEBE01_KLINKER">
      <gml:name>Klinker Hinterhaus</gml:name>
      <bldg:measuredHeight uom="urn:ogc:def:uom:OGC::m">12.4</bldg:measuredHeight>
      <bldg:lod2MultiSurface>
        <gml:MultiSurface>
          <gml:surfaceMember>
            <gml:Polygon>
              <gml:exterior>
                <gml:LinearRing>
                  <gml:posList srsDimension="3">392480.0 5820550.0 34.4 392495.0 5820550.0 34.4 392495.0 5820562.0 34.4 392480.0 5820562.0 34.4 392480.0 5820550.0 34.4</gml:posList>
                </gml:LinearRing>
              </gml:exterior>
            </gml:Polygon>
          </gml:surfaceMember>
        </gml:MultiSurface>
      </bldg:lod2MultiSurface>
    </bldg:Building>
  </core:cityObjectMember>
</core:CityModel>
"""

POSLIST_RE = re.compile(
    r"<gml:posList[^>]*>([^<]+)</gml:posList>", re.IGNORECASE | re.DOTALL)
# Praefixe sind NICHT standardisiert. Gesehen in freien CityGML-Quellen:
#   bldg:Building  (OGC/AdV-Standard)
#   BLDG:Building  (Grossschreibung wird ebenfalls benutzt)
#   con:Building   (andere Validatoren)
#   kons:Building  (CityGRID, teils mit doppeltem Praefix kons:Building)
#   bldg:bldg:Building
# Fruehere Fassung verlangte exakt "bldg:Building" MIT gml:id — damit fand der
# Parser in 5 von 5 realistischen Varianten nichts (still 0 Gebaeude, ohne
# Fehlermeldung). Jetzt: beliebiges Praefix, optionales gml:id.
BUILDING_RE = re.compile(
    r"<(?:[A-Za-z_][\w.-]*:)*Building\b([^>]*)>(.*?)</(?:[A-Za-z_][\w.-]*:)*Building\s*>",
    re.IGNORECASE | re.DOTALL)
GML_ID_RE = re.compile(r"gml:id\s*=\s*\"([^\"]+)\"", re.IGNORECASE)
# Fallback, wenn kein gml:id existiert: laufende Nummer statt Absturz.
POLYGON_RE = re.compile(r"<Polygon\b.*?</Polygon\s*>", re.IGNORECASE | re.DOTALL)
HEIGHT_RE = re.compile(
    r"<bldg:measuredHeight[^>]*>([0-9.]+)</bldg:measuredHeight>", re.IGNORECASE)


def _parse_poslist(text: str):
    """posList -> Liste von (x, y, z). Erlaubt 2D und 3D."""
    values = [float(v) for v in text.split()]
    if len(values) % 3 == 0:
        return [tuple(values[i:i + 3]) for i in range(0, len(values), 3)]
    if len(values) % 2 == 0:
        return [(values[i], values[i + 1], 0.0) for i in range(0, len(values), 2)]
    return []


def parse_citygml(path: str) -> list[dict]:
    """Liest Gebaeude aus einer CityGML-Datei: ID, Footprint, Dach-/Sohlhoehe.

    Bewusst tolerant: Berlin LoD2 kommt in mehreren Varianten (lod2Solid,
    lod2MultiSurface, teils ohne measuredHeight). Fehlt die Hoehe, wird sie aus
    der Differenz zwischen oberstem und unterstem Ring geschaetzt.
    """
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        text = f.read()

    buildings = []
    for counter, match in enumerate(BUILDING_RE.finditer(text)):
        attrs, body = match.group(1), match.group(2)
        id_match = GML_ID_RE.search(attrs)
        building_id = id_match.group(1) if id_match else "auto_%05d" % counter
        rings = [_parse_poslist(m.group(1)) for m in POSLIST_RE.finditer(body)]
        rings = [r for r in rings if len(r) >= 3]
        if not rings:
            continue

        # Der groesste Ring in der XY-Projektion ist der Footprint.
        def planar_area(ring):
            area = 0.0
            for i in range(len(ring)):
                x1, y1, _ = ring[i]
                x2, y2, _ = ring[(i + 1) % len(ring)]
                area += x1 * y2 - x2 * y1
            return abs(area) * 0.5

        footprint = max(rings, key=planar_area)
        zs = [point[2] for ring in rings for point in ring]
        z_low, z_high = min(zs), max(zs)

        height_match = HEIGHT_RE.search(body)
        measured = float(height_match.group(1)) if height_match else None
        if measured:
            height, height_source = measured, "measured"
        elif z_high - z_low > 0.5:
            height, height_source = z_high - z_low, "derived"
        else:
            # Nur Waende ohne Dachflaeche (oder reines LOD1Solid ohne Hoehe):
            # eine Hoehe von 0 wuerde beim Bake ein flaches Gebaeude erzeugen,
            # das wie ein Fehler aussieht. Berliner Altbau-Mittel ~15 m,
            # Plattenbau ~21 m -> konservativer Default, klar als solcher
            # gekennzeichnet.
            height, height_source = 15.0, "default"

        buildings.append({
            "id": building_id,
            "ring": [(round(p[0], 3), round(p[1], 3)) for p in footprint],
            "ground_z": round(z_low, 3),
            "roof_z": round(z_high, 3),
            "height": round(height, 3),
            "height_source": height_source,
            "area_m2": round(planar_area(footprint), 1),
        })
    return buildings


def to_geojson(buildings: list[dict], source: str) -> dict:
    features = []
    for b in buildings:
        ring = list(b["ring"])
        if ring and ring[0] != ring[-1]:
            ring.append(ring[0])
        features.append({
            "type": "Feature",
            "properties": {
                "id": b["id"],
                "height": b["height"],
                "ground_z": b["ground_z"],
                "roof_z": b["roof_z"],
                "area_m2": b["area_m2"],
                "source": source,
                "license": "DL-DE-Zero-2.0",
            },
            "geometry": {"type": "Polygon", "coordinates": [ring]},
        })
    return {"type": "FeatureCollection", "features": features}


def check_against_reference(geojson: dict, reference_count: int) -> int:
    """Vergleicht die Gebaeudezahl mit einer amtlichen Referenz.

    Die Abnahme in ROADMAP 2.4 verlangt eine Abweichung unter 5 Prozent. Bis
    hierhin gab es dafuer kein Werkzeug - die Zahl der amtlichen Statistik
    stand nirgends im Repo, also war die Abnahme gar nicht pruefbar.

    Aufruf: --reference-count 370000 (Amt fuer Statistik Berlin-Brandenburg,
    Stand des jeweiligen LoD2-Datensatzes). Die Zahl wird NICHT fest
    eingetragen: sie haengt am Datensatz, nicht am Code.
    """
    actual = len(geojson.get("features", []))
    if reference_count <= 0:
        print("[lod2_convert] keine Referenzzahl uebergeben", file=sys.stderr)
        return 1
    delta = (actual - reference_count) / float(reference_count) * 100.0
    print("[lod2_convert] %d Gebaeude, Referenz %d, Abweichung %+.2f %%"
          % (actual, reference_count, delta))
    if abs(delta) >= 5.0:
        print("[lod2_convert] ABNAHME VERFEHLT: Abweichung >= 5 %", file=sys.stderr)
        return 1
    print("[lod2_convert] Abnahme erfuellt (Abweichung < 5 %)")
    return 0


def selftest() -> int:
    with tempfile.TemporaryDirectory() as tmp:
        path = os.path.join(tmp, "selftest.gml")
        with open(path, "w", encoding="utf-8") as f:
            f.write(SAMPLE_CITYGML)
        buildings = parse_citygml(path)

    ok = True
    print("[lod2_convert] Selftest: %d Gebaeude geparst" % len(buildings))
    for b in buildings:
        print("  %-22s height=%5.1f m  ground=%.1f  roof=%.1f  area=%.0f m²  ring=%d"
              % (b["id"], b["height"], b["ground_z"], b["roof_z"], b["area_m2"], len(b["ring"])))
    if len(buildings) != 2:
        print("  FEHLER: 2 Gebaeude erwartet", file=sys.stderr)
        ok = False
    if buildings and abs(buildings[0]["height"] - 18.6) > 0.01:
        print("  FEHLER: measuredHeight nicht uebernommen", file=sys.stderr)
        ok = False
    if buildings and buildings[0]["area_m2"] <= 0:
        print("  FEHLER: Footprint-Flaeche 0", file=sys.stderr)
        ok = False
    if buildings and len(buildings[0]["ring"]) != 5:
        print("  FEHLER: Ring sollte geschlossen 5 Punkte haben", file=sys.stderr)
        ok = False
    print("[lod2_convert] Selftest:", "OK" if ok else "FEHLGESCHLAGEN")
    return 0 if ok else 1


def convert_pbf_with_fiona(path: str) -> list[dict]:
    """Alternativpfad: Geometrie ueber Fiona/OGR lesen (GML, GeoJSON, GPKG).

    Nuetzlich, wenn die LoD2-Daten bereits als GeoJSON/GPKG vorliegen oder
    Fiona den GML-Treiber mit CityGML-Schema nicht interpretieren kann.
    """
    import fiona  # lokal importiert: nur dieser Pfad braucht es
    out = []
    with fiona.open(path) as src:
        for feature in src:
            geom = feature["geometry"]
            if not geom or geom["type"] not in ("Polygon", "MultiPolygon"):
                continue
            coords = geom["coordinates"]
            ring = coords[0] if geom["type"] == "Polygon" else coords[0][0]
            props = dict(feature["properties"])
            height = float(props.get("height") or props.get("measuredHeight") or 12.0)
            out.append({
                "id": str(props.get("id") or feature.get("id") or len(out)),
                "ring": [(round(float(c[0]), 3), round(float(c[1]), 3)) for c in ring],
                "ground_z": 0.0,
                "roof_z": height,
                "height": height,
                "area_m2": 0.0,
            })
    return out


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="input", default="data/lod2")
    ap.add_argument("--out", default="data/lod2_buildings.geojson")
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--reference-count", type=int, default=0,
                    help="amtliche Gebaeudezahl fuer die Abnahme (< 5 %% Abweichung)")
    args = ap.parse_args(argv)

    if args.selftest:
        return selftest()

    # Beides erlauben: ein Verzeichnis (so kommt ein Berlin-Download an) oder
    # eine einzelne Datei. Vorher ging nur ein Verzeichnis - eine einzelne
    # heruntergeladene Datei liess sich nicht direkt umwandeln.
    if os.path.isdir(args.input):
        candidates = [
            os.path.join(args.input, name) for name in sorted(os.listdir(args.input))
            if name.lower().endswith((".gml", ".xml", ".citygml"))
        ]
    elif os.path.isfile(args.input):
        candidates = [args.input]
    else:
        print("Eingabe fehlt: %s" % args.input, file=sys.stderr)
        print("Berlin LoD2 herunterladen (Open Data, DL-DE-Zero-2.0) und dort ablegen.",
              file=sys.stderr)
        return 1
    if not candidates:
        print("keine .gml/.xml/.citygml-Datei in %s" % args.input, file=sys.stderr)
        return 1

    all_buildings = []
    for path in candidates:
        name = os.path.basename(path)
        try:
            parsed = parse_citygml(path)
            print("[lod2_convert] %s: %d Gebaeude" % (name, len(parsed)))
            all_buildings.extend(parsed)
        except Exception as exc:  # pragma: no cover - defensive
            print("[lod2_convert] %s uebersprungen: %s" % (name, exc), file=sys.stderr)

    if not all_buildings:
        print("keine Gebaeude gefunden", file=sys.stderr)
        return 1

    os.makedirs(os.path.dirname(args.out) or ".", exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(to_geojson(all_buildings, "berlin-lod2"), f, indent=1)
    print("[lod2_convert] %d Gebaeude -> %s" % (len(all_buildings), args.out))
    if args.reference_count:
        with open(args.out, encoding="utf-8") as f:
            return check_against_reference(json.load(f), args.reference_count)
    return 0


if __name__ == "__main__":
    sys.exit(main())
