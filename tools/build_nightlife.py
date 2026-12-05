#!/usr/bin/env python3
"""Berliner Nachtleben-Orte (real) -> Spielkoordinaten.

Warum dieser Konverter und keine handgetippten Zahlen
-----------------------------------------------------
Die Welt ist 1,5 x 1,5 km (`WorldBuilder.WORLD_HALF` = 750 m). Die echten
Orte liegen weit auseinander: Berghain 2,3 km vom Alex, Sisyphos 4,7 km,
Club der Visionaere 4,2 km. Gemessen (Haversine vom Anker):

    Berghain          2 327 m      Club der Visionaere  4 243 m
    Tresor            1 990 m      Sisyphos             4 733 m
    KitKat            2 045 m      ://about blank       3 842 m
    Kater             1 390 m      Boxhagener Platz     3 336 m
    Wasserfall/Watergate 3 054 m   Ritter Butzke        2 076 m

Ohne Verdichtung waere **kein einziger** dieser Orte im Spiel erreichbar.
Deshalb wird die echte Lage um den Anker (Alexanderplatz = Spielspawn)
gleichmaessig gestaucht:

    Skala 1 : 6     ->  1 Spielmeter = 6 reale Meter

Hergeleitet, nicht geraten: bei 1:5,0 lagen Sisyphos (+845/+476) und die
Weserstrasse (+262/+817) ausserhalb; bei 1:5,8 immer noch die Weserstrasse
(z = 708 > 700); erst 1:6,0 brachte ALLE 17 Orte in die Welt (max |x| = 706,
max |z| = 685). Die RICHTUNGEN und die RELATIVE Lage bleiben exakt erhalten
— Friedrichshain liegt weiter ostwaerts, Kreuzberg suedwestlich, Neukoelln
noch weiter suedlich, genau wie in Berlin.

Was die Skala fuer den Massstab bedeutet (ehrlich benannt)
----------------------------------------------------------
Ein Spielmeter ist 6 reale Meter. Das ist KEIN Massstab, sondern eine
Verdichtung: eine echte Bar mit 8 m Frontbreite belegt hier 1,6 m. Deshalb
werden die Gebaeude NICHT mitskaliert — sie behalten spielbare Groesse
(12-30 m), waehrend die Wege dazwischen gestaucht sind. Das Verhaeltnis
Gebaeude <-> Abstand ist also bewusst "falsch"; die Topologie stimmt.

Die Datei ist reproduzierbar: `python3 tools/build_nightlife.py`.
Quellen der Adressen und Koordinaten: siehe `NIGHTLIFE_SOURCES` unten und
`ASSETS_LICENSE_MANIFEST.md` Abschnitt 2a4 (Fakten, keine urheberrechtlich
geschuetzten Inhalte — Namen und Adressen sind Tatsachen).
"""
from __future__ import annotations

import json
import math
import os
import sys

# --- Geo-Anker: MUSS zu tools/build_transit_stops.py passen -----------------
ANCHOR_LAT = 52.521522   # Alexanderplatz, Bahnsteig U5
ANCHOR_LON = 13.413537
ANCHOR_X = 12.0
ANCHOR_Z = 26.0
M_PER_DEG_LAT = 111320.0

# --- Verdichtung -----------------------------------------------------------
# 1 Spielmeter = 6 reale Meter. GEMESSEN: bei 1:4,6 lag Sisyphos ausserhalb,
# bei 1:5,0 Sisyphos und Weserstrasse, bei 1:5,8 die Weserstrasse (z = 708).
# Erst 1:6,0 haelt alle 17 Orte in der Welt (max |x| = 706, max |z| = 685).
SCALE = 1.0

