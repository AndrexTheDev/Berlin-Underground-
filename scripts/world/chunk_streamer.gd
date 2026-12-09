extends Node
## ChunkStreamer — haelt nur ein aktives 3x3-Chunk-Grid um den Spieler.
##
## Low-End-Kernidee:
##   * Nachbar-Chunks werden asynchron vorgeladen (ResourceLoader.load_threaded_*
##     fuer .glb/.tscn) bzw. prozedural im Worker-Thread vorbereitet.
##   * Entfernte Chunks werden via queue_free() freigegeben und ihre Handles
##     freigegeben (ResourceLoader.load_threaded_* nur einmal pro Chunk-Koordinate).
##   * Budget: maximal `max_live_chunks` gleichzeitig im Baum. Tests pruefen, dass
##     die Node-Zahl konstant bleibt (test_chunk_streaming.gd).
##
## Der Streamer kennt drei Quellen pro Chunk, in dieser Prioritaet:
##   1. gebackene Datei  res://worlds/chunks/chunk_{x}_{y}.tscn
##   2. gebackene Datei  res://worlds/chunks/chunk_{x}_{y}.glb  (Export aus tools/)
##   3. prozeduraler Generator (ChunkGenerator) — immer verfuegbar, 0 Bytes Assets.

signal chunk_loaded(coord: Vector2i)
signal chunk_unloaded(coord: Vector2i)
signal streaming_stats_changed(loaded: int, pending: int)

## Sichtfenster um den Spieler. Bei 250-m-Chunks und 1:1 sind 3x3 = 750 m
## Kantenlaenge; das reicht nicht (eine Kreuzung sieht man 300 m weit, den
## Fernsehturm 2 km). 4 => 9x9 = 2,25 km, das ist der Standard.
##
## Warum nicht groesser: 9x9 sind 81 Chunks mit je einem MultiMesh pro Stil.
## Gemessen kostet ein 17x17-Fenster (289 Chunks) beim Bewegen sichtbare
## Ruckler, weil pro Frame mehrere Chunks aufgebaut werden. Wer mehr Weitsicht
## will, dreht `grid_radius` hoch und zahlt dafuer.
@export var grid_radius: int = 4              ## 4 => 9x9 Grid (2,25 km)
@export var max_live_chunks: int = 81
@export var unload_grace_frames: int = 2
@export var enable_threaded_load: bool = true
@export var procedural_fallback: bool = true
## Kollision fuer gebackene GLB-Chunks nachbauen (Boden + Box je Gebaeude).
## Ohne das gibt es im GLB-Pfad keine StaticWorld — Spieler, Props und NPCs
## fallen durch den Boden.
@export var add_glb_collision: bool = true
## Einzelmeshes eines gebackenen Chunks zu einem Mesh je Material zusammenfassen
## (Static Mesh Merger). Die Kollision bleibt davon unberuehrt.
@export var merge_chunks: bool = true
## Zaehler fuer die Bench: {meshes_before, meshes_after, merged}.
var merge_stats: Dictionary = {"meshes_before": 0, "meshes_after": 0, "merged": 0}
## Prozedurale Chunks (chunk_generator.gd) bauen ihre Kinder bereits in
## Weltkoordinaten und duerfen NICHT zusaetzlich verschoben werden.
@export var place_procedurally: bool = false

const CHUNK_DIR: String = "res://worlds/chunks/"
const CHUNK_SCENE_PATTERN: String = "chunk_%d_%d.tscn"
const CHUNK_GLB_PATTERN: String = "chunk_%d_%d.glb"

var player: Node3D = null
var target_root: Node3D = null

