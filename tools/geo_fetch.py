#!/usr/bin/env python3
"""Berlin city geometry fetcher with an explicit, documented fallback chain.

Chain:
  1. Berlin Open Data LoD2 (CityGML, Datenlizenz Deutschland Zero 2.0)
  2. Berlin WFS/Metadaten-Recherche per CKAN-API (findet den aktuellen
     Download-Link, weil der ATOM-Dienst seine Kachelnamen aendert)
  3. OpenStreetMap ueber Overpass (ODbL) -> GeoJSON/GML fuer Blosm
  4. prozedurale Parzellen (scripts/world/world_builder.gd) — immer verfuegbar

The sandbox only allows github.com / api.github.com / pypi.org /
registry.npmjs.org, so steps 1-3 usually report "unreachable" here. That is an
expected, documented outcome: the game runs on the procedural fallback and the
fetcher is the switch that upgrades it to real Berlin data on a machine with
open network access.

Usage:
    python3 tools/geo_fetch.py --source lod2 --bbox 13.4000,52.5150,13.4250,52.5300
    python3 tools/geo_fetch.py --source osm  --bbox 13.4000,52.5150,13.4250,52.5300
    python3 tools/geo_fetch.py --probe        # only test reachability
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

CKAN_SEARCH = "https://daten.berlin.de/api/3/action/package_search?q=lod2"
OVERPASS_ENDPOINTS = [
    "https://overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
]

BUILDING_QUERY = """
[out:json][timeout:120];
(
  way["building"]({s},{w},{n},{e});
);
out geom;
"""

ROAD_QUERY = """
[out:json][timeout:120];
(
  way["highway"~"primary|secondary|tertiary|residential"]({s},{w},{n},{e});
  way["railway"~"rail|tram"]({s},{w},{n},{e});
  way["natural"="water"]({s},{w},{n},{e});
  way["leisure"="park"]({s},{w},{n},{e});
);
out geom;
"""


def http_get(url: str, timeout: float = 45.0) -> bytes | None:
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "berlin-underground-geo-fetch/1.0"})
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.read()
    except Exception as exc:  # noqa: BLE001
        print("  unreachable: %s (%s)" % (url, exc))
        return None


def http_post(url: str, body: str, timeout: float = 180.0) -> bytes | None:
    try:
        data = body.encode("utf-8")
        req = urllib.request.Request(
            url,
            data=data,
            headers={
                "User-Agent": "berlin-underground-geo-fetch/1.0",
                "Content-Type": "application/x-www-form-urlencoded",
            },
        )
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.read()
    except Exception as exc:  # noqa: BLE001
        print("  unreachable: %s (%s)" % (url, exc))
        return None


def probe() -> int:
    state = {}
    for name, url in [
        ("daten.berlin.de", "https://daten.berlin.de/"),
        ("overpass-api.de", "https://overpass-api.de/api/status"),
        ("download.geofabrik.de", "https://download.geofabrik.de/europe/germany/berlin.html"),
    ]:
        body = http_get(url, timeout=20)
        state[name] = body is not None
        print("%-24s %s" % (name, "OK" if body is not None else "BLOCKED"))
    if not any(state.values()):
        print("\nAlle Geo-Endpunkte sind aus dieser Sandbox nicht erreichbar.")
        print("Fallback aktiv: WorldBuilder-Parzellen (prozedural, 100 % offline).")
    return 0


def find_lod2_links() -> list[str]:
    body = http_get(CKAN_SEARCH)
    if body is None:
        return []
    try:
        payload = json.loads(body)
        results = payload.get("result", {}).get("results", [])
    except json.JSONDecodeError:
        return []
    links = []
    for pkg in results:
        for res in pkg.get("resources", []):
            url = res.get("url", "")
            if url.lower().endswith((".zip", ".gml", ".xml", ".citygml")):
                links.append(url)
    return links


def fetch_lod2(bbox, out_dir: str) -> int:
    print("[1/2] CKAN-Suche nach Berlin LoD2 ...")
    links = find_lod2_links()
    if not links:
        print("  Kein LoD2-Download-Link erreichbar.")
        print("  -> Naechster Schritt: OSM-Fallback (Blosm/GeoJSON).")
        return 1
    os.makedirs(out_dir, exist_ok=True)
    for i, url in enumerate(links[:3]):
        print("  lade %s" % url)
        body = http_get(url, timeout=300)
        if body is None:
            continue
        dest = os.path.join(out_dir, "lod2_%02d%s" % (i, os.path.splitext(url)[1] or ".zip"))
        with open(dest, "wb") as f:
            f.write(body)
        print("  -> %s (%d bytes)" % (dest, len(body)))
    return 0


def fetch_osm(bbox, out_dir: str) -> int:
    south, west, north, east = bbox[1], bbox[0], bbox[3], bbox[2]
    os.makedirs(out_dir, exist_ok=True)
    for tag, query in (("buildings", BUILDING_QUERY), ("streets", ROAD_QUERY)):
        body_q = query.format(s=south, w=west, n=north, e=east)
        payload = urllib.parse.urlencode({"data": body_q})
        print("[osm] %s ..." % tag)
        data = None
        for endpoint in OVERPASS_ENDPOINTS:
            data = http_post(endpoint, payload)
            if data is not None:
                break
        if data is None:
            print("  Overpass nicht erreichbar -> prozeduraler Fallback bleibt aktiv.")
            return 1
        dest = os.path.join(out_dir, "osm_%s.json" % tag)
        with open(dest, "wb") as f:
            f.write(data)
        print("  -> %s (%d bytes)" % (dest, len(data)))
    return 0


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", choices=["lod2", "osm"], default="lod2")
    ap.add_argument("--bbox", default="13.4000,52.5150,13.4250,52.5300",
                    help="min_lon,min_lat,max_lon,max_lat (Alexanderplatz/Mitte)")
    ap.add_argument("--out", default="build/geo")
    ap.add_argument("--probe", action="store_true")
    args = ap.parse_args(argv)

    if args.probe:
        return probe()

    bbox = [float(v) for v in args.bbox.split(",")]
    if len(bbox) != 4:
        print("bbox braucht 4 Werte: min_lon,min_lat,max_lon,max_lat", file=sys.stderr)
        return 2

    if args.source == "lod2":
        rc = fetch_lod2(bbox, args.out)
        if rc != 0:
            print("\nLoD2 nicht verfuegbar -> OSM-Fallback wird versucht.")
            rc = fetch_osm(bbox, args.out)
    else:
        rc = fetch_osm(bbox, args.out)

    if rc != 0:
        print("\nKeine Geodaten beschaffbar. Das Spiel laeuft weiter auf")
        print("WorldBuilder-Parzellen (deterministisch, offline, 0 Bytes Assets).")
        print("Details: CHANGELOG_AUTONOMOUS.md -> 'Geo-Fallback'.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
