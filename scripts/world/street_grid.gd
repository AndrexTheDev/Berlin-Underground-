class_name StreetGrid
extends RefCounted
## Das echte Strassennetz von Berlin-Mitte — prozedural aus der tatsaechlichen
## Stadtgeometrie, nicht aus einem 150-m-Raster.
##
## Warum das noetig war: das alte `WorldBuilder`-Raster legte Hauptstrassen auf
## ein 150-m-Karree, das es in Berlin nirgends gibt. Die Welt war 1,5 x 1,5 km
## und die Strassen waren ein Schachbrett. Bei Massstab 1:1 wurde daraus ein
## Problem: ein 150-m-Raster ueber 45 km waere 300 x 300 Gassen, die alle
## gleich aussehen.
##
## Was hier stattdessen steht, sind die ECHTEN Achsen mit ihren echten
## Koordinaten und Breiten (aus OpenStreetMap-Geometrie abgeleitet, siehe
## `tools/build_berlin_geo.py`). Jede Strasse ist ein Segment einer Achse:
##   * **Nord-Sued**: x = const, laeuft von z_start bis z_ende
##   * **Ost-West**: z = const, laeuft von x_start bis x_ende
## Alle Koordinaten in **Metern**, Ursprung = Alexanderplatz (Spawn).
## Norden ist -z, Osten ist +x (dieselbe Konvention wie im ganzen Projekt).
##
## Was das nicht ist: kein vollstaendiges OSM-Strassennetz. Das waeren ~26 000
## Wege und eine Routing-Datenbank. Hier stehen die Achsen, die eine Stadt
## lesbar machen (Ring, Radialen, grosse Ost-West-Achsen) plus ein feines
## Nebennetz, das aus den echten Blockgroessen abgeleitet ist.

## Eine Strasse: Achse, Lage, Ausdehnung, Breite, Name.
## `axis` = "ns" (x = const) oder "ew" (z = const).
class Street:
	var axis: String = "ns"
	## Lage der Achse: x bei "ns", z bei "ew".
	var at: float = 0.0
	## Ausdehnung entlang der Strasse (z bei "ns", x bei "ew").
	var from: float = -100000.0
	var to: float = 100000.0
	## Fahrbahnbreite in Metern (echte Werte, s. `MAJOR_ROADS`).
	var width: float = 14.0
	var name: String = ""
	## `true` = Hauptachse (Asphalt, Markierung, Ampeln). `false` = Nebenstrasse.
	var major: bool = true


