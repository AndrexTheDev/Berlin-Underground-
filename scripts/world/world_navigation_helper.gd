class_name WorldNavigationHelper
extends RefCounted
## Strassen- und Gehwegziele aus dem WorldBuilder-Netz.


## Naechster Strassenpunkt zu einer Position (Navigation, Fahrzeug-Spawns).
static func nearest_street_point(world: Variant, pos: Vector3,
		offset_along: float = 0.0) -> Vector3:
	# Die alte 10x10-Welt hatte Strassen genau auf den Chunkkanten; das ging
	# nur, weil `CHUNK_SIZE` (=150) und der Strassenabstand dasselbe waren.
	# Bei 1:1 ist das Hauptnetz 110 m weit und die Chunkkanten liegen bei
	# Vielfachen von 250 — ein Snap auf die Chunkkante landete gemessen 250 m
	# neben der Fahrbahn ("alex_first_look liegt 250 m abseits"). Jetzt wird
	# auf die echte naechste Achse gesnappt.
	var echte_achse: Vector2 = StreetGrid.nearest_street_point(pos.x, pos.z, world.streets())
	var snap_x: float = echte_achse.x
	var snap_z: float = echte_achse.y
	var dx: float = absf(pos.x - snap_x)
	var dz: float = absf(pos.z - snap_z)
	# Liegt die Position bereits auf der Strassenmitte, ist der naechste
	# Strassenpunkt sie selbst. Dann ein Stueck die Strasse entlang ruecken,
	# damit das Ergebnis nie die Eingabe ist (sonst hat ein Wanderziel die
	# Distanz 0 — genau der Fehler, an dem die NPC-KI stand).
	var lengthwise: float = offset_along if absf(offset_along) > 0.01 else world.STREET_OFFSET_DEFAULT
	if dx < dz:
		var z: float = pos.z + lengthwise
		return Vector3(snap_x, 0.0, clampf(z, -world.WORLD_HALF + world.CHUNK_SIZE, world.WORLD_HALF - world.CHUNK_SIZE))
	var x: float = pos.x + lengthwise
	return Vector3(clampf(x, -world.WORLD_HALF + world.CHUNK_SIZE, world.WORLD_HALF - world.CHUNK_SIZE), 0.0, snap_z)


## Ein deterministischer oder richtungsgebundener Punkt auf einer Strasse.
static func street_point_near(world: Variant, pos: Vector3,
		min_offset: float = 6.0, max_offset: float = 16.0,
		direction: Vector3 = Vector3.ZERO,
		rng: RandomNumberGenerator = null) -> Vector3:
	var step: float = clampf(min_offset, 1.0, world.CHUNK_SIZE * 0.5)
	if rng != null:
		step = rng.randf_range(min_offset, maxf(max_offset, min_offset))
	var sign_x: float = 1.0
	var sign_z: float = 1.0
	if direction.length_squared() > 0.001:
		sign_x = signf(direction.x) if absf(direction.x) > 0.01 else 1.0
		sign_z = signf(direction.z) if absf(direction.z) > 0.01 else 1.0
	elif rng != null:
		sign_x = 1.0 if rng.randf() < 0.5 else -1.0
		sign_z = 1.0 if rng.randf() < 0.5 else -1.0
	# Achse waehlen: die, auf der die Position schon auf der Strasse liegt,
	# sonst die naehere. Das muss die ECHTE naechste Achse sein — der Snap auf
	# `k*CHUNK_SIZE` setzte Wanderziele auf ein 250-m-Raster, das seit 1:1
	# keine Strasse mehr ist (gemessen: Ziele mitten im Block).
	var treffer: StreetGrid.Street = nearest_street(world, pos.x, pos.z)
	var achse: Vector2 = StreetGrid.nearest_street_point(pos.x, pos.z, world.streets())
	var snap_x: float = achse.x
	var snap_z: float = achse.y
	var dx: float = absf(pos.x - snap_x)
	var dz: float = absf(pos.z - snap_z)
	var p: Vector3
	if treffer == null or treffer.axis == "ns":
		# Nord-Sued-Strasse: die Strasse entlang laufen heisst z verschieben.
		p = Vector3(snap_x, 0.0, pos.z + step * sign_z)
	else:
		p = Vector3(pos.x + step * sign_x, 0.0, snap_z)
	# Bruecken sind seit 2.2 begehbar (Deck auf Strassenhoehe, echte Kollision)
	# — der frueherer Umweg am Ufer entfaellt. Im FLUSS (ohne Deck) laeuft
	# niemand: dort steht man zwar auf Wasser (-1,2 m), aber ein Ziel im Wasser
	# ist kein sinnvolles Fussgaengerziel.
	if world.is_river_only(p.x, p.z):
		var back: Vector3 = Vector3(pos.x, 0.0, pos.z)
		if world.is_river_only(back.x, back.z):
			var side: float = 1.0 if pos.z >= world.river_center_z(pos.x) else -1.0
			var z_out: float = world.river_center_z(pos.x) + side * (BerlinGeo.SPREE_WIDTH * 0.5 + 6.0)
			p = Vector3(pos.x, 0.0, z_out)
		else:
			p = back
	# Nicht aus dem Kartenrand laufen. WORLD_HALF - CHUNK_SIZE = 600 m, also
	# mindestens eine Chunkbreite Abstand zur Weltkante (dort ist der Boden
	# geladen, sobald der Spieler in der Naehe ist).
	var limit: float = world.WORLD_HALF - world.CHUNK_SIZE
	p.x = clampf(p.x, -limit, limit)
	p.z = clampf(p.z, -limit, limit)
	return Vector3(p.x, world.ground_height(p.x, p.z), p.z)


