extends GutTest
## Abnahme: brennbare Benzin-/Alkoholspur.
##
## Gemessen (Debug-Lauf): 20 Segmente auf 10 m, Ausbreitung 6,0 m/s (ein
## Segment à 0,5 m alle 0,083 s), Brenndauer 8 s, Flammen als MultiMesh
## (1 Draw Call, kein GPUParticles3D — der Compatibility-Renderer kann das
## nicht, die Tests laufen aber mit beiden).

const FIRE := "res://scripts/combat/fire_system.gd"

var _world: Node3D
var _mover: Node3D
var _fire: FireSystem


func before_each() -> void:
	GameState.reset_session()
	_world = Node3D.new()
	add_child_autofree(_world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	_world.add_child(floor_body)
	GorePool.bind_world(_world)
	# Neutraler "Spieler": ein Node3D. Der echte PlayerController wertet in
	# `_process` Tastendruecke aus und stoppt die Spur, sobald "lay_fuel" nicht
	# gedrueckt ist — im Test waere das immer sofort.
	_mover = Node3D.new()
	_world.add_child(_mover)
	_mover.global_position = Vector3(0, 0.05, 0)
	_fire = FireSystem.new()
	_world.add_child(_fire)
	_fire.setup(_mover)
	# `_process` BLEIBT an: es treibt Flammen, Brenndauer und Abbrand. Nur das
	# Legen der Spur wird vom Test ueber `tick()` gesteuert (sonst haengt es an
	# der Tastenabfrage des echten Spielers).
	await get_tree().physics_frame


func after_each() -> void:
	GameState.reset_session()


## Laeuft in 0,5-m-Schritten geradeaus und legt dabei die Spur.
func _lay_straight(count: int) -> void:
	_fire.start_trail()
	for i in count:
		_mover.global_position += Vector3(0, 0, 0.5)
		_fire.tick(1.0 / 60.0)
		await get_tree().process_frame


## Wartet, bis SECONDS Engine-Zeit vergangen sind. Eine feste Frame-Zahl waere
## ein Flake: der Headless-Testlauf rendert ~7x langsamer als Echtzeit, dafuer
## ist `delta` gross (gemessen 0,008 s pro Frame ueber 120 Frames).
func _wait_engine_seconds(seconds: float) -> void:
	var t: float = 0.0
	while t < seconds:
		t += get_process_delta_time()
		await get_tree().process_frame


## Laesst die Spur brennen, bis sie aus ist. Gibt die Engine-Zeit zurueck.
func _burn_out(max_seconds: float = 40.0) -> float:
	var t: float = 0.0
	while _fire.trail_active and t < max_seconds:
		t += get_process_delta_time()
		await get_tree().process_frame
	return t


func test_trail_is_laid_in_half_metre_segments() -> void:
	await _lay_straight(20)
	assert_eq(_fire.segment_count(), 20, "20 Schritte à 0,5 m = 20 Segmente")
	var pos: Array[Vector3] = _fire.segment_positions()
	assert_almost_eq(pos[0].distance_to(pos[1]), 0.5, 0.05, "Segmentabstand 0,5 m")
	assert_almost_eq(pos[0].z, 0.5, 0.1, "Erstes Segment liegt vor dem Startpunkt")
	assert_almost_eq(pos[19].z, 10.0, 0.2, "Letztes Segment nach 10 m")


func test_trail_segments_stay_on_the_ground() -> void:
	await _lay_straight(10)
	for p: Vector3 in _fire.segment_positions():
		assert_lt(absf(p.y), 0.1, "Segment liegt auf dem Boden (y = %.3f)" % p.y)


func test_trail_ring_buffer_is_capped_at_forty_segments() -> void:
	_fire.start_trail()
	_fire.refill(100.0)
	for i in 60:
		_mover.global_position += Vector3(0, 0, 0.5)
		_fire.tick(1.0 / 60.0)
		await get_tree().process_frame
	assert_eq(_fire.segment_count(), 40,
		"Der Ringpuffer bleibt bei 40 Segmenten (fester Speicher)")
	assert_gt(_fire.total_segments_laid, 40, "Gelegt wurden trotzdem mehr")


func test_fuel_runs_out_after_the_canister_range() -> void:
	_fire.start_trail()
	assert_almost_eq(_fire.fuel_left(), 14.0, 0.01, "Kanister reicht 14 m")
	for i in 40:
		_mover.global_position += Vector3(0, 0, 0.5)
		_fire.tick(1.0 / 60.0)
		await get_tree().process_frame
	assert_almost_eq(_fire.fuel_left(), 0.0, 1.2, "Nach ~14 m ist der Kanister leer")
	assert_false(_fire.is_laying(), "Ohne Sprit wird nicht weiter gelegt")


func test_ignition_spreads_along_the_trail_at_six_metres_per_second() -> void:
	await _lay_straight(20)
	assert_true(_fire.ignite_nearest(), "Die Spur laesst sich anzuenden")
	assert_eq(_fire.burning_count(), 1, "Zuerst brennt genau ein Segment")
	# Nach 1 s muessen 6 m / 0,5 m = 12 Segmente erreicht sein. Gezuendet wurde
	# das Segment am naechsten zum Spieler (Index 19, Spur-Ende) -> das Feuer
	# laeuft nur rueckwaerts, also bis Index 19 - 12 = 7.
	await _wait_engine_seconds(1.0)
	var burning: int = _fire.burning_count()
	assert_between(burning, 11, 14,
		"Nach 1 s brennen ~12 Segmente (6 m/s bei 0,5 m Abstand), gemessen %d" % burning)


func test_fire_reaches_the_far_end_and_goes_out() -> void:
	await _lay_straight(20)
	_fire.ignite_at(0)
	var elapsed: float = await _burn_out()
	assert_false(_fire.trail_active, "Die Spur brennt vollstaendig ab und wird freigegeben")
	# 10 m / 6 m/s ~ 1,7 s Ausbreitung + 8 s Brenndauer des letzten Segments.
	assert_between(elapsed, 8.0, 13.0, "Gesamtdauer passt zu Ausbreitung + Brenndauer (%.1f s)" % elapsed)


func test_flames_are_a_multimesh_not_particles() -> void:
	await _lay_straight(6)
	_fire.ignite_at(0)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_gt(_fire.flame_instance_count(), 0, "Flammen werden gezeichnet")
	assert_eq(_world.find_children("*", "GPUParticles3D", true, false).size(), 0,
		"Kein GPUParticles3D (im Compatibility-Renderer nicht verfuegbar)")
	assert_eq(_world.find_children("*", "CPUParticles3D", true, false).size(), 0,
		"Auch keine Partikel-Notloesung: ein MultiMesh reicht")
	assert_eq(_world.find_children("*", "MultiMeshInstance3D", true, false).size(), 2,
		"Zwei MultiMeshes (Fluessigkeit + Flammen) = zwei Draw Calls fuer 40 Segmente")


func test_flammable_prop_catches_fire_and_takes_damage() -> void:
	await _lay_straight(6)
	var prop := _make_prop(Vector3(0, 0.4, 2.0), &"wood")
	var ignited: Array = []
	_fire.prop_caught_fire.connect(func(p: Node3D) -> void: ignited.append(p))
	_fire.ignite_at(0)
	# Das Feuer braucht Zeit, den Prop zu erreichen (Ausbreitung + Schadens-Takt).
	await _wait_engine_seconds(3.0)
	assert_eq(ignited.size(), 1, "Die Holzkiste faengt Feuer")
	assert_eq(ignited[0], prop, "Genau die Kiste auf der Spur")
	# `PhysicsProp3D` hat keine eigenen HP — gezaehlt wird, was das System ueber
	# die vorhandene `apply_hit`-Schnittstelle ausgegeben hat.
	assert_gt(_fire.total_damage_events, 0,
		"Der Prop bekommt Schaden ueber apply_hit (%d Ereignisse)" % _fire.total_damage_events)


func test_fire_damages_an_actor_over_time() -> void:
	await _lay_straight(6)
	var actor := HumanoidActor.new()
	_world.add_child(actor)
	actor.global_position = Vector3(0, 0.05, 2.0)
	await get_tree().physics_frame
	var health_before: float = actor.health
	_fire.ignite_at(0)
	await _wait_engine_seconds(3.0)
	assert_lt(actor.health, health_before,
		"Ein NPC im Feuer nimmt Schaden (%.0f -> %.0f) ueber apply_hit" % [health_before, actor.health])


func test_non_flammable_prop_does_not_catch_fire() -> void:
	await _lay_straight(6)
	var prop := _make_prop(Vector3(0, 0.4, 2.0), &"metal")
	var ignited: Array = []
	_fire.prop_caught_fire.connect(func(p: Node3D) -> void: ignited.append(p))
	_fire.ignite_at(0)
	await _wait_engine_seconds(3.0)
	assert_eq(ignited.size(), 0, "Ein Metallfass auf der Spur faengt kein Feuer")


func test_explosive_barrel_detonates() -> void:
	await _lay_straight(6)
	var barrel: PhysicsProp3D = _make_prop(Vector3(0, 0.4, 2.0), &"metal")
	barrel.explosive = true
	barrel.prop_id = &"barrel"
	_fire.ignite_at(0)
	await _wait_engine_seconds(3.0)
	assert_false(is_instance_valid(barrel) and not barrel.is_queued_for_deletion(),
		"Ein brennendes Fass detoniert ueber den vorhandenen _explode()-Pfad")


func test_fire_escalates_wanted_only_with_police_nearby() -> void:
	await _lay_straight(6)
	var officer := HumanoidActor.new()
	_world.add_child(officer)
	officer.global_position = Vector3(0, 0.05, 3.0)
	# Der Beamte muss ein `apply_hit`-Ziel sein, sonst loest das Feuer gar keinen
	# Schaden aus — und ohne Schaden auch keine Fahndung.
	officer.add_to_group(&"police_officers")
	await get_tree().physics_frame
	assert_eq(GameState.wanted_level, 0, "Vorbedingung: keine Fahndung")
	_fire.ignite_at(0)
	await _wait_engine_seconds(3.0)
	# Genau ein Stern durch das Feuer. Der Beamte schiesst zurueck (er steht im
	# Feuer) und die Polizei eskaliert bei eigenem Schaden — deshalb wird die
	# Fahndung VOR dem Antwortfeuer gemessen: `_wanted_granted` ist das Signal
	# des Feuers selbst.
	assert_true(bool(_fire.get("_wanted_granted")),
		"Das Feuer selbst hat die Fahndung ausgeloest (Zeuge in der Naehe)")
	assert_gte(GameState.wanted_level, 1, "Fahndungsstufe ist gestiegen")


func test_no_wanted_without_witnesses() -> void:
	await _lay_straight(6)
	_fire.ignite_at(0)
	await _wait_engine_seconds(3.0)
	assert_eq(GameState.wanted_level, 0,
		"Ohne Polizei in der Naehe keine Fahndung fuer ein Feuer im Nichts")


func test_second_trail_is_refused_while_one_is_burning() -> void:
	await _lay_straight(6)
	_fire.ignite_at(0)
	assert_false(_fire.start_trail(), "Waehrend des Brandes wird keine zweite Spur gelegt")
	await _burn_out()
	assert_false(_fire.trail_active, "Vorbedingung: die Spur ist abgebrannt")
	assert_true(_fire.start_trail(), "Nach dem Abbrennen geht es wieder")


func _make_prop(pos: Vector3, hint: StringName) -> PhysicsProp3D:
	var prop := PhysicsProp3D.new()
	prop.material_hint = hint
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.7, 0.7, 0.7)
	mi.mesh = box
	prop.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.7, 0.7, 0.7)
	cs.shape = shape
	prop.add_child(cs)
	_world.add_child(prop)
	prop.global_position = pos
	prop.freeze = true
	return prop



