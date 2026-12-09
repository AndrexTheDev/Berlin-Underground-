extends GutTest
## Tests fuer den Szenenbau der Missionen: entsteht am Zielort eine echte
## Szene, sind die Figuren animiert, raeumt die Szene sich wieder ab?

const MISSIONS := "res://data/missions.json"
const MAIN := "res://scenes/main.tscn"

var _missions: Array[Dictionary] = []


func before_each() -> void:
	_missions.clear()
	var raw: String = FileAccess.get_file_as_string(MISSIONS)
	var doc: Variant = JSON.parse_string(raw)
	assert_true(doc is Dictionary, "missions.json lesbar")
	if doc is Dictionary:
		for m: Dictionary in (doc as Dictionary).get("missions", []):
			_missions.append(m)
	MissionSceneBuilder.reset_materials()


# --- Daten ------------------------------------------------------------------
func test_jede_mission_hat_eine_szene() -> void:
	assert_gte(_missions.size(), 4, "mindestens vier Missionen (sind %d)" % _missions.size())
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
		# Szene SOFORT freigeben. Mit acht Missionen (vorher vier) sammelten
		# sich sonst ~80 Figuren mit je ~26 Physikkoerpern an, und Jolt meldete
		# "Maximum number of bodies" — ein Testartefakt, kein Spielfehler.
		parent.remove_child(root)
		root.free()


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
	# Eine Mission bauen, zaehlen, SOFORT freigeben. Acht Szenen gleichzeitig
	# sind ~80 Figuren mit je ~26 Physikkoerpern — mehr als der Jolt-Raum
	# verkraftet (gemessen: "Maximum number of bodies", 21 352 Folgemeldungen).
	# Die Material-IDs bleiben gueltig, weil `MissionSceneBuilder` seine
	# Materialien statisch haelt und nicht mit den Knoten freigibt.
	var materialien: Dictionary = {}
	var meshes: int = 0
	for m: Dictionary in _missions:
		var root: Node3D = MissionSceneBuilder.build(m, parent)
		for n: Node in [root]:
			for mesh: Node in _meshes(n):
				meshes += 1
				var inst: MeshInstance3D = mesh as MeshInstance3D
				if inst.material_override != null:
					materialien[inst.material_override.get_instance_id()] = true
		parent.remove_child(root)
		root.free()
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


# --- Rollen ----------------------------------------------------------------
## Vorher war `role` in `data/missions.json` reine Zierde: der Szenenbauer
## schrieb sie als Meta, und **niemand las sie**. Gemessen in einem Lauf ueber
## 120 Physikframes: die Wache am Kotti lief 18,15 m von ihrem Posten weg und
## fiel dabei ins Leere (y = -10,02), weil unter einer freien Position kein
## Boden lag; ein Kontaktleut stand ebenso wenig still wie ein Passant.
##
## Die Tests hier messen das Verhalten, nicht das Meta.

## Baut eine Testebene mit Boden. Ohne Kollision faellt jede Figur ins Nichts,
## und `_guard_void()` setzt sie dann per `nearest_street_point()` um — das sah
## im ersten Messlauf wie "Wandern" aus (18 m "Bewegung" ohne einen Schritt).
func _ebene() -> StaticBody3D:
	var boden := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600.0, 1.0, 600.0)
	shape.shape = box
	boden.add_child(shape)
	boden.position = Vector3(0, -0.5, 0)
	add_child_autofree(boden)
	return boden


func _figur(rolle: String, pos: Vector3) -> HumanoidActor:
	var a := HumanoidActor.new()
	add_child_autofree(a)
	a.global_position = pos
	a.apply_mission_role(rolle)
	return a


func test_rollen_setzen_sichtweite() -> void:
	var passant := _figur("civilian", Vector3(2, 0.1, 2))
	var wache := _figur("guard", Vector3(6, 0.1, 6))
	var kontakt := _figur("contact", Vector3(10, 0.1, 10))
	assert_eq(passant.role, HumanoidActor.Role.CIVILIAN)
	assert_eq(wache.role, HumanoidActor.Role.GUARD)
	assert_eq(kontakt.role, HumanoidActor.Role.CONTACT)
	assert_almost_eq(passant.sight_radius(), 12.0, 0.01, "Passant sieht 12 m")
	assert_almost_eq(wache.sight_radius(), 24.0, 0.01, "Wache sieht 24 m")
	assert_almost_eq(kontakt.sight_radius(), 14.0, 0.01, "Kontakt sieht 14 m")
	assert_gt(wache.sight_radius(), passant.sight_radius(), "Wache sieht weiter")
	assert_true(wache.is_witness(), "Wache ist Zeuge")
	assert_false(passant.is_witness(), "Passant ist kein Zeuge")


func test_wache_bleibt_auf_dem_posten() -> void:
	_ebene()
	var wache := _figur("guard", Vector3(12, 0.2, 26))
	var start: Vector3 = wache.global_position
	for i in 120:
		await get_tree().physics_frame
	var d: float = Vector2(wache.global_position.x - start.x,
		wache.global_position.z - start.z).length()
	assert_true(is_on_floor_or_close(wache), "Wache steht auf dem Boden (y=%.2f)" % wache.global_position.y)
	assert_lt(d, 0.05, "Wache bleibt am Posten (%.3f m gewandert)" % d)
	assert_lt(absf(wache.global_position.y - start.y), 0.3, "und faellt nicht")


