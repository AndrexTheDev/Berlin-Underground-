extends GutTest
## Abnahme 2.2: Bruecken-Kreuzungen begehbar, Fluss ein echter Fluss.
##
## Befund VOR diesem Test (gemessen, nicht vermutet):
##   * `WorldBuilder.ground_height()` behauptete im Fluss -1,20 m und auf
##     Bruecken +1,60 m. Die Kollision war eine flache 150x150-Platte bei y = 0:
##     34 969 Raycasts ueber die ganze Karte trafen IMMER 0,00 m. Es gab weder
##     Wasser noch Bruecken — und an der Brueckenmitte stand man auf Luft.
##   * Im GLB fehlten Wasser und Deck ganz (0 von 0 Meshes).
##   * Die 1,6-m-Deckkante war ausserdem nicht ueberwindbar: player blieb bei
##     z = -430 stehen (Sprung aus dem Stand schafft 0,81 m).
##
## Der Test haelt die Kette "ground_height() == Kollision == Mesh" fest.

const ChunkAssets := preload("res://tests/chunk_assets.gd")
## NICHT als Zahl dupliziert: `CHUNK_SIZE` stand hier als 150,0 und lief nach
## dem 1:1-Umbau (250 m) still auseinander. Die Kollision deckte dann nur 60 %
## der Kachel ab, und der Fluss lag ausserhalb (gemessen: -999 = kein Treffer).
const CHUNK: float = WorldBuilder.CHUNK_SIZE

var _world: Node3D = null


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)


func _load_grid(center: Vector2i, radius: int) -> void:
	for cy in range(center.y - radius, center.y + radius + 1):
		for cx in range(center.x - radius, center.x + radius + 1):
			var path: String = "res://worlds/chunks/chunk_%d_%d.glb" % [cx, cy]
			if not ResourceLoader.exists(path):
				continue
			var inst: Node3D = (load(path) as PackedScene).instantiate() as Node3D
			_world.add_child(inst)
			var origin: Vector3 = WorldBuilder.chunk_to_world(cx, cy)
			inst.position = origin
			ChunkCollision.attach(inst, CHUNK, Vector2(origin.x, origin.z))
	await get_tree().physics_frame
	await get_tree().physics_frame


func _ground_y(x: float, z: float) -> float:
	var space: PhysicsDirectSpaceState3D = _world.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 40.0, z), Vector3(x, -40.0, z))
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return -999.0
	return (hit["position"] as Vector3).y


func test_river_is_water_and_not_a_floor() -> void:
	if not ChunkAssets.ready(self):
		return
	# Flussmitte abseits jeder Strasse: dort muss Wasser sein, kein Boden.
	var x: float = -120.0
	var z: float = WorldBuilder.river_center_z(x)
	assert_true(WorldBuilder.is_river(x, z), "Testpunkt liegt im Fluss")
	assert_false(WorldBuilder.is_on_bridge(x, z), "und abseits der Bruecke")
	_load_grid(WorldBuilder.world_to_chunk(Vector3(x, 0, z)), 1)
	var y: float = _ground_y(x, z)
	assert_almost_eq(y, WorldBuilder.WATER_Y, 0.2,
		"man steht im Fluss auf %.2f m (Wasser), nicht auf 0,00 m" % y)


func test_bridge_deck_is_walkable_end_to_end() -> void:
	if not ChunkAssets.ready(self):
		return
	var x: float = -150.0
	var z_center: float = WorldBuilder.river_center_z(x)
	_load_grid(WorldBuilder.world_to_chunk(Vector3(x, 0, z_center)), 1)
	# Von Ufer zu Ufer in 1-m-Schritten: jeder Punkt ueber Wasser muss Deck sein.
	var z: float = z_center - 40.0
	var gaps: int = 0
	var max_step: float = 0.0
	var previous: float = _ground_y(x, z)
	while z <= z_center + 40.0:
		var y: float = _ground_y(x, z)
		if y < -900.0:
			gaps += 1
		elif WorldBuilder.is_river(x, z) and not WorldBuilder.is_on_bridge(x, z):
			if absf(y - WorldBuilder.WATER_Y) > 0.2:
				gaps += 1
		max_step = maxf(max_step, absf(y - previous))
		previous = y
		z += 1.0
	assert_eq(gaps, 0, "keine Luecke auf dem Weg ueber den Fluss")
	assert_lt(max_step, 0.5, "keine Stufe groesser 0,5 m (groesste: %.2f m)" % max_step)


