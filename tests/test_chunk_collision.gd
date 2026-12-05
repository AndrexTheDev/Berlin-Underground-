extends GutTest
## Abnahme-Test: die gebackene GLB-Welt muss begehbar sein.
##
## Befund vor diesem Test (gemessen, nicht vermutet):
##   * 0 StaticBody3D in 10 geladenen Chunks -> der GLB-Pfad hatte GAR KEINE
##     Kollision. Spieler, 101 Props und 18 NPCs fielen durch den Boden.
##   * Alle 9 Chunks standen auf (0,0,0), weil der Streamer die Chunk-Node nie
##     auf ihre Weltposition gesetzt hat (die GLBs tragen chunk-lokale
##     Koordinaten). Folge: 17 GroundBodies uebereinander.
##
## Diese Tests halten die Kette "GLB -> Kollision -> begehbarer Boden" fest.

const ChunkAssets := preload("res://tests/chunk_assets.gd")

const SAMPLE_CHUNKS: Array[String] = ["chunk_4_4.glb", "chunk_0_0.glb"]
## Bei Massstab 1:1 sind Chunks 250 m breit. Der Wert stand hier als eigene
## 150,0 — damit prueften Kollisionsflaeche und Raster gegen die alte Welt.
const CHUNK_SIZE: float = 250.0
const CHUNK_DIR: String = "res://worlds/chunks/"

## Einmal geladen: gdlint meldet sonst "duplicated-load".
var _collision_script: GDScript = null
var _main_scene: PackedScene = null


func _main() -> PackedScene:
	if _main_scene == null:
		_main_scene = load("res://scenes/main.tscn") as PackedScene
	return _main_scene


func _script() -> GDScript:
	if _collision_script == null:
		_collision_script = load("res://scripts/world/chunk_collision.gd") as GDScript
	return _collision_script


func _load_and_attach(file: String) -> Node3D:
	var path: String = "res://worlds/chunks/" + file
	if not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = load(path)
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return null
	_script().call("attach", inst, CHUNK_SIZE)
	return inst


func test_collision_is_created_for_every_building() -> void:
	if not ChunkAssets.ready(self):
		return
	for file in SAMPLE_CHUNKS:
		var inst: Node3D = _load_and_attach(file)
		assert_not_null(inst, "%s laedt" % file)
		if inst == null:
			continue
		var meshes: Array = _script().call("collect_meshes", inst)
		var bodies: Array[Node] = inst.find_children("*", "StaticBody3D", true, false)
		# Seit 2.2: viele Bodenstreifen (Fluss ausgespart) + Wasser/Deck statt
		# genau einer Bodenplatte. Geprueft wird deshalb, dass JEDES Gebaeude
		# eine Kollision hat und zusaetzlich Boden existiert.
		var buildings: int = 0
		for m in meshes:
			if String((m as MeshInstance3D).name).begins_with("Ground"):
				continue
			if String((m as MeshInstance3D).name).begins_with("Water"):
				continue
			if String((m as MeshInstance3D).name).begins_with("Bridge"):
				continue
			buildings += 1
		assert_gt(buildings, 0, "%s enthaelt Gebaeude" % file)
		assert_gte(bodies.size(), buildings + 1,
			"%s: %d Gebaeude + Boden/Wasser/Deck = %d Bodies" % [file, buildings, bodies.size()])
		inst.free()


