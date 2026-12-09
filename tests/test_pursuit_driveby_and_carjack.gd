extends GutTest
## Integrations-Tests fuer Paket 32:
##   1. Kinematischer KI-Verkehr ist per [F] stehlbar & wirft Fahrer-NPC raus (Carjacking)
##   2. Schuesse/Rammstoss wecken KI-Autos auf; Blaulicht-Sirene laesst Verkehr bremsen
##   3. GTA5 Drive-By-Feuergefecht aus dem Fahrzeug durchbricht eigene Scheibe & trifft Ziel
##   4. Polizei-Nagelbaender platzen Fahrzeugreifen & lassen sich zerstoeren
##   5. Polizei-Hubschrauber (4-5*) ortet per Suchscheinwerfer, stuerzt bei Abschuss ab & raeumt auf

var _world: Node3D = null
var _player: PlayerController = null


func before_each() -> void:
	GameState.reset_session()
	_world = Node3D.new()
	add_child_autofree(_world)
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(140, 1, 140)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	_world.add_child(floor_body)

	_player = PlayerController.new()
	_world.add_child(_player)
	_player.global_position = Vector3(0, 1.0, 0)
	await get_tree().physics_frame


func after_each() -> void:
	GameState.set_wanted(0)


func test_kinematic_traffic_can_be_steal_detected_and_carjacked() -> void:
	var tm := TrafficManager.new()
	_world.add_child(tm)
	tm.setup(_player)
	var car := VehicleController.new()
	car.skin = &"civilian"
	car.has_npc_driver = true
	car.position = Vector3(1.5, 0.8, 0.0)
	tm.add_child(car)
	car.set_kinematic_traffic(true)
	await get_tree().physics_frame

	assert_eq(car.collision_layer, 1 << 4, "Aktiver kinematischer Verkehr behaelt Layer 5 fuer Diebstahl/Treffer")
	_player._try_enter_vehicle()
	await get_tree().physics_frame
	await get_tree().physics_frame

	assert_eq(_player.current_vehicle, car, "[F] erkennt und klaut fahrendes kinematisches Verkehrsauto")
	assert_false(car.kinematic_mode, "Geklautes Verkehrsauto wechselt in volle Raycast-Physik")
	assert_false(car.has_npc_driver, "NPC-Fahrer nach Carjacking nicht mehr im Fahrzeug")
	assert_gt(car._alarm_timer, 0.0, "Geklautes Zivilauto loest kurze Alarmanlage aus")
	var ejected: Node = null
	for ch: Node in tm.get_children() + _world.get_children():
		if ch.name.begins_with("CarjackedDriver_"):
			ejected = ch
			break
	if ejected == null and get_tree().current_scene != null:
		for ch: Node in get_tree().current_scene.get_children():
			if ch.name.begins_with("CarjackedDriver_"):
				ejected = ch
				break
	assert_not_null(ejected, "Ausgeworfener NPC-Fahrer erscheint an der Fahrertuer")
	if ejected != null and is_instance_valid(ejected) and ejected.get_parent() != _world:
		ejected.queue_free()


func test_kinematic_traffic_wakes_on_gunfire_or_ram_and_yields_to_siren() -> void:
	var car_hit := VehicleController.new()
	car_hit.skin = &"taxi"
	_world.add_child(car_hit)
	car_hit.global_position = Vector3(10.0, 0.8, 0.0)
	car_hit.set_kinematic_traffic(true)
	await get_tree().physics_frame

	car_hit.apply_hit({"damage": 25.0, "direction": Vector3.FORWARD})
	await get_tree().physics_frame
	assert_false(car_hit.kinematic_mode, "Beschuss weckt kinematisches Verkehrsauto auf")

	# Sirenen-Vorfahrt: Einsatzfahrzeug mit aktivierter Sirene laesst Verkehr abbremsen
	var cop_car := VehicleController.new()
	cop_car.skin = &"police"
	_world.add_child(cop_car)
	cop_car.global_position = Vector3(-12.0, 0.8, 0.0)
	_player.enter_vehicle(cop_car)
	cop_car.honk()
	assert_true(cop_car.siren_on, "Polizeiwagen aktiviert Sirene ueber Hupe/Sirene")

	var traffic_car := VehicleController.new()
	traffic_car.skin = &"suv"
	_world.add_child(traffic_car)
	traffic_car.global_position = Vector3(-18.0, 0.8, 0.0)
	traffic_car.set_route(PackedVector3Array([Vector3(-18, 0.4, -20), Vector3(-18, 0.4, -60)]), 10.0)
	traffic_car.set_kinematic_traffic(true)
	traffic_car._siren_check_accum = 0.3
	traffic_car._tick_kinematic(0.05)
	assert_gt(traffic_car._siren_yield_timer, 0.0, "KI-Verkehr reagiert auf Blaulicht-Sirene in der Naehe")


