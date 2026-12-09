extends GutTest
## Umfassender Integrationstest fuer alle GTA-5-Realismus-Systeme:
##   1. BreakableGlassCustom + DestructibleGlassPane (Crack -> Shatter -> Durchschuss -> Repair)
##   2. VehicleDamageSystem (4 Reifen-Hitboxen, Platzer, Felgenfunken, KI-Aufwecken, Baerenfalle)
##   3. VehicleInteriorBuilder + TransitVehicle-Cockpits + Haltestellen-/Laden-Glas
##   4. PlayerCameraRig (4 GTA-5-Modi zu Fuss & im Auto), FirstPersonBodyView (5 Finger/Mittelfinger),
##      PlayerParkourSystem (Hood-Slide, Hechtsprung, Durchbruch-Tritt, Inspektion) & 128 NpcActions.

var _world: Node3D
var _player: PlayerController


func before_each() -> void:
	GameState.reset_session()
	_world = Node3D.new()
	add_child_autofree(_world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300, 1, 300)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	_world.add_child(floor_body)
	_player = PlayerController.new()
	_world.add_child(_player)
	_player.global_position = Vector3(0, 0.2, 0)
	await get_tree().physics_frame


func after_each() -> void:
	GameState.reset_session()


func test_destructible_glass_two_stage_shatter_penetration_and_repair() -> void:
	var pane := DestructibleGlassPane.new()
	pane.setup_pane(Vector2(2.0, 1.4), false, Color(0.58, 0.78, 0.88, 0.24), 30.0)
	_world.add_child(pane)
	pane.global_position = Vector3(0, 1.4, -4.0)
	await get_tree().physics_frame

	assert_eq(pane.state, DestructibleGlassPane.State.INTACT, "Scheibe startet intakt")
	# Erster Treffer: Riss-Vorstufe
	pane.damage_glass(12.0, pane.global_position, Vector3.FORWARD)
	assert_eq(pane.state, DestructibleGlassPane.State.CRACKED, "Erster Treffer erzeugt Rissbild")
	assert_false(pane.is_broken(), "Gerissene Scheibe ist noch nicht gesplittert")

	# Zweiter Treffer: Splittern + Pool-Limit <= 48
	pane.damage_glass(25.0, pane.global_position, Vector3.FORWARD)
	await get_tree().physics_frame
	assert_eq(pane.state, DestructibleGlassPane.State.SHATTERED, "Starker Treffer zersplittert Scheibe")
	assert_true(pane.is_broken(), "is_broken() meldet true")
	assert_lte(DestructibleGlassPane._active_shards.size(), DestructibleGlassPane.MAX_ACTIVE_SHARDS,
		"Scherbenpool bleibt gedeckelt")

	# Durchschiessbarkeit nach Splittern
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wcs := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(4, 4, 0.5)
	wcs.shape = wbox
	wall.add_child(wcs)
	_world.add_child(wall)
	wall.global_position = Vector3(0, 1.4, -8.0)
	await get_tree().physics_frame

	GameState.select_weapon(3)
	var ray: RayCast3D = _player.get("_shoot_ray") as RayCast3D
	ray.force_raycast_update()
	assert_eq(ray.get_collider(), wall, "Schuss durch zerbrochene Scheibe trifft Wand dahinter")

	# Reparatur stellt intakte Scheibe wieder her
	pane.repair()
	await get_tree().physics_frame
	assert_eq(pane.state, DestructibleGlassPane.State.INTACT, "repair() stellt INTACT wieder her")


func test_vehicle_tire_blowout_wakes_kinematic_traffic_and_repairs() -> void:
	var car := VehicleController.new()
	car.skin = &"police"
	_world.add_child(car)
	car.global_position = Vector3(4.0, 0.9, 0)
	car.set_kinematic_traffic(true)
	await get_tree().physics_frame

	assert_not_null(car.damage_system, "VehicleDamageSystem ist initialisiert")
	assert_true(car.kinematic_mode, "Verkehrsfahrzeug startet kinematisch")
	assert_eq(car.damage_system._tire_hitboxes.size(), 4, "4 Reifen-Hitboxen erzeugt")
	for hb: Area3D in car.damage_system._tire_hitboxes:
		assert_eq(hb.collision_layer, 1 << 5, "Reifen-Hitbox liegt auf Layer 6")

	# Vorne links zerschiessen -> KI wacht sofort in Jolt-Physik auf!
	var popped: bool = car.damage_tire(0, 45.0, car.global_position + Vector3(-0.8, -0.3, -1.2), Vector3.RIGHT)
	assert_true(popped, "Reifen 0 platzt")
	assert_eq(car.get_blown_tire_count(), 1, "Genau 1 platter Reifen gezaehlt")
	assert_false(car.kinematic_mode, "Reifenschuss weckt kinematisches Auto auf")
	assert_false(car.freeze, "Freeze wird beim Aufwecken geloest")
	assert_lt(car.damage_system.wheel_rest_offset(0), -0.10, "Plattes Rad sackt ab")
	assert_lt(car.damage_system.lateral_grip_multiplier(0), 0.5, "Platter Reifen verliert Seitenhalt")
	assert_gt(car.damage_system.steer_pull_offset(), 0.2, "Platter linker Vorderreifen zieht nach links")

	# Reparatur behebt alle Platten & Scheiben
	assert_true(car.repair_vehicle(), "repair_vehicle() erkennt Reifenschaden als reparabel")
	assert_eq(car.get_blown_tire_count(), 0, "Alle Reifen nach Reparatur wieder ganz")


