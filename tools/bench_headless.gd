extends Node
## Headless-Benchmark: misst die CPU-Kosten der Welt-Pipeline ohne GPU.
##
## Aufruf:
##   godot --headless --path . res://scenes/bench.tscn
## (Als Szene, nicht per -s: nur als Szenen-Node sind die Autoloads
##  GameState/ChunkStreamer/GorePool/AudioDirector/WorldBuilder verfuegbar.)
## Ergebnis: build/test-results/bench.log (und stdout).
##
## Gemessen wird, was auf einem iGPU/8-GB-Laptop den Unterschied macht:
##   * Kosten der Chunk-Generierung (MultiMesh + Kollision) pro Kachel
##   * Node-Zahl im steady-state 3x3-Grid
##   * Kosten von 100 Dismemberment-Ereignissen (Gore-Pool)
##   * Kosten von 10 Ragdolls über 3 Sekunden
##   * Physik-Tick-Dauer bei N aktiven RigidBodies

const MAIN_SCENE := "res://scenes/main.tscn"

var _results: Dictionary = {}


func _ready() -> void:
	_run.call_deferred()


func _log(msg: String) -> void:
	print(msg)
	var path: String = "res://build/test-results/bench.log"
	var mode: int = FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE
	var f := FileAccess.open(path, mode)
	if f != null:
		f.seek_end()
		f.store_line(msg)
		f.close()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/test-results"))
	_log("=== Berlin Underground headless benchmark %s ===" % Time.get_datetime_string_from_system())
	_log("engine=%s  renderer=%s  physics=%s" % [
		Engine.get_version_info().get("string", "?"),
		RenderingServer.get_current_rendering_method(),
		ProjectSettings.get_setting("physics/3d/physics_engine", "?"),
	])
	await _bench_chunk_generation()
	await _bench_world()
	await _bench_ragdoll()
	await _bench_gore()
	await _bench_physics_load()
	_log("")
	for key: String in _results.keys():
		_log("%-38s %s" % [key, str(_results[key])])
	get_tree().quit(0)


func _time_call(label: String, callable: Callable, iterations: int = 1) -> float:
	var t0: int = Time.get_ticks_usec()
	for i in iterations:
		callable.call()
	var dt: float = float(Time.get_ticks_usec() - t0) / 1000.0 / float(iterations)
	_results[label] = "%.2f ms" % dt
	return dt


func _bench_chunk_generation() -> void:
	var gen_script: Script = load("res://scripts/world/chunk_generator.gd")
	if gen_script == null:
		_log("chunk_generator not found")
		return
	var holder := Node3D.new()
	add_child(holder)
	var total: float = 0.0
	var buildings: int = 0
	for i in 9:
		var gen: Node3D = gen_script.new()
		holder.add_child(gen)
		var t0: int = Time.get_ticks_usec()
		gen.call("generate", Vector2i(i % 3, int(i / 3)))
		total += float(Time.get_ticks_usec() - t0) / 1000.0
		buildings += int(gen.get("building_count"))
	_log("chunk generation: total %.2f ms for 9 chunks, %d buildings (%.2f ms/chunk)" % [total, buildings, total / 9.0])
	_results["chunk_generate_9_chunks"] = "%.2f ms" % total
	_results["buildings_9_chunks"] = buildings
	_results["nodes_9_chunks"] = _count_nodes(holder)
	holder.queue_free()
	await get_tree().process_frame


func _count_nodes(n: Node) -> int:
	var c: int = 1
	for child in n.get_children():
		c += _count_nodes(child)
	return c


func _bench_prop_culling(main_node: Node) -> void:
	var culler: Node = main_node.get("prop_culler")
	if culler == null:
		_results["props_culled"] = "culler fehlt"
		return
	culler.call("step")  # Aufwaermen: der Mesh-Cache wird beim ersten Lauf gefuellt
	var t0: int = Time.get_ticks_usec()
	culler.call("step")
	var step_us: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var t1: int = Time.get_ticks_usec()
	for i in 8:
		culler.call("step_batched")
	var batch_us: float = float(Time.get_ticks_usec() - t1) / 1000.0 / 8.0
	var props: Array[Node] = get_tree().get_nodes_in_group(&"physics_props")
	var batcher: Node = main_node.get("prop_batcher")
	# Gebatchte Props haben ihre eigene MeshInstance3D aus und werden von der
	# MultiMesh-Kopie gezeichnet. Ohne diese Abfrage zaehlt der Benchmark sie
	# als "ausgeblendet" und der Bericht waere geschmeichelt.
	var visible_props: int = 0
	var frozen_props: int = 0
	var batched_props: int = 0
	for p in props:
		if batcher != null and bool(batcher.call("is_batched", p)):
			batched_props += 1
			visible_props += 1
			continue
		var seen: bool = false
		for mi: Node in p.find_children("*", "MeshInstance3D", true, false):
			if (mi as MeshInstance3D).visible:
				seen = true
				break
		if seen:
			visible_props += 1
			frozen_props += 1
	_results["props_visible"] = visible_props
	_results["props_batched"] = batched_props
	if batcher != null:
		_results["prop_batches"] = int(batcher.call("batched_group_count"))
		_results["prop_batch_instances"] = int(batcher.call("instance_count_total"))
	_results["props_culled"] = props.size() - visible_props
	_results["props_frozen"] = frozen_props
	_results["prop_cull_step"] = "%.3f ms" % step_us
	_results["prop_cull_batch"] = "%.3f ms" % batch_us


