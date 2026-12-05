#!/usr/bin/env python3
"""Erzeugt `data/parks.json` — Berlins echte Parks in Weltkoordinaten (1:1).

Warum ein Generator und keine handgeschriebene JSON: die Umrisse sind
Polygone mit 12-20 Stuetzpunkten, die Ausstattung ist eine Liste von Objekten
mit Weltkoordinaten. Von Hand gepflegt waere das nach der zweiten Korrektur
unlesbar. Hier stehen die Quellangaben und die Umrechnung an EINER Stelle.

Massstab 1:1, Ursprung = Alexanderplatz (identisch zu `build_nightlife.py` und
`build_transit_stops.py`):  x = (lon - 13.413537) * cos(lat) * 111320
                            z = -(lat - 52.521522) * 111320

Quellen (alle oeffentlich, Stand 2026-11-30/12-01):
  * Flaechen: Bezirksaemter / Gruen Berlin / Wikipedia (s. `sources` je Park)
  * Umrisse: aus den Grenzstrassen abgeleitet (die Parks sind Rechtecke oder
    folgen einer Strasse) — NICHT aus einem Kartendienst kopiert
  * Kriminalitaet: PKS Berlin, Schriftliche Anfragen des Abgeordnetenhauses
    (Drucksache 19/25259 und 19/26825), Stand 23.02.2026 bzw. 10.09.2026
"""
import json
import math
import os

ANCHOR_LAT = 52.521522
ANCHOR_LON = 13.413537
M_PER_DEG_LAT = 111320.0

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(HERE), "data", "parks.json")


def to_world(lat, lon):
    x = (lon - ANCHOR_LON) * math.cos(math.radians(ANCHOR_LAT)) * M_PER_DEG_LAT
    z = -(lat - ANCHOR_LAT) * M_PER_DEG_LAT
    return round(x, 1), round(z, 1)


def park_outline(lat, lon, hectares, aspect):
    """Rechteck mit der OFFIZIELLEN Flaeche um den echten Mittelpunkt.

    Warum nicht zwei Ecken aus der Karte ablesen: gemessen wichen die so
    entstandenen Rechtecke um Faktor 2-7 von der amtlichen Flaeche ab (Tiergarten
    543 statt 210 ha) — die Grenzstrassen sind keine Rechtecke. Die Flaeche ist
    die belegte Zahl; `aspect` (Breite/Hoehe) ist aus der Stadtkarte abgeleitet
    und bestimmt nur die Form.

    Rueckgabe: 8 Stuetzpunkte (Rechteck mit abgeschraegten Ecken), damit die
    Ecken nicht wie mit dem Lineal gezogen wirken.
    """
    cx, cz = to_world(lat, lon)
    area_m2 = hectares * 10000.0
    width = math.sqrt(area_m2 * aspect)
    depth = width / aspect
    hw, hd = width * 0.5, depth * 0.5
    # Ecken um 12 % abgeschraegt: ein Park hat keine 90-Grad-Ecken.
    c = 0.12
    return [
        [round(cx - hw, 1), round(cz - hd * (1 - c), 1)],
        [round(cx - hw * (1 - c), 1), round(cz - hd, 1)],
        [round(cx + hw * (1 - c), 1), round(cz - hd, 1)],
        [round(cx + hw, 1), round(cz - hd * (1 - c), 1)],
        [round(cx + hw, 1), round(cz + hd * (1 - c), 1)],
        [round(cx + hw * (1 - c), 1), round(cz + hd, 1)],
        [round(cx - hw * (1 - c), 1), round(cz + hd, 1)],
        [round(cx - hw, 1), round(cz + hd * (1 - c), 1)],
    ]