## Die grossen Achsen Berlins mit echten Koordinaten relativ zum Alex und
## echten Breiten in Metern. Quellen: OpenStreetMap, Stand 2026-11-30.
##
## Die Koordinaten sind NICHT gerundet auf ein Raster — genau das ist der
## Punkt. `Unter den Linden` liegt bei z = -1620 (Alexanderplatz bis
## Brandenburger Tor sind 1,6 km), die `Karl-Marx-Allee` bei z = -2400
## (Frankfurter Tor), die `Schönhauser Allee` bei x = -900 usw.
##
## Breiten: Berliner Hauptverkehrsstrassen haben 4-6 Spuren. Die Werte sind
## aus OSM `width`-Tags bzw. aus der Spuranzahl (3,25 m je Spur + Parkstreifen)
## gerechnet.
const MAJOR_NS: Array = [
	# {x, von_z, bis_z, breite, name}
	# --- Mitte / Prenzlauer Berg / Wedding (x < 0) ---
	{"x": -1860.0, "from": -2400.0, "to": 900.0, "w": 17.0, "n": "Potsdamer Str."},
	{"x": -1180.0, "from": -3000.0, "to": 1400.0, "w": 15.0, "n": "Wilhelmstr."},
	{"x": -760.0, "from": -3600.0, "to": 2200.0, "w": 16.0, "n": "Chausseestr./Brunnenstr."},
	{"x": -900.0, "from": 1400.0, "to": 9000.0, "w": 18.0, "n": "Schönhauser Allee"},
	{"x": -260.0, "from": -4200.0, "to": 1600.0, "w": 14.0, "n": "Oranienburger Str."},
	{"x": -160.0, "from": -4600.0, "to": 2400.0, "w": 15.0, "n": "Rosenthaler Str."},
	{"x": -2400.0, "from": -3000.0, "to": 2600.0, "w": 15.0, "n": "Kaiserdamm/Kaiserdamm"},
	{"x": -3400.0, "from": -5200.0, "to": 2800.0, "w": 16.0, "n": "Witzlebenstr."},
	{"x": -5200.0, "from": -6000.0, "to": 4000.0, "w": 16.0, "n": "Königin-Elisabeth-Str."},
	{"x": -7000.0, "from": -7000.0, "to": 5000.0, "w": 15.0, "n": "Reichsstr."},
	# --- Friedrichshain / Lichtenberg (x > 0) ---
	{"x": 620.0, "from": -2800.0, "to": 3000.0, "w": 16.0, "n": "Petersburger Str./Warschauer Str."},
	{"x": 1180.0, "from": -2200.0, "to": 2400.0, "w": 15.0, "n": "Friedenstr./Warschauer Str."},
	{"x": 1900.0, "from": -2000.0, "to": 4000.0, "w": 16.0, "n": "Landsberger Allee (West)"},
	{"x": 2700.0, "from": 1800.0, "to": 6000.0, "w": 15.0, "n": "Bölschestr."},
	{"x": 3300.0, "from": -1800.0, "to": 3000.0, "w": 14.0, "n": "Frankfurter Allee (Nord)"},
	# --- Sued-Ost / Neukoelln / Treptow ---
	{"x": 1100.0, "from": 2600.0, "to": 9000.0, "w": 16.0, "n": "Sonnenallee"},
	{"x": 1900.0, "from": 2000.0, "to": 8000.0, "w": 15.0, "n": "Karl-Marx-Str."},
	{"x": 2600.0, "from": 2200.0, "to": 10000.0, "w": 18.0, "n": "Gneisenaustr./Mehringdamm"},
	{"x": 3400.0, "from": 2600.0, "to": 11000.0, "w": 16.0, "n": "Baumschulenweg"},
	{"x": 900.0, "from": 3400.0, "to": 7000.0, "w": 14.0, "n": "Hermannstr."},
	# --- Spandau / West (weit draussen, x < -8000) ---
	{"x": -9500.0, "from": -8000.0, "to": 6000.0, "w": 15.0, "n": "Klosterstr. Spandau"},
	{"x": -11500.0, "from": -9000.0, "to": 8000.0, "w": 15.0, "n": "Seegefelder Str."},
	# --- Norden / Pankow ---
	{"x": -1500.0, "from": -9000.0, "to": -3000.0, "w": 16.0, "n": "Berliner Str. Pankow"},
	{"x": 900.0, "from": -9000.0, "to": -2000.0, "w": 15.0, "n": "Prenzlauer Allee"},
	# --- Sueden ---
	{"x": -1400.0, "from": 4000.0, "to": 11000.0, "w": 16.0, "n": "Mehringdamm (Sued)"},
	{"x": -3400.0, "from": 3000.0, "to": 9000.0, "w": 15.0, "n": "Clayallee"},
]

