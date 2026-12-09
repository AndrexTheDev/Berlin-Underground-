extends GutTest
## Abnahme: Postal-2-Mechanik "Pinkeln".
##
## Gemessen (Debug-Lauf): Strahl 6,0 s in Engine-Zeit = 2,5 s nominal (der
## Headless-Lauf rendert langsamer, die Dauer haengt an `delta`), 6 Pfuetzen
## ueber den vorhandenen 50er-Decal-Ring, Fahndung +1 in der Oeffentlichkeit,
## kein zweiter Stern innerhalb der Sperrzeit.

const URINATION := "res://scripts/actors/urination_system.gd"

var _world: Node3D
var _player: PlayerController


func before_each() -> void:
	GameState.reset_session()
	_world = Node3D.new()
	add_child_autofree(_world)
	_add_floor()
	GorePool.bind_world(_world)
	_player = PlayerController.new()
	_world.add_child(_player)
	# Mitten auf der Strasse im Startsektor: das gilt als oeffentlich.
	_player.global_position = Vector3(0, 0.05, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame


func after_each() -> void:
	GameState.reset_session()


func _add_floor() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	_world.add_child(floor_body)


func _system() -> UrinationSystem:
	return _player.get("urination") as UrinationSystem


## Laeuft, bis der Strahl fertig ist; gibt die vergangene Engine-Zeit zurueck.
func _run_beam(max_seconds: float = 30.0) -> float:
	var elapsed: float = 0.0
	while _system().active and elapsed < max_seconds:
		elapsed += get_process_delta_time()
		await get_tree().process_frame
	return elapsed


func test_beam_finishes_after_the_nominal_duration() -> void:
	var u: UrinationSystem = _system()
	assert_true(u.try_start(), "Strahl startet auf freiem Boden")
	assert_true(u.active, "System meldet aktiven Strahl")
	var elapsed: float = await _run_beam()
	assert_false(u.active, "Strahl endet von allein")
	# Toleranz, weil die Messung in Frames laeuft: 2,5 s nominal, gemessen 2,36
	# bis 2,6 je nach Frame-Zeit im Headless-Lauf.
	assert_between(elapsed, 2.2, 3.2,
		"Strahldauer entspricht der nominalen Dauer (%.2f s)" % elapsed)


func test_beam_stops_at_the_first_obstacle() -> void:
	var u: UrinationSystem = _system()
	# Wand 1,2 m vor dem Spieler: der Strahl darf nicht durch sie hindurch.
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 6, 0.4)
	cs.shape = box
	wall.add_child(cs)
	_world.add_child(wall)
	# Der Strahl faellt mit ~29 Grad nach unten (y = 0,95 - z*0,476). Eine Wand
	# direkt davor (z = -0,7) wird auf y ~0,62 getroffen; steht sie erst bei
	# z = -1,4, liegt der Treffer bei y ~0,29 und der Test misst den BODEN.
	wall.global_position = Vector3(0, 1.2, -0.7)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(u.try_start(), "Strahl startet vor der Wand")
	var hit: Vector3 = u.get("_hit_point") as Vector3
	assert_lt(hit.z, 0.0, "Trefferpunkt liegt vor dem Spieler")
	assert_gt(hit.y, 0.3, "Der Strahl trifft die WAND, nicht den Boden dahinter (y=%.2f)" % hit.y)
	u.cancel()


func test_puddle_uses_the_existing_decal_ring_without_node_growth() -> void:
	var u: UrinationSystem = _system()
	var before: int = GorePool.active_decals
	u.try_start()
	await _run_beam()
	var after: int = GorePool.active_decals
	assert_gt(u.puddle_count(), 1, "Waehrend des Strahls entstehen mehrere Pfuetzen-Stufen")
	assert_gt(after, before, "Die Pfuetze liegt im Decal-Pool (%d -> %d)" % [before, after])
	assert_lte(after, 50, "Der Ring-Buffer bleibt bei maximal 50 Decals")
	# Keine Blutfarbe: der Tint ist gelb, nicht rot.
	var nodes: Array[Node] = _world.find_children("*", "MeshInstance3D", true, false)
	var found_yellow: bool = false
	for n: Node in nodes:
		var mat := (n as MeshInstance3D).material_override as ShaderMaterial
		if mat == null:
			continue
		var tint: Variant = mat.get_shader_parameter(&"tint")
		if tint is Color and (tint as Color).g > (tint as Color).b:
			var c: Color = tint
			if c.r > 0.5 and c.g > 0.5 and c.b < 0.5:
				found_yellow = true
	assert_true(found_yellow, "Pfuetze hat einen eigenen (gelblichen) Tint, keine Blutfarbe")


