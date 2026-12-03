#!/usr/bin/env python3
"""WGS84-GeoJSON (Berlin LoD2) -> EPSG:25833 fuer den Chunk-Bake.

Warum das noetig ist: `tools/build_chunks.py::_load_lod2` erwartet Metern
in Berliner Landeskoordinaten (EPSG:25833, ETRS89/UTM 33N) und verschiebt sie
selbst auf den Weltmittelpunkt. `tools/lod2_convert.py` liefert dagegen das,
was aus dem CityGML kommt. Wer GeoJSON aus einer anderen Quelle hat (z. B.
ein WGS84-Export), braucht diesen Schritt, sonst liegen alle Gebaeude bei
lon/lat-Werten um 13/52 im "Meter"-Raster — also kilometerweit daneben.

Aufruf:
    python3 tools/lod2_reproject.py --in roh.geojson --out data/lod2_buildings.geojson
    python3 tools/lod2_reproject.py --in roh.geojson --out ... --reference-count 370000
    python3 tools/lod2_reproject.py --selftest

Lizenz: die Daten bleiben, was sie sind — dieses Skript aendert nur das
Bezugssystem. Die Lizenz der Quelle muss in ASSETS_LICENSE_MANIFEST.md stehen.
"""
from __future__ import annotations

import argparse
import json
import math
import sys

# Berlin-Mitte als Plausibilitaetsfenster: alles ausserhalb ist ein Fehler in
# der Quelle, nicht im Skript.
BERLIN_LON = (13.05, 13.80)
BERLIN_LAT = (52.30, 52.70)
# Meter pro Grad — nur fuer die Plausibilitaetspruefung, nicht fuer die
# Projektion selbst (die macht pyproj exakt).
M_PER_DEG_LAT = 110574.0
M_PER_DEG_LON = 63000.0


def _require_pyproj():
    try:
        from pyproj import Transformer  # noqa: PLC0415
    except ImportError:
        print("pyproj fehlt. Installieren mit:", file=sys.stderr)
        print("  build/toolchain/py/venv/bin/pip install pyproj", file=sys.stderr)
        return None
    return Transformer


def _iter_rings(geometry: dict):
    """Liefert alle Ringe einer Polygon- oder MultiPolygon-Geometrie."""
    kind = geometry.get("type")
    coords = geometry.get("coordinates") or []
    if kind == "Polygon":
        for ring in coords:
            yield ring
    elif kind == "MultiPolygon":
        for poly in coords:
            for ring in poly:
                yield ring
    else:
        raise ValueError("unbekannter Geometrietyp: %s" % kind)


# Der Anker, den `tools/build_chunks.py::_load_lod2` von den Koordinaten
# abzieht. Der Bake rechnet danach mit `cx - 392460, cz - 5820560`.
BAKE_ANCHOR = (392460.0, 5820560.0)


def polygon_area_m2(ring: list) -> float:
    """Flaecheninhalt eines Rings in Quadratmetern (Shoelace, Gauss-Krueger)."""
    total = 0.0
    for i in range(len(ring) - 1):
        total += ring[i][0] * ring[i + 1][1] - ring[i + 1][0] * ring[i][1]
    return abs(total) * 0.5