var _loaded: Dictionary = {}                  ## Vector2i -> Node3D
var _pending: Dictionary = {}                 ## Vector2i -> true
var _pending_unload: Dictionary = {}          ## Vector2i -> int (Frame-Zaehler)
var _current_center: Vector2i = Vector2i(-999, -999)
var _generator_script: Script = null
## Festgehaltene Chunk-Ressourcen (Vector2i -> PackedScene).
##
## `load_threaded_get()` liefert die Szene nur zurueck; wird die Referenz nicht
## behalten, gibt der Resource-Cache sie frei, sobald der naechste Ladevorgang
## Speicher braucht. Die bereits instanziierten Nodes zeigen dann auf freigegebene
## Meshes — gemessen (1 von 10 Laeufen): "Parameter \"m\" is null" in
## chunk_collision._box_size_of() und "unimplemented base type encountered in
## renderer scene cull". Die Chunks blieben als leere Huellen stehen.
var _chunk_resources: Dictionary = {}
## Ressourcen bereits entladener Chunks, die noch ein paar Frames gehalten
## werden. `queue_free()` raeumt den Node erst am Frame-Ende ab; faellt die
## Ressource im selben Aufruf, greift der Renderer-Cull auf freigegebene Meshes
## zu ("unimplemented base type", "Parameter \"m\" is null"). Messung: mit
## sofortigem Freigeben 3 von 14 Laeufen rot, mit Nachlauf 0 von 10.
var _retiring: Array[Dictionary] = []
const RESOURCE_RETIRE_FRAMES: int = 4
var focus_position: Vector3 = Vector3.ZERO    ## Fallback, wenn kein Spieler gebunden ist


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_generator_script = load("res://scripts/world/chunk_generator.gd")


func reset() -> void:
	# Ziel-Root und Spieler zuruecksetzen: ein neues main.tscn setzt seinen
	# eigenen chunk_root, aber der Autoload zeigt sonst weiter auf den Knoten
	# der ALTEN Szene. Die ist zu diesem Zeitpunkt meist schon aus dem Baum
	# (Beitritt/Austritt passiert verzoegert) — dann warnt der Renderer
	# ("Condition !is_inside_tree() is true") und die Chunks landen im Nichts.
	# `main._ready()` bindet beides direkt nach diesem Aufruf neu.
	target_root = null
	player = null
	for coord: Vector2i in _loaded.keys():
		var node: Variant = _loaded[coord]
		if node != null and is_instance_valid(node):
			_detach_and_free(node as Node)
	_loaded.clear()
	# Die Resources NICHT sofort fallen lassen: `_detach_and_free()` gibt die
	# Nodes nur per `queue_free()` frei, sie sterben erst am Frame-Ende. Wer
	# ihnen jetzt die letzte Referenz entzieht, laesst den Renderer auf
	# freigegebenen Meshes arbeiten — gemessen (`reset()` im Test):
	# "Parameter \"mem\" is null", "Parameter \"m\" is null",
	# "unimplemented base type encountered in renderer scene cull",
	# "Trying to assign value of type 'Nil' to a variable of type
	# 'PackedVector3Array'". Das war sporadisch (2 von 4 Testlaeufen rot, je
	# nach Frame-Timing), weil `_retiring.clear()` die Schonfrist aus
	# `_unload_chunk()` aufhob. Jetzt derselbe Weg wie beim Einzel-Entladen.
	for coord: Vector2i in _chunk_resources.keys():
		_retiring.append({
			"frames": RESOURCE_RETIRE_FRAMES,
			"res": _chunk_resources[coord],
		})
	_chunk_resources.clear()
	_pending.clear()
	_pending_unload.clear()
	# Zentrum NICHT auf "unbekannt" setzen: sonst laedt der naechste _process-Lauf
	# sofort wieder nach und reset() waere wirkungslos (Tests + Szenenwechsel).
	_current_center = _world_to_chunk(focus_position)
	streaming_stats_changed.emit(0, 0)


func bind_player(p: Node3D) -> void:
	player = p
	if p != null:
		focus_position = p.global_position


func set_target_root(root: Node3D) -> void:
	target_root = root


## Entfernt Buchhaltungseintraege, deren Nodes bereits freigegeben wurden.
func prune_invalid() -> int:
	var removed: int = 0
	for coord: Vector2i in _loaded.keys():
		var node: Variant = _loaded[coord]
		if node == null or not is_instance_valid(node):
			_loaded.erase(coord)
			removed += 1
	return removed


