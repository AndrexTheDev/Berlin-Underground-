extends GutTest
## Abnahme: Buerger laufen wirklich, Polizei laeuft statt zu teleportieren.
##
## Befund vorher: `humanoid_actor` setzte als Wanderziel
## `WorldBuilder.nearest_street_point(global_position)` — und die Funktion gab
## fuer Positionen, die schon auf der Strasse lagen, DIE EINGABE ZURUECK.
## Ziel = Standort, Distanz 0, Geschwindigkeit 0. Gemessen bewegte sich keiner
## der 18 Buerger ueber 3 Sekunden auch nur einen Meter (0,94 m = nur das
## Absacken auf den Boden).

var _world: Node3D


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)
	_add_ground()


func after_each() -> void:
	for n in get_tree().get_nodes_in_group(&"humanoids"):
		if is_instance_valid(n):
			n.queue_free()


func _add_ground() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600, 1, 600)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	_world.add_child(floor_body)


# ------------------------------------------------------------ WorldBuilder
func test_nearest_street_point_never_returns_the_input() -> void:
	# Punkt exakt auf einer Strassenmitte (Chunk-Kante).
	var on_street := Vector3(0.0, 0.0, 40.0)  # exakt auf einer Nord-Sued-Strasse
	var snapped: Vector3 = WorldBuilder.nearest_street_point(on_street)
	var planar: float = Vector2(snapped.x - on_street.x, snapped.z - on_street.z).length()
	assert_gt(planar, 0.5,
		"Punkt auf der Strasse: die Funktion darf nicht die Eingabe zurueckgeben")


func test_street_point_near_moves_away_from_the_actor() -> void:
	var here := Vector3(0.0, 0.0, 40.0)
	for i in 8:
		var target: Vector3 = WorldBuilder.street_point_near(here, 6.0, 18.0)
		var d: float = Vector2(target.x - here.x, target.z - here.z).length()
		assert_gte(d, 5.0, "Ziel liegt mindestens 5 m entfernt")
		assert_lte(d, 20.0, "Ziel liegt hoechstens 20 m entfernt")
		assert_true(WorldBuilder.is_street(target.x, target.z),
			"Ziel liegt auf dem Strassennetz")


func test_street_point_near_respects_direction() -> void:
	var here := Vector3(0.0, 0.0, 40.0)
	var target: Vector3 = WorldBuilder.street_point_near(here, 10.0, 10.0, Vector3(0, 0, -1))
	assert_lt(target.z, here.z, "Richtung -Z wird eingehalten")


# ------------------------------------------------------------------- NPCs
func _make_npc(pos: Vector3) -> HumanoidActor:
	var npc := HumanoidActor.new()
	_world.add_child(npc)
	npc.global_position = pos
	return npc


func _await_physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func test_citizen_walks_over_time() -> void:
	var npc: HumanoidActor = _make_npc(Vector3(0.0, 1.0, 40.0))
	await _await_physics(10)
	var start: Vector3 = npc.global_position
	await _await_physics(180)  # 3 s
	var walked: float = Vector2(npc.global_position.x - start.x,
		npc.global_position.z - start.z).length()
	assert_gt(walked, 2.0,
		"Buerger laeuft mindestens 2 m in 3 s (gemessen: %.2f m)" % walked)


func test_npc_walk_speed_is_used() -> void:
	var npc: HumanoidActor = _make_npc(Vector3(0.0, 1.0, 40.0))
	await _await_physics(10)
	npc.set_nav_direction(Vector3(0, 0, 1), 1.0)
	await _await_physics(60)
	var speed: float = Vector2(npc.get("velocity").x, npc.get("velocity").z).length()
	assert_almost_eq(speed, npc.walk_speed, 0.6,
		"Laufgeschwindigkeit entspricht walk_speed")
	npc.clear_nav_direction()


func test_nav_direction_overrides_wandering() -> void:
	var npc: HumanoidActor = _make_npc(Vector3(0.0, 1.0, 40.0))
	await _await_physics(10)
	assert_false(npc.has_nav_direction(), "Ohne Vorgabe wandert der NPC")
	npc.set_nav_direction(Vector3(1, 0, 0), 1.5)
	assert_true(npc.has_nav_direction())
	var before: Vector3 = npc.global_position
	await _await_physics(60)
	assert_gt(npc.global_position.x - before.x, 2.0, "NPC laeuft in +X")
	npc.clear_nav_direction()
	assert_false(npc.has_nav_direction(), "Richtung geloescht")