# ------------------------------------------------------ Kanister als Nachschub
func test_prop_has_hit_interface_for_fire_damage() -> void:
	# Die Roadmap versprach "vorhandene apply_hit-Schnittstelle" — Props hatten
	# sie NICHT. Ein Holzstuhl auf der Benzinspur war damit immun.
	var prop := _make_prop(Vector3(0, 0.4, 0.0), &"wood")
	assert_true(prop.has_method("apply_hit"), "Props haben jetzt apply_hit")
	var before: float = prop.health_fraction()
	prop.call("apply_hit", {"damage": 10.0, "position": prop.global_position, "direction": Vector3.UP})
	assert_lt(prop.health_fraction(), before, "Schaden senkt den Strukturzustand")
	prop.call("apply_hit", {"damage": 10000.0, "position": prop.global_position, "direction": Vector3.UP})
	assert_true(prop.is_queued_for_deletion(), "Genug Schaden zerlegt den Prop")


func test_player_canister_pickup_refills_fuel() -> void:
	var player := PlayerController.new()
	_world.add_child(player)
	player.global_position = Vector3(0, 0.05, 0)
	await get_tree().physics_frame
	assert_eq(int(player.get("fuel_canisters")), 0, "Vorbedingung: kein Kanister")
	var prop := _make_prop(Vector3(0, 0.4, -2.0), &"metal")
	prop.prop_id = &"canister"
	prop.set_meta(&"on_interact", func(who: Node3D) -> void: who.call("pickup_canister"))
	await get_tree().physics_frame
	# Ueber die echte Interakt-Schnittstelle des Props aufheben.
	prop.call("on_interact", player)
	assert_eq(int(player.get("fuel_canisters")), 1,
		"E auf den Kanister fuellt den Vorrat fuer die brennbare Spur")