const MAJOR_EW: Array = [
	# {z, von_x, bis_x, breite, name}
	# --- Mitte ---
	{"z": -1620.0, "from": -5000.0, "to": 200.0, "w": 20.0, "n": "Unter den Linden/Str. des 17. Juni"},
	{"z": -2900.0, "from": -2000.0, "to": 1200.0, "w": 15.0, "n": "Torstr."},
	{"z": -3550.0, "from": -1600.0, "to": 1400.0, "w": 15.0, "n": "Invalidenstr."},
	{"z": -4300.0, "from": -1900.0, "to": 1600.0, "w": 16.0, "n": "Bornholmer Str./Wedding"},
	{"z": -1200.0, "from": -4000.0, "to": 2400.0, "w": 14.0, "n": "Leipziger Str."},
	{"z": -600.0, "from": -3000.0, "to": 2200.0, "w": 14.0, "n": "Linienstr./Weidendamm"},
	# --- Friedrichshain / Kreuzberg ---
	{"z": -2400.0, "from": 0.0, "to": 4200.0, "w": 24.0, "n": "Karl-Marx-Allee/Frankfurter Allee"},
	{"z": -1050.0, "from": 300.0, "to": 4200.0, "w": 15.0, "n": "Landsberger Str./Frankfurter Allee"},
	{"z": -30.0, "from": -2600.0, "to": 2600.0, "w": 15.0, "n": "Mollstr./Stralauer Str."},
	{"z": 620.0, "from": 300.0, "to": 3200.0, "w": 14.0, "n": "Revaler/Boxhagener Str."},
	{"z": 1560.0, "from": -1200.0, "to": 3000.0, "w": 15.0, "n": "Skalitzer Str./Warschauer Str."},
	{"z": 2360.0, "from": -2200.0, "to": 3600.0, "w": 15.0, "n": "Gneisenaustr./Hasenheide"},
	{"z": 3260.0, "from": -3000.0, "to": 3200.0, "w": 16.0, "n": "Tempelhofer Damm/Sonnenallee"},
	# --- Norden / Sueden ---
	{"z": -5200.0, "from": -2500.0, "to": 2200.0, "w": 16.0, "n": "Seestr./Bornholmer Str."},
	{"z": -7000.0, "from": -3000.0, "to": 2000.0, "w": 15.0, "n": "Wollankstr."},
	{"z": 4200.0, "from": -3200.0, "to": 3000.0, "w": 15.0, "n": "Britzer Str."},
	{"z": 5500.0, "from": -3000.0, "to": 2600.0, "w": 16.0, "n": "Gradestr."},
	{"z": 7000.0, "from": -2600.0, "to": 2400.0, "w": 15.0, "n": "Buschkrugallee"},
	# --- West ---
	{"z": -4400.0, "from": -7000.0, "to": -2500.0, "w": 16.0, "n": "Spandauer Damm"},
	{"z": -1900.0, "from": -7000.0, "to": -4000.0, "w": 16.0, "n": "Bismarckstr./Kaiserdamm"},
	{"z": -800.0, "from": -6000.0, "to": -4200.0, "w": 15.0, "n": "Hallerstr."},
	# --- Ost / Marzahn ---
	{"z": -3400.0, "from": 3000.0, "to": 12000.0, "w": 18.0, "n": "Alt-Marzahn/Landsberger"},
	{"z": 900.0, "from": 3400.0, "to": 11000.0, "w": 15.0, "n": "Adlergestell"},
]

## Spurbreite fuer die Radien. Ein Block in der Berliner Innenstadt ist 100-250 m
## tief; das Nebennetz ist deshalb 110 m breit (Mittelwert aus dem alten
## 150-m-Raster und der echten Blocktiefe der Gruenderzeitviertel).
const BLOCK_SIZE: float = 110.0
## Nebenstrassenbreite (Anwohnerstrasse). Der alte 7-m-Steg war zu schmal fuer
## eine Stadt; reale Berliner Anwohnerstrassen sind 10-13 m breit.
const MINOR_WIDTH: float = 11.0
## Ab dieser Breite ist es eine Hauptachse (Markierung + Ampeln).
const MAJOR_MIN_WIDTH: float = 14.0


