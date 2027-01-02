class_name WorldWaterwayHelper
extends RefCounted
## Spreeabfragen und Kompatibilitaetsfassade fuer die Brueckengeometrie.


const WorldBridgeDeckBuilder := preload(
	"res://scripts/world/world_bridge_deck_builder.gd")


static func river_width() -> float:
	return BerlinGeo.SPREE_WIDTH


static func is_river(x: float, z: float) -> bool:
	return WorldBridgeDeckBuilder.is_river(x, z)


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


## Kompatibilitaetsfassade fuer die Deckrechtecke der Wasserquerungen.
static func bridge_decks(world: Variant, origin: Vector2, size: float) -> Array[Rect2]:
	return WorldBridgeDeckBuilder.build_decks(
		world, origin, size, WorldWaterwayHelper.bridge_half_width(world))


static func is_river_only(world: Variant, x: float, z: float) -> bool:
	return WorldWaterwayHelper.is_river(x, z) and not WorldWaterwayHelper.is_on_bridge(world, x, z)