func test_ground_collision_covers_the_chunk() -> void:
	if not ChunkAssets.ready(self):
		return
	var inst: Node3D = _load_and_attach("chunk_4_4.glb")
	assert_not_null(inst, "chunk_4_4.glb laedt")
	if inst == null:
		return
	# Der Boden besteht seit 2.2 aus Streifen (der Fluss wird ausgespart), nicht
	# mehr aus einer 150x150-Platte. Die Abdeckung wird deshalb als Flaeche
	# gemessen, nicht als Kantenlaenge einer einzelnen Box.
	var grounds: Array[Node] = []
	for b in inst.find_children("*", "StaticBody3D", true, false):
		# Seit 2.2 eindeutig benannt (`GroundBody_<x>_<z>`), weil Godot
		# gleichnamige Nodes umbenennt und dann nur EINE gefunden wird.
		if String(b.name).begins_with("GroundBody"):
			grounds.append(b)
	assert_gt(grounds.size(), 0, "GroundBody(s) existieren")
	var covered: float = 0.0
	for g in grounds:
		var shape: CollisionShape3D = g.get_child(0) as CollisionShape3D
		assert_not_null(shape, "GroundBody hat eine CollisionShape3D")
		if shape == null:
			continue
		var box := shape.shape as BoxShape3D
		assert_not_null(box, "Boden ist eine BoxShape3D")
		if box != null:
			covered += box.size.x * box.size.z
			# Oberkante: Fahrbahn 0,0 m, Buergersteig 0,18 m — dieselben Werte
			# wie `WorldBuilder.ground_height()`. Nichts dazwischen, sonst
			# schweben oder versinken Props.
			var top: float = shape.position.y + box.size.y * 0.5
			assert_true(top >= -0.01 and top <= WorldBuilder.SIDEWALK_Y + 0.01,
				"Bodenoberkante ist 0,0 oder 0,18 m (gemessen %.2f)" % top)
	# Die Fahrbahn-/Buergersteigflaeche einer Kachel ist 150x150 minus Fluss.
	assert_gt(covered, CHUNK_SIZE * CHUNK_SIZE * 0.6,
		"Boden deckt den Grossteil der Chunkflaeche (%.0f m2)" % covered)
	inst.free()


func test_building_bodies_sit_where_the_meshes_are() -> void:
	if not ChunkAssets.ready(self):
		return
	# Die Boxen muessen am Mesh-Zentrum sitzen, sonst kollidiert die Wand an
	# der falschen Stelle (Kollision und Optik wuerden auseinanderlaufen).
	var inst: Node3D = _load_and_attach("chunk_4_4.glb")
	assert_not_null(inst, "chunk_4_4.glb laedt")
	if inst == null:
		return
	var meshes: Array = _script().call("collect_meshes", inst)
	var checked: int = 0
	for m in meshes:
		var mi := m as MeshInstance3D
		if String(mi.name).begins_with("Ground"):
			continue
		var body: Node = null
		for b in inst.find_children("*", "StaticBody3D", true, false):
			if String(b.name) == "Body_%s" % mi.name:
				body = b
				break
		assert_not_null(body, "Kollisionskoerper fuer %s existiert" % mi.name)
		if body != null:
			var delta: Vector3 = (body as Node3D).position - mi.position
			assert_lt(delta.length(), 0.001,
				"%s: Box sitzt am Mesh (Abweichung %.4f m)" % [mi.name, delta.length()])
			checked += 1
	assert_gt(checked, 0, "mindestens ein Gebaeude geprueft")
	inst.free()


func test_invisible_ground_has_collision() -> void:
	if not ChunkAssets.ready(self):
		return
	# Randfall: drei Chunks enthalten keine Gebaeude (Alexanderplatz 5_5 und
	# die beiden Parks 1_7 / 7_2). Dort darf die Kollision NICHT leer sein —
	# sonst faellt der Spieler genau am Spawnpunkt durch die Welt.
	var path: String = "res://worlds/chunks/chunk_5_5.glb"
	if not ResourceLoader.exists(path):
		pass_test("chunk_5_5.glb nicht vorhanden")
		return
	var inst: Node3D = _load_and_attach("chunk_5_5.glb")
	assert_not_null(inst, "chunk_5_5.glb laedt")
	if inst == null:
		return
	var bodies: Array[Node] = inst.find_children("*", "StaticBody3D", true, false)
	assert_gte(bodies.size(), 1,
		"Alexanderplatz-Chunk hat mindestens den Boden (%d Bodies)" % bodies.size())
	inst.free()