def reproject_document(doc: dict, source_crs: str = "EPSG:4326",
                       anchor: tuple = None, license_id: str = "",
                       min_area_m2: float = 0.0) -> dict:
    """Projiziert alle Koordinaten nach EPSG:25833 (in place auf einer Kopie)."""
    Transformer = _require_pyproj()
    if Transformer is None:
        raise RuntimeError("pyproj fehlt")
    tr = Transformer.from_crs(source_crs, "EPSG:25833", always_xy=True)
    # Optionaler Anker: verschiebt den Datensatz so, dass seine MITTE auf dem
    # Bake-Anker liegt. Ohne das liegt ein Datensatz, der nicht um den
    # Alexanderplatz zentriert ist, kilometerweit neben der Spielwelt
    # (gemessen: Mitte 391234/5819570 gegen Anker 392460/5820560 = 1,6 km).
    shift = (0.0, 0.0)
    if anchor is not None:
        xs = []
        ys = []
        for feature in doc.get("features", []):
            try:
                for ring in _iter_rings(feature.get("geometry") or {}):
                    for point in ring:
                        x, y = tr.transform(point[0], point[1])
                        xs.append(x)
                        ys.append(y)
            except ValueError:
                continue
        if xs:
            shift = ((min(xs) + max(xs)) * 0.5 - anchor[0],
                     (min(ys) + max(ys)) * 0.5 - anchor[1])
            print("[reproject] Anker-Verschiebung: %.0f / %.0f m" % shift)
    out_features = []
    dropped = [0]
    for feature in doc.get("features", []):
        geom = feature.get("geometry") or {}
        try:
            rings = list(_iter_rings(geom))
        except ValueError as exc:
            print("  uebersprungen: %s" % exc, file=sys.stderr)
            continue
        new_rings = []
        for ring in rings:
            new_ring = []
            for point in ring:
                x, y = tr.transform(point[0], point[1])
                new_ring.append([round(x - shift[0], 2), round(y - shift[1], 2)])
            if len(new_ring) >= 4:
                new_rings.append(new_ring)
        if not new_rings:
            continue
        # Zielformat ist bewusst ein FLACHES Polygon: `build_chunks.py::
        # _load_lod2()` liest `coordinates[0]` als Aussenring. Ein MultiPolygon
        # haette dort eine Ebene zu viel ([[[x,y],...]]) — die Gebaeude landen
        # dann in keinem Chunk (gemessen: 0 statt 2355).
        # Bei mehreren Ringen (Loecher) wird der groesste als Aussenring
        # genommen; Loecher sind fuer Kollision und Bake unerheblich.
        # Groesster Ring nach FLAECHE, nicht nach Punktzahl: ein Loch mit
        # vielen Stuetzpunkten ist trotzdem nicht der Aussenring.
        biggest = max(new_rings, key=polygon_area_m2)
        # Flaechenfilter: der Quelldatensatz enthaelt rund 2 000 Fragmente von
        # je ~2,4 m2, die ueber 3x3 km verstreut liegen — eindeutig
        # Extraktionsartefakte, keine Gebaeude. Ein Gebaeude unter 10 m2 gibt es
        # in Berlin praktisch nicht (Garagen liegen bei 15-20 m2). Behalten
        # werden 342 echte Grundrisse mit zusammen 0,2 km2.
        area = polygon_area_m2(biggest)
        if area < min_area_m2:
            dropped[0] += 1
            continue
        new_geom = {"type": "Polygon", "coordinates": [biggest]}
        props = dict(feature.get("properties") or {})
        # Das Zielformat von `_load_lod2` liest `height`; `geom_height` ist die
        # geometrische Hoehe und der bessere Wert, wenn beide da sind.
        if props.get("geom_height") and not props.get("height"):
            props["height"] = props["geom_height"]
        # Lizenz PRO FEATURE, nicht nur oben in der Datei: sobald ein Datensatz
        # je Feature aus verschiedenen Quellen kommt (hier: LoD2 + OSM), ist die
        # Datei-Ebene zu grob. `tests/test_lod2_convert.gd` verlangt sie hier.
        if license_id:
            props["license"] = license_id
        out_features.append({"type": "Feature", "properties": props,
                             "geometry": new_geom})
    if dropped[0]:
        print("[reproject] %d Fragmente unter %.1f m2 verworfen"
              % (dropped[0], min_area_m2))
    result = dict(doc)
    result["features"] = out_features
    result["crs_note"] = "EPSG:25833 (ETRS89/UTM33N), Meter"
    return result


def sanity_check(doc: dict) -> int:
    """Prueft, ob die Koordinaten im Berliner Meterbereich liegen."""
    xs = []
    ys = []
    for feature in doc.get("features", []):
        for ring in _iter_rings(feature["geometry"]):
            for point in ring:
                xs.append(point[0])
                ys.append(point[1])
    if not xs:
        print("keine Koordinaten", file=sys.stderr)
        return 1
    # Berlin in EPSG:25833 liegt ungefaehr bei x = 380 000..420 000,
    # y = 5 817 000..5 826 000.
    ok_x = 340000.0 < min(xs) and max(xs) < 460000.0
    ok_y = 5800000.0 < min(ys) and max(ys) < 5840000.0
    print("[reproject] x: %.0f .. %.0f  y: %.0f .. %.0f"
          % (min(xs), max(xs), min(ys), max(ys)))
    span_x = (max(xs) - min(xs)) / 1000.0
    span_y = (max(ys) - min(ys)) / 1000.0
    print("[reproject] Ausdehnung: %.1f x %.1f km" % (span_x, span_y))
    if not (ok_x and ok_y):
        print("[reproject] AUSSERHALB BERLIN — falsches Bezugssystem?", file=sys.stderr)
        return 1
    if span_x > 45.0 or span_y > 45.0:
        # Die Spielwelt ist 1500 m breit; 45 km waere groesser als Berlin.
        print("[reproject] Ausdehnung unplausibel gross", file=sys.stderr)
        return 1
    return 0


