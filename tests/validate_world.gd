extends SceneTree
## Headless-Validierung der generierten Welt gegen Geometrie- und Raumfehler.
##
##   godot --headless --path . --script res://tests/validate_world.gd
##   godot --headless --path . --script res://tests/validate_world.gd -- --json=report.json
##   godot --headless --path . --script res://tests/validate_world.gd -- --chunks=2 --verbose
##
## Exit-Code 1, sobald ein ERROR gefunden wurde, sonst 0.
##
## ACHTUNG: Alle Schalter muessen NACH dem `--` stehen. Was davor steht, geht an
## die Engine und kommt in `OS.get_cmdline_user_args()` nicht an — der Lauf
## waere dann still ohne den gewuenschten Schalter.
##
## Ablauf:
##   1. Testkarte bauen: echte `ChunkGenerator`-Kacheln mit festem Seed, plus
##      Kollision ueber `ChunkCollision.attach()` — sonst sind alle
##      Physik-Pruefungen trivial leer.
##   2. Zwei Frames abwarten: Transforms und `World3D` sind erst dann aktuell.
##   3. Validatoren laufen lassen, Befunde sammeln, Bericht drucken.

## Fester Seed. Ohne ihn waeren die geprueften Kacheln bei jedem Lauf andere
## und ein Befund liesse sich nicht nachstellen.
const SEED: int = 20261201

## Welche Kacheln gebaut werden. Bewusst ein kleiner Block um den
## Alexanderplatz: dort liegen U-Bahn-Ausgaenge, Bruecken, Fussgaengerzone und
## Nebenstrassen — also alle Sonderfaelle in einem ueberschaubaren Bereich.
## (0,0) ist der Startchunk; die Nachbarn pruefen die Hoehenuebergaenge.
## Standard-Pruefbereich: 5x5 Kacheln (1250 x 1250 m) um den Alexanderplatz.
##
## Vorher waren es 4 Kacheln (0..1 x 0..1). Die waren zu klein: Kreuzungen,
## Flussufer und Strassen, die ueber eine Chunk-Grenze laufen, kommen darin
## nicht vor. Genau dort sassen die Fehler, die dieser Runner finden soll —
## 11 Gebaeude quer ueber einer Hauptstrasse und eine harte Uferkante bei
## z = -250 waren im 2x2-Ausschnitt unsichtbar und fielen erst bei 25 Kacheln
## auf (gemessen 2026-12-01).
##
## 25 Kacheln laufen in ~6 s. Wer mehr will: `-- --chunks=4` (81 Kacheln, ~20 s).
## `-- --chunks=1` bleibt fuer schnelle Zwischenlaeufe erhalten.
const CHUNKS: Array[Vector2i] = [
	Vector2i(-2, -2), Vector2i(-1, -2), Vector2i(0, -2), Vector2i(1, -2), Vector2i(2, -2),
	Vector2i(-2, -1), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(2, -1),
	Vector2i(-2, 0), Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0),
	Vector2i(-2, 1), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1),
	Vector2i(-2, 2), Vector2i(-1, 2), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2),
]

var _report: ValidationReport
var _asset: AssetValidator
var _layout: LayoutValidator
var _physics: PhysicsValidator

## WorldBuilder-Instanz. Statisch nicht referenzierbar: siehe
## `_install_autoloads()`.
var _wb: Node = null
var _world_root: Node3D
var _chunk_nodes: Array[Node3D] = []
var _parcels_by_chunk: Dictionary = {}
var _verbose: bool = false
var _json_path: String = ""


## Wird VOR dem Laden der Hauptskripte aufgerufen — der einzige Zeitpunkt, an
## dem sich Autoloads unter `--script` registrieren lassen.
##
## Warum das noetig ist: `--script` startet ein reines `SceneTree` ohne
## Autoloads (`root` hat null Kinder). Produktionsskripte wie
## `chunk_generator.gd` referenzieren `WorldBuilder` aber zur COMPILE-Zeit;
## ohne registrierten Singleton scheitert schon das Laden mit
## "Identifier not found: WorldBuilder". In `_init()` ist es zu spaet — der
## `_initialize()`-Aufruf kommt vorher.
func _initialize() -> void:
	_install_autoloads()
	_start()


func _init() -> void:
	# Nur als Fallback, falls `_initialize()` uebersprungen wird.
	if _wb == null:
		_install_autoloads()


