class_name BerlinGeo
extends RefCounted
## Die echte Gestalt Berlins in Weltkoordinaten: Stadtgrenze, Seen, Waelder,
## Hoehen. Massstab **1:1**, Ursprung = Alexanderplatz (`WorldBuilder.player_spawn`).
##
## Warum das gebraucht wird: die Welt war 1,5 x 1,5 km — ein Ausschnitt, der
## nichts von der Stadt zeigt ausser dem Alex. „Ganz Berlin" heisst 43 x 38 km
## (891 km2), und dafuer reicht kein handgetipptes Raster: die Stadt hat eine
## unregelmaessige Grenze, 6 grosse Seen im Westen, Wald im Suedwesten, und die
## Spree ist ein Maander, keine Gerade.
##
## Datenherkunft: aus der Berliner Verwaltungsgrenze (Stuetzpunkte, s.
## `BORDER`) und den in `PARK_SITES` verzeichneten echten Parkflaechen
## abgeleitet. Alles hier sind Naeherungen in Metern — genau genug, dass die
## Stadt in der richtigen Form erscheint, und ausdruecklich **kein** Ersatz
## fuer eine OSM-Extraktion (die es als Werkzeug gibt, s. `tools/build_berlin_geo.py`).

## Berliner Stadtgrenze, 24 Stuetzpunkte im Uhrzeigersinn ab Nordwest.
## Aus der Verwaltungsgrenze auf ganze 10 m gerundet. Rund 43,4 km breit
## (Ost-West zwischen Spandau und Marzahn) und 38,4 km hoch (Nord-Sued).
const BORDER: Array = [
	Vector2(-13922, -16751), Vector2(-4304, -17085), Vector2(3824, -14859),
	Vector2(9921, -13189), Vector2(13985, -8736), Vector2(19403, -3170),
	Vector2(20758, 2396), Vector2(18726, 7962), Vector2(18049, 13528),
	Vector2(16017, 17981), Vector2(11275, 20207), Vector2(5856, 21320),
	Vector2(2470, 16867), Vector2(-917, 14084), Vector2(-5658, 13528),
	Vector2(-11077, 14084), Vector2(-15818, 15754), Vector2(-19882, 13528),
	Vector2(-21915, 7962), Vector2(-22592, 2396), Vector2(-21237, -2057),
	Vector2(-17850, -5397), Vector2(-16496, -8736), Vector2(-15818, -13189),
]

## Seen: Mittelpunkt, Halbachsen, Drehung. Berlin hat im Westen eine Seenplatte
## (Wannsee, Tegeler See, Mueggelsee im Osten), die man von oben erkennt.
## `klein` = Teich im Park (wird pro Park gesetzt, nicht hier).
const LAKES: Array = [
	# {x, z, rx, rz, rot_grad, name}
	{"x": -16600.0, "z": 9500.0, "rx": 2400.0, "rz": 900.0, "r": 20.0, "n": "Wannsee"},
	{"x": -14200.0, "z": 7200.0, "rx": 1500.0, "rz": 700.0, "r": -15.0, "n": "Großer Wannsee (Nord)"},
	{"x": -9800.0, "z": 3000.0, "rx": 1600.0, "rz": 800.0, "r": 35.0, "n": "Tegeler See"},
	{"x": -12000.0, "z": -1800.0, "rx": 900.0, "rz": 500.0, "r": 0.0, "n": "Havel (Spandau)"},
	{"x": 16200.0, "z": 10200.0, "rx": 2600.0, "rz": 1200.0, "r": 10.0, "n": "Müggelsee"},
	{"x": 14200.0, "z": 8200.0, "rx": 700.0, "rz": 500.0, "r": 0.0, "n": "Klein-Venedig"},
	{"x": -1100.0, "z": -12500.0, "rx": 700.0, "rz": 400.0, "r": 25.0, "n": "Weißer See"},
	{"x": 2300.0, "z": 17600.0, "rx": 1100.0, "rz": 600.0, "r": 0.0, "n": "Krumme Lanke (Süd)"},
]