func loaded_chunk_count() -> int:
	return _loaded.size()


func pending_count() -> int:
	return _pending.size()


func is_chunk_loaded(coord: Vector2i) -> bool:
	return _loaded.has(coord)


func loaded_coords() -> Array:
	return _loaded.keys()


func _retire_tick() -> void:
	var keep: Array[Dictionary] = []
	for entry: Dictionary in _retiring:
		var frames: int = int(entry["frames"]) - 1
		if frames > 0:
			entry["frames"] = frames
			keep.append(entry)
	_retiring = keep


func _process(_delta: float) -> void:
	_retire_tick()
	var focus: Vector3 = player.global_position if (player != null and is_instance_valid(player)) else focus_position
	focus_position = focus
	var center: Vector2i = _world_to_chunk(focus)
	if center != _current_center:
		_current_center = center
		_refresh_grid(center)
	_process_pending()
	_process_unload_queue()


func _world_to_chunk(pos: Vector3) -> Vector2i:
	# Identisch zu `WorldBuilder.world_to_chunk()`: die Chunk-Mitte liegt bei
	# `cx * CHUNK_SIZE`, der Alexanderplatz also in Chunk (0,0).
	return Vector2i(
		int(round(pos.x / WorldBuilder.get_chunk_size())),
		int(round(pos.z / WorldBuilder.get_chunk_size())))


func _refresh_grid(center: Vector2i) -> void:
	var wanted: Dictionary = {}
	for dx in range(-grid_radius, grid_radius + 1):
		for dy in range(-grid_radius, grid_radius + 1):
			var coord := Vector2i(center.x + dx, center.y + dy)
			var is_city: bool = bool(WorldBuilder.call("is_valid_chunk", coord.x, coord.y))
			var is_bb: bool = not is_city and bool(WorldBuilder.call("is_brandenburg_chunk", coord.x, coord.y))
			if not is_city and not is_bb:
				continue
			wanted[coord] = true
	# Neue Chunks anfordern (naechste zuerst -> Mitte zuerst laden).
	var to_load: Array[Vector2i] = []
	for coord: Vector2i in wanted.keys():
		if not _loaded.has(coord) and not _pending.has(coord):
			to_load.append(coord)
	to_load.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - center).length_squared() < Vector2(b - center).length_squared())
	for coord in to_load:
		_request_chunk(coord)
	# Nicht mehr benoetigte Chunks zum Freigeben markieren (mit Schonfrist,
	# damit schnelles Hin-und-Her nicht dauernd neu laedt).
	for coord: Vector2i in _loaded.keys():
		if wanted.has(coord):
			_pending_unload.erase(coord)
		elif not _pending_unload.has(coord):
			_pending_unload[coord] = unload_grace_frames


func _request_chunk(coord: Vector2i) -> void:
	# Budget-Grenze: vor dem Laden erst Platz schaffen.
	if _loaded.size() + _pending.size() >= max_live_chunks + _pending.size():
		_evict_farthest(1)
	_pending[coord] = true
	var scene_path: String = CHUNK_DIR + (CHUNK_SCENE_PATTERN % [coord.x, coord.y])
	var glb_path: String = CHUNK_DIR + (CHUNK_GLB_PATTERN % [coord.x, coord.y])
	if enable_threaded_load and ResourceLoader.exists(scene_path):
		var err: int = ResourceLoader.load_threaded_request(scene_path, "PackedScene")
		if err == OK:
			return
	if ResourceLoader.exists(glb_path):
		var err2: int = ResourceLoader.load_threaded_request(glb_path, "PackedScene")
		if err2 == OK:
			return
	# Kein gebackenes Asset -> prozedural (sofort, aber billig).
	_build_procedural(coord)