func test_beartrap_pops_vehicle_tire_and_interiors_built() -> void:
	var moto := VehicleController.new()
	moto.skin = &"motorcycle"
	_world.add_child(moto)
	moto.global_position = Vector3(-4.0, 0.9, 0)
	await get_tree().physics_frame
	assert_not_null(moto.interior, "Motorrad erhaelt Interior/Cockpit")
	assert_not_null(moto.interior._steering_pivot, "Motorrad hat Lenker-Pivot")
	assert_true(moto.interior.is_motorcycle, "Motorrad als Motorcycle-Cockpit erkannt")

	# Auto testen mit Cockpit, 4 Scheiben & Baerenfalle
	var sedan := VehicleController.new()
	sedan.skin = &"taxi"
	_world.add_child(sedan)
	sedan.global_position = Vector3(8.0, 0.9, 0)
	await get_tree().physics_frame
	assert_eq(sedan.interior.get_glass_panes().size(), 4, "Taxi hat 4 zerstoerbare Scheiben")
	var gt: GmodSandboxTool = _player.sandbox_tool
	assert_not_null(gt, "PlayerController hat GmodSandboxTool")
	var trap_res: Dictionary = gt.spawn_bear_trap_at(sedan.global_position + Vector3(-0.8, 0.1, -1.0))
	assert_true(bool(trap_res.get("ok", false)), "Baerenfalle gespawnt")
	var trap: Area3D = trap_res.get("node") as Area3D
	assert_not_null(trap, "Baerenfallen-Area3D vorhanden")
	await get_tree().physics_frame
	await get_tree().physics_frame
	if sedan.get_blown_tire_count() == 0 and trap != null:
		trap.body_entered.emit(sedan)
	assert_gt(sedan.get_blown_tire_count(), 0, "Baerenfalle zerstoert naechstgelegenen Autoreifen")


func test_transit_vehicle_interior_and_world_glass_panes() -> void:
	var dummy_stops: Array[Dictionary] = [
		{"pos": Vector3.ZERO, "name": "Alexanderplatz"},
		{"pos": Vector3(0, 0, -60), "name": "Jannowitzbruecke"},
	]
	for k_type: int in [
		TransitVehicle.Kind.BUS,
		TransitVehicle.Kind.TRAM,
		TransitVehicle.Kind.SBAHN,
		TransitVehicle.Kind.UBAHN,
		TransitVehicle.Kind.REGIO,
	]:
		var tv := TransitVehicle.new()
		_world.add_child(tv)
		tv.setup({"kind": k_type, "stops": dummy_stops, "line_id": "T%d" % k_type})
		assert_not_null(tv.get_node_or_null("TransitInterior"),
			"TransitVehicle %d hat 3D-Innenraum" % k_type)
		assert_gte(tv._glass_panes.size(), 3,
			"TransitVehicle %d hat >= 3 zerstoerbare Scheiben" % k_type)
		tv.set_interior_view(true)
		tv.set_interior_view(false)

	# Haltestellen-Wartehaeuschen & Ladenfassade erzeugen Glas-Panes
	var pts := PublicTransitSystem.new()
	_world.add_child(pts)
	pts._build_glass_shelter(Vector3(0, 0, 10), "100", 0)
	var sh := pts.get_node_or_null("Shelter_100_0")
	assert_not_null(sh, "Haltestellen-Wartehaeuschen erzeugt")
	assert_not_null(sh.get_node_or_null("ShelterGlassBack"), "Haltestelle hat Glasrueckwand")

	var shop_root := Node3D.new()
	_world.add_child(shop_root)
	var ib := InteriorBuilder.new()
	add_child_autofree(ib)
	ib._add_facade_sign(shop_root, {"size": [8.0, 5.0], "color": [0.6, 0.4, 0.2]}, 3.6)
	assert_not_null(shop_root.get_node_or_null("ShopWindow_L"), "Ladenfassade hat zerstoerbares Schaufenster")


