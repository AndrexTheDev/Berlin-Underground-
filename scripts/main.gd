extends Node3D
## Berlin Underground — Szenen-Root. Baut die Welt komplett zur Laufzeit auf,
## damit es keine zerbrechlichen .tscn-Verkettungen gibt und Headless-Tests
## exakt dieselbe Welt erzeugen wie der Spieler sieht.

@export var headless_smoke: bool = false
@export var spawn_props: bool = true
@export var spawn_npcs: bool = true

var player: PlayerController = null
var chunk_root: Node3D = null
var actor_root: Node3D = null
var prop_root: Node3D = null
var traffic: TrafficManager = null
var police: PoliceDirector = null
var missions: MissionSystem = null
var hud: GameHUD = null
var _pawns_spawned: bool = false
var _spawned_prop_chunks: Dictionary = {}
var prop_count: int = 0

## Strassenobjekte: Muelltonnen, Kisten, Faesser, Fahrraeder, Stuehle, Schilder.
## Verteilt deterministisch pro Chunk (fester Seed aus der Chunk-Koordinate) und
## als Kind des Chunk-Knotens. Dadurch:
##   * keine Props im Nichts, waehrend ein Chunk noch laedt,
##   * Props werden mit ihrem Chunk freigegeben (RAM-Deckel),
##   * beim Zurueckkommen in einen Chunk entsteht exakt dieselbe Szene.
const PROP_KINDS: Array[Dictionary] = [
	{"id": &"crate", "size": Vector3(0.7, 0.7, 0.7), "mass": 18.0, "material": &"wood", "color": Color(0.45, 0.32, 0.18)},
	{"id": &"bin", "size": Vector3(0.62, 1.0, 0.62), "mass": 26.0, "material": &"metal", "color": Color(0.16, 0.22, 0.20)},
	{"id": &"barrel", "size": Vector3(0.55, 0.95, 0.55), "mass": 34.0, "material": &"metal", "color": Color(0.55, 0.42, 0.10), "explosive": true},
	{"id": &"chair", "size": Vector3(0.5, 0.9, 0.5), "mass": 6.0, "material": &"plastic", "color": Color(0.30, 0.10, 0.10)},
	{"id": &"bike", "size": Vector3(0.4, 1.0, 1.7), "mass": 12.0, "material": &"metal", "color": Color(0.12, 0.12, 0.16)},
	{"id": &"sign", "size": Vector3(0.9, 1.6, 0.1), "mass": 9.0, "material": &"metal", "color": Color(0.75, 0.72, 0.35)},
]



func _ready() -> void:
	WorldEnvironmentSetup.build_into(self)
	_build_containers()
	_build_player()
	_build_systems()
	ChunkStreamer.bind_player(player)
	ChunkStreamer.set_target_root(chunk_root)
	GorePool.bind_world(chunk_root)
	# Street-Props haengen an ihrem Chunk: sie entstehen, sobald der Chunk da ist,
	# und verschwinden mit ihm. Damit bleibt die Prop-Zahl pro Chunk konstant und
	# der Speicher gedeckelt (auch wenn Chunks asynchron nachgeladen werden).
	if spawn_props:
		_spawned_prop_chunks.clear()
		if not ChunkStreamer.chunk_loaded.is_connected(_on_chunk_loaded):
			ChunkStreamer.chunk_loaded.connect(_on_chunk_loaded)
		# Chunks aus einer vorherigen Szene koennen in der Autoload-Buchhaltung
		# stehen, obwohl ihre Nodes mit dem alten Szenenbaum gestorben sind.
		ChunkStreamer.prune_invalid()
	ChunkStreamer.force_load_at(player.global_position)
	if spawn_props:
		# Bereits synchron geladene Chunks (prozeduraler Pfad) sofort befuellen.
		for coord: Vector2i in ChunkStreamer.loaded_coords():
			_on_chunk_loaded(coord)
	if spawn_npcs:
		_spawn_npcs()
	_pawns_spawned = true
	if not headless_smoke:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_containers() -> void:
	chunk_root = Node3D.new()
	chunk_root.name = "Chunks"
	add_child(chunk_root)
	actor_root = Node3D.new()
	actor_root.name = "Actors"
	add_child(actor_root)
	prop_root = Node3D.new()
	prop_root.name = "Props"
	add_child(prop_root)


func _build_player() -> void:
	player = PlayerController.new()
	player.name = "Player"
	add_child(player)
	player.global_position = WorldBuilder.player_spawn()
	player.died.connect(_on_player_died)


func _build_systems() -> void:
	traffic = TrafficManager.new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.setup(player)

	police = PoliceDirector.new()
	police.name = "Police"
	add_child(police)
	police.setup(player)

	missions = MissionSystem.new()
	missions.name = "Missions"
	add_child(missions)
	missions.setup(player)

	hud = GameHUD.new()
	hud.name = "HUD"
	add_child(hud)
	hud.setup(player, missions, police)