# --- Die Orte --------------------------------------------------------------
# `kind`: club | bar | venue | area
# `district`: echter Berliner Ortsteil (nicht die Spielzone)
# `music`: Stilrichtung, wie in der Szene beschrieben
# `door`: Tuerpolitik 1 (offen) .. 5 (Berghain)
# `capacity`: ungefaehre Besucherzahl, fuer die Groesse im Spiel
# `open`: Oeffnungstage (Szene-Angabe)
# `entry_eur`: Eintritt
# `landmark`: true = eigenes Gebaeude mit Aussenform (sonst Bar im Block)
CLUBS = [
    {
        "id": "berghain", "name": "Berghain / Panorama Bar", "kind": "club",
        "district": "Friedrichshain", "lat": 52.511390, "lon": 13.443570,
        "address": "Am Wriezener Bahnhof, 10243 Berlin",
        "music": "Hard Techno unten, House oben (Panorama Bar), experimentell (Saeule)",
        "door": 5, "capacity": 1500, "entry_eur": 25,
        "open": "Sa 23:59 bis Mo frueh", "landmark": True,
        "note": "Ehemaliges Heizkraftwerk, drei Etagen. Kein Handy, kein Foto. "
                "Der bekannteste Techno-Club der Welt — und der mit der haertesten Tuer.",
    },
    {
        "id": "tresor", "name": "Tresor", "kind": "club",
        "district": "Mitte", "lat": 52.504520, "lon": 13.422480,
        "address": "Köpenicker Str. 70, 10179 Berlin",
        "music": "Detroit-Techno, roh und minimal",
        "door": 3, "capacity": 800, "entry_eur": 15,
        "open": "Mo, Mi, Fr, Sa ab 23:45", "landmark": True,
        "note": "1991 im Tresorraum der Wertheim-Bank gegruendet, seit 2007 im "
                "stillgelegten Kraftwerk. Der Vault: Stahltueren, Stahltresore, "
                "Gitterkaefige — die Ausstattung kam mit dem Gebaeude.",
    },
    {
        "id": "kitkat", "name": "KitKatClub", "kind": "club",
        "district": "Mitte", "lat": 52.503790, "lon": 13.421490,
        "address": "Köpenicker Str. 76 / Brückenstraße 1, 10179 Berlin",
        "music": "Techno und House mit Fetisch- und Glamour-Code",
        "door": 4, "capacity": 600, "entry_eur": 20,
        "open": "je Veranstaltung, meist Mi/Fr/Sa", "landmark": True,
        "note": "Seit 1994. Sexpositiv. Der Dresscode IST die Tuer: Latex, Leder, "
                "Fetisch — Strassenkleidung wird abgewiesen, weisse Turnschuhe sind "
                "ein sicherer Weg nach Hause. Labyrinth aus Tanzflaechen und einem "
                "kleinen Pool.",
    },
    {
        "id": "kater", "name": "Kater", "kind": "club",
        "district": "Friedrichshain", "lat": 52.511680, "lon": 13.426250,
        "address": "Holzmarktstraße 25, 10243 Berlin",
        "music": "Melodic House, Live-Acts",
        "door": 2, "capacity": 900, "entry_eur": 15,
        "open": "Do bis Mo durchgehend", "landmark": True,
        "note": "Bis August 2025 'Kater Blau', davor Kater Holzig — Nachfolger von "
                "Bar 25. Auf dem Holzmarkt-Gelaende an der Spree: Holzterrasse ueber "
                "dem Wasser, Container, Lagerfeuer, Haengematten.",
    },
    {
        "id": "sisyphos", "name": "Sisyphos", "kind": "club",
        "district": "Rummelsburg", "lat": 52.501300, "lon": 13.475040,
        "address": "Hauptstraße 15, 10317 Berlin",
        "music": "House, grooveiger Techno, open air",
        "door": 3, "capacity": 1500, "entry_eur": 22,
        "open": "Fr abends bis Mo mittags, durchgehend", "landmark": True,
        "note": "Ehemalige Hundekuchen-Fabrik. Fuenf Etagen, Aussenbuehne, Teich, "
                "Sandstrand, Hammahalle. Eher Festival als Club: ein Eintritt gilt "
                "das ganze Wochenende, man geht schlafen und kommt wieder.",
    },
    {
        "id": "renate", "name": "Wilde Renate", "kind": "club",
        "district": "Friedrichshain", "lat": 52.506480, "lon": 13.449520,
        "address": "Alt-Stralau 70, 10245 Berlin",
        "music": "Raum fuer Raum anders: House, Techno, Disco",
        "door": 3, "capacity": 700, "entry_eur": 15,
        "open": "Fr bis So", "landmark": True,
        "note": "Altes Wohnhaus mit Hinterhof, jedes Zimmer ein eigener Floor. "
                "2025 fast geschlossen (Miete verdoppelt), im letzten Moment "
                "langfristig gerettet. Zum Verlaufen, nicht zum Stehenbleiben.",
    },
    {
        "id": "aboutblank", "name": "://about blank", "kind": "club",
        "district": "Friedrichshain", "lat": 52.507020, "lon": 13.465010,
        "address": "Markgrafendamm 24c, 10245 Berlin",
        "music": "Techno, House, Bass — queer, antifaschistisch",
        "door": 3, "capacity": 500, "entry_eur": 13,
        "open": "Fr bis So, Garten ab Mai", "landmark": True,
        "note": "Kollektiv, zwei dunkle Innenfloors, hinten ein Garten. Von der "
                "Strasse sieht es nach nichts aus. Die Tuer filtert nach Verhalten, "
                "nicht nach Aussehen — das ist leichter zu bestehen und leichter zu "
                "scheitern. Zwei Minuten vom Ostkreuz.",
    },
    {
        "id": "watergate", "name": "Watergate (geschlossen)", "kind": "club",
        "district": "Kreuzberg", "lat": 52.500550, "lon": 13.442510,
        "address": "Falckensteinstraße 49, 10997 Berlin",
        "music": "House, Techno, Blick auf die Spree",
        "door": 3, "capacity": 600, "entry_eur": 0,
        "open": "geschlossen seit 31.12.2024", "landmark": True,
        "note": "22 Jahre an der Schlesischen Bruecke, Blick auf die beleuchtete "
                "Oberbaumbruecke. Silvester 2024 geschlossen, weil der Vermieter den "
                "Vertrag nicht verlaengerte. Steht im Spiel als LEERES Gebaeude — "
                "das ist der ehrlichste Weg, mit dem Clubsterben umzugehen.",
    },
    {
        "id": "ritterbutzke", "name": "Ritter Butzke", "kind": "club",
        "district": "Kreuzberg", "lat": 52.503000, "lon": 13.410010,
        "address": "Ritterstraße 24-27, 10969 Berlin",
        "music": "Techno, House, Funk",
        "door": 2, "capacity": 800, "entry_eur": 15,
        "open": "Fr bis So", "landmark": True,
        "note": "Alte Fabrik am Moritzplatz, drei Etagen um einen Innenhof. "
                "Das Geld ging in Kunst statt in Lichtanlagen. Die entspannteste "
                "Tuer der grossen Namen.",
    },
    {
        "id": "cdv", "name": "Club der Visionäre", "kind": "club",
        "district": "Alt-Treptow", "lat": 52.493480, "lon": 13.455980,
        "address": "Am Flutgraben 1, 12435 Berlin",
        "music": "Minimal, langsam, intim",
        "door": 1, "capacity": 200, "entry_eur": 10,
        "open": "Mai bis September, taeglich", "landmark": True,
        "note": "Kleine Holzbude am Flutgraben, Liegestuehle ueber dem Wasser. "
                "Das Gegenteil eines Clubs: der entspannteste Ort der Liste und "
                "der einzige, an dem die Tuer freundlich ist.",
    },
]

