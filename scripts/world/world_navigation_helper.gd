class_name WorldNavigationHelper
extends RefCounted
## Strassenziele und Fassaden fuer Gehwegnavigation.


const WorldSidewalkTargetHelper := preload(
	"res://scripts/world/world_sidewalk_target_helper.gd")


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


## Kompatibilitaetsfassade fuer sichere Gehwegpunkte.
static func sidewalk_point_near(world: Variant, pos: Vector3,
		seite: int = 0, rng: RandomNumberGenerator = null) -> Vector3:
	return WorldSidewalkTargetHelper.sidewalk_point_near(
		world, pos, seite, rng)