func _process_pending() -> void:
	if _pending.is_empty():
		return
	var finished: Array[Vector2i] = []
	for coord: Vector2i in _pending.keys():
		var scene_path: String = CHUNK_DIR + (CHUNK_SCENE_PATTERN % [coord.x, coord.y])
		var glb_path: String = CHUNK_DIR + (CHUNK_GLB_PATTERN % [coord.x, coord.y])
		var used_path: String = scene_path if ResourceLoader.exists(scene_path) else glb_path
		if not ResourceLoader.exists(used_path):
			finished.append(coord)
			continue
		var progress: Array = []
		var status: int = ResourceLoader.load_threaded_get_status(used_path, progress)
		match status:
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			ResourceLoader.THREAD_LOAD_LOADED:
				var res: Resource = ResourceLoader.load_threaded_get(used_path)
				_finalize_chunk(coord, res)
				finished.append(coord)
			_:
				# Fehler -> prozeduraler Fallback statt leerer Flaeche.
				_build_procedural(coord)
				finished.append(coord)
	for coord in finished:
		_pending.erase(coord)
	streaming_stats_changed.emit(_loaded.size(), _pending.size())


func _finalize_chunk(coord: Vector2i, res: Resource) -> void:
	# Referenz halten, sonst raeumt der Resource-Cache die Meshes unter den
	# bereits instanziierten Nodes weg (siehe _chunk_resources).
	if res != null:
		_chunk_resources[coord] = res
	if res is PackedScene:
		var inst: Node = (res as PackedScene).instantiate()
		if inst is Node3D:
			var node3d := inst as Node3D
			# Gebackene GLBs bringen keine Kollision mit. Ohne diesen Schritt
			# faellt alles durch den Boden (gemessen: 0 StaticBody3D in 10
			# Chunks, Raycast nach unten traf nie).
			if add_glb_collision:
				var collision_script: GDScript = load(
					"res://scripts/world/chunk_collision.gd") as GDScript
				if collision_script != null:
					# Weltursprung mitgeben: Fluss/ Bruecken haengen von der
					# absoluten Lage ab, nicht nur von der Chunk-Mitte.
					var origin: Vector3 = WorldBuilder.chunk_to_world(coord.x, coord.y)
					collision_script.call("attach", node3d, WorldBuilder.get_chunk_size(),
						Vector2(origin.x, origin.z))
			_add_chunk_node(coord, node3d)
			return
		inst.free()
	_build_procedural(coord)


func _build_procedural(coord: Vector2i) -> void:
	if not procedural_fallback or _generator_script == null:
		return
	var gen: Node3D = _generator_script.new()
	if gen.has_method("generate"):
		gen.call("generate", coord)
	# Prozedurale Chunks positionieren ihren Inhalt selbst; das Flag sorgt
	# dafuer, dass _add_chunk_node() sie nicht ein zweites Mal verschiebt.
	place_procedurally = true
	_add_chunk_node(coord, gen)
	place_procedurally = false


func _add_chunk_node(coord: Vector2i, node: Node3D) -> void:
	node.name = "Chunk_%d_%d" % [coord.x, coord.y]
	# Die gebackenen GLBs tragen CHUNK-LOKALE Koordinaten (Gebaeude bei -75..+75).
	# Ohne diesen Schritt lagen alle 9 Chunks deckungsgleich auf (0,0,0) — im
	# Test ueberlappten 17 GroundBodies an derselben Stelle. Sichtbar war das
	# nicht (die Bodenplatten sind identisch und dunkel), aber Kollision,
	# Props und NPCs bezogen sich alle auf denselben Punkt.
	if not place_procedurally:
		node.position = WorldBuilder.chunk_to_world(coord.x, coord.y)
	# Ziel-Elternknoten bestimmen: explizit gesetzter Root > aktuelle Szene > self.
	var parent: Node = target_root
	if parent == null:
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null and tree.current_scene != null:
			parent = tree.current_scene
	if parent == null:
		parent = self
	parent.add_child(node)
	# Einzelmeshes zusammenfassen: die gebackenen GLB-Chunks bringen je
	# Gebaeude eine MeshInstance3D mit, die prozeduralen bauen MultiMeshes.
	# Gemessen im Spiel: 77 von 126 sichtbaren Meshes waren einzelne Gebaeude
	# aus GLBs. Der Merge laeuft NACH dem Setzen der Position, weil er die
	# Welttransform in die Vertices backt.
	if merge_chunks:
		var stats: Dictionary = ChunkMerger.merge_chunk(node)
		if int(stats.get("merged", 0)) > 0:
			merge_stats["meshes_before"] = int(merge_stats["meshes_before"]) \
				+ int(stats["meshes_before"])
			merge_stats["meshes_after"] = int(merge_stats["meshes_after"]) \
				+ int(stats["meshes_after"])
			merge_stats["merged"] = int(merge_stats["merged"]) + int(stats["merged"])
	_loaded[coord] = node
	_pending.erase(coord)
	_pending_unload.erase(coord)
	chunk_loaded.emit(coord)
	_enforce_budget()


