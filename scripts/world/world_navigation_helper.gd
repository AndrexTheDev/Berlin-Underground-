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
	return WorldStreetTargetHelper.nearest_street_point(world, pos, offset_along)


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
