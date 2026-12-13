class_name WorldBuildingPlacementHelper
extends RefCounted
## Bebauungs- und Baulandpruefungen aus dem WorldBuilder.


static func footprint_is_free(world: Variant, x: float, z: float, width: float, depth: float) -> bool:
	# Je Achse die EIGENE Kante. Mit `max(width, depth)` fuer beide Achsen
	# wurde ein 29 x 71 m langes Haus als 71 x 71 geprueft und verworfen —
	# ganze Blocks blieben leer (gemessen: Chunk (11,10) mit 0 Haeusern,
	# obwohl 45 von 81 Rasterpunkten bebaubar waren).
	var hx: float = width * 0.5
	var hz: float = depth * 0.5
	# Hauptfahrbahnen werden NICHT abgetastet, sondern exakt geschnitten.
	#
	# Fund (2026-12-01): die frueheren acht Randpunkte reichten nicht. Die
	# Gebaeude sind 41-71 m tief, die Hauptachsen liegen bei krummen
	# Koordinaten (Mollstr. z = -30, Linienstr. z = -600) und das Lot-Raster
	# auf Vielfachen von 110. Eine 66 m tiefe Fassade kann eine Fahrbahn
	# VOLLSTAENDIG ueberspannen, ohne einen Randpunkt zu treffen — gemessen
	# 11 Gebaeude quer ueber einer Hauptstrasse, eines davon ueber die ganze
	# Mollstr. hinweg (z = -75.6 bis -9.7).
	#
	# Ein feineres 4-m-Raster fand sie, kostete aber 6.3 ms pro Haus und trieb
	# den Bake-Sync-Test in den Timeout. Strassen sind achsenparallel und die
	# Grundrisse stehen mit yaw = 0, also ist der Schnitt zweier Rechtecke eine
	# exakte Rechnung: keine Probe kann eine Fahrbahn mehr verfehlen, und es
	# kostet einen Vergleich je Strasse.
	if WorldBuildingPlacementHelper._crosses_major_street(world, x, z, hx, hz):
		return false
	# Wasser, Wald und Park werden weiter punktuell geprueft: ihre Grenzen
	# sind unregelmaessig (Spree-Kurve, Waldpolygone) und eine Rechteck-
	# Naeherung wuerde dort zu viel Bauland verwerfen.
	var probes: Array[Vector2] = [
		Vector2(x - hx, z - hz), Vector2(x + hx, z - hz),
		Vector2(x - hx, z + hz), Vector2(x + hx, z + hz),
		Vector2(x - hx, z), Vector2(x + hx, z),
		Vector2(x, z - hz), Vector2(x, z + hz),
	]
	for p: Vector2 in probes:
		if not BerlinGeo.inside_city(p.x, p.y):
			return false
		if world.is_river(p.x, p.y) or BerlinGeo.is_water(p.x, p.y):
			return false
		if BerlinGeo.is_forest(p.x, p.y) or world.is_park_at(p.x, p.y):
			return false
	return true


static func _crosses_major_street(world: Variant, x: float, z: float, hx: float, hz: float) -> bool:
	return StreetGrid.crosses_rect(x, z, hx, hz, world.streets())


static func can_build_at(world: Variant, x: float, z: float) -> bool:
	if not BerlinGeo.inside_city(x, z):
		return false
	var blocked: bool = (
		world.is_street(x, z) or world.is_sidewalk(x, z) or world.is_inner_street(x, z)
		or world.is_river_only(x, z) or world.is_plaza(x, z)
		or BerlinGeo.is_water(x, z) or BerlinGeo.is_forest(x, z)
		or world.is_park_at(x, z) or world.is_reserved(x, z)
	)
	return not blocked


static func is_outside_city(x: float, z: float) -> bool:
	return not BerlinGeo.inside_city(x, z)


static func _block_is_buildable(world: Variant, cx: float, cz: float, size: float) -> bool:
	var h: float = size * 0.5 - 2.0
	for p: Vector2 in [Vector2(cx, cz), Vector2(cx - h, cz - h),
			Vector2(cx + h, cz - h), Vector2(cx - h, cz + h),
			Vector2(cx + h, cz + h)]:
		if not BerlinGeo.inside_city(p.x, p.y):
			return false
		if world.is_river(p.x, p.y) or BerlinGeo.is_water(p.x, p.y):
			return false
		if BerlinGeo.is_forest(p.x, p.y) or world.is_park_at(p.x, p.y):
			return false
	return true