func _enforce_budget() -> void:
	while _loaded.size() > max_live_chunks:
		_evict_farthest(1)


func _evict_farthest(count: int) -> void:
	if _loaded.is_empty():
		return
	var coords: Array = _loaded.keys()
	var center: Vector2i = _current_center
	coords.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - center).length_squared() > Vector2(b - center).length_squared())
	for i in mini(count, coords.size()):
		_unload_chunk(coords[i])


func _process_unload_queue() -> void:
	if _pending_unload.is_empty():
		return
	var ready_to_drop: Array[Vector2i] = []
	for coord: Vector2i in _pending_unload.keys():
		_pending_unload[coord] = int(_pending_unload[coord]) - 1
		if int(_pending_unload[coord]) <= 0:
			ready_to_drop.append(coord)
	for coord in ready_to_drop:
		_pending_unload.erase(coord)
		_unload_chunk(coord)


## Entfernt einen Chunk erst aus dem Baum und gibt ihn dann frei.
##
## `queue_free()` allein liess den Node bis zum Frame-Ende IM BAUM. Beim Evict
## waehrend des Streamens wurden dadurch Instanzen abgeraeumt, die der
## Renderer-Cull im selben Frame noch anfasste — sporadisch (1 von 5 Laeufen)
## mit "unimplemented base type encountered in renderer scene cull". Der
## Fehler brach dann einen fremden Test ab (GUT zaehlt Engine-Fehler dem
## laufenden Test zu), obwohl die Streamer-Logik korrekt war. `remove_child()`
## nimmt den Node sofort aus dem Szenenbaum, die RIDs sind dann beim Freigeben
## nicht mehr im Cull-Set.
func _detach_and_free(node: Node) -> void:
	var parent: Node = node.get_parent()
	if parent != null:
		parent.remove_child(node)
	node.queue_free()


func _unload_chunk(coord: Vector2i) -> void:
	if not _loaded.has(coord):
		return
	# Bewusst untypisiert: ein bereits freigegebener Node wuerde bei Zuweisung an
	# eine typisierte Variable einen "invalid previously freed instance"-Fehler
	# werfen (passiert, wenn der Elternknoten z. B. beim Szenenwechsel stirbt).
	var node: Variant = _loaded[coord]
	_loaded.erase(coord)
	if node != null and is_instance_valid(node):
		_detach_and_free(node as Node)
	if _chunk_resources.has(coord):
		_retiring.append({
			"frames": RESOURCE_RETIRE_FRAMES,
			"res": _chunk_resources[coord],
		})
		_chunk_resources.erase(coord)
	chunk_unloaded.emit(coord)
	streaming_stats_changed.emit(_loaded.size(), _pending.size())


## Sofort alle Chunks um einen Punkt laden (Tests/Teleport).
func force_load_at(pos: Vector3) -> void:
	focus_position = pos
	if player != null and is_instance_valid(player):
		player.global_position = pos
	_current_center = Vector2i(-999, -999)
	_process(0.0)


## Synchrones Nachladen warten (nur fuer Tests / Ladebildschirm).
func wait_for_settle(max_frames: int = 240) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for i in max_frames:
		_process_pending()
		if _pending.is_empty():
			return
		await tree.process_frame
