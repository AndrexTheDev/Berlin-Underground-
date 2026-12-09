extends GutTest
## Regressionstests fuer drei gemessene Fehler:
##   1. Jeder Schuss traf den Spieler selbst (Ray startete in der eigenen Kapsel).
##   2. Ein Schuss auf eine Wand erzeugte keinerlei Einschlag-Feedback.
##   3. Der KI-Verkehr spawnte praktisch nie (1 von 12 Versuchen im Radius).

var _world: Node3D
var _player: PlayerController


func before_each() -> void:
	GameState.reset_session()
	_world = Node3D.new()
	add_child_autofree(_world)
	_add_ground()
	# Ohne bind_world() findet der GorePool keine 3D-Szene (GUT hat keine
	# current_scene) und spawn_decal() bricht still ab — der Test waere gruen
	# ohne je einen Decal erzeugt zu haben.
	GorePool.bind_world(_world)
	_player = PlayerController.new()
	_world.add_child(_player)
	_player.global_position = Vector3(0, 0.05, 0)
	# Pistole statt Faeuste — _fire() mit "fists" macht Nahkampf, kein Raycast.
	GameState.select_weapon(3)
	await get_tree().physics_frame


func after_each() -> void:
	GameState.reset_session()


func _add_ground() -> void:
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


## Wand 10 m vor dem Spieler (Kamera blickt in -Z).
func _add_wall() -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 6, 1)
	cs.shape = box
	wall.add_child(cs)
	_world.add_child(wall)
	wall.global_position = Vector3(0, 2.0, -10.0)
	return wall


func test_shot_hits_wall_not_the_player() -> void:
	var wall: StaticBody3D = _add_wall()
	await get_tree().physics_frame
	_player.call("_fire")
	var ray: RayCast3D = _player.get("_shoot_ray") as RayCast3D
	assert_true(ray.is_colliding(), "Schuss trifft die Wand")
	var collider: Object = ray.get_collider()
	assert_ne(collider, _player, "Schuss darf den Spieler NICHT selbst treffen")
	assert_eq(collider, wall, "Schuss trifft die Wand")


func test_shot_on_wall_spawns_impact_decal() -> void:
	_add_wall()
	await get_tree().physics_frame
	var before: int = GorePool.total_decals_requested
	_player.call("_fire")
	assert_gt(GorePool.total_decals_requested, before,
		"Einschlag an der Fassade erzeugt eine Marke")
	assert_gt(GorePool.active_decals, 0, "Marke liegt im Decal-Pool")


func test_impact_mark_skipped_on_damageable_targets() -> void:
	var wall: StaticBody3D = _add_wall()
	await get_tree().physics_frame
	var before: int = GorePool.total_decals_requested
	_player.call("_spawn_impact_mark", Vector3(0, 2, -9.4), Vector3.BACK, wall)
	assert_gt(GorePool.total_decals_requested, before, "Wand bekommt eine Marke")
	before = GorePool.total_decals_requested
	var npc := HumanoidActor.new()
	_world.add_child(npc)
	_player.call("_spawn_impact_mark", Vector3(0, 1.2, -2), Vector3.BACK, npc)
	assert_eq(GorePool.total_decals_requested, before,
		"NPCs bekommen Bluteffekte, keine Staubmarke")


func test_traffic_spawns_near_player() -> void:
	var traffic := TrafficManager.new()
	_world.add_child(traffic)
	traffic.setup(_player)
	await get_tree().physics_frame
	for i in 6:
		traffic.call("_spawn_one")
	assert_gte(traffic.get_active_count(), 5,
		"Mindestens 5 von 6 Spawn-Versuchen treffen das Spawn-Fenster")
	for v: VehicleController in traffic.active_vehicles:
		var d: float = v.global_position.distance_to(_player.global_position)
		assert_gte(d, 15.0, "Fahrzeug spawnt nicht vor der Nase")
		assert_lte(d, TrafficManager.SPAWN_RADIUS, "Fahrzeug spawnt im Spawn-Radius")
	traffic.reset()


func test_traffic_spawn_cache_rebuilds_after_player_moves() -> void:
	var traffic := TrafficManager.new()
	_world.add_child(traffic)
	traffic.setup(_player)
	await get_tree().physics_frame
	traffic.call("_spawn_one")
	var origin: Vector3 = traffic.get("_spawn_points_origin") as Vector3
	_player.global_position = origin + Vector3(120, 0, 0)
	var before: int = traffic.get_active_count()
	traffic.call("_spawn_one")
	var moved_origin: Vector3 = traffic.get("_spawn_points_origin") as Vector3
	assert_ne(origin, moved_origin, "Cache wird nach Spielerbewegung neu gebaut")
	assert_eq(traffic.get_active_count(), before + 1, "Zweites Fahrzeug spawnt")
	var fresh: VehicleController = traffic.active_vehicles[traffic.active_vehicles.size() - 1]
	assert_lte(fresh.global_position.distance_to(_player.global_position),
		TrafficManager.SPAWN_RADIUS, "Neuer Spawn liegt um die neue Position")
	assert_gte(fresh.global_position.distance_to(_player.global_position), 15.0,
		"Neuer Spawn nicht direkt auf dem Spieler")
	traffic.reset()


func test_traffic_does_not_spawn_on_a_pedestrian() -> void:
	# Buerger laufen auf denselben Strassenpunkten, auf denen Fahrzeuge spawnen.
	# Vorher stand ein Auto im Extremfall auf einem Koerper und die Depenetration
	# schob ihn meterweit weg (gemessen: 169 m).
	var traffic := TrafficManager.new()
	_world.add_child(traffic)
	traffic.setup(_player)
	await get_tree().physics_frame
	traffic.call("_spawn_one")
	assert_gt(traffic.get_active_count(), 0, "Erstes Fahrzeug spawnt")
	var spawn: Vector3 = traffic.active_vehicles[0].global_position
	# Buerger genau auf den naechsten Spawnpunkt der Route stellen.
	var bystander := HumanoidActor.new()
	_world.add_child(bystander)
	bystander.global_position = spawn
	assert_true(traffic.call("_spawn_is_occupied", spawn),
		"Belegter Spawnpunkt wird erkannt")
	bystander.queue_free()
	traffic.reset()
