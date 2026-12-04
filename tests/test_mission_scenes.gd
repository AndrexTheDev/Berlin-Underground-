extends GutTest
## Tests fuer den Szenenbau der Missionen: entsteht am Zielort eine echte
## Szene, sind die Figuren animiert, raeumt die Szene sich wieder ab?

const MISSIONS := "res://data/missions.json"
const MAIN := "res://scenes/main.tscn"

var _missions: Array[Dictionary] = []


func before_each() -> void:
	var raw: String = FileAccess.get_file_as_string(MISSIONS)
	var doc: Variant = JSON.parse_string(raw)
	assert_true(doc is Dictionary, "missions.json lesbar")
	if doc is Dictionary:
		for m: Dictionary in (doc as Dictionary).get("missions", []):
			_missions.append(m)
	MissionSceneBuilder.reset_materials()


# --- Daten ------------------------------------------------------------------
func test_jede_mission_hat_eine_szene() -> void:
	assert_eq(_missions.size(), 4, "vier Missionen")
	for m: Dictionary in _missions:
		assert_true(m.has("scene"), "Mission '%s' hat einen scene-Block" % m.get("id", "?"))
		var scene: Dictionary = m.get("scene", {})
		var figuren: int = 0
		for a: Dictionary in scene.get("actors", []):
			figuren += int(a.get("count", 0))
		assert_gt(figuren, 3, "Mission '%s' hat Figuren (%d)" % [m.get("id", "?"), figuren])


func test_missionen_haben_unterschiedliche_schauplaetze() -> void:
	# Wenn jede Mission dieselbe Szene baut, ist der Szenenbau nur Zierde.
	var profile: Dictionary = {}
	for m: Dictionary in _missions:
		var scene: Dictionary = m.get("scene", {})
		var teile: Array[String] = []
		for a: Dictionary in scene.get("actors", []):
			teile.append("%s:%d" % [a.get("walk_variant", "?"), int(a.get("count", 0))])
		profile[String(m.get("id", ""))] = ",".join(teile)
	var eindeutig: Dictionary = {}
	for key: Variant in profile.keys():
		eindeutig[profile[key]] = true
	assert_eq(eindeutig.size(), profile.size(),
		"jede Mission hat ein eigenes Figurenprofil")


func test_gangarten_der_szenen_existieren_im_katalog() -> void:
	var cat := AnimationLibrarySet.new()
	assert_true(cat.load_from(), "Animationskatalog laedt")
	for m: Dictionary in _missions:
		for a: Dictionary in (m.get("scene", {}) as Dictionary).get("actors", []):
			var v: String = String(a.get("walk_variant", ""))
			if v.is_empty():
				continue
			assert_false(cat.variant_of(v).is_empty(),
				"Mission '%s' nutzt die bekannte Gangart '%s'" % [m.get("id", "?"), v])


# --- Bau --------------------------------------------------------------------
func test_szene_entsteht_am_zielort_mit_figuren_und_requisiten() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	for m: Dictionary in _missions:
		var root: Node3D = MissionSceneBuilder.build(m, parent)
		assert_not_null(root, "Mission '%s' baut eine Szene" % m.get("id", "?"))
		var ziel: Vector3 = Vector3(float(m["target_pos"][0]), float(m["target_pos"][1]),
			float(m["target_pos"][2]))
		assert_almost_eq(root.position.x, ziel.x, 0.001, "Szene steht am Zielort (x)")
		assert_almost_eq(root.position.z, ziel.z, 0.001, "Szene steht am Zielort (z)")
		var stat: Dictionary = MissionSceneBuilder.count_parts(root)
		assert_gt(int(stat["actors"]), 3, "Mission '%s' hat Figuren" % m.get("id", "?"))
		assert_gt(int(stat["props"]), 2, "Mission '%s' hat Requisiten" % m.get("id", "?"))
		assert_gt(int(stat["meshes"]), int(stat["actors"]),
			"die Szene hat sichtbare Geometrie")


func test_figuren_bekommen_ihre_gangart() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	var kotti: Dictionary = {}
	for m: Dictionary in _missions:
		if String(m.get("id", "")) == "kotti_prophet":
			kotti = m
	assert_false(kotti.is_empty(), "kotti_prophet gefunden")
	var root: Node3D = MissionSceneBuilder.build(kotti, parent)
	assert_not_null(root)
	var actor_root: Node = root.get_node(NodePath("Actors"))
	var gangarten: Dictionary = {}
	for child: Node in actor_root.get_children():
		var a: HumanoidActor = child as HumanoidActor
		assert_not_null(a, "Kind von Actors ist ein HumanoidActor")
		gangarten[a.walk_variant] = true
	assert_true(gangarten.has("drunk"), "am Kotti laufen Betrunkene (%s)" % str(gangarten.keys()))
	assert_gt(gangarten.size(), 1, "und nicht nur eine Sorte")


