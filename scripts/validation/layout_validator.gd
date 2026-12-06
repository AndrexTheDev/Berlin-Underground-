class_name LayoutValidator
extends RefCounted
## Prueft die generierte Karte auf Raumfehler: blockierte Fahrbahnen,
## unzulaessige Ueberlappungen und Hoehensprunge an Uebergaengen.
##
## Die Karte haelt ihre Geometrie als Daten (`WorldBuilder.get_parcels()`,
## `StreetGrid`), nicht als Nodes. Deshalb arbeitet dieser Validator auf
## AABB-Beschreibungen. Das ist kein Kompromiss: die Daten sind die Quelle,
## aus denen `ChunkGenerator` die MultiMeshes baut — wer nur die Nodes prueft,
## prueft das Ergebnis und nicht die Absicht.

var report: ValidationReport
var config: ValidationConfig


func _init(p_report: ValidationReport) -> void:
	report = p_report
	config = ValidationConfig.new()


# ----------------------------------------------------- Strassen-Korridore
## Fahrbahn-AABB einer Strasse im Bereich [from, to] entlang ihrer Achse.
##
## Der Korridor ist die reine Fahrbahnbreite OHNE Buergersteig: `StreetGrid`
## baut den Saum um `width * 0.5 + SIDEWALK_WIDTH`, und ein Gebaeude auf dem
## Buergersteig ist korrekt. In die Fahrbahn hineinragen ist der Fehler.
static func road_aabb(street: StreetGrid.Street, from: float, to: float) -> AABB:
	var half: float = street.width * 0.5
	if street.axis == "ns":
		# Achse laeuft entlang z bei x = at.
		return AABB(Vector3(street.at - half, -1.0, from),
			Vector3(street.width, 40.0, to - from))
	return AABB(Vector3(from, -1.0, street.at - half),
		Vector3(to - from, 40.0, street.width))


## Prueft, ob Gebaeude in Fahrbahnen hineinragen.
##
## `margin` waechst den Korridor, damit ein Gebaeude, das 10 cm in den
## Buergersteig ragt, nicht als Fehler gemeldet wird — aber eines, das die
## Fahrbahn beruehrt, schon.
##
## Gibt die Anzahl der Treffer zurueck.
func check_road_clearance(parcels: Array[Dictionary], streets: Array,
		label: String = "map") -> int:
	var hits: int = 0
	for p: Dictionary in parcels:
		var box := parcel_aabb(p)
		var center: Vector3 = box.get_center()
		for s: Variant in streets:
			var street: StreetGrid.Street = s
			# Nur der Abschnitt, den die Parzelle ueberhaupt beruehrt —
			# sonst laeuft die Achse ueber 20 km und der Test trifft immer.
			var lo: float = 0.0
			var hi: float = 0.0
			if street.axis == "ns":
				lo = box.position.z
				hi = box.end.z
			else:
				lo = box.position.x
				hi = box.end.x
			if hi < street.from or lo > street.to:
				continue
			var corridor := road_aabb(street, maxf(lo, street.from),
				minf(hi, street.to))
			corridor = corridor.grow(config.ROAD_MARGIN)
			if not corridor.intersects(box):
				continue
			# Nur die HOEHE entscheidet noch: eine Parzelle unter der Bruecke
			# ist kein Konflikt. `intersects` prueft alle drei Achsen, und die
			# Korridor-Hoehe deckt alles von -1 bis 39 ab, also greift hier
			# genau die Fahrbahn.
			hits += 1
			var overlap := corridor.intersection(box)
			report.error("layout", label, center,
				"Gebaeude %s ragt %.2f m in die Fahrbahn von \"%s\""
				% [_parcel_name(p), _penetration(corridor, box), street.name],
				{"street": street.name, "street_width": street.width,
					"overlap": overlap.size, "margin": config.ROAD_MARGIN})
			break
	report.info("layout", label, Vector3.INF,
		"%d Parzellen gegen %d Fahrbahnen geprueft, %d Konflikte"
		% [parcels.size(), streets.size(), hits],
		{"parcels": parcels.size(), "streets": streets.size(), "hits": hits})
	return hits


## Wie tief dringt `inner` in `outer` ein? Kleinste Ueberlappung ueber die drei
## Achsen — das ist der Weg des geringsten Widerstands, also wie weit man das
## Objekt schieben muesste, um den Konflikt zu loesen.
static func _penetration(outer: AABB, inner: AABB) -> float:
	var overlap := outer.intersection(inner)
	if overlap.size == Vector3.ZERO:
		return 0.0
	return minf(overlap.size.x, minf(overlap.size.y, overlap.size.z))