func _start() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var chunk_radius: int = 0
	for a: String in args:
		if a == "--verbose":
			_verbose = true
		elif a.begins_with("--json="):
			_json_path = a.substr(7)
		elif a.begins_with("--chunks="):
			chunk_radius = maxi(0, int(a.substr(9)))

	_report = ValidationReport.new()
	_asset = AssetValidator.new(_report)
	_layout = LayoutValidator.new(_report)
	_physics = PhysicsValidator.new(_report)

	print("Geometrie-Validierung — Godot %s"
		% String(Engine.get_version_info().get("string", "?")))
	print("Projekt: %s" % ProjectSettings.globalize_path("res://"))
	print("Seed: %d" % SEED)
	print("")

	# `_init` kann nicht `await`en; `_run` wird als Coroutine gestartet.
	_run.call_deferred(chunk_radius)


func _run(chunk_radius: int) -> void:
	if _wb == null:
		print("FEHLER: WorldBuilder nicht verfuegbar — Welt nicht pruefbar.")
		quit(1)
		return
	var chunks: Array[Vector2i] = _choose_chunks(chunk_radius)
	var t0: int = Time.get_ticks_usec()
	await _build_world(chunks)
	print("▶ Welt gebaut: %d Kacheln in %.0f ms"
		% [chunks.size(), (Time.get_ticks_usec() - t0) / 1000.0])
	print("")

	# --- Stufe 1: Assets / Masse -----------------------------------------
	print("▶ Asset-Masse und Pivots")
	await _validate_assets()

	# --- Stufe 2: Layout (reine Daten) ------------------------------------
	print("▶ Layout: Fahrbahnen, Ueberlappungen, Hoehen")
	_validate_layout(chunks)

	# --- Stufe 3: Physik (echte Welt) ------------------------------------
	print("▶ Physik: Collider, Spawns, Boden")
	await _validate_physics()

	# --- Bericht ----------------------------------------------------------
	print("")
	print(_report.summary())

	if _verbose:
		print("")
		print("INFO-Befunde:")
		for f: Dictionary in _report.sorted_findings():
			if int(f["severity"]) != ValidationReport.Severity.INFO:
				continue
			print(_report.format_finding(f))

	if _json_path != "":
		var abs_path: String = _json_path
		if abs_path.begins_with("res://"):
			abs_path = ProjectSettings.globalize_path(abs_path)
		var file := FileAccess.open(abs_path, FileAccess.WRITE)
		if file == null:
			print("WARNUNG: JSON-Report nicht schreibbar: %s" % abs_path)
		else:
			file.store_string(_report.to_json({
				"seed": SEED,
				"chunks": chunks.map(func(c: Vector2i) -> Array: return [c.x, c.y]),
				"godot": String(Engine.get_version_info().get("string", "?")),
			}))
			file.close()
			print("JSON-Report: %s" % abs_path)

	print("")
	var status: String = "OK" if not _report.has_errors() else "FEHLGESCHLAGEN"
	print("ERGEBNIS: %s — %d ERROR, %d WARN, %d INFO" % [status,
		_report.errors(), _report.warns(),
		_report.count(ValidationReport.Severity.INFO)])

	_teardown()
	quit(1 if _report.has_errors() else 0)


# ------------------------------------------------------------- Testkarte
func _choose_chunks(radius: int) -> Array[Vector2i]:
	if radius <= 0:
		return CHUNKS.duplicate()
	var out: Array[Vector2i] = []
	for x: int in range(-radius, radius + 1):
		for y: int in range(-radius, radius + 1):
			out.append(Vector2i(x, y))
	return out


## Autoloads bereitstellen.
##
## `--script` startet ein reines `SceneTree` OHNE Autoloads: `root` hat dort
## null Kinder. Ein `WorldBuilder.get_parcels()` scheitert dann schon beim
## Kompilieren mit "Identifier not found". Die Produktionsskripte erwarten die
## Singletons aber als echte Instanzen (und `WorldBuilder` baut intern einen
## Parzellen-Cache).
##
## Deshalb werden die benoetigten Autoloads hier unter ihrem Projektnamen in
## den Baum gehaengt. Damit verhaelt sich der Runner wie das Spiel — ohne dass
## Produktionscode geaendert werden muss.
func _install_autoloads() -> void:
	# Bewusst OHNE ChunkStreamer: der Streamer referenziert `WorldBuilder`
	# selbst zur Compile-Zeit und ist fuer die Geometrie-Pruefung nicht noetig.
	# Ihn mitzuladen zog einen Compile-Fehler nach sich, der den Streamer
	# dauerhaft unbrauchbar machte.
	for name: String in ["WorldBuilder", "GameState", "GorePool", "AudioDirector"]:
		if root.has_node(NodePath(name)):
			continue
		var path: String = String(ProjectSettings.get_setting(
			"autoload/" + name, ""))
		if path == "":
			continue
		path = path.trim_prefix("*")
		var script: GDScript = load(path)
		if script == null:
			print("WARNUNG: Autoload %s laedt nicht (%s)" % [name, path])
			continue
		var instance: Node = script.new()
		instance.name = name
		root.add_child(instance)
		if name == "WorldBuilder":
			_wb = instance