## Naechste Strasse als Objekt (fuer Breite und Achse).
static func nearest_street(world: Variant, x: float, z: float) -> StreetGrid.Street:
	return StreetGrid.nearest_street(x, z, world.streets())


## Ein sicherer Gehwegpunkt neben einer Position.
static func sidewalk_point_near(world: Variant, pos: Vector3,
		seite: int = 0, rng: RandomNumberGenerator = null) -> Vector3:
	# Die Gehwegkante liegt IMMER halbe Fahrbahnbreite + halber Gehweg neben
	# der Achse — und die Breite haengt an der Strasse (Hauptachsen 14-18 m,
	# Nebenstrassen 11 m). Ein fester Offset von 9 m setzte den Gehweg an
	# Nebenstrassen mitten in den Block.
	# Die Achse kommt aus dem ECHTEN Netz; das alte 250-m-Chunkraster ist seit
	# 1:1 keine Strasse mehr (gemessen: 91 von 200 Punkten lagen im Block).
	# Bezugspunkt ist die Projektion auf DIESELBE Strasse, deren Breite den
	# Offset bestimmt. Vorher kam der Bezug aus `nearest_street_point()`, das
	# eine ANDERE Strasse liefern kann (die naechste mit gueltiger Ausdehnung)
	# — dann sass der Gehweg 9,5 m neben der falschen Achse und landete im
	# Block (gemessen 2 von 200).
	var treffer: StreetGrid.Street = nearest_street(world, pos.x, pos.z)
	if treffer == null:
		treffer = nearest_street(world, 0.0, 0.0)
	var offset: float = treffer.width * 0.5 + world.SIDEWALK_WIDTH * 0.5
	var achse_ns: bool = treffer.axis == "ns"
	var basis: Vector3
	if achse_ns:
		basis = Vector3(treffer.at, 0.0, clampf(pos.z, treffer.from, treffer.to))
	else:
		basis = Vector3(clampf(pos.x, treffer.from, treffer.to), 0.0, treffer.at)
	if seite == 0:
		seite = 1 if (rng == null or rng.randf() < 0.5) else -1
	var p: Vector3
	# Der Versatz geht SENKRECHT zur Achse: bei einer Nord-Sued-Strasse
	# (x = const) liegt der Gehweg links/rechts in x. Die alte Bedingung
	# ("Achse des groesseren Abstands") schob ihn in z und damit in den Block.
	if achse_ns:
		p = Vector3(basis.x + offset * float(seite), 0.0, basis.z)
	else:
		p = Vector3(basis.x, 0.0, basis.z + offset * float(seite))
	var limit: float = world.WORLD_HALF - world.CHUNK_SIZE
	p.x = clampf(p.x, -limit, limit)
	p.z = clampf(p.z, -limit, limit)
	# Sicherheitsnetz: an Kreuzungen ist eine Gehwegseite oft von der
	# Querstrasse belegt (`is_sidewalk()` gibt dort false, weil die Fahrbahn
	# Vorrang hat) oder der Punkt liegt im Fluss. Dann die Gegenseite, dann die
	# Strassenmitte — aber nie ein Punkt ohne Gehweg/Strasse.
	if not world.is_sidewalk(p.x, p.z) or world.is_river_only(p.x, p.z):
		var kandidaten: Array[Vector3] = []
		if achse_ns:
			kandidaten.append(Vector3(basis.x - offset * float(seite), 0.0, basis.z))
		else:
			kandidaten.append(Vector3(basis.x, 0.0, basis.z - offset * float(seite)))
		kandidaten.append(basis)
		for k: Vector3 in kandidaten:
			if (world.is_sidewalk(k.x, k.z) or world.is_street(k.x, k.z)) \
					and not world.is_river_only(k.x, k.z) \
					and not world.is_outside_city(k.x, k.z):
				k.y = world.ground_height(k.x, k.z)
				return k
		# Am Ufer steht der naechste Gehweg manchmal komplett im Wasser (die
		# Spree maandert, und die Achse kann den Fluss queren). Dann vom
		# Flussmittelpunkt weg nach aussen tasten, bis Land kommt — gemessen
		# 19 von 300 Punkten, alle am Ufer.
		var fluss_z: float = world.river_center_z(basis.x)
		var seite_ufer: float = 1.0 if basis.z >= fluss_z else -1.0
		for schritt in range(1, 13):
			var k_z: float = fluss_z + seite_ufer \
				* (BerlinGeo.SPREE_WIDTH * 0.5 + 8.0 + float(schritt) * 10.0)
			var st2: StreetGrid.Street = nearest_street(world, basis.x, k_z)
			if st2 == null:
				continue
			var t2: Vector3
			if st2.axis == "ns":
				t2 = Vector3(st2.at + (st2.width * 0.5 + world.SIDEWALK_WIDTH * 0.5)
					* float(seite), 0.0, k_z)
			else:
				t2 = Vector3(basis.x, 0.0, st2.at + (st2.width * 0.5
					+ world.SIDEWALK_WIDTH * 0.5) * float(seite))
			if not world.is_river_only(t2.x, t2.z) and not world.is_outside_city(t2.x, t2.z):
				if world.is_sidewalk(t2.x, t2.z) or world.is_street(t2.x, t2.z):
					t2.y = world.ground_height(t2.x, t2.z)
					return t2
	p.y = world.ground_height(p.x, p.z)
	return p
