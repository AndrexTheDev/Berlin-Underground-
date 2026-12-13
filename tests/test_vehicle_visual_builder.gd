extends GutTest
## Fahrzeugaufbau bleibt nach dem Herausloesen des Visual Builders vollstaendig.


func _vehicle(vehicle_skin: StringName = &"civilian") -> VehicleController:
	var vehicle := VehicleController.new()
	vehicle.skin = vehicle_skin
	add_child_autofree(vehicle)
	return vehicle


func test_chassis_and_four_wheel_rays_are_built() -> void:
	var vehicle := _vehicle()
	assert_eq(vehicle.wheel_points.size(), 4, "vier Radpositionen")
	assert_eq(vehicle.wheels_grounded.size(), 4, "vier Bodenkontakte")
	assert_eq(vehicle._rays.size(), 4, "vier Federbein-Raycasts")
	assert_eq(vehicle._fallback_wheels.size(), 4, "vier Ersatzraeder")
	assert_not_null(vehicle._body_visual, "Karosserie-Container bleibt erhalten")
	if vehicle._body_visual != null:
		assert_gt(vehicle._body_visual.get_child_count(), 0, "Karosserie ist befuellt")

	var collision: CollisionShape3D = null
	for child: Node in vehicle.get_children():
		if child is CollisionShape3D:
			collision = child as CollisionShape3D
			break
	assert_not_null(collision, "Chassis-Kollision wird gebaut")
	if collision == null:
		return
	var shape := collision.shape as BoxShape3D
	assert_not_null(shape, "Chassis nutzt weiterhin eine BoxShape")
	if shape != null:
		assert_eq(shape.size, vehicle.chassis_size, "Kollisionsgroesse folgt dem Chassis")
	assert_eq(collision.position, Vector3(0, VehicleController.KOLLISION_Y_OFFSET, 0),
		"Kollisionsoffset bleibt unveraendert")
	for ray: RayCast3D in vehicle._rays:
		assert_almost_eq(ray.target_position.y,
			-(vehicle.rest_length + VehicleController.WHEEL_RADIUS), 0.001,
			"Federweg reicht bis unter den Radmittelpunkt")


func test_skin_specific_tail_and_emergency_lights_are_built() -> void:
	var sedan := _vehicle()
	assert_eq(sedan._taillights.size(), 2, "normales Fahrzeug hat zwei Ruecklichter")
	assert_not_null(sedan._taillight_mat, "Ruecklichter teilen ihr Material")
	assert_null(sedan._siren_mat_l, "ziviles Fahrzeug hat keine Sirenen")

	var police := _vehicle(&"police")
	assert_eq(police._taillights.size(), 2, "Streifenwagen hat Ruecklichter")
	assert_not_null(police._siren_mat_l, "Streifenwagen hat linkes Blaulichtmaterial")
	assert_not_null(police._siren_mat_r, "Streifenwagen hat rechtes Blaulichtmaterial")
	assert_not_null(police._body_visual, "Streifenwagen hat einen Karosserie-Container")
	if police._body_visual != null:
		assert_not_null(police._body_visual.get_node_or_null("PoliceRoofBeacon_L"),
			"linkes Dach-Blaulicht wird gebaut")
		assert_not_null(police._body_visual.get_node_or_null("PoliceRoofBeacon_R"),
			"rechtes Dach-Blaulicht wird gebaut")

	var motorcycle := _vehicle(&"motorcycle")
	assert_true(motorcycle._taillights.is_empty(), "Motorrad ueberspringt die Auto-Ruecklichter")
	assert_null(motorcycle._taillight_mat, "Motorrad erzeugt kein ungenutztes Ruecklichtmaterial")
	assert_null(motorcycle._siren_mat_l, "Motorrad bekommt keine Sirenen")


func test_skin_decals_keep_taxi_sign_and_police_bands() -> void:
	var taxi := VehicleController.new()
	taxi.skin = &"taxi"
	taxi._build_skin_decals()
	assert_not_null(taxi.get_node_or_null("Decal_links"), "Taxi-Seitenband links")
	assert_not_null(taxi.get_node_or_null("Decal_rechts"), "Taxi-Seitenband rechts")
	assert_not_null(taxi.get_node_or_null("TaxiSchild"), "Taxischild auf dem Dach")
	taxi.free()

	var police := VehicleController.new()
	police.skin = &"police"
	police._build_skin_decals()
	assert_not_null(police.get_node_or_null("Decal_links"), "Polizei-Band links")
	assert_not_null(police.get_node_or_null("Decal_rechts"), "Polizei-Band rechts")
	assert_null(police.get_node_or_null("TaxiSchild"), "Polizeiauto erhaelt kein Taxischild")
	police.free()
