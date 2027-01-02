class_name WorldBridgeDeckBuilder
extends RefCounted
## Erzeugt Deckrechtecke fuer Hauptstrassenquerungen ueber der Spree.


## Liegt ein Punkt innerhalb der echten Spreebreite?
static func is_river(x: float, z: float) -> bool:
	return BerlinGeo.distance_to_spree(x, z) < BerlinGeo.SPREE_WIDTH * 0.5


## Baut und beschneidet die Deckrechtecke fuer einen Weltbereich.
##
## `half_width` kommt aus `WorldWaterwayHelper.bridge_half_width()`, damit die
## Brueckengeometrie weiterhin dieselbe Breite wie Strasse und Gehweg nutzt.
static func build_decks(world: Variant, origin: Vector2, size: float,
		half_width: float) -> Array[Rect2]:
	# Bruecken entstehen dort, wo eine ECHTE Hauptachse den Fluss quert.
	# Vorher lagen sie auf dem 250-m-Chunkraster ("jede 250 m eine Bruecke"),
	# das mit dem Strassennetz nichts zu tun hatte: gemessen lag der Testpunkt
	# auf keinem Deck, und Fussgaenger fanden 0 von 40 Zielen auf einer Bruecke.
	var out: Array[Rect2] = []
	var hw: float = half_width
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
				var wet: bool = WorldBridgeDeckBuilder.is_river(st.at, z)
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
				var wet2: bool = WorldBridgeDeckBuilder.is_river(x, st.at)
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
