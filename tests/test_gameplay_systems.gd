extends GutTest
## Zusatz-Abnahme: GameState, Carry-Physik, Missionssystem, Polizei-Eskalation.

var _world: Node3D
var _player: PlayerController


func before_each() -> void:
	GameState.reset_session()
	_world = Node3D.new()
	add_child_autofree(_world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300, 1, 300)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	_world.add_child(floor_body)
	_player = PlayerController.new()
	_world.add_child(_player)
	_player.global_position = Vector3(0, 1.1, 0)
	await get_tree().physics_frame


func after_each() -> void:
	GameState.reset_session()


func _make_prop(pos: Vector3, mass_value: float = 15.0) -> PhysicsProp3D:
	var prop := PhysicsProp3D.new()
	prop.mass = mass_value
	prop.material_hint = &"wood"
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 0.6, 0.6)
	mi.mesh = box
	prop.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.6, 0.6, 0.6)
	cs.shape = shape
	prop.add_child(cs)
	_world.add_child(prop)
	prop.global_position = pos
	return prop


# ------------------------------------------------------------------ GameState
func test_weapon_cycle_wraps() -> void:
	GameState.select_weapon(0)
	GameState.cycle_weapon(-1)
	assert_eq(GameState.weapon_index, GameState.WEAPONS.size() - 1, "Waffenrad laeuft rueckwaerts um")
	GameState.cycle_weapon(1)
	assert_eq(GameState.weapon_index, 0, "Waffenrad laeuft vorwaerts um")


func test_ammo_consumption() -> void:
	var before: int = int(GameState.WEAPONS[3]["ammo"])
	assert_true(GameState.consume_ammo("pistol", 1), "Pistole hat Munition")
	assert_eq(int(GameState.WEAPONS[3]["ammo"]), before - 1, "Munition wird verbraucht")
	assert_true(GameState.consume_ammo("fists", 1), "Nahkampf braucht keine Munition")


func test_wanted_level_clamped_and_decays() -> void:
	GameState.set_wanted(9)
	assert_eq(GameState.wanted_level, GameState.WANTED_MAX, "Fahndungslevel ist auf 5 begrenzt")
	GameState.wanted_decay_timer = 0.01
	GameState._process(0.02)
	assert_eq(GameState.wanted_level, GameState.WANTED_MAX - 1, "Fahndung sinkt nach Cooldown")


func test_money_spending() -> void:
	GameState.money = 100
	assert_false(GameState.try_spend(150), "Kein Kauf ohne Deckung")
	assert_eq(GameState.money, 100, "Guthaben unveraendert")
	assert_true(GameState.try_spend(60), "Kauf mit Deckung")
	assert_eq(GameState.money, 40, "Guthaben korrekt abgezogen")


# --------------------------------------------------------------- GravityCarry
func test_carry_component_grabs_and_throws() -> void:
	# Physikalischer Treffertest: Spieler schaut auf einen Prop, Raycast trifft.
	# (Der Kamera-SpringArm ist in Headless-Tests bewusst nicht Teil des Tests —
	#  getestet wird die Trage-/Wurfmechanik, nicht die Kamera-Positionierung.)
	# Erst warten, bis der Kamera-SpringArm seine Endposition erreicht hat,
	# dann Prop und Strahl aus DEMSELBEN (stabilen) Kamerazustand ableiten.
	for i in 4:
		await get_tree().physics_frame
	var cam: Camera3D = _player.get_camera()
	var origin: Vector3 = cam.global_position
	var forward: Vector3 = -cam.global_transform.basis.z
	var prop := _make_prop(origin + forward * 2.2)
	await get_tree().physics_frame
	var grabbed: bool = _player.carry.try_grab_along(origin, forward, 4.0)
	assert_true(grabbed, "Prop wird aufgehoben (Raycast trifft)")
	if not grabbed:
		return
	assert_true(_player.carry.is_holding(), "Carry haelt den Prop")
	assert_eq(prop.gravity_scale, 0.0, "Schwerkraft waehrend des Tragens aus")
	_player.carry.release(true)
	assert_false(_player.carry.is_holding(), "Prop wurde losgelassen")
	assert_eq(prop.gravity_scale, 1.0, "Schwerkraft wieder aktiv")
	await get_tree().physics_frame
	assert_gt(prop.linear_velocity.length(), 4.0,
		"Geworfener Prop hat Wurfgeschwindigkeit (%.2f m/s)" % prop.linear_velocity.length())


func test_carry_rejects_heavy_props() -> void:
	var cam: Camera3D = _player.get_camera()
	var heavy := _make_prop(cam.global_position + (-cam.global_transform.basis.z) * 2.5, 400.0)
	await get_tree().physics_frame
	assert_false(_player.carry.grab_prop(heavy), "Zu schwere Props koennen nicht getragen werden")
	assert_false(_player.carry.is_holding())


# ------------------------------------------------------------------ Missionen
func test_mission_progression() -> void:
	var sys := MissionSystem.new()
	add_child_autofree(sys)
	sys.setup(_player)
	assert_gt(sys.missions.size(), 0, "Missionen aus JSON geladen")
	var first: Dictionary = sys.available_missions()[0]
	assert_true(sys.start_mission(String(first["id"])), "Erste Mission startet")
	sys.report_event("kill_count", 1)
	sys.report_event("dismember_count", 2)
	assert_true(sys.active_mission.size() > 0 or sys.is_completed(String(first["id"])),
		"Mission bleibt aktiv oder ist abgeschlossen")


func test_mission_reward_pays_out() -> void:
	var sys := MissionSystem.new()
	add_child_autofree(sys)
	sys.setup(_player)
	var before: int = GameState.money
	var first: Dictionary = sys.available_missions()[0]
	sys.start_mission(String(first["id"]))
	_player.global_position = Vector3(float(first["target_pos"][0]), float(first["target_pos"][1]), float(first["target_pos"][2]))
	sys.tick(0.016)
	assert_true(sys.is_completed(String(first["id"])), "Zielerreichung schliesst die Mission ab")
	assert_gt(GameState.money, before, "Belohnung wurde ausgezahlt")


# -------------------------------------------------------------------- Polizei
func test_police_escalates_with_wanted_level() -> void:
	var pol := PoliceDirector.new()
	add_child_autofree(pol)
	pol.setup(_player)
	GameState.set_wanted(3)
	for i in 12:
		pol._process(0.5)
	assert_gt(pol.officer_count(), 0, "Beamte spawnen bei Fahndungslevel 3")
	assert_lte(pol.officer_count(), PoliceDirector.OFFICERS_PER_STAR[3], "Anzahl bleibt im Budget")
	GameState.set_wanted(0)
	pol._on_wanted_changed(0)
	assert_eq(pol.officer_count(), 0, "Bei Level 0 werden alle Einheiten abgezogen")