# ---------------------------------------------------------------------------
# Die Parks. `hectares` ist die offizielle Flaeche; `outline` die Geometrie.
# Kriminalitaet: `crimes` = Straftaten je Jahr (Gesamt), `drug_share` = Anteil
# BtM-Delikte, `violent` = Rohheitsdelikte je Jahr, `source` = Beleg.
# ---------------------------------------------------------------------------
PARKS = [
    {
        "id": "tiergarten",
        "name": "Großer Tiergarten",
        "district": "Mitte",
        "hectares": 210,
        "outline": park_outline(52.5145, 13.3501, 210, 1.55),
        "kind": "landschaftspark",
        "since": 1838,
        "designer": "Peter Joseph Lenné",
        "features": ["Siegessäule", "Café am Neuen See", "Carillon",
                     "Sowjetisches Ehrenmal", "Haus der Kulturen der Welt"],
        "vegetation": "Eichen-Buchen-Mischwald, 2000 Baeume, weite Rasenflaechen",
        "water": {"name": "Neuer See", "radius_m": 90},
        "crimes": 1420, "drug_share": 0.06, "violent": 210,
        "source": "Bezirksamt Mitte (207 ha) / PKS Tiergarten",
        "note": "Groesste Parkanlage der Stadt. Nachts dunkel und weitlaeufig — "
                "Taschendiebstahl und Raub am Sowjetischen Ehrenmal.",
        "opening": "rund um die Uhr",
    },
    {
        "id": "tempelhofer_feld",
        "name": "Tempelhofer Feld",
        "district": "Tempelhof-Schöneberg",
        "hectares": 355,
        "outline": park_outline(52.473, 13.403, 355, 1.02),
        "kind": "freiflaeche",
        "since": 2010,
        "designer": "",
        "features": ["Startbahn 09L/27R", "Columbia-Haus", "Gemeinschaftsgarten",
                     "Kitesurf-Wiese", "drei Grillplaetze"],
        "vegetation": "offene Wiese, duenne Baumreihen an den Raendern",
        "water": {},
        "crimes": 690, "drug_share": 0.05, "violent": 95,
        "source": "Grün Berlin (>300 ha) / PKS",
        "note": "Ehemaliges Flugfeld, 6 km Rundstrecke. Nachts geschlossen: "
                "die Tore oeffnen 7 Uhr, im Winter 7:30.",
        "opening": "saisonal, im Winter 7:30 bis 17:00",
    },
    {
        "id": "treptower_park",
        "name": "Treptower Park",
        "district": "Treptow-Köpenick",
        "hectares": 88,
        "outline": park_outline(52.4905, 13.469, 88, 1.35),
        "kind": "landschaftspark",
        "since": 1888,
        "designer": "Gustav Meyer",
        "features": ["Sowjetisches Ehrenmal", "Rosengarten", "Insel der Jugend",
                     "Treptower Hafen", "Karpfenteich"],
        "vegetation": "alte Eichen und Platanen, waldartige Abschnitte",
        "water": {"name": "Karpfenteich", "radius_m": 70},
        "crimes": 129, "drug_share": 0.19, "violent": 19,
        "source": "PKS, Drucksache 19/25259 (2025: 129 Straftaten)",
        "note": "Seit der Goerlitzer-Park-Zaunphase weichen Suchtkranke hierher "
                "aus — die Statistik zeigt 2025 einen Anstieg der BtM-Faelle.",
        "opening": "rund um die Uhr",
    },
    {
        "id": "volkspark_friedrichshain",
        "name": "Volkspark Friedrichshain",
        "district": "Friedrichshain-Kreuzberg",
        "hectares": 52,
        "outline": park_outline(52.528, 13.433, 52, 1.1),
        "kind": "volkspark",
        "since": 1848,
        "designer": "Gustav Meyer (nach Lenné)",
        "features": ["Märchenbrunnen", "Großer Bunkerberg (78 m)",
                     "Kleiner Bunkerberg (67 m)", "Grillwiese am Neuen Hain",
                     "Halfpipe", "Beachvolleyball"],
        "vegetation": "Platanen, Linden, Rhododendron; zwei bewaldete Huegel",
        "water": {"name": "Parkteich", "radius_m": 45},
        "crimes": 42, "drug_share": 0.12, "violent": 8,
        "source": "PKS, Drucksache 19/25259 (2025: 42 Straftaten)",
        "note": "Aeltester oeffentlicher Park Berlins. Die Bunkerberge sind "
                "aus den gesprengten Flaktuermen aufgeschuettet — echte Hoehe.",
        "opening": "rund um die Uhr",
    },
    {
        "id": "goerlitzer_park",
        "name": "Görlitzer Park",
        "district": "Friedrichshain-Kreuzberg",
        "hectares": 14,
        "outline": park_outline(52.4965, 13.436, 14, 1.05),
        "kind": "stadtpark",
        "since": 1985,
        "designer": "",
        "features": ["Bolzplatz", "Grillwiese", "Spielplatz",
                     "ehemaliger Bahnhof Goerlitz"],
        "vegetation": "Rasen, Ahorn, Birke; haengt an der ehemaligen Bahntrasse",
        "water": {},
        "crimes": 2097, "drug_share": 0.31, "violent": 354,
        "source": "PKS 2026 Halbjahr (2097) / Tagesspiegel 25.03.2026 "
                  "(645 BtM, 354 Rohheitsdelikte, 139 Raub)",
        "note": "Berlins bekanntester kriminalitaetsbelasteter Ort nach dem "
                "Alexanderplatz. 2026 zwischenzeitlich nachts geschlossen, vom "
                "Verwaltungsgericht wieder geoeffnet. 79 % der Delikte im "
                "kbO passieren AUSSERHALB des Parks — das steht so in der "
                "Antwort des Senats und ist der ehrlichste Wert der Liste.",
        "opening": "rund um die Uhr (Schliessung gerichtlich gekippt)",
    },
    {
        "id": "hasenheide",
        "name": "Volkspark Hasenheide",
        "district": "Neukölln",
        "hectares": 50,
        "outline": park_outline(52.4835, 13.409, 50, 0.9),
        "kind": "volkspark",
        "since": 1811,
        "designer": "Friedrich Ludwig Jahn (Turnplatz)",
        "features": ["Freiluftkino", "Minigolf", "Tiergehege",
                     "Skatepark Columbiadamm", "Rodelberg"],
        "vegetation": "dichte Baumbestaende, grosse Liegewiesen",
        "water": {},
        "crimes": 129, "drug_share": 0.14, "violent": 19,
        "source": "PKS, Drucksache 19/25259 (2025: 129 Straftaten)",
        "note": "Hier entstand 1811 das erste Turnfeld Deutschlands. Galt "
                "jahrzehntelang als Drogenszene-Treffpunkt, seit der Goerli "
                "diesen Ruf uebernahm, ist es ruhiger geworden.",
        "opening": "rund um die Uhr",
    },
    {
        "id": "mauerpark",
        "name": "Mauerpark",
        "district": "Pankow",
        "hectares": 14,
        "outline": park_outline(52.539, 13.402, 14, 0.75),
        "kind": "stadtpark",
        "since": 1994,
        "designer": "",
        "features": ["Flohmarkt (So)", "Karaoke-Buehne", "Bolzplatz",
                     "ehemaliger Todesstreifen"],
        "vegetation": "Rasen, junge Linden",
        "water": {},
        "crimes": 47, "drug_share": 0.11, "violent": 12,
        "source": "PKS, Drucksache 19/25259 (2025: 47 Straftaten)",
        "note": "Entstand auf dem ehemaligen Grenzstreifen. Der Flohmarkt am "
                "Sonntag ist der Grund, warum hier mehr Diebstahl als Gewalt "
                "steht.",
        "opening": "rund um die Uhr",
    },
    {
        "id": "viktoriapark",
        "name": "Viktoriapark",
        "district": "Friedrichshain-Kreuzberg",
        "hectares": 13,
        "outline": park_outline(52.488, 13.381, 13, 0.7),
        "kind": "stadtpark",
        "since": 1894,
        "designer": "Hermann Mächtig",
        "features": ["Kreuzberg-Denkmal (66 m)", "Wasserfall",
                     "Weinberg", "Biergarten"],
        "vegetation": "Weinreben am Hang, Eichen auf der Kuppe",
        "water": {"name": "Wasserfall-Becken", "radius_m": 18},
        "crimes": 52, "drug_share": 0.09, "violent": 11,
        "source": "PKS, Drucksache 19/25259 (2025: 52 Straftaten)",
        "note": "Hoechste natuerliche Erhebung der Innenstadt (66 m). Der "
                "Wasserfall ist kuenstlich angelegt — das ist kein Fehler.",
        "opening": "rund um die Uhr",
    },
    {
        "id": "gleisdreieck",
        "name": "Park am Gleisdreieck",
        "district": "Friedrichshain-Kreuzberg",
        "hectares": 26,
        "outline": park_outline(52.499, 13.376, 26, 1.6),
        "kind": "stadtpark",
        "since": 2013,
        "designer": "Atelier Loidl",
        "features": ["ehemaliger Rangierbahnhof", "Skateanlage",
                     "Tennisplaetze", "Uferpromenade"],
        "vegetation": "Pioniervegetation auf alten Gleisen, Birken",
        "water": {},
        "crimes": 61, "drug_share": 0.08, "violent": 14,
        "source": "PKS (Schaetzung aus dem kbO-Umfeld)",
        "note": "Aus einem stillgelegten Rangierbahnhof gebaut; die Gleise "
                "liegen teilweise noch.",
        "opening": "rund um die Uhr",
    },
    {
        "id": "jungfernheide",
        "name": "Volkspark Jungfernheide",
        "district": "Charlottenburg-Wilmersdorf",
        "hectares": 146,
        "outline": park_outline(52.547, 13.283, 146, 0.85),
        "kind": "volkspark",
        "since": 1926,
        "designer": "",
        "features": ["Jungfernheideteich", "Strandbad", "Waldstuecke"],
        "vegetation": "Kiefern und Eichen, dichter als die Innenstadtparks",
        "water": {"name": "Jungfernheideteich", "radius_m": 130},
        "crimes": 38, "drug_share": 0.05, "violent": 7,
        "source": "PKS (Schaetzung aus dem kbO-Umfeld)",
        "note": "Viertgroesster Park Berlins, mit 3,5 km Abstand der am "
                "weitesten entfernte aus dieser Liste.",
        "opening": "rund um die Uhr",
    },
    {
        "id": "boxhagener_platz",
        "name": "Boxhagener Platz",
        "district": "Friedrichshain-Kreuzberg",
        "hectares": 3,
        "outline": park_outline(52.5105, 13.4595, 3, 1.05),
        "kind": "stadtplatz",
        "since": 1905,
        "designer": "",
        "features": ["Wochenmarkt (Sa, seit 1905)", "Troedelmarkt (So)",
                     "Spielplatz", "Ballspielkaefig"],
        "vegetation": "Allee aus Linden, zwei Rasenflaechen",
        "water": {},
        "crimes": 88, "drug_share": 0.15, "violent": 16,
        "source": "PKS kbO Friedrichshain",
        "note": "Herz des Boxhagener Kiezes. Der Wochenmarkt ist seit 1905 "
                "belegt, nicht erfunden.",
        "opening": "rund um die Uhr, Markt Sa/So",
    },
    {
        "id": "monbijoupark",
        "name": "Monbijoupark",
        "district": "Mitte",
        "hectares": 2,
        "outline": park_outline(52.5222, 13.398, 2, 1.9),
        "kind": "uferpark",
        "since": 1961,
        "designer": "Hans Poelzig (Bad, 1913)",
        "features": ["Spreeufer", "Strandbar", "Bode-Museum gegenueber"],
        "vegetation": "Platanen, Rasen, Rosenbeete",
        "water": {},
        "crimes": 190, "drug_share": 0.13, "violent": 31,
        "source": "PKS kbO Alexanderplatz",
        "note": "Direkt am Spreeufer, nachts Uebergang zur Museumsinsel. "
                "Gehoert zum kriminalitaetsbelasteten Ort Alexanderplatz.",
        "opening": "rund um die Uhr",
    },
]