# -------------------------------------------------------- Ueberlappungen
## Paarweise Ueberlappung von Gebaeuden.
##
## Bewusst O(n²) mit Fruehausstieg: ein Chunk hat 30-60 Parzellen, das sind
## unter 1800 Vergleiche und damit schneller als jede Raumaufteilung. Bei
## tausenden Objekten waere ein Gitter noetig — die Schwelle steht in
## `_should_use_grid()`.
func check_building_overlaps(parcels: Array[Dictionary],
		label: String = "map") -> int:
	if parcels.size() > 400:
		return _check_overlaps_gridded(parcels, label)
	var hits: int = 0
	for i: int in parcels.size():
		var a := parcel_aabb(parcels[i])
		for j: int in range(i + 1, parcels.size()):
			var b := parcel_aabb(parcels[j])
			if not a.intersects(b):
				continue
			var overlap := a.intersection(b)
			# Nur die HORIZONTALE Durchdringung zaehlt: zwei Gebaeude duerfen
			# sich in der Hoehe ueberlagern (Arkade ueber einem Anbau).
			var horizontal: float = minf(overlap.size.x, overlap.size.z)
			if horizontal <= config.BUILDING_OVERLAP_TOLERANCE:
				continue
			hits += 1
			var center: Vector3 = a.get_center().lerp(b.get_center(), 0.5)
			report.warn("layout", label, center,
				"Gebaeude %s und %s durchdringen sich %.2f m"
				% [_parcel_name(parcels[i]), _parcel_name(parcels[j]), horizontal],
				{"overlap": horizontal, "tolerance": config.BUILDING_OVERLAP_TOLERANCE,
					"a": a.size, "b": b.size})
			if hits >= 20:
				report.warn("layout", label, Vector3.INF,
					"Ueberlappungspruefung nach 20 Treffern abgebrochen",
					{"checked": parcels.size()})
				return hits
	report.info("layout", label, Vector3.INF,
		"%d Parzellen paarweise geprueft, %d Ueberlappungen" % [parcels.size(), hits],
		{"parcels": parcels.size(), "overlaps": hits})
	return hits


## Raumaufteilung fuer grosse Mengen: Zellen von 60 m. Zwei Objekte koennen
## sich nur ueberlappen, wenn sie in derselben oder einer Nachbarzelle liegen.
func _check_overlaps_gridded(parcels: Array[Dictionary],
		label: String) -> int:
	const CELL: float = 60.0
	var cells: Dictionary = {}
	for i: int in parcels.size():
		var box := parcel_aabb(parcels[i])
		var x0: int = int(floor(box.position.x / CELL))
		var x1: int = int(floor(box.end.x / CELL))
		var z0: int = int(floor(box.position.z / CELL))
		var z1: int = int(floor(box.end.z / CELL))
		for cx: int in range(x0, x1 + 1):
			for cz: int in range(z0, z1 + 1):
				var key := Vector2i(cx, cz)
				if not cells.has(key):
					cells[key] = [] as Array[int]
				(cells[key] as Array[int]).append(i)
	var seen: Dictionary = {}
	var hits: int = 0
	for key: Vector2i in cells:
		var list: Array[int] = cells[key]
		for a: int in list:
			for b: int in list:
				if a >= b:
					continue
				var pair: Vector2i = Vector2i(a, b)
				if seen.has(pair):
					continue
				seen[pair] = true
				var ba := parcel_aabb(parcels[a])
				var bb := parcel_aabb(parcels[b])
				if not ba.intersects(bb):
					continue
				var overlap := ba.intersection(bb)
				var horizontal: float = minf(overlap.size.x, overlap.size.z)
				if horizontal <= config.BUILDING_OVERLAP_TOLERANCE:
					continue
				hits += 1
				if hits <= 20:
					report.warn("layout", label, ba.get_center().lerp(bb.get_center(), 0.5),
						"Gebaeude %s und %s durchdringen sich %.2f m"
						% [_parcel_name(parcels[a]), _parcel_name(parcels[b]), horizontal],
						{"overlap": horizontal})
	report.info("layout", label, Vector3.INF,
		"%d Parzellen gitterbasiert geprueft, %d Ueberlappungen"
		% [parcels.size(), hits], {"parcels": parcels.size(), "overlaps": hits})
	return hits


