extends GutTest
## Vehicle cockpit metadata stays complete while interior construction is split into helpers.

const InteriorCatalog := preload("res://scripts/vehicles/vehicle_interior_catalog.gd")
const InteriorBuilder := preload("res://scripts/vehicles/vehicle_interior_builder.gd")

const VEHICLE_SKINS: Array[StringName] = [
	&"civilian", &"taxi", &"police", &"bvg", &"van", &"suv", &"truck",
	&"ambulance", &"delivery", &"garbage", &"hatchback", &"firetruck",
	&"sports", &"luxury_suv", &"delivery_flat", &"loader", &"race",
	&"motorcycle", &"truck_green", &"truck_red",
]


func test_every_vehicle_skin_has_a_complete_cockpit_spec() -> void:
	for vehicle_skin: StringName in VEHICLE_SKINS:
		var spec: Dictionary = InteriorCatalog.spec_for_skin(vehicle_skin)
		assert_false(spec.is_empty(), "%s has a cockpit spec" % vehicle_skin)
		for key: String in ["head", "wheel", "dash_z", "dash_y", "width", "trim", "accent", "has_roof"]:
			assert_true(spec.has(key), "%s spec includes %s" % [vehicle_skin, key])
		assert_eq(typeof(spec.get("head")), TYPE_VECTOR3, "%s head offset is Vector3" % vehicle_skin)
		assert_eq(typeof(spec.get("wheel")), TYPE_VECTOR3, "%s wheel offset is Vector3" % vehicle_skin)
		assert_eq(typeof(spec.get("trim")), TYPE_COLOR, "%s trim is a Color" % vehicle_skin)
		assert_eq(typeof(spec.get("accent")), TYPE_COLOR, "%s accent is a Color" % vehicle_skin)
		assert_gt(float(spec.get("width", 0.0)), 0.0, "%s cabin width is positive" % vehicle_skin)
		if vehicle_skin == &"motorcycle":
			assert_false(bool(spec["has_roof"]), "motorcycle uses an open cockpit")
			continue
		for key: String in ["cab_top", "wind_z", "rear_z"]:
			assert_true(spec.has(key), "%s car spec includes %s" % [vehicle_skin, key])
		assert_gt(float(spec["cab_top"]), float(spec["dash_y"]),
			"%s roofline clears the dashboard" % vehicle_skin)


func test_builder_keeps_its_skin_lookup_facade() -> void:
	var builder: VehicleInteriorBuilder = InteriorBuilder.new()
	add_child_autofree(builder)
	for vehicle_skin: StringName in VEHICLE_SKINS:
		assert_eq(builder._spec_for_skin(vehicle_skin), InteriorCatalog.spec_for_skin(vehicle_skin),
			"builder facade preserves the %s spec" % vehicle_skin)


func test_catalog_keeps_race_and_heavy_vehicle_special_cases() -> void:
	var race_spec: Dictionary = InteriorCatalog.spec_for_skin(&"race")
	assert_true(bool(race_spec.get("center_seat", false)), "race cockpit remains center-seated")
	assert_false(bool(race_spec["has_roof"]), "race cockpit remains open-top")

	for heavy_skin: StringName in [&"truck", &"delivery", &"delivery_flat", &"garbage", &"firetruck", &"loader", &"truck_green", &"truck_red"]:
		var heavy_spec: Dictionary = InteriorCatalog.spec_for_skin(heavy_skin)
		assert_true(bool(heavy_spec.get("heavy", false)), "%s keeps heavy cabin layout" % heavy_skin)