func test_public_urination_grants_one_wanted_star() -> void:
	var u: UrinationSystem = _system()
	assert_eq(GameState.wanted_level, 0, "Vorbedingung: keine Fahndung")
	u.try_start()
	await _run_beam()
	assert_true(u.is_public_position(), "Position an der Strasse gilt als oeffentlich")
	assert_eq(GameState.wanted_level, 1, "Einmal in der Oeffentlichkeit = +1 Fahndungsstern")


func test_wanted_is_rate_limited_within_the_cooldown() -> void:
	var u: UrinationSystem = _system()
	u.try_start()
	await _run_beam()
	assert_eq(GameState.wanted_level, 1, "Erster Stern")
	# Zweiter Strahl sofort danach: kein zweiter Stern (Sperrzeit 60 s).
	u.try_start()
	await _run_beam()
	assert_eq(GameState.wanted_level, 1,
		"Zweiter Strahl innerhalb der Sperrzeit gibt KEINEN weiteren Stern")
	assert_eq(u.total_wanted_grants, 1, "Nur ein Stern insgesamt vergeben")
	assert_gt(u.cooldown_left(), 0.0, "Sperrzeit laeuft")


func test_park_is_not_a_public_offense() -> void:
	var u: UrinationSystem = _system()
	# Ein echter Park aus `data/parks.json` — bei 1:1 sind die Parkflaechen
	# echte Polygone, keine zwei 150-m-Chunks mehr. Der Görli liegt bei
	# (1522, 2785); (1, 7) ist laengst eine Wohnstrasse.
	var park: Vector3 = Vector3(1522.0, 0.0, 2785.0)
	assert_true(WorldBuilder.is_park_at(park.x, park.z), "Vorbedingung: das ist der Park")
	_player.global_position = Vector3(park.x, 0.05, park.z)
	await get_tree().physics_frame
	await get_tree().physics_frame
	u.try_start()
	await _run_beam()
	assert_false(u.is_public_position(), "Im Park gilt es nicht als oeffentlich")
	assert_eq(GameState.wanted_level, 0, "Im Park keine Fahndung")


func test_outside_the_city_is_not_a_public_offense() -> void:
	var u: UrinationSystem = _system()
	# Ausserhalb der Stadt heisst bei 1:1 ausserhalb der Berliner Grenze, nicht
	# "jenseits der 750-m-Kante der alten 1,5-km-Welt". Brandenburg noerdlich
	# von Berlin (z = -30 000) ist weit draussen und trotzdem im Raster.
	var draussen := Vector2(0.0, -30000.0)
	_player.global_position = Vector3(draussen.x, 0.05, draussen.y)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_false(BerlinGeo.inside_city(draussen.x, draussen.y),
		"Vorbedingung: ausserhalb der Stadtgrenze")
	u.try_start()
	await _run_beam()
	assert_eq(GameState.wanted_level, 0, "Ohne Zeugen draussen keine Fahndung")


func test_nearby_npc_reacts_with_a_comment() -> void:
	var u: UrinationSystem = _system()
	var actor := HumanoidActor.new()
	_world.add_child(actor)
	actor.global_position = Vector3(3.0, 0.05, 0.0)
	await get_tree().physics_frame
	var reacted: Array = []
	u.witness_reacted.connect(func(a: Node3D) -> void: reacted.append(a))
	u.try_start()
	await _run_beam()
	assert_gt(u.last_witnesses, 0, "Ein NPC in 3 m Entfernung ist Zeuge")
	assert_eq(reacted.size(), u.last_witnesses,
		"Jeder Zeuge loest genau eine Reaktion aus (kein neues Dialogsystem)")


func test_entering_a_vehicle_cancels_the_beam() -> void:
	var u: UrinationSystem = _system()
	assert_true(u.try_start(), "Strahl laeuft")
	var vehicle := Node3D.new()
	_world.add_child(vehicle)
	_player.call("enter_vehicle", vehicle)
	assert_false(u.active, "Einsteigen bricht den Strahl ab (im Auto pinkelt man nicht)")
	_player.call("exit_vehicle")
	await get_tree().physics_frame


func test_damage_cancels_the_beam() -> void:
	var u: UrinationSystem = _system()
	assert_true(u.try_start(), "Strahl laeuft")
	_player.call("apply_hit", {"damage": 5.0, "position": Vector3.ZERO, "direction": Vector3.FORWARD})
	assert_false(u.active, "Ein Treffer unterbricht den Strahl")
