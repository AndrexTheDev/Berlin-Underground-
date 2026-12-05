extends GutTest
## Welt-Integritaet: sitzen die platzierten Objekte dort, wo sie hingehoeren?
##
## Diese Runde hat einen Fehler aufgedeckt, den kein Strukturtest finden konnte:
## **0 von 450 Graffiti-Strichen lagen in einem Gebaeude**, der weiteste 383 m
## von der naechsten Wand entfernt. Die Platzierung schob einen Gehwegpunkt in
## Richtung *Strasse* — also von der Wand weg. Sichtbar waere das nur mit
## Grafik gewesen; messbar ist es mit dem Parzellendatensatz.
##
## Die Tests hier pruefen Geometrie gegen Geometrie, nicht Code gegen Code.

const CHUNKS: Array[Vector2i] = [
	Vector2i(4, 4), Vector2i(5, 5), Vector2i(6, 5), Vector2i(5, 6), Vector2i(3, 7),
]


func _furniture(coord: Vector2i) -> StreetFurniture:
	var f := StreetFurniture.new()
	add_child_autofree(f)
	f.build(coord, WorldBuilder.chunk_to_world(coord.x, coord.y), WorldBuilder)
	return f


## Kuerzester Abstand eines Punkts zur Grundflaeche des naechsten Gebaeudes.
## Negativ = im Gebaeude, positiv = davor.
func _wandabstand(x: float, z: float, parcels: Array) -> float:
	var best: float = INF
	for p: Dictionary in parcels:
		var c: Vector3 = p["center"]
		var s: Vector2 = p["size"]
		var dx: float = absf(x - c.x) - s.x * 0.5
		var dz: float = absf(z - c.z) - s.y * 0.5
		# Innerhalb beider Achsen -> im Gebaeude (negativ).
		var d: float = maxf(dx, dz)
		best = minf(best, d)
	return best


func test_graffiti_sitzen_an_einer_fassade() -> void:
	var gesamt: int = 0
	var an_der_wand: int = 0
	var weit_weg: Array[String] = []
	for coord: Vector2i in CHUNKS:
		var parcels: Array = WorldBuilder.get_parcels(coord.x, coord.y)
		for p: Vector3 in _furniture(coord).graffiti_positions:
			gesamt += 1
			var d: float = _wandabstand(p.x, p.z, parcels)
			# 3 cm vor der Wand, plus Quader-Tiefe: alles unter 0,5 m ist "an der
			# Wand". Negativ ist erlaubt (Strich ragt in die Fassade, max. 20 cm).
			if d < 0.5 and d > -0.3:
				an_der_wand += 1
			else:
				weit_weg.append("%s: %.2f m" % [p, d])
	assert_gt(gesamt, 50, "es gibt Graffiti (%d)" % gesamt)
	assert_eq(weit_weg.size(), 0,
		"%d von %d Strichen haengen nicht an einer Wand: %s"
		% [weit_weg.size(), gesamt, weit_weg.slice(0, 5)])


func test_graffiti_bleiben_in_den_unteren_2_5_metern() -> void:
	# Ein Tag in 8 m Hoehe waere kein Graffiti mehr, sondern ein Banner.
	for coord: Vector2i in CHUNKS:
		for p: Vector3 in _furniture(coord).graffiti_positions:
			assert_between(p.y, 0.4, 2.6, "Graffiti auf %.2f m" % p.y)


func test_graffiti_stehen_auf_dem_gehweg() -> void:
	# Von der Fahrbahn aus sieht man sie nicht — ein Tag gehoert an die Wand
	# hinter dem Gehweg, nicht mitten in die Strasse.
	var auf_fahrbahn: int = 0
	var gesamt: int = 0
	for coord: Vector2i in CHUNKS:
		for p: Vector3 in _furniture(coord).graffiti_positions:
			gesamt += 1
			if WorldBuilder.is_street(p.x, p.z):
				auf_fahrbahn += 1
	assert_eq(auf_fahrbahn, 0,
		"%d von %d Graffiti stehen auf der Fahrbahn" % [auf_fahrbahn, gesamt])