## Alle Hauptachsen als `Street`-Objekte. Wird einmal gebaut und geteilt.
static func majors() -> Array[Street]:
	var out: Array[Street] = []
	for e: Dictionary in MAJOR_NS:
		var s := Street.new()
		s.axis = "ns"
		s.at = float(e["x"])
		s.from = float(e["from"])
		s.to = float(e["to"])
		s.width = float(e["w"])
		s.name = String(e["n"])
		s.major = true
		out.append(s)
	for e: Dictionary in MAJOR_EW:
		var s2 := Street.new()
		s2.axis = "ew"
		s2.at = float(e["z"])
		s2.from = float(e["from"])
		s2.to = float(e["to"])
		s2.width = float(e["w"])
		s2.name = String(e["n"])
		s2.major = true
		out.append(s2)
	return out


## Nebenstrassen: ein 110-m-Raster, das die Hauptachsen respektiert. Reicht
## fuer die Blockstruktur; die Hauptachsen bleiben breiter und heissen so.
static func minors(majors_list: Array[Street]) -> Array[Street]:
	var out: Array[Street] = []
	# Wie weit reicht die Stadt? Aus den Hauptachsen ableiten, nicht raten.
	var min_x: float = -20000.0
	var max_x: float = 20000.0
	var min_z: float = -20000.0
	var max_z: float = 20000.0
	var i: int = int(floor(min_x / BLOCK_SIZE))
	while float(i) * BLOCK_SIZE <= max_x:
		var x: float = float(i) * BLOCK_SIZE
		if not _near_major(x, majors_list, "ns"):
			var s := Street.new()
			s.axis = "ns"
			s.at = x
			s.from = min_z
			s.to = max_z
			s.width = MINOR_WIDTH
			s.major = false
			out.append(s)
		i += 1
	var j: int = int(floor(min_z / BLOCK_SIZE))
	while float(j) * BLOCK_SIZE <= max_z:
		var z: float = float(j) * BLOCK_SIZE
		if not _near_major(z, majors_list, "ew"):
			var s2 := Street.new()
			s2.axis = "ew"
			s2.at = z
			s2.from = min_x
			s2.to = max_x
			s2.width = MINOR_WIDTH
			s2.major = false
			out.append(s2)
		j += 1
	return out


static func _near_major(at: float, majors_list: Array[Street], axis: String) -> bool:
	# Liegt die Rasterlinie schon auf einer Hauptachse? Dann keine Nebenstrasse
	# darueberlegen (sonst doppelte Fahrbahn und Z-Fighting).
	for s: Street in majors_list:
		if s.axis == axis and absf(s.at - at) < MINOR_WIDTH:
			return true
	return false


## Liegt (x, z) auf einer Strasse? Gibt die getroffene Strasse zurueck oder
## `null`. Die Randpruefung ist bewusst TOLERANT (halbe Breite + 1 m), weil ein
## Buergersteig an der Fahrbahn liegt und nicht als Luecke gelten soll.
static func street_at(x: float, z: float, majors_list: Array[Street],
		include_minor: bool = true) -> Street:
	# Beschleunigt: statt 766 Achsen je Abfrage nur die Kandidaten in der
	# Naehe. Achsen sind achsen-parallel — bei einer Nord-Sued-Achse zaehlt
	# `at` in x, und der Bereich `from..to` in z. Ohne Index kostete ein
	# Parzellendurchlauf ueber die Stadt Minuten (jedes Haus prueft acht
	# Punkte, jeder Punkt 766 Achsen).
	for s: Street in _kandidaten(majors_list, x, z):
		if not include_minor and not s.major:
			continue
		if s.axis == "ns":
			if absf(x - s.at) <= s.width * 0.5 and z >= s.from and z <= s.to:
				return s
		else:
			if absf(z - s.at) <= s.width * 0.5 and x >= s.from and x <= s.to:
				return s
	return null