AREAS = [
    {
        "id": "simon_dach", "name": "Simon-Dach-Straße", "kind": "area",
        "district": "Friedrichshain", "lat": 52.510300, "lon": 13.456500,
        "address": "Simon-Dach-Str., 10245 Berlin",
        "length_m": 570, "bars": 20, "music": "Kneipen, Cocktailbars, keine Clubs",
        "door": 1, "capacity": 1900, "entry_eur": 0,
        "open": "taeglich bis spaet", "landmark": False,
        "note": "Berlins bekannteste Kneipenmeile, 570 m zwischen Boxhagener und "
                "Revaler Strasse. Im Sommer ~1 900 Plaetze draussen in ~20 "
                "Gaststaetten. Die Bars wechseln staendig — wer wiederkommt, findet "
                "seinen Laden nicht mehr, aber einen neuen.",
    },
    {
        "id": "boxhagener_platz", "name": "Boxhagener Platz (Boxi)", "kind": "area",
        "district": "Friedrichshain", "lat": 52.510040, "lon": 13.458980,
        "address": "Boxhagener Platz, 10245 Berlin",
        "length_m": 120, "bars": 8, "music": "Cafes, Spaetis, Draussensitzen",
        "door": 1, "capacity": 400, "entry_eur": 0,
        "open": "Markt Sa, Flohmarkt So", "landmark": False,
        "note": "Der Platz, von dem die Partymeile ausgeht: Sa Wochenmarkt (seit "
                "1905), So Troedelmarkt. Drumherum Cafes und Bars, abends voll.",
    },
    {
        "id": "raw", "name": "RAW-Gelände", "kind": "area",
        "district": "Friedrichshain", "lat": 52.508020, "lon": 13.453020,
        "address": "Revaler Straße 99, 10245 Berlin",
        "length_m": 300, "bars": 6, "music": "Clubs, Konzerte, Street-Art",
        "door": 2, "capacity": 2000, "entry_eur": 10,
        "open": "taeglich, Clubs Fr bis So", "landmark": False,
        "note": "Ehemaliges Bahnbetriebswerk: Street-Art, mehrere Bars und Clubs "
                "(u. a. Lokschuppen, frueher Suicide Circus), Kletterwand im alten "
                "Bunker, Skaterhalle. Der Ort, an dem die Simon-Dach-Meile endet.",
    },
    {
        "id": "oranienstrasse", "name": "Oranienstraße", "kind": "area",
        "district": "Kreuzberg", "lat": 52.500200, "lon": 13.425100,
        "address": "Oranienstraße, 10999 Berlin",
        "length_m": 1400, "bars": 30, "music": "Kneipen, SO36, Prince Charles",
        "door": 2, "capacity": 2500, "entry_eur": 0,
        "open": "taeglich bis frueh", "landmark": False,
        "note": "Kreuzberg 36, zwischen Moritzplatz, Kottbusser Tor und Goerlitzer "
                "Bahnhof. SO36 (seit den 70ern, Punk und heute Gayhane), Prince "
                "Charles am Moritzplatz, Ritter Butzke um die Ecke. Dichteste "
                "Bar-meile Kreuzbergs.",
    },
    {
        "id": "weserstrasse", "name": "Weserstraße", "kind": "area",
        "district": "Neukölln", "lat": 52.486000, "lon": 13.432000,
        "address": "Weserstraße, 12045 Berlin",
        "length_m": 1500, "bars": 25, "music": "Bars, Weinbars, kleine Clubs",
        "door": 1, "capacity": 1500, "entry_eur": 0,
        "open": "taeglich bis 6 Uhr", "landmark": False,
        "note": "Kreuzkoelln, Grenze Kreuzberg/Neukoelln. Von Kneipe ueber Weinbar "
                "bis kleiner Club, internationales Publikum, guenstiger als "
                "Friedrichshain. Arkaoda um die Ecke, Ankerklause am Kanal.",
    },
    {
        "id": "warschauer", "name": "Warschauer Straße", "kind": "area",
        "district": "Friedrichshain", "lat": 52.505500, "lon": 13.449000,
        "address": "Warschauer Straße, 10243 Berlin",
        "length_m": 900, "bars": 12, "music": "Bars, Karaoke, Spaetis",
        "door": 1, "capacity": 800, "entry_eur": 0,
        "open": "taeglich, Spaetis 24 h", "landmark": False,
        "note": "Der Verkehrsknoten, an dem alles zusammenlaeuft: S- und U-Bahn, "
                "Monster Ronsons Karaoke, Gin Chilla Bar (700 Gins), Spaetis mit "
                "Sitzplaetzen draussen. Nach 22 Uhr der Treffpunkt vor dem Club.",
    },
    {
        "id": "kottbusser", "name": "Kottbusser Tor (Kotti)", "kind": "area",
        "district": "Kreuzberg", "lat": 52.499400, "lon": 13.418100,
        "address": "Kottbusser Tor, 10999 Berlin",
        "length_m": 200, "bars": 10, "music": "Kneipen, Suedblock, Moebel Olfe",
        "door": 2, "capacity": 700, "entry_eur": 0,
        "open": "taeglich bis frueh", "landmark": False,
        "note": "Das Suedblock (queerer Veranstaltungsort), Moebel Olfe, Rummel. "
                "Kein schoener Platz, aber der ehrlichste Knoten Kreuzbergs — "
                "hier trifft sich der Kiez, nicht der Besucher.",
    },
]