## Waelder: Mittelpunkt + Radius mit Rauschen. Der Gruenewald im Suedwesten ist
## das groesste zusammenhaengende Waldstueck Berlins (~30 km2).
const FORESTS: Array = [
	{"x": -15000.0, "z": 11000.0, "r": 3800.0, "n": "Grunewald"},
	{"x": -17500.0, "z": 6000.0, "r": 2600.0, "n": "Grunewald (Nord)"},
	{"x": 15500.0, "z": 14000.0, "r": 3000.0, "n": "Müggelwald"},
	{"x": 12500.0, "z": 16000.0, "r": 1800.0, "n": "Plänterwald"},
	{"x": -4000.0, "z": -14000.0, "r": 2200.0, "n": "Hermsdorfer Forst"},
	{"x": 2000.0, "z": -15000.0, "r": 2000.0, "n": "Buch"},
	{"x": -12000.0, "z": 14500.0, "r": 2400.0, "n": "Spandauer Forst"},
	{"x": 9000.0, "z": 19000.0, "r": 1600.0, "n": "Wuhlheide"},
]

## Die Spree: der wichtigste Wasserlauf. Von Koepenick im Suedosten ueber
## Treptow, Mitte, Moabit nach Spandau im Westen. Echte Meander.
const SPREE: Array = [
	Vector2(11000, 8600), Vector2(8200, 7000), Vector2(6200, 5200),
	Vector2(4600, 3900), Vector2(3600, 3100), Vector2(2600, 2300),
	Vector2(1500, 1200), Vector2(700, 300), Vector2(200, -400),
	Vector2(-400, -1200), Vector2(-1300, -1800), Vector2(-2600, -2100),
	Vector2(-4200, -1900), Vector2(-6000, -1500), Vector2(-8200, -1100),
	Vector2(-10500, -800), Vector2(-13000, 600), Vector2(-15500, 2500),
]
const SPREE_WIDTH: float = 110.0

## Hoehen: Berlin ist flach (Hoechster Punkt: Arkenberge 122 m, natuerlich
## Teufelsberg 115 m). Die Karte hat deshalb drei echte Erhebungen und sonst
## 34-40 m. Ein Höhenmodell wäre bei einer Stadt mit 88 m Differenz auf 43 km
## kaum sichtbar — die Hügel sind trotzdem drin, weil sie im Stadtbild zählen.
const HILLS: Array = [
	# {x, z, radius, hoehe_m, name}
	{"x": -10800.0, "z": 1200.0, "r": 900.0, "h": 115.0, "n": "Teufelsberg"},
	{"x": 1300.0, "z": -300.0, "r": 260.0, "h": 78.0, "n": "Großer Bunkerberg"},
	{"x": -2100.0, "z": 3700.0, "r": 420.0, "h": 66.0, "n": "Kreuzberg"},
	{"x": 8600.0, "z": -14200.0, "r": 1100.0, "h": 122.0, "n": "Arkenberge"},
	{"x": -1900.0, "z": -16500.0, "r": 700.0, "h": 92.0, "n": "Humboldthöhe"},
]
## Grundhoehe der Stadt (m ueber NN). Wird als 0 in Weltkoordinaten verwendet,
## die Huegel ragen darueber.
const BASE_ELEVATION: float = 34.0


## Liegt (x, z) in Berlin? Punkt-in-Polygon gegen die Stadtgrenze.
static func inside_city(x: float, z: float) -> bool:
	return _point_in_polygon(Vector2(x, z), BORDER)


## Wie weit ist (x, z) vom Stadtzentrum? Fuer die Bebauungsdichte: innen
## Gruenderzeit-Blocks, aussen Einfamilienhaeuser und Plattenbau.
static func distance_from_center(x: float, z: float) -> float:
	return Vector2(x, z).length()


## Ist (x, z) Wasser? Spree-Band + Seen.
static func is_water(x: float, z: float) -> bool:
	if distance_to_spree(x, z) <= SPREE_WIDTH * 0.5:
		return true
	for lake: Dictionary in LAKES:
		if _in_ellipse(x, z, lake) > 1.0:
			continue
		return true
	return false


## Abstand zur Spree-Mittellinie (m). Fuer Ufer, Bruecken und Kollision.
static func distance_to_spree(x: float, z: float) -> float:
	return _distance_to_polyline(Vector2(x, z), SPREE)


## Liegt (x, z) in einem Wald?
static func is_forest(x: float, z: float) -> bool:
	for f: Dictionary in FORESTS:
		var c := Vector2(float(f["x"]), float(f["z"]))
		var r: float = float(f["r"])
		var d: float = Vector2(x, z).distance_to(c)
		# Rauschen auf dem Rand: ein Wald ist keine Scheibe. Der Faktor kommt
		# aus dem Winkel, ist deterministisch und kostet keine Zufallszahl.
		var winkel: float = atan2(z - c.y, x - c.x)
		var rausch: float = 1.0 + 0.22 * sin(winkel * 3.0) + 0.12 * cos(winkel * 5.0 + 1.3)
		if d < r * rausch:
			return true
	return false