func test_chunks_are_placed_at_distinct_world_positions() -> void:
	if not ChunkAssets.ready(self):
		return
	# Alle 9 GLB-Chunks trugen chunk-lokale Koordinaten und standen deshalb
	# deckungsgleich auf (0,0,0) — gemessen: 17 GroundBodies uebereinander.
	# Streamer ZUERST zuruecksetzen: der Autoload traegt die Buchhaltung der
	# vorherigen Testszene (9 Chunks), waehrend deren Nodes mit der Szene
	# gestorben sind. Ohne reset() sieht die Warteschleife sofort "9 geladen",
	# bricht ab, und die NEUE Szene hat noch gar keine Chunks (gemessen: war 0).
	ChunkStreamer.reset()
	var main: Node = _main().instantiate()
	add_child_autofree(main)
	var streamer: Node = get_node_or_null("/root/ChunkStreamer")
	for i in 180:
		await get_tree().process_frame
		if streamer != null and int(streamer.call("loaded_chunk_count")) >= 9:
			break
	var chunk_root: Node = main.get("chunk_root")
	assert_not_null(chunk_root, "chunk_root existiert")
	if chunk_root == null:
		return
	var positions: Array[Vector3] = []
	for child in chunk_root.get_children():
		if String(child.name).begins_with("Chunk_"):
			positions.append((child as Node3D).position)
	assert_gte(positions.size(), 9, "3x3-Grid geladen (war %d)" % positions.size())
	var unique: Array[Vector3] = []
	for p in positions:
		for u in unique:
			assert_ne(p, u, "zwei Chunks stehen auf derselben Position (%s)" % str(p))
		unique.append(p)
	# Aufraeumen VOR dem Assert-Ende — Begruendung wie zwei Tests weiter unten:
	# die Chunks haengen am Autoload, nicht an der Testszene. Werden sie erst
	# beim Aufraeumen freigegeben, trifft der Renderer sie mitten im Abbau an
	# ("Parameter \"m\" is null", "Method/function failed. Returning: nullptr").
	# Gemessen war das sporadisch: 2 von 4 Laeufen rot, je nach Frame-Timing.
	if streamer != null:
		streamer.call("reset")
	for i in 3:
		await get_tree().process_frame
	# Abstand muss ein Chunk-Raster sein, nicht ein Vielfaches von 0.
	#
	# Bei Massstab 1:1 gilt `chunk_to_world(cx, cy) = (cx * 250, 0, cy * 250)`:
	# KEIN Versatz mehr. Die alte Welt hatte den Ursprung in der Blockmitte
	# zwischen zwei Strassenachsen (+CHUNK_SIZE/2), weil die Strassen auf den
	# Chunk-Kanten lagen. Bei 1:1 haengen die Bloecke am echten 110-m-Netz, und
	# der Chunk-Ursprung liegt auf dem Alex — also auf 0.
	var expected: float = CHUNK_SIZE
	for p in positions:
		var on_grid_x: bool = is_zero_approx(fmod(p.x, expected))
		var on_grid_z: bool = is_zero_approx(fmod(p.z, expected))
		assert_true(on_grid_x and on_grid_z,
			"Chunk steht auf dem %0.f-m-Raster (Ursprung Alexanderplatz): %s"
			% [expected, str(p)])
	# Aufraeumen VOR dem Assert-Ende: die Chunks haengen am Autoload, nicht an
	# der Testszene. Werden sie erst nach dem Test freigegeben, trifft der
	# Renderer sie beim Aufraeumen an ("Parameter material is null",
	# "unimplemented base type encountered in renderer scene cull").
	if streamer != null:
		streamer.call("reset")
	for i in 3:
		await get_tree().process_frame