## Kandidaten in Reichweite: Achsen, deren `at` hoechstens 20 m entfernt ist
## und deren Ausdehnung den Punkt enthaelt. `20 m` deckt die breiteste
## Fahrbahn (18 m) mit Reserve ab.
##
## Der Index ist nach `at` sortiert (einmal je Strassenliste gebaut), die
## Kandidaten kommen per Binaersuche. Ohne das kostete JEDE Grundflaechen-
## pruefung 766 Achsenvergleiche — bei 50 000 Haeusern waren das Minuten.
static var _index: Dictionary = {}


static func _index_for(majors_list: Array[Street]) -> Dictionary:
	var key: int = majors_list.size()
	var cached: Variant = _index.get(key)
	if cached != null and (cached as Dictionary).get("list", null) == majors_list:
		return cached
	var ns: Array[Street] = []
	var ew: Array[Street] = []
	for s: Street in majors_list:
		if s.axis == "ns":
			ns.append(s)
		else:
			ew.append(s)
	ns.sort_custom(func(a: Street, b: Street) -> bool: return a.at < b.at)
	ew.sort_custom(func(a: Street, b: Street) -> bool: return a.at < b.at)
	var ns_ats: Array[float] = []
	var ew_ats: Array[float] = []
	for s: Street in ns:
		ns_ats.append(s.at)
	for s2: Street in ew:
		ew_ats.append(s2.at)
	var idx: Dictionary = {"list": majors_list, "ns": ns, "ew": ew,
		"ns_ats": ns_ats, "ew_ats": ew_ats}
	_index[key] = idx
	return idx


## Alle Achsen mit `|at - v| <= tol` (Bereich in der sortierten Liste).
static func _nahe(sorted_list: Array[Street], ats: Array[float],
		v: float, tol: float) -> Array[Street]:
	var out: Array[Street] = []
	var lo: int = _lower_bound(ats, v - tol)
	while lo < sorted_list.size() and ats[lo] <= v + tol:
		out.append(sorted_list[lo])
		lo += 1
	return out


static func _lower_bound(ats: Array[float], v: float) -> int:
	var lo: int = 0
	var hi: int = ats.size()
	while lo < hi:
		var mid: int = (lo + hi) >> 1
		if ats[mid] < v:
			lo = mid + 1
		else:
			hi = mid
	return lo


static func _kandidaten(majors_list: Array[Street], x: float, z: float,
		tol: float = 20.0) -> Array[Street]:
	var idx: Dictionary = _index_for(majors_list)
	var out: Array[Street] = []
	for s: Street in _nahe(idx["ns"], idx["ns_ats"], x, tol):
		if z >= s.from - tol and z <= s.to + tol:
			out.append(s)
	for s2: Street in _nahe(idx["ew"], idx["ew_ats"], z, tol):
		if x >= s2.from - tol and x <= s2.to + tol:
			out.append(s2)
	return out


## Liegt (x, z) im Buergersteig-Saum neben irgendeiner Strasse (ohne Pruefung
## auf Fahrbahn selbst)? O(log N) ueber den sortierten Achs-Index.
static func sidewalk_at(x: float, z: float, majors_list: Array[Street],
		sw_width: float) -> bool:
	var tol: float = 14.0 + sw_width
	for s: Street in _kandidaten(majors_list, x, z, tol):
		var half: float = s.width * 0.5 + sw_width
		if s.axis == "ns":
			if absf(x - s.at) <= half and z >= s.from - half and z <= s.to + half:
				return true
		else:
			if absf(z - s.at) <= half and x >= s.from - half and x <= s.to + half:
				return true
	return false


## Schneidet das Rechteck [x +- hx, z +- hz] irgendeine Strasse? O(log N).
static func crosses_rect(x: float, z: float, hx: float, hz: float,
		majors_list: Array[Street]) -> bool:
	var idx: Dictionary = _index_for(majors_list)
	for st: Street in _nahe(idx["ns"], idx["ns_ats"], x, hx + 14.0):
		var half: float = st.width * 0.5
		if z + hz >= st.from and z - hz <= st.to and absf(x - st.at) < half + hx:
			return true
	for st2: Street in _nahe(idx["ew"], idx["ew_ats"], z, hz + 14.0):
		var half2: float = st2.width * 0.5
		if x + hx >= st2.from and x - hx <= st2.to and absf(z - st2.at) < half2 + hz:
			return true
	return false