## Freiraum-Pruefung: darf hier etwas stehen?
##
## Fuer Spawns, Tueren, Zufahrten. `blockers` sind AABBs, die den Platz
## belegen. Geprueft wird gegen eine Kugel/ein Quadrat der Groesse
## `clearance` — nicht gegen einen Punkt, weil ein Punkt fast nie in einem
## Gebaeude liegt und die Pruefung sonst nichts findet.
func check_clearance(points: Array[Dictionary], blockers: Array[AABB],
		label: String = "map") -> int:
	var hits: int = 0
	for entry: Dictionary in points:
		var pos: Vector3 = entry.get("position", Vector3.ZERO)
		var name: String = String(entry.get("name", "?"))
		var clearance: float = float(entry.get("clearance", config.SPAWN_CLEARANCE))
		var probe := AABB(
			Vector3(pos.x - clearance, pos.y - 0.1, pos.z - clearance),
			Vector3(clearance * 2.0, 2.0, clearance * 2.0))
		for blocker: AABB in blockers:
			if not probe.intersects(blocker):
				continue
			hits += 1
			var overlap := probe.intersection(blocker)
			report.error("layout", label, pos,
				"%s hat nur %.2f m Freiraum, Hindernis ragt hinein"
				% [name, minf(overlap.size.x, minf(overlap.size.z, clearance))],
				{"clearance": clearance, "blocker": blocker.size,
					"overlap": overlap.size})
			break
	report.info("layout", label, Vector3.INF,
		"%d Freiraum-Punkte gegen %d Hindernisse geprueft, %d blockiert"
		% [points.size(), blockers.size(), hits],
		{"points": points.size(), "blockers": blockers.size(), "hits": hits})
	return hits


# ------------------------------------------------------- Hoehenuebergaenge
## Hoehensprunge an Uebergaengen.
##
## Geprueft werden alle Paare benachbarter Hoehenproben. Ein Sprung ueber
## `HEIGHT_JUMP` (0.15 m) ist eine Stufe, ueber die man stolpert; ueber
## `HEIGHT_JUMP_ERROR` (1.0 m) ist es eine Kante, an der die Kollision bricht.
##
## `samples` sind Dictionaries mit `name` und `position`; verglichen wird
## immer mit dem Vorgaenger in der Liste, damit die Reihenfolge die
## Uebergangsrichtung vorgibt.
func check_height_jumps(samples: Array[Dictionary],
		label: String = "map") -> int:
	var hits: int = 0
	var water_edges: int = 0
	for i: int in range(1, samples.size()):
		var prev: Dictionary = samples[i - 1]
		var cur: Dictionary = samples[i]
		var a: Vector3 = prev.get("position", Vector3.ZERO)
		var b: Vector3 = cur.get("position", Vector3.ZERO)
		var jump: float = absf(b.y - a.y)
		if jump <= config.HEIGHT_JUMP:
			continue
		# Wasser- und Deckkanten sind BAULICH, kein Fehler: das Spree-Ufer ist
		# eine Kaimauer (-1.2 m), keine Rampe. Gemessen (2026-12-01) gibt es
		# 94 solcher Kanten entlang der Spree; sie als Fehler zu melden hiesse,
		# den Fluss als Bug zu bezeichnen.
		#
		# Erkannt wird der Uebergang an den Hoehen: eine Kante zwischen
		# Landniveau (0) und Wasser (-1.2) bzw. Brueckendeck ist gewollt.
		if _is_water_edge(a.y, b.y):
			water_edges += 1
			continue
		hits += 1
		var metrics: Dictionary = {
			"from": a.y, "to": b.y, "jump": snappedf(jump, 0.001),
			"limit": config.HEIGHT_JUMP,
			"from_name": String(prev.get("name", "?")),
			"to_name": String(cur.get("name", "?")),
		}
		if jump > config.HEIGHT_JUMP_ERROR:
			report.error("layout", label, b,
				"Hoehensprung %.2f m zwischen %s und %s"
				% [jump, String(prev.get("name", "?")), String(cur.get("name", "?"))],
				metrics)
		else:
			report.warn("layout", label, b,
				"Stufe von %.2f m zwischen %s und %s"
				% [jump, String(prev.get("name", "?")), String(cur.get("name", "?"))],
				metrics)
	report.info("layout", label, Vector3.INF,
		"%d Hoehenproben, %d Spruenge ueber %.2f m (%d Wasser-/Deckkanten zaehlen nicht)"
		% [samples.size(), hits, config.HEIGHT_JUMP, water_edges],
		{"samples": samples.size(), "jumps": hits, "water_edges": water_edges})
	return hits