func test_street_props_come_to_rest_on_the_ground() -> void:
	if not ChunkAssets.ready(self):
		return
	# Der Endtest der ganzen Kette: Props fallen nicht mehr durch die Welt.
	# Vorher: 0 von 101 Props ruhten, 92 lagen unter y = -1 (Hoehe stieg
	# unbegrenzt), weil Kollision UND Chunk-Positionierung fehlten.
	var main: Node = _main().instantiate()
	add_child_autofree(main)
	var streamer: Node = get_node_or_null("/root/ChunkStreamer")
	for i in 180:
		await get_tree().process_frame
		if streamer != null and int(streamer.call("loaded_chunk_count")) >= 9:
			break
	# Warten, BIS alle Props ruhen (max. 400 Physik-Frames). Eine feste
	# Frame-Zahl war sporadisch zu knapp: einzelne Props brauchen laenger, bis
	# sie zur Ruhe kommen, und der Test wurde dann grundlos rot.
	#
	# "Ruhen" heisst: schlafend ODER praktisch unbewegt. `sleeping` allein ist
	# zu streng — Godots Sleep-Timer laeuft erst nach einer Weile Stillstand an,
	# und ein Prop, der NACH dem Laden eines weiteren Chunks entsteht, beginnt
	# bei Null. Gemessen: ein Prop lag mit y = 0,22 (Buergersteig) und
	# v = 0,000 auf dem Boden und galt trotzdem als "wach". Die eigentliche
	# Regression — Props, die durch die Welt fallen — faengt der Test
	# darunter ueber `y < -1.0` ab, nicht dieser.
	const REST_SPEED: float = 0.05
	for i in 400:
		await get_tree().physics_frame
		var all_resting: bool = true
		for p in get_tree().get_nodes_in_group(&"physics_props"):
			var body := p as RigidBody3D
			if not body.sleeping and body.linear_velocity.length() > REST_SPEED:
				all_resting = false
				break
		if all_resting:
			break
	var props: Array[Node] = get_tree().get_nodes_in_group(&"physics_props")
	assert_gt(props.size(), 0, "Props vorhanden")
	var below: int = 0
	var sleeping: int = 0
	var rest_speed: float = 0.05
	for p in props:
		var rb := p as RigidBody3D
		if rb.global_position.y < -1.0:
			below += 1
		if rb.sleeping or rb.linear_velocity.length() <= rest_speed:
			sleeping += 1
	assert_eq(below, 0, "kein Prop liegt unter dem Boden (%d von %d)" % [below, props.size()])
	var sleeping_count: int = sleeping
	var total: int = props.size()
	if streamer != null:
		streamer.call("reset")
	for i in 3:
		await get_tree().process_frame
	assert_eq(sleeping_count, total,
		"alle %d Props sind zur Ruhe gekommen (%d ruhen)" % [total, sleeping_count])