def selftest() -> int:
    """Projiziert einen bekannten Punkt und prueft das Ergebnis."""
    Transformer = _require_pyproj()
    if Transformer is None:
        return 1
    tr = Transformer.from_crs("EPSG:4326", "EPSG:25833", always_xy=True)
    # Alexanderplatz, 52.5219 N / 13.4132 O. In EPSG:25833 sind das rund
    # x = 392 400, y = 5 820 500 (Berliner Stadtmitte).
    x, y = tr.transform(13.4132, 52.5219)
    print("[reproject] Alexanderplatz -> %.0f, %.0f" % (x, y))
    if not (391000.0 < x < 394000.0 and 5819000.0 < y < 5822000.0):
        print("[reproject] Selftest FEHLGESCHLAGEN", file=sys.stderr)
        return 1
    # Rundlauf: zurueck nach WGS84 muss wieder der Startpunkt herauskommen.
    back = Transformer.from_crs("EPSG:25833", "EPSG:4326", always_xy=True)
    lon, lat = back.transform(x, y)
    if abs(lon - 13.4132) > 1e-6 or abs(lat - 52.5219) > 1e-6:
        print("[reproject] Rundlauf FEHLGESCHLAGEN: %.7f, %.7f" % (lon, lat),
              file=sys.stderr)
        return 1
    print("[reproject] Selftest: OK (Projektion und Rundlauf)")
    return 0


def check_reference(doc: dict, reference_count: int) -> int:
    """Vergleicht die Gebaeudezahl mit einer amtlichen Referenz (< 5 %)."""
    actual = len(doc.get("features", []))
    if reference_count <= 0:
        print("[reproject] keine Referenzzahl uebergeben", file=sys.stderr)
        return 1
    delta = (actual - reference_count) / float(reference_count) * 100.0
    print("[reproject] %d Gebaeude, Referenz %d, Abweichung %+.2f %%"
          % (actual, reference_count, delta))
    if abs(delta) >= 5.0:
        print("[reproject] ABNAHME VERFEHLT: Abweichung >= 5 %", file=sys.stderr)
        return 1
    return 0


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--in", dest="input", default="")
    ap.add_argument("--out", dest="output", default="data/lod2_buildings.geojson")
    ap.add_argument("--source-crs", default="EPSG:4326")
    ap.add_argument("--license", dest="license_id", default="DL-DE-Zero-2.0",
                    help="Lizenz-ID, die JEDES Feature bekommt")
    ap.add_argument("--min-area", type=float, default=10.0,
                    help="Grundrisse unter N m2 verwerfen (Quell-Artefakte)")
    ap.add_argument("--anchor", default="",
                    help="x,y in EPSG:25833 — Datensatzmitte auf diesen Punkt "
                         "schieben (Standard: kein Versatz)")
    ap.add_argument("--anchor-bake", action="store_true",
                    help="Anker von build_chunks.py benutzen (Alexanderplatz)")
    ap.add_argument("--reference-count", type=int, default=0,
                    help="amtliche Gebaeudezahl fuer die Abnahme (< 5 %%)")
    ap.add_argument("--selftest", action="store_true")
    args = ap.parse_args(argv)

    if args.selftest:
        return selftest()
    if not args.input:
        print("--in fehlt", file=sys.stderr)
        return 2
    try:
        with open(args.input, encoding="utf-8") as f:
            doc = json.load(f)
    except OSError as exc:
        print("Eingabe nicht lesbar: %s" % exc, file=sys.stderr)
        return 1

    features = doc.get("features", [])
    if not features:
        print("keine Features in %s" % args.input, file=sys.stderr)
        return 1
    print("[reproject] %d Features aus %s" % (len(features), args.input))

    anchor = None
    if args.anchor:
        parts = args.anchor.split(",")
        if len(parts) != 2:
            print("--anchor braucht 'x,y'", file=sys.stderr)
            return 2
        anchor = (float(parts[0]), float(parts[1]))
    elif args.anchor_bake:
        anchor = BAKE_ANCHOR
    out = reproject_document(doc, args.source_crs, anchor, args.license_id,
                             args.min_area)
    if sanity_check(out) != 0:
        return 1
    with open(args.output, "w", encoding="utf-8") as f:
        json.dump(out, f, separators=(",", ":"))
    print("[reproject] geschrieben: %s" % args.output)
    if args.reference_count:
        return check_reference(out, args.reference_count)
    return 0


if __name__ == "__main__":
    sys.exit(main())