## Baut echte Chunks. `ChunkGenerator` ist der Produktionscode — hier wird
## nichts nachgebaut, was im Spiel anders waere.
func _build_world(chunks: Array[Vector2i]) -> void:
	_world_root = Node3D.new()
	_world_root.name = "ValidationWorld"
	root.add_child(_world_root)

	# Determinismus: der Generator seedet sich aus (cx, cy). Der globale Seed
	# wird trotzdem gesetzt, damit auch alle `randf()`-Aufrufe ohne eigenen
	# Generator reproduzierbar sind.
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	seed(SEED)

	# `ChunkGenerator` per `load()` statt ueber den Klassennamen: das Skript
	# referenziert `WorldBuilder` zur Compile-Zeit. Als statische Referenz
	# haette schon das Laden des Runners einen Compile-Fehler erzeugt; als
	# `load()` passiert es erst, nachdem `_install_autoloads()` den Singleton
	# registriert hat.
	var generator_script: GDScript = load("res://scripts/world/chunk_generator.gd")
	if generator_script == null or not generator_script.can_instantiate():
		print("FEHLER: ChunkGenerator nicht ladbar — Welt nicht pruefbar.")
		quit(1)
		return

	for coord: Vector2i in chunks:
		var gen: Node3D = generator_script.new()
		gen.name = "Chunk_%d_%d" % [coord.x, coord.y]
		_world_root.add_child(gen)
		var t0: int = Time.get_ticks_usec()
		gen.call("generate", coord)
		var build_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
		# Kollision wie im Streamer: ohne sie waeren Spawn- und Bodenpruefungen
		# leer und wuerden gruen melden, ohne etwas gemessen zu haben.
		var collision_script: GDScript = load("res://scripts/world/chunk_collision.gd")
		var bodies: int = collision_script.call("attach", gen,
			int(_wb.call("get_chunk_size")), Vector2(
				gen.position.x, gen.position.z))
		_chunk_nodes.append(gen)
		_parcels_by_chunk[coord] = _wb.call("get_parcels", coord.x, coord.y)
		_report.info("world", "Chunk_%d_%d" % [coord.x, coord.y],
			gen.position,
			"Kachel gebaut: %d Gebaeude, %d Collider, %.0f ms"
			% [int(gen.get("building_count")), bodies, build_ms],
			{"buildings": int(gen.get("building_count")), "bodies": bodies,
				"ms": snappedf(build_ms, 0.1)})

	# Zwei Physik-Frames: der erste schiebt die Bodies in den Space, der
	# zweite macht die Transforms der Kinder gueltig. Ein einzelner Frame
	# reicht nicht — `global_transform` eines frisch eingefuegten Kindes ist
	# vorher noch nicht aufgeloest.
	await physics_frame
	await physics_frame


# --------------------------------------------------------------- Assets
func _validate_assets() -> void:
	# Parzellen als Boxen: das sind die Gebaeude, die der Generator baut.
	for coord: Vector2i in _parcels_by_chunk.keys():
		var parcels: Array = _parcels_by_chunk[coord]
		if parcels.is_empty():
			continue
		var boxes: Array[Dictionary] = []
		for p: Dictionary in parcels:
			var box := LayoutValidator.parcel_aabb(p)
			boxes.append({"center": box.get_center(), "size": box.size})
		# EIN Profil fuer alle Parzellen. Die Karte baut eine Gebaeudefamilie
		# (Breite 28.7/43.9, Tiefe 38-71, Hoehe 10.7-23.5 — ein Kontinuum).
		# Eine Aufteilung in `building_small`/`building_large` erzeugte 16
		# Fehlalarme, weil jede Klassengrenze mitten in der Verteilung liegt.
		# `building_block` ist an der Messung kalibriert.
		_asset.validate_boxes(boxes, "building_block", "Chunk_%d_%d" % [coord.x, coord.y])

	# Sichtbare Meshes direkt: der Boden, die MultiMesh-Gebaeude, die
	# Strassenmoebel. Hier greift die echte AABB-Rechnung.
	for chunk: Node3D in _chunk_nodes:
		for child: Node in chunk.get_children():
			if child is Node3D and child.name == "Geometry":
				continue
	var total_meshes: int = 0
	for chunk: Node3D in _chunk_nodes:
		var geometry: Node = chunk.get_node_or_null("Geometry")
		if geometry == null:
			continue
		total_meshes += AssetValidator.visual_count(geometry)
	_report.info("asset", "world", Vector3.INF,
		"%d sichtbare Meshes in %d Kacheln" % [total_meshes, _chunk_nodes.size()],
		{"meshes": total_meshes})


