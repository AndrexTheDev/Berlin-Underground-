class_name WorldSidewalkTargetHelper
extends RefCounted
## Sichere Fussgaengerziele neben dem realen Strassennetz.


static func _nearest_street(world: Variant, x: float, z: float) -> StreetGrid.Street:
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
	var treffer: StreetGrid.Street = _nearest_street(world, pos.x, pos.z)
	if treffer == null:
		treffer = _nearest_street(world, 0.0, 0.0)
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
			var st2: StreetGrid.Street = _nearest_street(world, basis.x, k_z)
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