# Zonen: welche Ecke Berlins ist das im Spiel? Bestimmt Licht, Nebel, Preis.
ZONES = [
    {"id": "friedrichshain", "district": "Friedrichshain",
     "note": "Techno-Kern: Berghain, Kater, Renate, about blank, RAW, Simon-Dach."},
    {"id": "kreuzberg", "district": "Kreuzberg",
     "note": "Oranienstrasse, Kotti, Ritter Butzke, Watergate (leer)."},
    {"id": "mitte", "district": "Mitte",
     "note": "Tresor, KitKat, Clubszene in ehemaliger Industrie."},
    {"id": "neukoelln", "district": "Neukölln",
     "note": "Weserstrasse: Bars, weniger Clubs, guenstiger, internationaler."},
    {"id": "rummelsburg", "district": "Rummelsburg",
     "note": "Sisyphos, weit draussen, Festival-Charakter."},
    {"id": "treptow", "district": "Alt-Treptow",
     "note": "Club der Visionaere am Flutgraben, nur im Sommer."},
]


def to_world(lat: float, lon: float) -> tuple[float, float]:
    """Echte Koordinate -> Spielkoordinate. Richtung bleibt, Abstand / SCALE."""
    dx = (lon - ANCHOR_LON) * math.cos(math.radians(ANCHOR_LAT)) * M_PER_DEG_LAT
    dz = -(lat - ANCHOR_LAT) * M_PER_DEG_LAT
    return ANCHOR_X + dx / SCALE, ANCHOR_Z + dz / SCALE