# --------------------------------------------------------------- Layout
func _validate_layout(chunks: Array[Vector2i]) -> void:
	var wb: Node = _wb
	var all_streets: Array = wb.call("streets")

	# Alle Parzellen des geprueften Bereichs zusammen.
	var parcels: Array[Dictionary] = []
	for coord: Vector2i in _parcels_by_chunk.keys():
		for p: Dictionary in _parcels_by_chunk[coord]:
			parcels.append(p)

	# 1. Fahrbahnen freihalten.
	_layout.check_road_clearance(parcels, all_streets, "world")

	# 2. Ueberlappungen — je Kachel, weil Gebaeude nur innerhalb einer Kachel
	#    entstehen und die Nachbarschaft an der Kachelgrenze gewollt ist.
	for coord: Vector2i in _parcels_by_chunk.keys():
		var local: Array[Dictionary] = []
		for p: Dictionary in _parcels_by_chunk[coord]:
			local.append(p)
		_layout.check_building_overlaps(local, "Chunk_%d_%d" % [coord.x, coord.y])

	# 3. Hoehenuebergaenge entlang der Chunk-Raender. Genau dort treffen zwei
	#    unabhaengig generierte Kacheln aufeinander.
	var step: float = float(wb.call("get_chunk_size"))
	var ground := func(x: float, z: float) -> float:
		return float(wb.call("ground_height", x, z))
	# JEDE Kante einzeln pruefen. Die Linien mehrerer Kacheln aneinanderzuhaengen
	# war ein Fehler des Tests: das Ende von Kachel (1,0) liegt bei x=498,
	# der Anfang von Kachel (0,1) bei x=2 — der "Sprung" von 1,22 m war die
	# Distanz zwischen zwei Orten, nicht ein Hoehenunterschied.
	var edge_count: int = 0
	for coord: Vector2i in chunks:
		var origin: Vector3 = wb.call("chunk_to_world", coord.x, coord.y)
		for axis: String in ["x", "z"]:
			var from := Vector2.ZERO
			var to := Vector2.ZERO
			if axis == "x":
				from = Vector2(origin.x + step - 2.0, origin.z + step * 0.5)
				to = Vector2(origin.x + step + 2.0, origin.z + step * 0.5)
			else:
				from = Vector2(origin.x + step * 0.5, origin.z + step - 2.0)
				to = Vector2(origin.x + step * 0.5, origin.z + step + 2.0)
			var line := LayoutValidator.sample_ground_line(from, to, 8, ground,
				"rand_%s_%d_%d" % [axis, coord.x, coord.y])
			_layout.check_height_jumps(line, "chunk_edge_%s_%d_%d"
				% [axis, coord.x, coord.y])
			edge_count += 1

	# 4. Freiraum am Spieler-Spawn.
	var spawn: Vector3 = wb.call("player_spawn")
	var blockers: Array[AABB] = []
	for p: Dictionary in parcels:
		blockers.append(LayoutValidator.parcel_aabb(p))
	_layout.check_clearance([
		{"name": "player_spawn", "position": spawn, "clearance": 1.5},
	], blockers, "world")