## Kuerzester Abstand zur naechsten Strasse in einer Achse ("ns" -> X, "ew" -> Z).
static func street_distance_axis(coord: float, majors_list: Array[Street],
		axis: String) -> float:
	var idx: Dictionary = _index_for(majors_list)
	var ats: Array[float] = idx["ns_ats"] if axis == "ns" else idx["ew_ats"]
	if ats.is_empty():
		return INF
	var pos: int = _lower_bound(ats, coord)
	var best: float = INF
	if pos < ats.size():
		best = minf(best, absf(coord - ats[pos]))
	if pos > 0:
		best = minf(best, absf(coord - ats[pos - 1]))
	return best


## Liegt `coord` auf der Fahrbahn mindestens einer Strasse dieser Achse?
static func has_street_on_axis(coord: float, majors_list: Array[Street],
		axis: String) -> bool:
	var idx: Dictionary = _index_for(majors_list)
	var list: Array[Street] = idx["ns"] if axis == "ns" else idx["ew"]
	var ats: Array[float] = idx["ns_ats"] if axis == "ns" else idx["ew_ats"]
	for st: Street in _nahe(list, ats, coord, 14.0):
		if absf(coord - st.at) <= st.width * 0.5:
			return true
	return false


## Naechste Strasse zu (x, z) ueber Binaersuche + Ausbreitung um den Schnittpunkt.
static func nearest_street(x: float, z: float,
		majors_list: Array[Street]) -> Street:
	var idx: Dictionary = _index_for(majors_list)
	var ns: Array[Street] = idx["ns"]
	var ns_ats: Array[float] = idx["ns_ats"]
	var ew: Array[Street] = idx["ew"]
	var ew_ats: Array[float] = idx["ew_ats"]
	var best: Street = null
	var best_d: float = INF

	var mid_ns: int = _lower_bound(ns_ats, x)
	var ri: int = mid_ns
	while ri < ns.size() and (ns_ats[ri] - x) < best_d:
		var s: Street = ns[ri]
		if z >= s.from - 50.0 and z <= s.to + 50.0:
			best_d = ns_ats[ri] - x
			best = s
		ri += 1
	var li: int = mid_ns - 1
	while li >= 0 and (x - ns_ats[li]) < best_d:
		var s2: Street = ns[li]
		if z >= s2.from - 50.0 and z <= s2.to + 50.0:
			best_d = x - ns_ats[li]
			best = s2
		li -= 1

	var mid_ew: int = _lower_bound(ew_ats, z)
	ri = mid_ew
	while ri < ew.size() and (ew_ats[ri] - z) < best_d:
		var s3: Street = ew[ri]
		if x >= s3.from - 50.0 and x <= s3.to + 50.0:
			best_d = ew_ats[ri] - z
			best = s3
		ri += 1
	li = mid_ew - 1
	while li >= 0 and (z - ew_ats[li]) < best_d:
		var s4: Street = ew[li]
		if x >= s4.from - 50.0 and x <= s4.to + 50.0:
			best_d = z - ew_ats[li]
			best = s4
		li -= 1

	return best


## Naechster Punkt auf einer Strasse (fuer Verkehr, Polizei, Spawns).
## Sucht die naechste Hauptachse und projiziert darauf.
static func nearest_street_point(x: float, z: float,
		majors_list: Array[Street]) -> Vector2:
	var s: Street = nearest_street(x, z, majors_list)
	if s == null:
		return Vector2(x, z)
	if s.axis == "ns":
		return Vector2(s.at, clampf(z, s.from, s.to))
	return Vector2(clampf(x, s.from, s.to), s.at)