func test_figuren_stehen_im_zielradius() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	for m: Dictionary in _missions:
		var root: Node3D = MissionSceneBuilder.build(m, parent)
		var radius: float = float(m.get("target_radius", 10.0))
		for child: Node in root.get_node(NodePath("Actors")).get_children():
			var a: Node3D = child as Node3D
			var d: float = Vector2(a.position.x, a.position.z).length()
			assert_lte(d, radius + 0.01,
				"Figur von '%s' steht im Zielradius (%.1f <= %.1f)"
					% [m.get("id", "?"), d, radius])


func test_hoechstzahl_figuren_wird_nicht_ueberschritten() -> void:
	# Ein Datenfehler (count: 999) darf das Spiel nicht mit Koerpern fluten.
	var mission := {
		"id": "stress", "target_pos": [0, 0, 0], "target_radius": 20.0,
		"scene": {"actors": [{"id": "Masse", "count": 999, "radius": 15.0}],
			"props": [{"kind": "crate", "count": 999, "radius": 10.0}]},
	}
	var parent := Node3D.new()
	add_child_autofree(parent)
	var root: Node3D = MissionSceneBuilder.build(mission, parent)
	var stat: Dictionary = MissionSceneBuilder.count_parts(root)
	assert_lte(int(stat["actors"]), MissionSceneBuilder.MAX_ACTORS,
		"hoechstens %d Figuren (%d)" % [MissionSceneBuilder.MAX_ACTORS, int(stat["actors"])])
	assert_lte(int(stat["props"]), MissionSceneBuilder.MAX_PROPS,
		"hoechstens %d Requisiten (%d)" % [MissionSceneBuilder.MAX_PROPS, int(stat["props"])])


func test_mission_ohne_scene_block_baut_nichts_und_stuerzt_nicht() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	var root: Node3D = MissionSceneBuilder.build({"id": "leer", "target_pos": [0, 0, 0]}, parent)
	assert_not_null(root, "baut trotzdem einen (leeren) Wurzelknoten")
	var stat: Dictionary = MissionSceneBuilder.count_parts(root)
	assert_eq(int(stat["actors"]), 0, "keine Figuren")
	assert_eq(int(stat["props"]), 0, "keine Requisiten")


func test_materialien_werden_geteilt() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	MissionSceneBuilder.reset_materials()
	for m: Dictionary in _missions:
		MissionSceneBuilder.build(m, parent)
	var materialien: Dictionary = {}
	var meshes: int = 0
	for n: Node in parent.get_children():
		for mesh: Node in _meshes(n):
			meshes += 1
			var inst: MeshInstance3D = mesh as MeshInstance3D
			if inst.material_override != null:
				materialien[inst.material_override.get_instance_id()] = true
	assert_gt(meshes, 20, "genug Meshes fuer die Aussage (%d)" % meshes)
	assert_lt(materialien.size(), 12,
		"alle Szenen teilen wenige Materialien (%d fuer %d Meshes)"
			% [materialien.size(), meshes])


func _meshes(node: Node) -> Array[Node]:
	var out: Array[Node] = []
	if node is MeshInstance3D:
		out.append(node)
	for c: Node in node.get_children():
		out.append_array(_meshes(c))
	return out


# --- Halter -----------------------------------------------------------------
func test_halter_baut_einmal_und_raeumt_ab() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	var halter := MissionScene.new()
	add_child_autofree(halter)
	halter.setup(parent)
	var m: Dictionary = _missions[0]
	var id: String = String(m["id"])
	var a: Node3D = halter.build_for(m)
	var b: Node3D = halter.build_for(m)
	assert_not_null(a, "Szene gebaut")
	assert_eq(a, b, "zweimal build_for baut nicht doppelt")
	assert_true(halter.has_scene(id), "Halter kennt die Szene")
	assert_eq(parent.get_child_count(), 1, "genau eine Szene unter dem Elternknoten")
	halter.clear(id)
	assert_false(halter.has_scene(id), "nach clear ist sie weg")
	assert_eq(parent.get_child_count(), 0, "und aus dem Baum entfernt")


