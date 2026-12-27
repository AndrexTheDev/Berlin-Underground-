class_name WorldSurfaceQueryHelper
extends RefCounted
## Strassen- und Bodenabfragen aus der WorldBuilder-Fassade.


static var _grid: Array[StreetGrid.Street] = []
static var _major_grid: Array[StreetGrid.Street] = []
static var _grid_built: bool = false


static func streets() -> Array[StreetGrid.Street]:
	if not _grid_built:
		_grid_built = true
		_major_grid = StreetGrid.majors()
		_grid = _major_grid.duplicate()
		for street: StreetGrid.Street in StreetGrid.minors(_major_grid):
			_grid.append(street)
	return _grid


static func major_streets() -> Array[StreetGrid.Street]:
	if not _grid_built:
		streets()
	return _major_grid


static func street_distance_x(x: float) -> float:
	return StreetGrid.street_distance_axis(x, WorldSurfaceQueryHelper.streets(), "ns")


static func street_distance_z(z: float) -> float:
	return StreetGrid.street_distance_axis(z, WorldSurfaceQueryHelper.streets(), "ew")


static func is_street_x(x: float) -> bool:
	return StreetGrid.has_street_on_axis(x, WorldSurfaceQueryHelper.streets(), "ns")


static func is_street_z(z: float) -> bool:
	return StreetGrid.has_street_on_axis(z, WorldSurfaceQueryHelper.streets(), "ew")


static func is_street(x: float, z: float) -> bool:
	return StreetGrid.street_at(x, z, WorldSurfaceQueryHelper.streets(), true) != null


static func is_inner_street(x: float, z: float) -> bool:
	var st: StreetGrid.Street = StreetGrid.street_at(x, z, WorldSurfaceQueryHelper.streets(), true)
	return st != null and not st.major


static func is_sidewalk(world: Variant, x: float, z: float) -> bool:
	if WorldSurfaceQueryHelper.is_street(x, z):
		return false
	return StreetGrid.sidewalk_at(x, z, WorldSurfaceQueryHelper.streets(), world.SIDEWALK_WIDTH)


static func is_plaza(world: Variant, x: float, z: float) -> bool:
	return Vector2(x - world.PLAZA_CENTER.x, z - world.PLAZA_CENTER.z).length() < world.PLAZA_RADIUS


static func ground_height(world: Variant, x: float, z: float) -> float:
	if world.is_river(x, z):
		if world._is_on_bridge_river(x, z):
			return world.BRIDGE_Y
		return world.WATER_Y
	var st: StreetGrid.Street = StreetGrid.street_at(x, z, WorldSurfaceQueryHelper.streets(), true)
	if st != null:
		return 0.0 if st.major else world.SIDE_STREET_LIFT
	if StreetGrid.sidewalk_at(x, z, WorldSurfaceQueryHelper.streets(), world.SIDEWALK_WIDTH):
		return world.SIDEWALK_Y
	return 0.0