func test_fassadensuche_findet_die_wand() -> void:
	# Der neue Baustein selbst: Punkt auf der Grundflaechenkante + Aussennormale.
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xFA5ADE
	var gefunden: int = 0
	var falsche_normale: int = 0
	for i in 300:
		var start := Vector3(rng.randf_range(-600, 600), 0, rng.randf_range(-600, 600))
		# Nur Punkte AUSSERHALB der Bebauung: aus einem Gebaeude heraus ist
		# „1 m in Normalenrichtung" noch im Gebaeude, und die Aussage des Tests
		# waere falsch. Genau dieser Fall (Punkt im Haus) ist im Spiel keiner:
		# Graffiti werden nur von Gehwegen aus gesetzt.
		var hier: Vector2i = WorldBuilder.world_to_chunk(start)
		var local: Array = WorldBuilder.get_parcels(hier.x, hier.y)
		if _wandabstand(start.x, start.z, local) < 1.5:
			continue
		var w: Dictionary = WorldBuilder.facade_point_near(start.x, start.z, 12.0)
		if not bool(w.get("found", false)):
			continue
		gefunden += 1
		var punkt: Vector3 = w["point"]
		var normale: Vector3 = w["normal"]
		# Die Normale muss vom Gebaeude WEG zeigen: 1 m in Normalenrichtung
		# liegt ausserhalb, 1 m entgegen liegt im Gebaeude.
		var coord: Vector2i = WorldBuilder.world_to_chunk(punkt)
		var parcels: Array = WorldBuilder.get_parcels(coord.x, coord.y)
		var aussen: float = _wandabstand(punkt.x + normale.x, punkt.z + normale.z, parcels)
		var innen: float = _wandabstand(punkt.x - normale.x, punkt.z - normale.z, parcels)
		if not (aussen >= 0.5 and innen < 0.5):
			falsche_normale += 1
	# Bei 1:1 sind die Bloecke 110 m gross und die Haeuser fuellen nur den
	# inneren Teil (die Gehwege sind jetzt freigehalten), also liegt ein
	# groesserer Anteil der Zufallspunkte im Blockinneren oder auf der
	# Fahrbahn. Gemessen: 51 von 300 Punkten haben eine Wand in 12 m.
	assert_gt(gefunden, 40, "die Suche findet Waende (%d von 300 Punkten)" % gefunden)
	assert_eq(falsche_normale, 0,
		"%d Normalen zeigen ins Gebaeude statt nach aussen" % falsche_normale)


func test_fassadensuche_ohne_gebaeude() -> void:
	# Im Fluss gibt es keine Parzellen — die Suche darf nichts erfinden.
	var z: float = WorldBuilder.river_center_z(0.0)
	var w: Dictionary = WorldBuilder.facade_point_near(0.0, z, 3.0)
	assert_false(bool(w.get("found", false)), "im Fluss keine Wand (oder zu weit weg)")


func test_moebel_stehen_auf_dem_gehweg() -> void:
	# Muell, Poller und Buegel werden auf Gehwegpunkten gesetzt. Geprueft wird
	# das Ergebnis in Weltkoordinaten — die Instanzen selbst liegen LOKAL im
	# Chunk-Knoten, ein Vergleich ohne `origin` misst die falsche Stelle
	# (gemessen: dann "liegen" 515 von 617 Moebeln nirgends).
	var gesamt: int = 0
	var falsch: int = 0
	for coord: Vector2i in CHUNKS:
		for p: Vector3 in _furniture(coord).sidewalk_prop_positions:
			gesamt += 1
			if not WorldBuilder.is_sidewalk(p.x, p.z):
				falsch += 1
	# 5 Chunks enthalten gemessen 120 Moebel (die 25-Chunk-Messung: 617).
	assert_gt(gesamt, 80, "es gibt Gehweg-Moebel (%d)" % gesamt)
	assert_eq(falsch, 0, "%d von %d Moebeln stehen nicht auf dem Gehweg" % [falsch, gesamt])


func test_moebel_stehen_in_keiner_wand() -> void:
	# Ein Muell mitten im Gebaeude waere unsichtbar und unerreichbar.
	var in_wand: int = 0
	var gesamt: int = 0
	for coord: Vector2i in CHUNKS:
		var parcels: Array = WorldBuilder.get_parcels(coord.x, coord.y)
		for p: Vector3 in _furniture(coord).sidewalk_prop_positions:
			gesamt += 1
			for par: Dictionary in parcels:
				var c: Vector3 = par["center"]
				var sz: Vector2 = par["size"]
				if absf(p.x - c.x) < sz.x * 0.5 and absf(p.z - c.z) < sz.y * 0.5:
					in_wand += 1
					break
	assert_eq(in_wand, 0, "%d von %d Moebeln stehen in einer Wand" % [in_wand, gesamt])


func test_moebel_stehen_auf_gehweghoehe() -> void:
	for coord: Vector2i in CHUNKS:
		for p: Vector3 in _furniture(coord).sidewalk_prop_positions:
			assert_almost_eq(p.y, WorldBuilder.SIDEWALK_Y, 0.001,
				"Moebel auf Gehweghoehe (%.3f)" % p.y)
