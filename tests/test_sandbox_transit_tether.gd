extends GutTest
## Verifiziert alle vier grossen Sandbox-, OePNV-, Fluch- & Tether-Erweiterungen:
##  1. Fluchen/Mittelfinger im Fahrzeug & Autofahrer-Panik/Reaktion
##  2. Voll-OePNV Berlin & Brandenburg (Bus 100, Bus M48, Tram M10, S5, S41, RE1)
##  3. Physikalisches 2-Punkt-Lasso (`RopeTether`) inkl. echtem NPC-Ragdoll-Schleifen
##  4. Spielplatz-Physik (`PlaygroundBuilder`) & GMod-Toolgun (`GmodSandboxTool`) + 12 GLBs


func test_sandbox_cc0_glbs_and_toolgun_registration() -> void:
	var expected_glbs := [
		"BearTrap_Open.glb", "BearTrap_Closed.glb", "Bomb.glb", "Bouncer.glb",
		"Cannon.glb", "Cannonball.glb", "Ladder_medium.glb", "Lever.glb",
		"MovingPlatform_Long.glb", "PropaneTank.glb", "SpikyBall.glb", "YellowBox.glb",
	]
	for fname: String in expected_glbs:
		var p: String = "res://assets/props/sandbox/" + fname
		assert_true(ResourceLoader.exists(p), "Sandbox CC0-GLB vorhanden: " + p)
		var ps := load(p) as PackedScene
		assert_not_null(ps, "Sandbox GLB ladbar: " + p)

	assert_eq(GameState.weapon_index_of("pistol"), 3, "Pistole bleibt Index 3")
	assert_eq(GameState.weapon_index_of("lasso"), 9, "Lasso bleibt Index 9")
	assert_eq(GameState.weapon_index_of("sandbox_tool"), 10, "Toolgun auf Index 10")
	assert_true(InputMap.has_action(&"sandbox_mode"), "Action sandbox_mode [6] registriert")
	assert_true(InputMap.has_action(&"sandbox_activate"), "Action sandbox_activate [7] registriert")

	var wheel := GtaRadialWheel.new()
	add_child_autofree(wheel)
	wheel.open_weapons(0)
	assert_eq(wheel.get_item_count(), GameState.WEAPONS.size(),
		"Waffenrad enthaelt Toolgun (11 Slots)")


func test_vehicle_swear_gesture_and_driver_reactions() -> void:
	var p := PlayerController.new()
	add_child_autofree(p)
	p.global_position = Vector3.ZERO

	var own_car := VehicleController.new()
	add_child_autofree(own_car)
	own_car.global_position = Vector3.ZERO

	var npc_car := VehicleController.new()
	add_child_autofree(npc_car)
	npc_car.global_position = Vector3(11.0, 0.2, 0.0)
	npc_car.set_kinematic_traffic(true)

	await get_tree().physics_frame
	p.enter_vehicle(own_car)
	assert_eq(p.current_vehicle, own_car, "Spieler sitzt im eigenen Auto")

	var res: Dictionary = p.trigger_swear("middle_finger")
	assert_true(bool(res.get("ok", false)), "Fluchen im Auto ausgefuehrt")
	assert_gte(int(res.get("vehicles_reacted", 0)), 1, "Fremder Autofahrer hat reagiert")
	assert_gt(float(npc_car.get("_swear_panic_timer")), 0.0,
		"Fremdes Auto geht in Panik-/Ausweich-Timer")
	assert_almost_eq(float(own_car.get("_swear_panic_timer")), 0.0, 0.001,
		"Eigenes Auto panikiert nicht durch eigene Geste")
	var gest_root: Node3D = p.swear_system.get("_vm_root") as Node3D
	assert_not_null(gest_root, "Gesten-Hand vorhanden")
	assert_true(gest_root.visible, "Mittelfinger/Geste auch im Fahrzeug sichtbar")