func test_kontakt_steht_still_und_dreht_nicht() -> void:
	_ebene()
	var kontakt := _figur("contact", Vector3(-20, 0.2, 14))
	var start: Vector3 = kontakt.global_position
	for i in 90:
		await get_tree().physics_frame
	var d: float = Vector2(kontakt.global_position.x - start.x,
		kontakt.global_position.z - start.z).length()
	assert_lt(d, 0.05, "Kontaktleut bleibt stehen (%.3f m)" % d)
	assert_almost_eq(kontakt.rotation.y, 0.0, 0.001,
		"und schaut starr in eine Richtung (kein Umschauen wie eine Wache)")


func test_wache_schaut_sich_um() -> void:
	_ebene()
	var wache := _figur("guard", Vector3(40, 0.2, -40))
	var gesehen: Array[float] = []
	for i in 90:
		await get_tree().physics_frame
		gesehen.append(wache.rotation.y)
	var min_y: float = gesehen[0]
	var max_y: float = gesehen[0]
	for y: float in gesehen:
		min_y = minf(min_y, y)
		max_y = maxf(max_y, y)
	assert_gt(max_y - min_y, 0.05,
		"die Wache dreht den Kopf (Spanne %.3f rad)" % (max_y - min_y))


func test_passant_wandert_weiter() -> void:
	_ebene()
	# Der Passant braucht Strassendaten fuer sein Ziel — der Test prueft nur,
	# dass er sich ueberhaupt bewegt. Gelandet wird im echten Chunk.
	var passant := _figur("civilian", Vector3(0, 0.2, 0))
	var start: Vector3 = passant.global_position
	for i in 240:
		await get_tree().physics_frame
	var d: float = Vector2(passant.global_position.x - start.x,
		passant.global_position.z - start.z).length()
	assert_gt(d, 0.5, "ein Passant laeuft los (%.2f m)" % d)


func test_wachen_aus_den_missionsdaten_sind_zeugen_mit_hp() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	# kotti_prophet: 2 Wachen, 120 HP laut Daten.
	var kotti: Dictionary = {}
	for m: Dictionary in _missions:
		if String(m.get("id", "")) == "kotti_prophet":
			kotti = m
	assert_false(kotti.is_empty(), "kotti_prophet gefunden")
	var root: Node3D = MissionSceneBuilder.build(kotti, parent)
	var wachen: Array[HumanoidActor] = []
	var passanten: int = 0
	for child: Node in root.get_node(NodePath("Actors")).get_children():
		var a: HumanoidActor = child as HumanoidActor
		if a == null:
			continue
		if a.role == HumanoidActor.Role.GUARD:
			wachen.append(a)
		else:
			passanten += 1
	assert_eq(wachen.size(), 2, "zwei Wachen am Kotti")
	assert_eq(passanten, 11, "elf Passanten am Kotti")
	for w: HumanoidActor in wachen:
		assert_true(w.is_on_post(), "Wache '%s' steht auf Posten" % w.name)
		assert_almost_eq(w.max_health, 120.0, 0.01, "Wache hat die HP aus den Daten")
		assert_eq(w.health, w.max_health, "und startet voll")
		assert_eq(String(w.get_meta(&"mission_role", "")), "guard", "Rolle im Meta")


func test_wache_ohne_hp_angabe_bekommt_mehr_als_ein_passant() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	var mission := {
		"id": "ohne_hp", "target_pos": [0, 0, 0], "target_radius": 10.0,
		"scene": {"actors": [{"id": "Wache", "role": "guard", "count": 1}]},
	}
	var root: Node3D = MissionSceneBuilder.build(mission, parent)
	var w: HumanoidActor = root.get_node(NodePath("Actors")).get_child(0) as HumanoidActor
	assert_almost_eq(w.max_health, 140.0, 0.01, "Wachen-Standard 140 HP")
	assert_gt(w.max_health, 100.0, "mehr als ein Buerger")


func test_feuer_weckt_nur_wachen_als_zeugen() -> void:
	# Sichtweite ist erst dann eine Regel und keine Zahl, wenn jemand sie liest.
	var wache := _figur("guard", Vector3(0, 0.2, 0))
	var passant := _figur("civilian", Vector3(3, 0.2, 0))
	assert_true(wache.can_witness(Vector3(20, 0.2, 0)),
		"Wache sieht ein Feuer 20 m entfernt (Sicht 24 m)")
	assert_false(wache.can_witness(Vector3(30, 0.2, 0)),
		"aber nicht 30 m entfernt")
	assert_false(passant.can_witness(Vector3(3, 0.2, 0)),
		"ein Passant direkt daneben ist kein Zeuge")


## Kleine Hilfe: steht die Figur auf dem Boden (oder nur minimal darueber)?
func is_on_floor_or_close(a: HumanoidActor) -> bool:
	return a.global_position.y > -1.0