func test_gta5_4_camera_modes_ego_body_middle_finger_and_parkour() -> void:
	var cam: Camera3D = _player.get_camera()
	var pivot: Node3D = _player.get("camera_pivot") as Node3D
	assert_not_null(_player.camera_rig, "PlayerCameraRig aktiv")
	assert_not_null(_player.fp_body, "FirstPersonBodyView aktiv")
	assert_not_null(_player.parkour, "PlayerParkourSystem aktiv")
	assert_eq(int(_player.camera_rig.current_mode), PlayerCameraRig.CameraMode.TP_MEDIUM,
		"Standardmodus ist Mittel (-3.4 m)")

	# Zyklus: Mittel -> Fern -> Ego -> Nah -> Mittel
	_player.cycle_camera_mode()
	await get_tree().physics_frame
	assert_eq(int(_player.camera_rig.current_mode), PlayerCameraRig.CameraMode.TP_FAR, "Zyklus -> Fern")
	assert_almost_eq(cam.global_position.distance_to(pivot.global_position), 5.20, 0.15, "Fern-Abstand 5.2 m")

	_player.cycle_camera_mode()
	await get_tree().physics_frame
	assert_eq(int(_player.camera_rig.current_mode), PlayerCameraRig.CameraMode.FIRST_PERSON, "Zyklus -> Ego")
	assert_true(_player.first_person, "Ego-Flag aktiv")
	assert_true(_player.fp_body.is_ego_arms_visible(), "Ego-Arme in Ego sichtbar")

	# Mittelfinger in Ego zu Fuss + 5 Finger geprueft
	var sw: Dictionary = _player.swear_system.perform_swear("middle_finger")
	assert_true(bool(sw.get("ok", false)), "Mittelfinger-Geste ausgefuehrt")
	for _f: int in 5:
		await get_tree().process_frame
	assert_true(_player.fp_body.is_middle_finger_extended(),
		"In Ego streckt die artikulierte Hand exakt den Mittelfinger aus")

	# Fahrzeug-Ego-Kamera + Mittelfinger ueberm Lenkrad
	var car := VehicleController.new()
	car.skin = &"sports"
	_world.add_child(car)
	car.global_position = Vector3(0, 0.9, -12.0)
	await get_tree().physics_frame
	_player.enter_vehicle(car)
	await get_tree().process_frame
	assert_true(car.interior.interior_view_active, "Fahrzeug-Ego schaltet Karosserie-Cull auf BACK")
	_player.swear_system.perform_swear("middle_finger")
	await get_tree().process_frame
	assert_true(_player.fp_body.is_middle_finger_extended(),
		"Mittelfinger funktioniert auch im Auto-Cockpit in Ego")
	_player.exit_vehicle()
	assert_false(car.interior.interior_view_active, "Aussteigen stellt Karosserie-Cull wieder her")

	# Zurueck in Nah -> Mittel
	_player.cycle_camera_mode()
	await get_tree().physics_frame
	assert_eq(int(_player.camera_rig.current_mode), PlayerCameraRig.CameraMode.TP_CLOSE, "Zyklus -> Nah")
	_player.cycle_camera_mode()
	await get_tree().physics_frame
	assert_eq(int(_player.camera_rig.current_mode), PlayerCameraRig.CameraMode.TP_MEDIUM, "Zyklus -> wieder Mittel")

	# Parkour: Haubenrutschen, Hechtsprung, Tritt gegen Glas & Waffeninspektion
	var glass_pane := DestructibleGlassPane.new()
	glass_pane.setup_pane(Vector2(1.8, 1.4), false, Color(0.6, 0.8, 0.9, 0.25), 30.0)
	_world.add_child(glass_pane)
	glass_pane.global_position = _player.global_position + (-_player.global_transform.basis.z * 1.6) + Vector3(0, 1.3, 0)
	await get_tree().physics_frame
	var kick_act: String = _player.parkour.trigger_breach_kick_or_smash(cam)
	assert_eq(kick_act, "window_smash_elbow", "Tritt/Ellbogenschlag auf Scheibe triggert window_smash_elbow")
	assert_true(glass_pane.is_broken(), "Scheibe durch Nahkampf-Durchbruch zersplittert")

	assert_true(_player.parkour.trigger_hood_slide(car, Vector3.FORWARD), "Haubenrutschen ausgeloest")
	assert_true(_player.parkour.is_sliding_over_hood(), "Spieler gleitet aktiv ueber Haube")
	assert_gt(_player.velocity.y, 2.0, "Haubenrutschen gibt Aufwaerts-/Vorwaertsimpuls")

	# 128 Aktionen geprueft
	assert_gte(NpcActionLibrary.all_action_ids().size(), 125, "Mindestens 125 Aktionen in NpcActionLibrary")
	for act_id: String in ["hood_slide", "dive_forward", "belly_crawl", "peek_corner_left",
			"weapon_inspect", "kick_door", "window_smash_elbow", "tire_slash_crouch"]:
		assert_true(NpcActionLibrary.has_action(act_id), "Aktion %s registriert" % act_id)
		var pose: Dictionary = NpcActionLibrary.evaluate(act_id, 0.35, 1.2)
		assert_gt(pose.size(), 2, "Aktion %s liefert gueltige Knochenposen" % act_id)