func test_public_transit_berlin_and_brandenburg_lines() -> void:
	var p := PlayerController.new()
	add_child_autofree(p)
	p.global_position = Vector3(14.0, 0.2, -16.0)

	var pts := PublicTransitSystem.new()
	add_child_autofree(pts)
	pts.setup(p)
	await get_tree().process_frame

	assert_gte(pts.vehicles.size(), 6, "Mindestens 6 OePNV-Linien aktiv")
	var line_ids: Array[String] = []
	var brandenburg_stops: int = 0
	var re1_veh: TransitVehicle = null
	for v: TransitVehicle in pts.vehicles:
		line_ids.append(v.line_id)
		if v.line_id == "RE1":
			re1_veh = v
		for st: Dictionary in v.stops:
			var sp: Vector3 = st.get("pos", Vector3.ZERO) as Vector3
			if not BerlinGeo.inside_city(sp.x, sp.z):
				brandenburg_stops += 1
	assert_true(line_ids.has("Bus 100"), "Bus 100 aktiv")
	assert_true(line_ids.has("Tram M10"), "Tram M10 aktiv")
	assert_true(line_ids.has("S5"), "S5 aktiv")
	assert_true(line_ids.has("RE1"), "RE1 Brandenburg aktiv")
	assert_gte(brandenburg_stops, 3, "Mindestens 3 Brandenburger Haltestellen")
	assert_not_null(re1_veh, "RE1 Fahrzeug existiert")

	re1_veh.warp_to_stop(0)
	re1_veh.board_player(p)
	assert_eq(p.current_vehicle, re1_veh, "Spieler in RE1 eingestiegen")
	assert_true(re1_veh.request_stop(), "Haltewunsch im Transit aktivierbar")
	var dest_brandenburg: String = ""
	for _i: int in 4:
		var hop_st: Dictionary = re1_veh.trigger_express_hop()
		dest_brandenburg = String(hop_st.get("name", ""))
		if not BerlinGeo.inside_city(p.global_position.x, p.global_position.z):
			break
	assert_false(dest_brandenburg.is_empty(), "Express-Fahrt liefert Halt")
	assert_false(BerlinGeo.inside_city(p.global_position.x, p.global_position.z),
		"Spieler faehrt mit RE1 bis ins Brandenburger Umland")
	re1_veh.leave_player()
	assert_null(p.current_vehicle, "Spieler ist wieder ausgestiegen")


func test_two_point_lasso_tether_drags_npc_into_ragdoll() -> void:
	var p := PlayerController.new()
	add_child_autofree(p)
	p.global_position = Vector3.ZERO

	var car := VehicleController.new()
	add_child_autofree(car)
	car.global_position = Vector3(3.0, 0.4, 0.0)
	car.freeze = true

	var npc := HumanoidActor.new()
	add_child_autofree(npc)
	npc.global_position = Vector3(0.0, 0.0, 0.0)

	await get_tree().physics_frame
	var start_bone_pos: Vector3 = npc.bone_world_position(HumanoidActor.BONE_PELVIS)
	var tether: RopeTether = p.lasso.create_tether_between(
		car, car.global_position, npc, start_bone_pos, 1.5)
	assert_not_null(tether, "2-Punkt-Tether erzeugt")
	assert_eq(p.lasso.active_tethers.size(), 1, "Aktiver Tether in LassoSystem")

	# Auto faehrt deutlich weg -> Tether muss NPC in echten Ragdoll reissen & ziehen
	car.global_position = Vector3(14.0, 0.4, 0.0)
	for _f: int in 18:
		await get_tree().physics_frame

	assert_true(npc.ragdoll_active, "NPC wechselt durch Fahrzeug-Zug in echtes Ragdoll")
	assert_gt(npc.ragdoll_tether_count, 0, "Ragdoll-Tether-Sperre aktiv")
	var dragged_pos: Vector3 = npc.bone_world_position(HumanoidActor.BONE_PELVIS)
	assert_gt(dragged_pos.x - start_bone_pos.x, 0.25,
		"NPC-Ragdoll-Knochen wird real Richtung Auto gezogen")

	p.lasso.reel_all_tethers(0.2)
	assert_lt(tether.rest_length, 1.5, "Einziehen verkuerzt Ruhelaenge")
	var cleared: int = p.lasso.clear_all_tethers()
	assert_eq(cleared, 1, "clear_all_tethers loest Seil")
	assert_eq(npc.ragdoll_tether_count, 0, "Tether-Zaehler sauber freigegeben")