func test_police_closes_distance_without_teleporting() -> void:
	GameState.reset_session()
	var player := PlayerController.new()
	_world.add_child(player)
	player.global_position = Vector3(0, 1.0, 30.0)
	var director: PoliceDirector = PoliceDirector.new()
	_world.add_child(director)
	director.setup(player)
	GameState.set_wanted(3)
	await _await_physics(30)
	assert_eq(director.officer_count(), 4, "3 Sterne = 4 Beamte")
	var officer: HumanoidActor = director.officers[0]
	# Beamten in eine feste Position setzen, damit die Messung sauber ist.
	officer.global_position = Vector3(40.0, 1.0, 30.0)
	await _await_physics(2)
	var start_dist: float = officer.global_position.distance_to(player.global_position)
	var max_step: float = 0.0
	var prev: Vector3 = officer.global_position
	for i in 60:
		await get_tree().physics_frame
		if not is_instance_valid(officer):
			break
		max_step = maxf(max_step, officer.global_position.distance_to(prev))
		prev = officer.global_position
	var end_dist: float = officer.global_position.distance_to(player.global_position)
	assert_lt(end_dist, start_dist - 1.0, "Beamter kommt naeher (%.1f -> %.1f m)" % [start_dist, end_dist])
	assert_lt(max_step, 1.0,
		"kein Teleport: groesster Schritt %.2f m (frueher 0,23 m pro Frame durch Waende)" % max_step)
	director.reset()
	GameState.reset_session()


func test_actor_falling_into_the_void_is_recovered() -> void:
	# Ausserhalb des geladenen Chunk-Grids gibt es keinen Boden. Ein Buerger,
	# der dahin wandert, fiel gemessen 17 m tief und verschwand ohne Fehler.
	var npc: HumanoidActor = _make_npc(Vector3(0.0, 1.0, 40.0))
	await _await_physics(5)
	npc.global_position = Vector3(0.0, -30.0, 40.0)
	await _await_physics(3)
	assert_gt(npc.global_position.y, HumanoidActor.VOID_Y,
		"Actor wird aus dem Nichts zurueckgeholt (y = %.1f)" % npc.global_position.y)
	assert_true(npc.call("is_on_floor") or npc.global_position.y > 0.0,
		"steht wieder auf dem Boden")


func test_npc_spawn_distance_stays_inside_loaded_area() -> void:
	# Das geladene 3x3-Grid reicht ~225 m; NPCs duerfen nicht am Rand spawnen.
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child_autofree(main)
	for i in 60:
		await get_tree().process_frame
		if get_tree().get_nodes_in_group(&"humanoids").size() >= 18:
			break
	var player: Node3D = main.get("player")
	var too_far: int = 0
	for n in get_tree().get_nodes_in_group(&"humanoids"):
		if (n as Node3D).global_position.distance_to(player.global_position) > 160.0:
			too_far += 1
	assert_eq(too_far, 0, "kein Buerger spawnt weiter als 160 m entfernt")
	ChunkStreamer.reset()
	await get_tree().process_frame


func test_pedestrian_can_cross_the_bridge() -> void:
	# Bis 2.2 war die Brueckenkreuzung fuer Fussgaenger gesperrt, weil dort die
	# Fahrbahn fehlte (angeblich 12 m Fall). Gemessen war die Kollision flach
	# und die Bruecken selbst fehlten ganz. Seit 2.2 ist das Deck auf
	# Strassenhoehe begehbar — der Umweg am Ufer ist entfernt.
	# Die Bruecke liegt dort, wo eine ECHTE Nord-Sued-Achse den Fluss quert.
	# Frueher war -150 eine Chunkkante und damit automatisch eine Strasse; bei
	# 1:1 liegt die naechste Achse bei x = -160 (Rosenthaler Str.), und ein
	# Punkt 10 m daneben ist kein Deck mehr.
	var river_z: float = WorldBuilder.river_center_z(-160.0)
	var bridge_spot := Vector3(-160.0, 0.0, river_z)
	assert_true(WorldBuilder.is_on_bridge(bridge_spot.x, bridge_spot.z),
		"Testpunkt liegt wirklich auf einer Bruecke")
	# Ein Fussgaenger muss die Bruecke DER LAENGE NACH ueberqueren koennen: die
	# Fahrbahn ist hier durchgehend Deck, und kein Punkt auf der Achse liegt im
	# offenen Wasser. (Vorher wurde mit `street_point_near` gewuerfelt, das
	# bewusst 6-16 m seitlich ausweicht — bei einem 14 m breiten Deck landet
	# damit fast jedes Ziel neben der Bruecke, egal ob das Deck existiert.)
	var on_bridge: int = 0
	var im_wasser: int = 0
	var z: float = river_z - 80.0
	while z <= river_z + 80.0:
		if WorldBuilder.is_on_bridge(-160.0, z):
			on_bridge += 1
			if WorldBuilder.is_river_only(-160.0, z):
				im_wasser += 1
		z += 4.0
	assert_gt(on_bridge, 10,
		"die Bruecke deckt die ganze Flussbreite ab (%d Punkte auf dem Deck)" % on_bridge)
	assert_eq(im_wasser, 0, "auf dem Deck steht niemand im Wasser")
	# Und die Ziele, die ein Fussgaenger auf der Achse bekommt, liegen nie im
	# offenen Fluss.
	for i in 40:
		var target: Vector3 = WorldBuilder.street_point_near(bridge_spot, 6.0, 18.0)
		assert_false(WorldBuilder.is_river_only(target.x, target.z),
			"Fussgaengerziel liegt nie im offenen Fluss (%s)" % str(target))