func _bench_world() -> void:
	var packed: PackedScene = load(MAIN_SCENE)
	if packed == null:
		return
	var t0: int = Time.get_ticks_usec()
	var main_node: Node = packed.instantiate()
	add_child(main_node)
	# Threaded-Load braucht mehr als einen Frame. Ohne diese Warteschleife
	# schwankte mesh_by_chunks zwischen 1 und 83 — der Benchmark hat dann
	# nicht die Welt gemessen, sondern den Ladezustand.
	var streamer_early: Node = get_node_or_null("/root/ChunkStreamer")
	for i in 90:
		await get_tree().process_frame
		if streamer_early != null and int(streamer_early.call("loaded_chunk_count")) >= 9:
			break
	# Props werden seit der Kollisions-Korrektur EINEN Frame nach dem
	# chunk_loaded-Signal gesetzt (damit die Gebaeude-Grundflaechen sicher
	# existieren). Ohne dieses Nachwarten zaehlt der Benchmark 21 statt 101
	# Props — er misst dann den Ladezustand, nicht die Szene.
	for i in 60:
		await get_tree().process_frame
		if get_tree().get_nodes_in_group(&"physics_props").size() >= 90:
			break
	for i in 20:
		await get_tree().physics_frame
	# Auf den Ruhezustand warten statt eine feste Frame-Zahl zu messen: frisch
	# gespawnte Schilder kippeln die ersten Sekunden. Gemessen wurde dadurch
	# props_visible = 15..18 je nach Zufall (rutschende Props sind zu Recht
	# nicht gebatcht) — der Wert schwankte also mit dem Messzeitpunkt.
	var settle_frames: int = 0
	for i in 180:
		var movers: int = 0
		for p in get_tree().get_nodes_in_group(&"physics_props"):
			var rb := p as RigidBody3D
			if is_instance_valid(rb) and not rb.sleeping and not rb.freeze \
					and rb.linear_velocity.length() > 0.35:
				movers += 1
		if movers == 0:
			break
		settle_frames += 1
		await get_tree().physics_frame
	var build_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	_results["prop_settle_frames"] = settle_frames
	_results["main_scene_build"] = "%.2f ms" % build_ms
	var streamer: Node = get_node_or_null("/root/ChunkStreamer")
	var streamer_loaded: int = -1
	if streamer != null:
		streamer_loaded = int(streamer.call("loaded_chunk_count"))
	_results["chunks_loaded"] = streamer_loaded
	_results["nodes_total"] = _count_nodes(main_node)
	_results["props"] = get_tree().get_nodes_in_group(&"physics_props").size()
	# Prop-Distanz-Culling: vorher standen alle 101 Props mit Mesh + aktivem
	# RigidBody im Baum, obwohl gemessen 83 weiter als 120 m weg lagen.
	# Der Benchmark misst deshalb sichtbare und eingefrorene Props getrennt —
	# sonst sieht der Prop-Anteil der Draw Calls besser aus, als er ist.
	_bench_prop_culling(main_node)
	_results["humanoids"] = get_tree().get_nodes_in_group(&"humanoids").size()
	# Die Polizei ist kein Weltinhalt, sondern eine REAKTION auf Fahndung. Der
	# Benchmark darf sie nicht mitmessen, sonst haengt die Draw-Call-Zahl davon
	# ab, ob ein Test vorher einen Stern vergeben hat (gemessen: 4 Polizisten
	# aus einem vorherigen Testlauf standen noch in der Szene).
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and int(gs.get("wanted_level")) != 0:
		_results["wanted_geleakt"] = int(gs.get("wanted_level"))
		gs.call("set_wanted", 0)
	if main_node.has_method("_clear_police"):
		main_node.call("_clear_police")
	# Render-Kosten-Treiber: jeder MultiMeshInstance3D ist EIN Draw Call pro
	# Surface, jede einzelne MeshInstance3D ebenfalls. Diese Zahlen fuettern
	# tools/gpu_budget.py, damit die GPU-Schaetzung nicht geraten ist.
	var mmi_count := 0
	var mesh_count := 0
	var invisible_count := 0
	for node in main_node.find_children("*", "MultiMeshInstance3D", true, false):
		mmi_count += 1
	for node in main_node.find_children("*", "MeshInstance3D", true, false):
		mesh_count += 1
		# Unsichtbare MeshInstance3D erzeugen KEINEN Draw Call. Frueher wurden
		# die Stumpf-Kappen aller 13 Knochen vorab angelegt und auf
		# visible=false gesetzt; der Zaehler hat sie mitgerechnet und den
		# NPC-Anteil um Faktor 2 zu hoch ausgewiesen. Getrennt ausweisen, damit
		# "Node-Instanzen" und "Draw Calls" nicht verwechselt werden.
		if not (node as GeometryInstance3D).visible:
			invisible_count += 1
	# Label3D ist KEIN MeshInstance3D, rendert aber trotzdem: ein eigenes
	# Mesh mit Font-Atlas, also ein Draw Call je Schild. Vorher fehlte diese
	# Zahl komplett in der Schaetzung (171 U-Bahn-Schilder = 171 Draw Calls,
	# die niemand gesehen hat).
	var label_count := 0
	for node in main_node.find_children("*", "Label3D", true, false):
		if (node as Label3D).visible:
			label_count += 1
	_results["multimesh_instances"] = mmi_count
	_results["mesh_instances"] = mesh_count
	_results["mesh_instances_invisible"] = invisible_count
	_results["label3d_instances"] = label_count
	_results["draw_calls_estimate"] = mmi_count + mesh_count - invisible_count + label_count
	# Aufschluesselung: woher kommen die Draw Calls?
	var per_root := {}
	for node in main_node.find_children("*", "MeshInstance3D", true, false):
		var top: String = "other"
		var cursor: Node = node
		while cursor != null and cursor != main_node:
			if cursor.name.begins_with("Chunk_") or String(cursor.name).begins_with("chunk"):
				top = "chunks"
				break
			if cursor.is_in_group(&"humanoids"):
				top = "humanoids"
				break
			if cursor.is_in_group(&"physics_props"):
				top = "props"
				break
			cursor = cursor.get_parent()
		per_root[top] = int(per_root.get(top, 0)) + 1
	for key in per_root:
		_results["mesh_by_" + String(key)] = per_root[key]

	# Frame-Kosten über 120 Frames messen (CPU-seitig)
	var frames: int = 120
	t0 = Time.get_ticks_usec()
	for i in frames:
		await get_tree().process_frame
	var per_frame: float = float(Time.get_ticks_usec() - t0) / 1000.0 / float(frames)
	_results["process_frame_avg"] = "%.3f ms" % per_frame
	main_node.queue_free()
	await get_tree().process_frame
	if streamer != null:
		streamer.call("reset")


