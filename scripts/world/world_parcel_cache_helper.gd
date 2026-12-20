class_name WorldParcelCacheHelper
extends RefCounted
## Instanzgebundener Ergebniscache fuer prozedurale WorldBuilder-Parzellen.


var _parcel_cache: Dictionary = {}


func get_parcels(world: Variant, cx: int, cy: int) -> Array[Dictionary]:
	var key: Vector2i = Vector2i(cx, cy)
	var cached: Variant = _parcel_cache.get(key)
	if cached != null:
		return cached
	var parcels: Array[Dictionary] = world._build_parcels(cx, cy)
	_parcel_cache[key] = parcels
	return parcels


func invalidate() -> void:
	_parcel_cache.clear()