# --------------------------------------------------------------- Physik
func _validate_physics() -> void:
	if not _physics.attach(_world_root.get_world_3d()):
		return

	# Collider-Abgleich nur fuer die Gebaeude-Kollision, nicht fuer Dekor:
	# ein Laternenpfahl ohne Collider ist Absicht (Performance), eine Fassade
	# ohne Collider ist ein Fehler.
	var missing: int = 0
	for chunk: Node3D in _chunk_nodes:
		missing += _physics.check_missing_colliders(chunk, [],
			PackedStringArray(["Lamps", "Trees", "Bollards", "Markings",
				"Ground", "SideStreets", "Occluder"]))
	_report.info("physics", "world", Vector3.INF,
		"%d Meshes ohne Collider in %d Kacheln" % [missing, _chunk_nodes.size()],
		{"missing": missing, "chunks": _chunk_nodes.size()})

	# Spawn-Punkte: Spieler plus Fahrzeug-Spawns an Strassenkreuzungen und
	# KI-Punkte (Polizei). Die Punkte kommen aus dem Produktionscode, nicht aus
	# erfundenen Koordinaten.
	var spawn_points: Array[Dictionary] = _collect_spawn_points()

	# Der Spieler-Spawn steht auf dem Buergersteig bei y = 1.2. Die erwartete
	# Bodenhoehe ist `ground_height()` an derselben Stelle.
	var wb: Node = _wb
	for entry: Dictionary in spawn_points:
		var pos: Vector3 = entry["position"]
		entry["ground_y"] = float(wb.call("ground_height", pos.x, pos.z))

	_physics.check_spawn_clearance(spawn_points, "world")
	_physics.check_ground(spawn_points, "world")

	_collect_runtime_stats()


## Spawn-Punkte aus dem Produktionscode sammeln.
##
## Bewusst ueber die oeffentlichen Funktionen (`player_spawn()`, Routen des
## Verkehrs) statt ueber Literale: ein Audit, der eigene Koordinaten erfindet,
## prueft seine eigene Meinung und nicht das Spiel.
func _collect_spawn_points() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var wb: Node = _wb
	var player: Vector3 = wb.call("player_spawn")
	out.append({"name": "player_spawn", "position": player, "clearance": 1.2})

	# Strassenkreuzungen als Fahrzeug-Spawns: der Verkehr manager setzt genau
	# dort seine Autos hin (`TrafficManager._refresh_spawn_points`).
	var streets: Array = wb.call("streets")
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var ns: Array = []
	var ew: Array = []
	for s: Variant in streets:
		var street: StreetGrid.Street = s
		if street.axis == "ns":
			ns.append(street)
		else:
			ew.append(street)
	var stamp: float = float(wb.call("get_chunk_size"))
	var placed: int = 0
	if not ns.is_empty() and not ew.is_empty():
		for i: int in 12:
			var a: StreetGrid.Street = ns[rng.randi_range(0, ns.size() - 1)]
			var b: StreetGrid.Street = ew[rng.randi_range(0, ew.size() - 1)]
			var x: float = a.at
			var z: float = b.at
			if z < a.from or z > a.to or x < b.from or x > b.to:
				continue
			var pos := Vector3(x, float(wb.call("ground_height", x, z)) + 0.5, z)
			# Nur Punkte im gebauten Bereich: ausserhalb gibt es keine Kachel
			# und damit keinen Boden — das waere ein Befund ueber den Testaufbau
			# und nicht ueber das Spiel.
			if not _inside_built_area(pos, stamp):
				continue
			out.append({"name": "vehicle_spawn_%d" % placed,
				"position": pos, "clearance": 1.4})
			placed += 1
	_report.info("physics", "world", Vector3.INF,
		"%d Spawn-Punkte gesammelt (%d Fahrzeug)" % [out.size(), placed],
		{"total": out.size(), "vehicles": placed})
	return out


func _inside_built_area(pos: Vector3, _step: float) -> bool:
	for chunk: Node3D in _chunk_nodes:
		var origin := Vector3(chunk.position.x, 0.0, chunk.position.z)
		var size: float = int(_wb.call("get_chunk_size"))
		if pos.x >= origin.x and pos.x <= origin.x + size \
				and pos.z >= origin.z and pos.z <= origin.z + size:
			return true
	return false


## Laufzeitmesswerte. Ohne GPU sind nur Objekt- und Speicherzaehler
## aussagekraeftig; `RENDER_TOTAL_DRAW_CALLS` bleibt im Dummy-Renderer 0 und
## wird deshalb nicht bewertet.
func _collect_runtime_stats() -> void:
	_report.info("runtime", "world", Vector3.INF,
		"%d Nodes, %d Objekte, %.1f MB Speicher"
		% [int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			int(Performance.get_monitor(Performance.OBJECT_COUNT)),
			float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0],
		{"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT))})


func _teardown() -> void:
	if _world_root != null and is_instance_valid(_world_root):
		_world_root.queue_free()
	_chunk_nodes.clear()
	_parcels_by_chunk.clear()