func test_playground_joints_and_gmod_sandbox_tool() -> void:
	var host := Node3D.new()
	add_child_autofree(host)
	var pg := PlaygroundBuilder.build_playground_into(host, Vector3.ZERO, 0.0, "Test")
	await get_tree().physics_frame

	assert_not_null(pg.get_node_or_null("SwingRig"), "Schaukel gebaut")
	assert_not_null(pg.get_node_or_null("SeesawRig"), "Wippe gebaut")
	assert_not_null(pg.get_node_or_null("CarouselRig"), "Karussell gebaut")
	assert_not_null(pg.get_node_or_null("BouncerPad"), "Trampolin-Bouncer gebaut")
	assert_not_null(pg.get_node_or_null("SlideTower"), "Rutsche gebaut")
	assert_gt(pg.find_children("*", "HingeJoint3D", true, false).size(), 3,
		"Mindestens 4 echte HingeJoint3D fuer Schaukel/Wippe/Karussell")

	var crate := PhysicsProp3D.new()
	add_child_autofree(crate)
	crate.mass = 15.0
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	crate.add_child(cs)
	crate.global_position = Vector3(-3.8, 0.85, 3.0)
	for _i: int in 14:
		await get_tree().physics_frame
	assert_gt(crate.linear_velocity.y, 2.0, "Bouncer katapultiert Props nach oben")

	var p := PlayerController.new()
	add_child_autofree(p)
	var tool := p.sandbox_tool
	assert_not_null(tool, "GmodSandboxTool am PlayerController")

	var prop := PhysicsProp3D.new()
	add_child_autofree(prop)
	prop.global_position = Vector3(0.0, 2.0, -5.0)
	var grab: Dictionary = tool.grab_node(prop)
	assert_true(bool(grab.get("ok", false)), "PhysGun greift Prop")
	var frz: Dictionary = tool.secondary_fire()
	assert_true(bool(frz.get("frozen", false)), "PhysGun-RMB friert Prop in der Luft ein")
	assert_true(prop.freeze, "Prop ist physikalisch eingefroren")

	var thr: Dictionary = tool.attach_thruster_to(crate, crate.global_position, Vector3.UP)
	assert_true(bool(thr.get("ok", false)), "Thruster an Prop angeheftet")
	assert_true(tool.toggle_thrusters(), "Thruster gezundet")

	var bal: Dictionary = tool.attach_balloon_to(crate, crate.global_position)
	assert_true(bool(bal.get("ok", false)), "Helium-Ballon angehaengt")
	var bal_area := bal["node"] as Area3D
	assert_true(bal_area.has_meta(&"apply_hit_proxy"), "Ballon ist abschiessbar")

	var trap: Dictionary = tool.spawn_bear_trap_at(Vector3(6.0, 0.0, 0.0))
	assert_true(bool(trap.get("ok", false)), "Baerenfalle gespawnt")
	var can: Dictionary = tool.spawn_cannon_at(Vector3(8.0, 0.0, 0.0))
	assert_true(bool(can.get("ok", false)), "Kanone gespawnt")
	var ball: RigidBody3D = tool.fire_cannon(p, can["node"] as Node3D)
	assert_not_null(ball, "Kanone feuert echte Kanonenkugel")
	assert_gt(ball.linear_velocity.length(), 20.0, "Kanonenkugel fliegt schnell")
	var toy: Dictionary = tool.spawn_toy_at("spiky_ball", Vector3(10.0, 0.0, 0.0))
	assert_true(bool(toy.get("ok", false)), "Sandbox-Toy SpikyBall gespawnt")
