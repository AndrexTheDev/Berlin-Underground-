class_name WorldNavigationHelper
extends RefCounted
## Strassenziele und Fassaden fuer Gehwegnavigation.


const WorldSidewalkTargetHelper := preload(
	"res://scripts/world/world_sidewalk_target_helper.gd")
const WorldStreetTargetHelper := preload(
	"res://scripts/world/world_street_target_helper.gd")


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
	return WorldStreetTargetHelper.street_point_near(
		world, pos, min_offset, max_offset, direction, rng)


## Naechste Strasse als Objekt (fuer Breite und Achse).
static func nearest_street(world: Variant, x: float, z: float) -> StreetGrid.Street:
	return StreetGrid.nearest_street(x, z, world.streets())


## Kompatibilitaetsfassade fuer sichere Gehwegpunkte.
static func sidewalk_point_near(world: Variant, pos: Vector3,
		seite: int = 0, rng: RandomNumberGenerator = null) -> Vector3:
	return WorldSidewalkTargetHelper.sidewalk_point_near(
		world, pos, seite, rng)