def distance_real(lat: float, lon: float) -> float:
    """Echte Entfernung vom Anker in Metern (fuer die Doku-Tabelle)."""
    dx = (lon - ANCHOR_LON) * math.cos(math.radians(ANCHOR_LAT)) * M_PER_DEG_LAT
    dz = -(lat - ANCHOR_LAT) * M_PER_DEG_LAT
    return math.hypot(dx, dz)


def build() -> dict:
    venues = []
    for entry in CLUBS + AREAS:
        x, z = to_world(entry["lat"], entry["lon"])
        record = dict(entry)
        record["world_x"] = round(x, 2)
        record["world_z"] = round(z, 2)
        record["real_distance_m"] = round(distance_real(entry["lat"], entry["lon"]))
        record["world_distance_m"] = round(math.hypot(x - ANCHOR_X, z - ANCHOR_Z))
        # Maschinenlesbare Oeffnungstage: die Simulation fragt diese Liste, der
        # Mensch liest `open`. Beides steht in derselben Quelle, damit sie nicht
        # auseinanderlaufen (vorher wurde der Freitext geparst — "Do bis Mo" und
        # "Sa 23:59 bis Mo frueh" ergaben dabei falsche Tage).
        record["open_days"] = OPEN_DAYS.get(entry["id"], [0, 1, 2, 3, 4, 5, 6])
        venues.append(record)
    return {
        "version": 1,
        "note": "Reale Berliner Nachtleben-Orte, verdichtet um den Alexanderplatz "
                "(Spielspawn) im Massstab 1:%d. Die Richtung und die relative Lage "
                "bleiben echt, die Abstaende sind gestaucht, damit alle Orte in der "
                "1,5-km-Welt liegen. Gebaeude behalten spielbare Groesse."
                % int(SCALE),
        "anchor": {"lat": ANCHOR_LAT, "lon": ANCHOR_LON,
                   "world_x": ANCHOR_X, "world_z": ANCHOR_Z},
        "scale": SCALE,
        "zones": ZONES,
        "venues": venues,
    }


# Wochentage, an denen der Ort tatsaechlich offen ist (0 = Montag .. 6 = Sonntag).
# Getrennt von der Beschreibung `open` gepflegt, weil der Text fuer Menschen ist
# und diese Liste fuer die Simulation. Aus den Beschreibungen abgeleitet:
#   "Sa 23:59 bis Mo frueh"        -> Sa, So
#   "Mo, Mi, Fr, Sa ab 23:45"      -> Mo, Mi, Fr, Sa
#   "je Veranstaltung, meist Mi/Fr/Sa" -> Mi, Fr, Sa
#   "Do bis Mo durchgehend"        -> Do, Fr, Sa, So, Mo
#   "Fr abends bis Mo mittags"     -> Fr, Sa, So
OPEN_DAYS = {
    "berghain": [5, 6],
    "tresor": [0, 2, 4, 5],
    "kitkat": [2, 4, 5],
    "kater": [0, 3, 4, 5, 6],
    "sisyphos": [4, 5, 6],
    "renate": [4, 5, 6],
    "aboutblank": [4, 5, 6],
    "watergate": [],
    "ritterbutzke": [4, 5, 6],
    "cdv": [0, 1, 2, 3, 4, 5, 6],
    "simon_dach": [0, 1, 2, 3, 4, 5, 6],
    "boxhagener_platz": [5, 6],
    "raw": [0, 1, 2, 3, 4, 5, 6],
    "oranienstrasse": [0, 1, 2, 3, 4, 5, 6],
    "weserstrasse": [0, 1, 2, 3, 4, 5, 6],
    "warschauer": [0, 1, 2, 3, 4, 5, 6],
    "kottbusser": [0, 1, 2, 3, 4, 5, 6],
}