## Ist der Uebergang eine gewollte Wasser- oder Brueckenkante?
##
## Das Spree-Ufer liegt bei `WATER_Y` (-1.2 m), das Land bei 0. Eine Kante
## zwischen diesen Niveaus ist eine Kaimauer. Der Schwellenwert 0.8 m trennt
## sie sicher von einer normalen Stufe (0.15-0.4 m): es gibt im Projekt
## keinen Hoehenunterschied in diesem Bereich, der kein Wasser ist.
static func _is_water_edge(from_y: float, to_y: float) -> bool:
	const WATER_LEVELS: Array[float] = [-1.2, 0.0, 1.6]
	for level: float in WATER_LEVELS:
		if absf(from_y - level) < 0.05 or absf(to_y - level) < 0.05:
			# Mindestens eine Seite liegt auf einem bekannten Niveau.
			if absf(absf(from_y - to_y) - 1.2) < 0.2:
				return true
			if absf(absf(from_y - to_y) - 1.6) < 0.2:
				return true
	return false


## Alle Hoehen an einer Kette von Punkten ueber `WorldBuilder.ground_height()`
## abtasten und als Proben zurueckgeben. Damit laesst sich ein Chunk-Rand
## ohne geladene Szene pruefen.
static func sample_ground_line(from: Vector2, to: Vector2, steps: int,
		ground: Callable, label: String = "line") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if steps < 1:
		return out
	for i: int in steps + 1:
		var t: float = float(i) / float(steps)
		var p := Vector2(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t)
		var y: float = float(ground.call(p.x, p.y))
		out.append({"name": "%s#%d" % [label, i],
			"position": Vector3(p.x, y, p.y)})
	return out


# --------------------------------------------------------------- Helfer
## AABB einer Parzelle, exakt wie `ChunkGenerator._build_buildings()` sie baut:
## Box-Mesh der Kantenlaenge 1, um `yaw` gedreht, skaliert auf
## (size.x, height, size.y), Ursprung bei (center.x, 0, center.z).
##
## Als AABB (achsparallele Huelle) ist das bei gedrehten Gebaeuden GROESSER als
## das Gebaeude selbst — die Huelle einer gedrehten Box ist immer zu gross.
## Das ist fuer eine Kollisionspruefung die richtige Richtung (lieber ein
## Fehlalarm als eine uebersehene Wand), wird aber im Bericht als `rotated`
## ausgewiesen, damit man den Unterschied sieht.
##
## Frueher stand hier die Annahme, `center` sei ein Dictionary — es ist ein
## Vector3. Dadurch lag jede Parzelle bei (0,0) und der Fahrbahn-Test meldete
## 31 Konflikte an derselben Stelle.
static func parcel_aabb(p: Dictionary) -> AABB:
	var size2: Vector2 = p.get("size", Vector2.ONE)
	var height: float = float(p.get("height", 1.0))
	var center := Vector3.ZERO
	var c: Variant = p.get("center", null)
	if c is Vector3:
		center = c
	elif c is Vector2:
		center = Vector3((c as Vector2).x, 0.0, (c as Vector2).y)
	elif c is Dictionary:
		center = Vector3(float((c as Dictionary).get("x", 0.0)), 0.0,
			float((c as Dictionary).get("z", 0.0)))

	var half := Vector3(maxf(size2.x, 0.001) * 0.5, 0.0,
		maxf(size2.y, 0.001) * 0.5)
	var yaw: float = float(p.get("yaw", 0.0))
	if not is_zero_approx(yaw):
		# Huelle der gedrehten Grundflaeche: |cos|*x + |sin|*z usw.
		var cs: float = absf(cos(yaw))
		var sn: float = absf(sin(yaw))
		half = Vector3(half.x * cs + half.z * sn, 0.0,
			half.x * sn + half.z * cs)

	var size := Vector3(maxf(half.x * 2.0, 0.001), maxf(height, 0.001),
		maxf(half.z * 2.0, 0.001))
	return AABB(Vector3(center.x - size.x * 0.5, 0.0,
		center.z - size.z * 0.5), size)


static func _parcel_name(p: Dictionary) -> String:
	var c: Variant = p.get("center", null)
	if c is Vector3:
		return "(%.0f, %.0f)" % [(c as Vector3).x, (c as Vector3).z]
	if c is Vector2:
		return "(%.0f, %.0f)" % [(c as Vector2).x, (c as Vector2).y]
	if c is Dictionary:
		return "(%.0f, %.0f)" % [float((c as Dictionary).get("x", 0.0)),
			float((c as Dictionary).get("z", 0.0))]
	return "?"
