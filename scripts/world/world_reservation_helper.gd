class_name WorldReservationHelper
extends RefCounted
## Gemeinsame Club-Fussabdruecke und Bebauungsreservierungen.


static var _reserved: Array[Rect2] = []
static var _club_footprints: Array[Rect2] = []
static var _club_heights: Array[float] = []


static func reserve_area(center_x: float, center_z: float, half_x: float,
		half_z: float, margin: float = 2.0) -> void:
	_reserved.append(Rect2(center_x - half_x - margin, center_z - half_z - margin,
		(half_x + margin) * 2.0, (half_z + margin) * 2.0))


static func is_reserved(x: float, z: float) -> bool:
	for r: Rect2 in _reserved:
		if r.has_point(Vector2(x, z)):
			return true
	return false


static func mark_club_footprint(center_x: float, center_z: float, size_x: float,
		size_z: float, height: float = 8.0) -> void:
	_club_footprints.append(Rect2(
		center_x - size_x * 0.5, center_z - size_z * 0.5, size_x, size_z))
	_club_heights.append(height)


static func club_height_limit(cx: float, cz: float, half_x: float, half_z: float) -> float:
	var test := Rect2(cx - half_x, cz - half_z, half_x * 2.0, half_z * 2.0)
	var limit: float = -1.0
	for i: int in _club_footprints.size():
		if _club_footprints[i].intersects(test):
			limit = maxf(limit, _club_heights[i])
	return limit


static func club_footprint_count() -> int:
	return _club_footprints.size()


static func clear_club_footprints() -> void:
	_club_footprints.clear()
	_club_heights.clear()


static func is_reserved_rect(cx: float, cz: float, half_x: float, half_z: float) -> bool:
	var test := Rect2(cx - half_x, cz - half_z, half_x * 2.0, half_z * 2.0)
	for r: Rect2 in _reserved:
		if r.intersects(test):
			return true
	return false


static func clear_reserved() -> void:
	_reserved.clear()
	WorldReservationHelper.clear_club_footprints()


static func reserved_count() -> int:
	return _reserved.size()