func test_boden_wird_nicht_uebermaessig_zerschnitten() -> void:
	if not ChunkAssets.ready(self):
		return
	# Der Boden wird an jeder Grabenkante in Baender zerlegt (Fluss + U-Bahn-
	# Zugaenge). Bei zu vielen Schnitten entstehen hunderte kleiner Boxen — bis
	# 2026-06 lag das bei 6 390 StaticBodies im Spiel, Jolt hat ein Limit von
	# 10 240 und der Spieler hatte danach GAR keine Kollision mehr.
	#
	# Gemessen 2026-12-01: Median 66 Boxen je Chunk, Maximum 208 in Chunk (4,5).
	# Die 208 sind korrekt: dort liegen 29 der 171 Zugaenge, und 29 x 2 Kanten
	# + 2 Chunkraender = 60 Baender ist das erreichbare Minimum. Der Test haelt
	# die Groessenordnung fest, nicht die exakte Zahl.
	var pro_chunk: Array[int] = []
	for cx in 10:
		for cy in 10:
			var path: String = CHUNK_DIR + ("chunk_%d_%d.glb" % [cx, cy])
			if not ResourceLoader.exists(path):
				continue
			var inst: Node3D = _load_and_attach(path.get_file())
			if inst == null:
				continue
			var n: int = 0
			for b in inst.find_children("*", "StaticBody3D", true, false):
				if String(b.name).begins_with("GroundBody"):
					n += 1
			pro_chunk.append(n)
			# `queue_free()`, nicht `free()`: die GLB-Nodes tragen MeshInstances,
			# deren RIDs der Renderer noch haelt. Sofortiges Freigeben fuehrt zu
			# "Parameter \"m\" is null" — und GUT schreibt die Fehler dem NAECHSTEN
			# Test zu (gemessen: test_street_props_come_to_rest_on_the_ground rot).
			inst.queue_free()
	# Erst die Freigaben abwarten, dann auswerten: sonst laufen die 100
	# GLB-Nodes noch im Baum, waehrend der naechste Test seine eigene Welt baut.
	for i in 3:
		await get_tree().process_frame
	assert_gt(pro_chunk.size(), 0, "Chunks geladen")
	if pro_chunk.is_empty():
		return
	var summe: int = 0
	var max_n: int = 0
	for n in pro_chunk:
		summe += n
		max_n = maxi(max_n, n)
	var mittel: float = float(summe) / float(pro_chunk.size())
	# Schwellen mit Reserve ueber dem Messwert 2026-12-01 (Mittel 85, Maximum
	# 208, Summe 8 500). Sie sollen eine Rueckkehr zu 6 390 Bodies IM SPIEL
	# fangen — das waren ~700 je Chunk, also fast das Zehnfache.
	assert_lt(mittel, 200.0,
		"im Mittel unter 200 Bodenboxen je Chunk (gemessen %.0f)" % mittel)
	assert_lt(max_n, 400,
		"kein Chunk ueber 400 Bodenboxen (Maximum %d) — sonst zerfaellt der "
			% max_n + "Boden in Splitter")
	assert_lt(summe, 20000,
		"unter 20 000 Bodenboxen fuer 100 Chunks (gemessen %d)" % summe)


func test_ragdoll_bones_stay_above_ground() -> void:
	if not ChunkAssets.ready(self):
		return
	# Nach dem Tod deaktivierte die Kapsel-Aufraeumroutine ALLE
	# CollisionShape3D — auch die der 13 Ragdoll-Knochen. Der Simulator
	# startete danach mit formlosen Knochen: die Leiche fiel durch die Welt
	# (gemessen: tiefster Knochen y = -21 m). Sichtbar wurde das erst, als die
	# Welt ueberhaupt Kollision hatte.
	var main: Node = _main().instantiate()
	add_child_autofree(main)
	var streamer: Node = get_node_or_null("/root/ChunkStreamer")
	for i in 180:
		await get_tree().process_frame
		if streamer != null and int(streamer.call("loaded_chunk_count")) >= 9:
			break
	for i in 60:
		await get_tree().physics_frame
	var actors: Array[Node] = get_tree().get_nodes_in_group(&"humanoids")
	if actors.is_empty():
		if streamer != null:
			streamer.call("reset")
		pass_test("keine Humanoiden in der Szene")
		return
	var victim := actors[0] as HumanoidActor
	var start_y: float = victim.global_position.y
	victim.die(Vector3(1, 0.3, 0), {"impulse": 120.0, "position": victim.global_position})
	for i in 180:
		await get_tree().physics_frame
	var lowest: float = 999.0
	for node in victim.find_children("*", "PhysicalBone3D", true, false):
		lowest = minf(lowest, (node as PhysicalBone3D).global_position.y)
	if streamer != null:
		streamer.call("reset")
	for i in 3:
		await get_tree().process_frame
	assert_gt(lowest, -1.0,
		"tiefster Ragdoll-Knochen liegt auf dem Boden (y = %.2f, Start %.2f)"
		% [lowest, start_y])