func test_gta5_drive_by_shooting_breaks_own_side_window_and_hits_target() -> void:
	var car := VehicleController.new()
	car.skin = &"civilian"
	_world.add_child(car)
	car.global_position = Vector3(-4.0, 0.85, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame

	_player.enter_vehicle(car)
	_player.set_camera_mode(int(PlayerCameraRig.CameraMode.FIRST_PERSON))
	await get_tree().physics_frame
	await get_tree().process_frame

	var target := HumanoidActor.new()
	target.is_hostile = true
	_world.add_child(target)
	var cam_fwd: Vector3 = -_player.camera.global_transform.basis.z
	var aim_pos: Vector3 = _player.camera.global_position + cam_fwd * 5.5
	target.global_position = Vector3(aim_pos.x, maxf(0.0, aim_pos.y - 1.0), aim_pos.z)
	await get_tree().physics_frame

	var pistol_idx: int = GameState.weapon_index_of("pistol")
	GameState.select_weapon(pistol_idx)
	var hp_before: float = target.health
	var ok: bool = _player.trigger_drive_by_shot()
	await get_tree().process_frame
	assert_true(ok, "Drive-By-Schuss aus dem fahrenden Auto ausgeloest")

	var broken_count: int = 0
	for gp: DestructibleGlassPane in car.interior.get_glass_panes():
		if gp.is_broken():
			broken_count += 1
	assert_gt(broken_count, 0, "Erster Drive-By-Schuss zerschlaegt eigene Fahrzeugscheibe")
	assert_lt(target.health, hp_before, "Drive-By-Schuss trifft Ziel ausserhalb des Fahrzeugs")


func test_police_spike_strip_pops_tires_and_is_destructible() -> void:
	var strip := PoliceSpikeStrip.new()
	_world.add_child(strip)
	strip.global_position = Vector3(0.0, 0.0, -8.0)

	var car := VehicleController.new()
	car.skin = &"civilian"
	_world.add_child(car)
	car.global_position = Vector3(0.0, 0.8, -6.0)
	car.linear_velocity = Vector3(0.0, 0.0, -14.0)
	await get_tree().physics_frame

	strip._on_body_entered(car)
	await get_tree().physics_frame
	assert_gte(car.get_blown_tire_count(), 2, "Nagelband zerschiesst Vorderreifen des Fahrzeugs")
	assert_eq(strip.used_count, 1, "Nagelband zaehlt Ausloesung")

	var strip2 := PoliceSpikeStrip.new()
	_world.add_child(strip2)
	strip2.apply_hit({"damage": 60.0})
	assert_true(strip2.is_queued_for_deletion(), "Beschossenes Nagelband wird zerstoert")


func test_police_director_spawns_spikes_and_helicopter_can_crash_and_cleanup() -> void:
	var pd := PoliceDirector.new()
	_world.add_child(pd)
	pd.setup(_player)
	await get_tree().process_frame

	GameState.set_wanted(3)
	pd._ensure_strength()
	assert_gte(pd.spike_strip_count(), 1, "Ab 3 Sternen legt Polizei Nagelbaender aus")
	assert_eq(pd.helicopter_count(), 0, "Bei 3 Sternen noch kein Hubschrauber")

	GameState.set_wanted(4)
	pd._ensure_strength()
	assert_gte(pd.spike_strip_count(), 2, "Ab 4 Sternen mindestens 2 Nagelbaender")
	assert_eq(pd.helicopter_count(), 1, "Ab 4 Sternen kreist 1 Polizei-Hubschrauber")

	var hl: PoliceHelicopter = pd.helicopters[0]
	assert_true(hl.tick(0.1, _player, true, false), "Hubschrauber meldet freie Sicht ueber Suchscheinwerfer")
	hl.apply_hit({"damage": 300.0})
	assert_true(hl.crashing, "Abschuss versetzt Hubschrauber in Absturz")
	for _i: int in range(30):
		if hl.destroyed:
			break
		hl.tick(0.1, _player, false, false)
	assert_true(hl.destroyed, "Abgeschossener Hubschrauber stuerzt am Boden explodierend ab")

	GameState.set_wanted(0)
	await get_tree().process_frame
	assert_eq(pd.spike_strip_count(), 0, "Nagelbaender werden bei 0 Sternen aufgeraeumt")
	assert_eq(pd.helicopter_count(), 0, "Hubschrauber werden bei 0 Sternen aufgeraeumt")