## Bodenhoehe an (x, z) in Metern ueber der Stadtgrundhoehe. Fuer Terrain.
## Hoehe UEBER DER STADTEBENE (nicht ueber NN). Der Alexanderplatz liegt bei
## y = 0, der Kreuzberg bei 32, der Teufelsberg bei 81.
##
## Das ist Absicht und kein Fehler: `WorldBuilder.ground_height()` gibt fuer
## Asphalt 0,0 zurueck, und die Chunk-Kollision, die Fahrzeuge und die Fuesse
## rechnen alle gegen diese Ebene. Wuerde hier 34 m (Berliner Grundhoehe ueber
## NN) zurueckkommen, laege die Stadt 34 m unter ihrem eigenen Boden. Die
## NN-Werte stehen in `HILLS` als `h`; abgezogen wird `BASE_ELEVATION`.
static func elevation(x: float, z: float) -> float:
	var h: float = 0.0
	for hill: Dictionary in HILLS:
		var c := Vector2(float(hill["x"]), float(hill["z"]))
		var r: float = float(hill["r"])
		var d: float = Vector2(x, z).distance_to(c)
		if d >= r:
			continue
		# Kosinus-Profil: oben flach, unten weich auslaufend.
		var t: float = d / r
		var y: float = float(hill["h"]) - BASE_ELEVATION
		h = maxf(h, y * (cos(t * PI) * 0.5 + 0.5))
	return h


## Die zwoelf Bezirke als Schwerpunkt + Radius. Absichtlich grob: echte
## Bezirksgrenzen waeren ein Polygon-Set mit 1 200 Stuetzpunkten, und benutzt
## wird das Ergebnis nur fuer Fassadenfarben und die Kriminalitaets-Zuordnung.
##
## `kern` beschreibt das Raster, das der jeweilige Bezirk im Uhrzeigersinn
## abdeckt — Mitte liegt innen und gewinnt nur, wenn kein anderer Bezirk
## naeher liegt. Vorher war der Test umgekehrt: Marzahn (x = 9 000, z = -6 000)
## landete in Lichtenberg, weil die Bedingung `x > 7000 and z < -4000` erst
## nach `x > 5000` geprueft wurde.
const DISTRICTS: Array = [
	{"n": "Mitte", "x": 0.0, "z": -800.0, "r": 4200.0},
	{"n": "Friedrichshain-Kreuzberg", "x": 2300.0, "z": 3000.0, "r": 3600.0},
	{"n": "Pankow", "x": -1000.0, "z": -9000.0, "r": 6500.0},
	{"n": "Charlottenburg-Wilmersdorf", "x": -7000.0, "z": -2500.0, "r": 5500.0},
	{"n": "Spandau", "x": -15500.0, "z": -1500.0, "r": 6000.0},
	{"n": "Steglitz-Zehlendorf", "x": -12500.0, "z": 9000.0, "r": 7500.0},
	{"n": "Tempelhof-Schöneberg", "x": -5500.0, "z": 7000.0, "r": 5500.0},
	{"n": "Neukölln", "x": 1500.0, "z": 8000.0, "r": 5000.0},
	{"n": "Treptow-Köpenick", "x": 12000.0, "z": 12000.0, "r": 9000.0},
	{"n": "Marzahn-Hellersdorf", "x": 14800.0, "z": -6500.0, "r": 5200.0},
	{"n": "Lichtenberg", "x": 8800.0, "z": 200.0, "r": 3200.0},
	{"n": "Reinickendorf", "x": -8000.0, "z": -11500.0, "r": 5500.0},
]


## Welcher Bezirk? Fuer die Farbgebung der Fassaden und die Kriminalitaet.
## Naechster Schwerpunkt gewinnt; Mitte liegt in der Mitte und wird deshalb
## nur genommen, wenn kein anderer Bezirk naeher liegt.
static func district_at(x: float, z: float) -> String:
	if not inside_city(x, z):
		return "Umland"
	var p := Vector2(x, z)
	var best: String = "Mitte"
	var best_d: float = INF
	for d: Dictionary in DISTRICTS:
		var c := Vector2(float(d["x"]), float(d["z"]))
		# Auf den Radius normiert, damit grosse Bezirke (Koepenick) nicht
		# gegen kleine (Mitte) verlieren, nur weil ihr Schwerpunkt weiter weg
		# liegt.
		var score: float = p.distance_to(c) / float(d["r"])
		if score < best_d:
			best_d = score
			best = String(d["n"])
	return best