func test_halter_ignoriert_mission_ohne_szene() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	var halter := MissionScene.new()
	add_child_autofree(halter)
	halter.setup(parent)
	assert_null(halter.build_for({"id": "leer", "target_pos": [0, 0, 0]}),
		"Mission ohne scene-Block bekommt keine Szene")
	assert_eq(parent.get_child_count(), 0, "und nichts wird angehaengt")


func test_fortschritt_faerbt_die_markierung() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	var halter := MissionScene.new()
	add_child_autofree(halter)
	halter.setup(parent)
	var m: Dictionary = _missions[0]
	halter.build_for(m)
	assert_true(halter.set_progress(String(m["id"]), 0.0), "Farbe bei 0 % gesetzt")
	var root: Node3D = halter.scene_of(String(m["id"]))
	var ring: Node = root.get_node(NodePath("ObjectiveRing"))
	var erstes: MeshInstance3D = ring.get_child(0) as MeshInstance3D
	var rot: Color = (erstes.material_override as StandardMaterial3D).albedo_color
	halter.set_progress(String(m["id"]), 1.0)
	var gruen: Color = (erstes.material_override as StandardMaterial3D).albedo_color
	assert_gt(gruen.g, rot.g, "bei 100 % ist die Markierung gruener als bei 0 %")
	assert_lt(gruen.r, rot.r, "und weniger rot")


func test_szene_stirbt_mit_der_figur_weiter_reichung() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	var halter := MissionScene.new()
	add_child_autofree(halter)
	halter.setup(parent)
	var m: Dictionary = _missions[0]
	halter.build_for(m)
	watch_signals(halter)
	var root: Node3D = halter.scene_of(String(m["id"]))
	var actor: HumanoidActor = root.get_node(NodePath("Actors")).get_child(0) as HumanoidActor
	actor.died.emit(actor)
	assert_signal_emitted(halter, "actor_died", "Tod einer Szenen-Figur wird weitergereicht")


# --- Im echten Spiel --------------------------------------------------------
func test_mission_start_baut_die_szene_im_spiel() -> void:
	SaveSystem.delete_save("slot1")
	GameState.reset_session()
	var main: Node = load(MAIN).instantiate()
	add_child_autofree(main)
	for i in 70:
		await get_tree().process_frame
	var halter: MissionScene = main.get("mission_scenes") as MissionScene
	var missions: MissionSystem = main.get("missions") as MissionSystem
	assert_not_null(halter, "Missionsszenen-Halter existiert")
	assert_not_null(missions, "Missionssystem existiert")
	if halter == null or missions == null:
		return
	# `kotti_prophet` verlangt `alex_first_look` — die Missionskette gilt auch
	# fuer den Szenenbau. Ohne Vorbedingung startet die Mission nicht (und der
	# Test hat genau das gemeldet).
	assert_true(missions.start_mission("alex_first_look"), "erste Mission startet")
	missions.report_event("reach", 1)
	missions.tick(0.1)
	assert_true(missions.start_mission("kotti_prophet"), "zweite Mission startet")
	await get_tree().process_frame
	assert_true(halter.has_scene("kotti_prophet"), "Szene wurde beim Start gebaut")
	var stat: Dictionary = halter.stats("kotti_prophet")
	assert_gt(int(stat["actors"]), 3, "mit Figuren (%d)" % int(stat["actors"]))
	assert_gt(int(stat["meshes"]), 10, "und sichtbarer Geometrie")


func test_mission_abschluss_raeumt_die_szene() -> void:
	SaveSystem.delete_save("slot1")
	GameState.reset_session()
	var main: Node = load(MAIN).instantiate()
	add_child_autofree(main)
	for i in 70:
		await get_tree().process_frame
	var halter: MissionScene = main.get("mission_scenes") as MissionScene
	var missions: MissionSystem = main.get("missions") as MissionSystem
	if halter == null or missions == null:
		assert_true(false, "Szene oder Missionen fehlen")
		return
	missions.start_mission("alex_first_look")
	await get_tree().process_frame
	assert_true(halter.has_scene("alex_first_look"), "Szene steht")
	# Ziel erreichen: die Mission "reach" schliesst beim Betreten der Zone ab.
	var actor_root: Node = main.get("actor_root")
	assert_not_null(actor_root, "Actor-Root existiert")
	GameState.set_mission_state("alex_first_look", "active")
	missions.report_event("reach", 1)
	missions.tick(0.1)
	await get_tree().process_frame
	assert_true(missions.is_completed("alex_first_look"), "Mission ist abgeschlossen")
	assert_false(halter.has_scene("alex_first_look"),
		"nach dem Abschluss ist die Szene abgebaut")