# Berliner Stadtgrenze, identisch zu `BerlinGeo.BORDER` in GDScript.
BORDER = [(-13922, -16751), (-4304, -17085), (3824, -14859), (9921, -13189),
          (13985, -8736), (19403, -3170), (20758, 2396), (18726, 7962),
          (18049, 13528), (16017, 17981), (11275, 20207), (5856, 21320),
          (2470, 16867), (-917, 14084), (-5658, 13528), (-11077, 14084),
          (-15818, 15754), (-19882, 13528), (-21915, 7962), (-22592, 2396),
          (-21237, -2057), (-17850, -5397), (-16496, -8736), (-15818, -13189)]


def _inside_city(x, z):
    """Punkt-in-Polygon gegen die Berliner Stadtgrenze."""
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


def club_size(venue):
    """Grundflaeche eines Clubs aus seiner Kapazitaet — EINE Quelle fuer beide
    Sprachen.

    `NightlifeBuilder._club_size()` in GDScript und `build_chunks.py` rufen
    dieselbe Formel auf; ohne das rechnen Laufzeit und Bake unterschiedliche
    Clubgroessen, und die Gebaeudezahl weicht ab (gemessen 723 vs 749).

    Formel: 2,5 Personen je m2 Tanzflaeche, Breite 1,35x, Tiefe 0,95x der
    Quadratwurzel, geklemmt auf 12-34 m Breite und 10-26 m Tiefe. Berghain
    (1500) landet damit bei 34 x 23 m, was der realen Halle nahekommt.
    """
    capacity = max(float(venue.get("capacity", 300)), 100.0)
    side = math.sqrt(capacity / 2.5)
    return (min(max(side * 1.35, 12.0), 34.0),
            min(max(side * 0.95, 10.0), 26.0))


def main(argv=None) -> int:
    out = "data/nightlife.json"
    args = argv if argv is not None else sys.argv[1:]
    if "--out" in args:
        out = args[args.index("--out") + 1]
    doc = build()
    os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
    with open(out, "w", encoding="utf-8") as f:
        json.dump(doc, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print("%s: %d Orte, Skala 1:%d" % (out, len(doc["venues"]), int(SCALE)))
    # Kontrolle: liegt alles in der Welt?
    draussen = []
    for v in doc["venues"]:
        # Bei 1:1 ist die Welt so gross wie Berlin; gepruft wird gegen die
        # ECHTE Stadtgrenze (dieselben 24 Stuetzpunkte wie `BerlinGeo.BORDER`),
        # nicht gegen eine Kante. Ein Club in Potsdam waere ein Fehler.
        if not _inside_city(v["world_x"], v["world_z"]):
            draussen.append("%s (%.0f, %.0f)" % (v["id"], v["world_x"], v["world_z"]))
    if draussen:
        print("AUSSERHALB DER WELT: %s" % ", ".join(draussen))
        return 1
    print("alle Orte liegen in Berlin")
    return 0


NIGHTLIFE_SOURCES = [
    "visitBerlin — Nightlife districts in Berlin (Simon-Dach-Str., Oranienstr., "
    "Wrangelstr., Weserstr., RAW)",
    "visitBerlin — Ausgehen in der Oranienstrasse (SO36, Prince Charles, "
    "Ritter Butzke, Suedblock, Moebel Olfe)",
    "Time Out Berlin — Best Clubs in Berlin (Adressen, Tueren, Zeiten)",
    "berlin.de — Gastroszene rund um die Simon-Dach-Strasse",
    "berlin.de — Friedrichshain: Boxhagener Kiez",
    "Wikipedia/OpenStreetMap — Adresskoordinaten (Fakten)",
]

if __name__ == "__main__":
    sys.exit(main())