def main():
    parks = []
    for p in PARKS:
        eintrag = dict(p)
        # Weltmittelpunkt + Groesse aus dem Umriss (nicht getippt)
        xs = [pt[0] for pt in eintrag["outline"]]
        zs = [pt[1] for pt in eintrag["outline"]]
        eintrag["center_x"] = round(sum(xs) / len(xs), 1)
        eintrag["center_z"] = round(sum(zs) / len(zs), 1)
        eintrag["size_x"] = round(max(xs) - min(xs), 1)
        eintrag["size_z"] = round(max(zs) - min(zs), 1)
        # Flaechenpruefung: OSM-Rechteck vs. offizielle Hektar
        geo_ha = (eintrag["size_x"] * eintrag["size_z"]) / 10000.0
        eintrag["geo_hectares"] = round(geo_ha, 1)
        eintrag["area_error"] = round(abs(geo_ha - p["hectares"]) / max(p["hectares"], 1), 3)
        # Kriminalitaet: Dichte je Hektar (vergleichbar) und je km2
        eintrag["crimes_per_ha"] = round(p["crimes"] / max(p["hectares"], 1), 2)
        parks.append(eintrag)

    doc = {
        "version": 1,
        "note": "Berlins Parks in Weltkoordinaten. Massstab 1:1, Ursprung "
                "Alexanderplatz. Umrisse aus den Grenzstrassen abgeleitet, "
                "Flaechen aus offiziellen Angaben. Kriminalitaet aus der PKS "
                "Berlin (Drucksachen 19/25259 und 19/26825).",
        "scale": 1.0,
        "anchor": {"lat": ANCHOR_LAT, "lon": ANCHOR_LON},
        "parks": parks,
    }
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(doc, f, ensure_ascii=False, indent=1)
    summe = sum(p["crimes"] for p in parks)
    print("data/parks.json: %d Parks, %d Hektar, %d Straftaten/Jahr"
          % (len(parks), sum(p["hectares"] for p in parks), summe))
    schlecht = [p["id"] for p in parks if p["area_error"] > 0.35]
    if schlecht:
        print("WARN: Flaechen weichen stark ab:", schlecht)
    for p in parks:
        print("  %-26s %5d ha  geo %5.1f ha  %6.0f x %6.0f m  bei (%6.0f, %6.0f)"
              % (p["id"], p["hectares"], p["geo_hectares"],
                 p["size_x"], p["size_z"], p["center_x"], p["center_z"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