func _bench_ragdoll() -> void:
	var world := Node3D.new()
	add_child(world)
	var actors: Array = []
	for i in 10:
		var a := HumanoidActor.new()
		world.add_child(a)
		a.global_position = Vector3(float(i) * 1.5, 1.2, 0)
		actors.append(a)
	await get_tree().physics_frame
	var t0: int = Time.get_ticks_usec()
	for a in actors:
		a.die(Vector3(1, 0.3, 0).normalized(), {"impulse": 220.0, "position": a.global_position})
	var spawn_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var frames: int = 180
	t0 = Time.get_ticks_usec()
	for i in frames:
		await get_tree().physics_frame
	var sim_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / float(frames)
	_results["ragdoll_spawn_10"] = "%.2f ms" % spawn_ms
	_results["ragdoll_10_sim_per_frame"] = "%.3f ms" % sim_ms
	world.queue_free()
	await get_tree().physics_frame


func _bench_gore() -> void:
	var world := Node3D.new()
	add_child(world)
	var gp: Node = get_node_or_null("/root/GorePool")
	if gp != null:
		gp.call("bind_world", world)
		gp.call("clear_all")
	var t0: int = Time.get_ticks_usec()
	for i in 100:
		if gp != null:
			gp.call("spawn_decal", Vector3(float(i), 0, 0), Vector3.UP, 1.0)
	var decal_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	_results["gore_100_decals"] = "%.2f ms" % decal_ms
	_results["gore_active_decals"] = int(gp.get("active_decals")) if gp != null else 0
	var gib_ms: float = _time_call("gore_gib_25", func() -> void:
		for i in 25:
			var gib := RigidBody3D.new()
			if gp != null:
				gp.call("register_gib", gib)
	)
	_results["gore_active_gibs"] = int(gp.get("active_gibs")) if gp != null else 0
	if gp != null:
		gp.call("clear_all")
	world.queue_free()
	await get_tree().process_frame


func _bench_physics_load() -> void:
	var world := Node3D.new()
	add_child(world)
	var bodies: Array[RigidBody3D] = []
	for i in 200:
		var rb := RigidBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.6, 0.6, 0.6)
		cs.shape = shape
		rb.add_child(cs)
		world.add_child(rb)
		rb.global_position = Vector3(float(i % 20) * 1.2, 2.0 + float(i / 20), 0.0)
		bodies.append(rb)
	await get_tree().physics_frame
	var frames: int = 120
	var t0: int = Time.get_ticks_usec()
	for i in frames:
		await get_tree().physics_frame
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / float(frames)
	_results["physics_200_bodies_per_frame"] = "%.3f ms" % ms
	world.queue_free()
	await get_tree().physics_frame