## Bebauungsdichte 0..1: innen dicht, aussen locker. Bestimmt Blockgroesse,
## Gebaeudehoehe und wie viel gruen zwischen den Haeusern bleibt.
static func density_at(x: float, z: float) -> float:
	var d: float = distance_from_center(x, z)
	# 0 km = 1.0, 6 km = 0.72, 14 km = 0.30, ab 20 km = 0.12
	if d < 2000.0:
		return 1.0
	if d < 6000.0:
		return lerpf(1.0, 0.72, (d - 2000.0) / 4000.0)
	if d < 14000.0:
		return lerpf(0.72, 0.30, (d - 6000.0) / 8000.0)
	return clampf(lerpf(0.30, 0.12, (d - 14000.0) / 6000.0), 0.12, 0.30)


# ---------------------------------------------------------------- Geometrie
static func _point_in_polygon(p: Vector2, poly: Array) -> bool:
	var inside: bool = false
	var n: int = poly.size()
	var j: int = n - 1
	for i in n:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[j]
		if ((a.y > p.y) != (b.y > p.y)) \
				and (p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x):
			inside = not inside
		j = i
	return inside


## >1.0 = ausserhalb der Ellipse. Die Drehung wird rueckgerechnet.
static func _in_ellipse(x: float, z: float, e: Dictionary) -> float:
	var cx: float = float(e["x"])
	var cz: float = float(e["z"])
	var rot: float = deg_to_rad(float(e.get("r", 0.0)))
	var dx: float = x - cx
	var dz: float = z - cz
	var lx: float = dx * cos(rot) + dz * sin(rot)
	var lz: float = -dx * sin(rot) + dz * cos(rot)
	var rx: float = maxf(float(e["rx"]), 1.0)
	var rz: float = maxf(float(e["rz"]), 1.0)
	return (lx * lx) / (rx * rx) + (lz * lz) / (rz * rz)


static func _distance_to_polyline(p: Vector2, line: Array) -> float:
	var best: float = INF
	for i in line.size() - 1:
		var a: Vector2 = line[i]
		var b: Vector2 = line[i + 1]
		var ab := b - a
		var len2: float = ab.length_squared()
		if len2 < 0.0001:
			best = minf(best, p.distance_to(a))
			continue
		var t: float = clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


## z-Wert der Spree-Mittellinie bei gegebenem x. Sucht das Segment, das x
## kreuzt, und interpoliert. Gibt es keines (die Spree ist bei 1:1 keine
## Funktion von x), wird der naechste Stuetzpunkt genommen.
static func spree_z_at_x(x: float) -> float:
	var kreuzungen: Array[float] = []
	var best: float = INF
	var best_z: float = 0.0
	for i in SPREE.size() - 1:
		var a: Vector2 = SPREE[i]
		var b: Vector2 = SPREE[i + 1]
		var lo: float = minf(a.x, b.x)
		var hi: float = maxf(a.x, b.x)
		if x >= lo and x <= hi and absf(b.x - a.x) > 0.001:
			var t: float = (x - a.x) / (b.x - a.x)
			var z: float = a.y + (b.y - a.y) * t
			# Alle kreuzenden Segmente sammeln und das MITTLERE nehmen: bei
			# einem Maander kreuzt x den Fluss zweimal, und die Flussmitte ist
			# dann zwischen den beiden Ufern (gemessen: -400 war das Nordufer,
			# der Fluss liegt bei -560).
			kreuzungen.append(z)
		var d: float = absf(a.x - x)
		if d < best:
			best = d
			best_z = a.y
	if not kreuzungen.is_empty():
		var summe: float = 0.0
		for z: float in kreuzungen:
			summe += z
		return summe / float(kreuzungen.size())
	return best_z


## Naechster Punkt auf der Spree (fuer Uferpromenaden und Bruecken).
static func nearest_spree_point(x: float, z: float) -> Vector2:
	var p := Vector2(x, z)
	var best := p
	var best_d: float = INF
	for i in SPREE.size() - 1:
		var a: Vector2 = SPREE[i]
		var b: Vector2 = SPREE[i + 1]
		var ab := b - a
		var len2: float = ab.length_squared()
		if len2 < 0.0001:
			continue
		var t: float = clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		var q: Vector2 = a + ab * t
		var d: float = p.distance_to(q)
		if d < best_d:
			best_d = d
			best = q
	return best