func test_ground_height_matches_the_collision() -> void:
	if not ChunkAssets.ready(self):
		return
	# Die zentrale Zusicherung: was `ground_height()` sagt, trifft der Raycast.
	var x: float = -150.0
	var z_center: float = WorldBuilder.river_center_z(x)
	_load_grid(WorldBuilder.world_to_chunk(Vector3(x, 0, z_center)), 1)
	var worst: float = 0.0
	var worst_at: Vector3 = Vector3.ZERO
	var z: float = z_center - 60.0
	while z <= z_center + 60.0:
		var y: float = _ground_y(x, z)
		var want: float = WorldBuilder.ground_height(x, z)
		if y > -900.0:
			var diff: float = absf(y - want)
			if diff > worst:
				worst = diff
				worst_at = Vector3(x, y, z)
		z += 2.0
	assert_lt(worst, 0.25,
		"Kollision weicht hoechstens 0,25 m von ground_height() ab (gemessen %.2f m bei %s)"
			% [worst, str(worst_at)])


func test_bridge_meshes_exist_in_the_baked_chunk() -> void:
	if not ChunkAssets.ready(self):
		return
	# Die Bruecke ist nicht nur Kollision, sondern auch sichtbar.
	var x: float = -150.0
	var cc: Vector2i = WorldBuilder.world_to_chunk(Vector3(x, 0, WorldBuilder.river_center_z(x)))
	var path: String = "res://worlds/chunks/chunk_%d_%d.glb" % [cc.x, cc.y]
	assert_true(ResourceLoader.exists(path), "Chunk-GLB existiert")
	var inst: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	add_child_autofree(inst)
	var names: Array = ChunkCollision.collect_meshes(inst).map(func(m: MeshInstance3D) -> String:
		return String(m.name))
	var bridges: Array = names.filter(func(n: String) -> bool: return n.begins_with("Bridge"))
	var water: Array = names.filter(func(n: String) -> bool: return n.begins_with("Water"))
	assert_gt(bridges.size(), 0, "Brueckendeck ist im GLB (%s)" % str(bridges))
	assert_gt(water.size(), 0, "Wasserflaeche ist im GLB")
	# Und zwar an der Teststelle, nicht 75 m daneben. Die Node-Position ist 0,0
	# (die Vertices tragen die Koordinaten), deshalb wird die AABB gemessen.
	#
	# Gemessen wird das UEBERDECKEN, nicht die Deckmitte: die Deckmitte liegt
	# per Konstruktion bei `line ± bridge_half_width()` (das Deck ist 21 m breit
	# und deckt die Fahrbahn symmetrisch), und ein Vergleich der Mitte mit der
	# Achse war um genau diese halbe Breite daneben (gemessen: Deckmitte -160,0
	# bei Testpunkt -150,0 -> 10 m "Fehler", der keiner war).
	var origin: Vector3 = WorldBuilder.chunk_to_world(cc.x, cc.y)
	var found: bool = false
	for m: MeshInstance3D in ChunkCollision.collect_meshes(inst):
		if not String(m.name).begins_with("Bridge_X"):
			continue
		var aabb: AABB = m.mesh.get_aabb()
		if origin.x + aabb.position.x <= x and x <= origin.x + aabb.end.x:
			found = true
	assert_true(found, "das Deck deckt die Strasse x = %.0f ab" % x)
