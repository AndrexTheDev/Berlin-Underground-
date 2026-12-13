class_name WorldWaterwayHelper
extends RefCounted
## Spree-, Wasser- und Brueckengeometrie aus dem WorldBuilder-Strassennetz.


static func river_width() -> float:
	return BerlinGeo.SPREE_WIDTH


static func is_river(x: float, z: float) -> bool:
	return BerlinGeo.distance_to_spree(x, z) < BerlinGeo.SPREE_WIDTH * 0.5


static func river_center_z(x: float) -> float:
	# Den Spree-Verlauf bei diesem x suchen: das Segment, das x kreuzt, und
	# dort interpolieren. Vorher (`nearest_spree_point(x, 0)`) war das falsch:
	# die Spree liegt bei x = 0 nicht bei z = -230, sondern bei z = -667, und
	# `Atmosphere` hat die Flusszone deshalb nie getroffen (gemessen: 0 statt 1).
	return BerlinGeo.spree_z_at_x(x)


static func bridge_half_width(world: Variant) -> float:
	# Deckbreite = halbe Fahrbahn + halber Buergersteig + Kappe. Bewusst EINE
	# Breite fuer beide Strassenrichtungen: die Kreuzung ist symmetrisch, und
	# zwei verschiedene Breiten waeren zwei Gelegenheiten fuer eine Luecke.
	return world.STREET_WIDTH * 0.5 + world.SIDEWALK_WIDTH * 0.5 + world.BRIDGE_DECK_EXTRA


static func is_on_bridge(world: Variant, x: float, z: float) -> bool:
	if not WorldWaterwayHelper.is_river(x, z):
		return false
	return WorldWaterwayHelper._is_on_bridge_river(world, x, z)


static func _is_on_bridge_river(world: Variant, x: float, z: float) -> bool:
	var probe := Rect2(x - 0.01, z - 0.01, 0.02, 0.02)
	var list: Array[Rect2] = WorldWaterwayHelper.bridge_decks(world, Vector2(x - 1.0, z - 1.0), 2.0)
	for r: Rect2 in list:
		if r.intersects(probe):
			return true
	return false


static func bridge_decks(world: Variant, origin: Vector2, size: float) -> Array[Rect2]:
	# Bruecken entstehen dort, wo eine ECHTE Hauptachse den Fluss quert.
	# Vorher lagen sie auf dem 250-m-Chunkraster ("jede 250 m eine Bruecke"),
	# das mit dem Strassennetz nichts zu tun hatte: gemessen lag der Testpunkt
	# auf keinem Deck, und Fussgaenger fanden 0 von 40 Zielen auf einer Bruecke.
	var out: Array[Rect2] = []
	var hw: float = WorldWaterwayHelper.bridge_half_width(world)
	var area := Rect2(origin, Vector2(size, size))
	var span: float = size + 400.0
	for st: StreetGrid.Street in world.major_streets():
		# Der Fluss wird in 2-m-Schritten abgetastet: `is_river()` misst den
		# echten Abstand zur Spree (sie maandert), nicht mehr `|z - f(x)|`.
		var run_start: float = NAN
		if st.axis == "ns":
			if absf(st.at - (origin.x + size * 0.5)) > size * 0.5 + hw:
				continue
			var z: float = maxf(st.from, area.position.y - span)
			var z_end: float = minf(st.to, area.end.y + span)
			while z <= z_end:
				var wet: bool = WorldWaterwayHelper.is_river(st.at, z)
				if wet and is_nan(run_start):
					run_start = z
				elif not wet and not is_nan(run_start):
					out.append(Rect2(st.at - hw, run_start, hw * 2.0, z - run_start))
					run_start = NAN
				z += 2.0
			if not is_nan(run_start):
				out.append(Rect2(st.at - hw, run_start, hw * 2.0, z_end - run_start))
		else:
			if absf(st.at - (origin.y + size * 0.5)) > size * 0.5 + hw:
				continue
			var x: float = maxf(st.from, area.position.x - span)
			var x_end: float = minf(st.to, area.end.x + span)
			while x <= x_end:
				var wet2: bool = WorldWaterwayHelper.is_river(x, st.at)
				if wet2 and is_nan(run_start):
					run_start = x
				elif not wet2 and not is_nan(run_start):
					out.append(Rect2(run_start, st.at - hw, x - run_start, hw * 2.0))
					run_start = NAN
				x += 2.0
			if not is_nan(run_start):
				out.append(Rect2(run_start, st.at - hw, x_end - run_start, hw * 2.0))
	# Nur die Rechtecke zurueckgeben, die den Bereich wirklich treffen.
	var kept: Array[Rect2] = []
	for r: Rect2 in out:
		if r.intersects(area):
			kept.append(r)
	return kept


static func is_river_only(world: Variant, x: float, z: float) -> bool:
	return WorldWaterwayHelper.is_river(x, z) and not WorldWaterwayHelper.is_on_bridge(world, x, z)