func _process(delta: float) -> void:
	# Missionslogik braucht echte Zeit, nicht Physik-Ticks.
	if missions != null:
		missions.tick(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("escape_menu"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("enter_vehicle") and player != null and player.current_vehicle != null:
		var v: Node3D = player.current_vehicle
		player.exit_vehicle()
		if v is VehicleController:
			traffic.on_vehicle_stolen(v as VehicleController)


# ------------------------------------------------------------------ Inhalte
const PROPS_PER_CHUNK_MIN: int = 10
const PROPS_PER_CHUNK_MAX: int = 16


func _on_chunk_loaded(coord: Vector2i) -> void:
	if not spawn_props or _spawned_prop_chunks.has(coord):
		return
	var chunk_node: Node3D = null
	for child in chunk_root.get_children():
		if child.name == "Chunk_%d_%d" % [coord.x, coord.y] and child is Node3D:
			chunk_node = child as Node3D
			break
	if chunk_node == null:
		# Chunk-Node noch nicht im Baum -> nicht als "befuellt" markieren, damit
		# ein spaeterer Aufruf (z. B. force_load_at nach dem Laden) nachholt.
		return
	_spawned_prop_chunks[coord] = true
	var origin: Vector3 = WorldBuilder.chunk_to_world(coord.x, coord.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(coord) ^ 0x1B0B
	var count: int = rng.randi_range(PROPS_PER_CHUNK_MIN, PROPS_PER_CHUNK_MAX)
	var spawned: int = 0
	for i in count:
		var kind: Dictionary = PROP_KINDS[rng.randi() % PROP_KINDS.size()]
		var pos: Vector3 = origin + Vector3(rng.randf_range(-70.0, 70.0), 0.0, rng.randf_range(-70.0, 70.0))
		if WorldBuilder.is_river_only(pos.x, pos.z):
			continue
		pos.y = WorldBuilder.ground_height(pos.x, pos.z) + float(kind["size"].y) * 0.5 + 0.05
		_spawn_prop(kind, pos, chunk_node)
		spawned += 1
	prop_count += spawned


## Material und Mesh je Prop-Art. Vorher legte JEDER Prop sein eigenes
## StandardMaterial3D und sein eigenes BoxMesh an (101 Materialien, 101 Meshes).
##
## Ehrlich gemessen: das senkt die Draw Call ZAHL NICHT (Benchmark vorher 203,
## nachher 203). Godots automatisches Batching greift bei verschiedenen
## Transforms/Instanzen nicht, und der Node-Zaehler misst ohnehin Instanzen,
## nicht gerenderte Batches. Der Gewinn ist real, aber ein anderer:
## 101 -> 6 Material- und Mesh-Ressourcen (weniger RAM, weniger
## State-Sortieraufwand in der RenderingServer-Queue).
static var _prop_materials: Dictionary = {}
static var _prop_meshes: Dictionary = {}


static func _prop_material(kind: Dictionary) -> StandardMaterial3D:
	var id: StringName = kind["id"]
	if _prop_materials.has(id):
		return _prop_materials[id] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = kind["color"]
	mat.roughness = 0.75
	mat.metallic = 0.25 if kind["material"] == &"metal" else 0.0
	_prop_materials[id] = mat
	return mat


static func _prop_mesh(kind: Dictionary) -> BoxMesh:
	var id: StringName = kind["id"]
	if _prop_meshes.has(id):
		return _prop_meshes[id] as BoxMesh
	var box := BoxMesh.new()
	box.size = kind["size"]
	_prop_meshes[id] = box
	return box


func _spawn_prop(kind: Dictionary, pos: Vector3, parent: Node3D) -> PhysicsProp3D:
	var prop := PhysicsProp3D.new()
	prop.prop_id = kind["id"]
	prop.material_hint = kind["material"]
	prop.mass = kind["mass"]
	prop.explosive = bool(kind.get("explosive", false))
	var size: Vector3 = kind["size"]
	var mi := MeshInstance3D.new()
	mi.mesh = _prop_mesh(kind)
	mi.material_override = _prop_material(kind)
	prop.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	prop.add_child(cs)
	parent.add_child(prop)
	prop.global_position = pos
	return prop


const NPC_CULL_DISTANCE: float = 55.0


func _apply_npc_culling(actor: Node) -> void:
	for node in actor.find_children("*", "MeshInstance3D", true, true):
		var mi := node as MeshInstance3D
		mi.visibility_range_end = NPC_CULL_DISTANCE
		mi.visibility_range_end_margin = 8.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


func _spawn_npcs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5A1A
	for i in 18:
		var npc := HumanoidActor.new()
		npc.name = "Citizen_%d" % i
		npc.max_health = 100.0
		npc.health = 100.0
		npc.body_tint = Color(0.55, 0.50, 0.46).lerp(Color(0.30, 0.34, 0.40), rng.randf())
		# Distanz-Culling: ein NPC-Koerper besteht aus 26 MeshInstance3D (13
		# Koerperteile + 13 Stumpf-Kappen). 26 Draw Calls pro Figur x 18 NPCs
		# = 468 Draw Calls — der groesste Einzelposten im Frame, groesser als
		# die ganze Stadt (83). Ab 55 m sind die Boxen ohnehin < 20 px, deshalb
		# schalten wir sie dort ab (visibility_range_end auf jeder Mesh-Instanz;
		# der Actor selbst ist kein GeometryInstance3D).
		_apply_npc_culling(npc)
		actor_root.add_child(npc)
		var angle: float = rng.randf() * TAU
		var dist: float = rng.randf_range(20.0, 160.0)
		var spawn: Vector3 = player.global_position + Vector3(cos(angle), 0, sin(angle)) * dist
		spawn = WorldBuilder.nearest_street_point(spawn)
		npc.global_position = spawn + Vector3(0, 1.0, 0)
		npc.died.connect(_on_actor_died)


func _on_actor_died(actor: HumanoidActor) -> void:
	if missions != null:
		missions.report_event("kill_count", 1)
	if actor != null and actor.get_detached_count() > 0 and missions != null:
		missions.report_event("dismember_count", actor.get_detached_count())


func _on_player_died() -> void:
	if hud != null:
		hud.set_hp(100.0)


## Headless/CI-Helfer: Welt ohne Input/Zeit simulieren.
func run_headless_frames(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
