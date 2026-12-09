extends GutTest
## Tests fuer Paket 4: PauseMenuPanel-Extraktion, ChunkPropSpawner-Modularisierung,
## CityLifeDirector (Hund streicheln, Fuchs-Flucht, Kiez-Umzug) und
## SaveSystem ohne Autoload-Bindung.

const PROBE_SLOT: String = "gut_standalone_probe"


class _TestInteractor extends Node3D:
	var stamina: float = 50.0
	var velocity: Vector3 = Vector3.ZERO
	var _muzzle_timer: float = 0.0
	var _hud: Object = null


func after_each() -> void:
	if get_tree() != null:
		get_tree().paused = false
	SaveSystem.bind_state_for_test(null)
	SaveSystem.delete_save(PROBE_SLOT)


func test_pause_menu_panel_and_hud_compatibility() -> void:
	var hud := GameHUD.new()
	add_child_autofree(hud)
	await get_tree().process_frame

	var opened: bool = hud.toggle_pause()
	assert_true(opened, "Pausemenue laesst sich oeffnen")
	var panel: Variant = hud.get("_pause_panel")
	assert_true(panel is PauseMenuPanel, "_pause_panel nutzt PauseMenuPanel")
	var btns: Dictionary = hud.get("_pause_load_btns") as Dictionary
	assert_has(btns, "slot1", "Slot 1 Ladebutton vorhanden")
	assert_has(btns, "slot2", "Slot 2 Ladebutton vorhanden")
	assert_has(btns, "slot3", "Slot 3 Ladebutton vorhanden")

	hud.set_save_slots_status({"slot1": true, "slot2": false, "slot3": true})
	var b1: Button = btns["slot1"] as Button
	var b2: Button = btns["slot2"] as Button
	assert_false(b1.disabled, "Vorhandener Slot 1 ist aktiv")
	assert_eq(b1.text, "Laden", "Vorhandener Slot zeigt 'Laden'")
	assert_true(b2.disabled, "Leerer Slot 2 bleibt gesperrt")
	assert_eq(b2.text, "Leer", "Leerer Slot zeigt 'Leer'")

	var help_lbl: Label = hud.get("_pause_help_box") as Label
	assert_not_null(help_lbl, "Hilfetext-Label bleibt am HUD erreichbar")
	assert_false(hud.toggle_pause(), "Pausemenue schliesst sauber")
	assert_false(get_tree().paused, "Szenenbaum nach Schliessen entpausiert")


func test_chunk_prop_spawner_normals_and_transit_exclusion() -> void:
	assert_eq(ChunkPropSpawner.PROP_KINDS.size(), 7, "alle 7 Prop-Kategorien")
	var metal_kind: Dictionary = ChunkPropSpawner.PROP_KINDS[1]  # bin (metal)
	var mat: StandardMaterial3D = ChunkPropSpawner.prop_material(metal_kind)
	assert_not_null(mat, "Metall-Prop-Material erzeugt")
	assert_true(mat.normal_enabled, "Metall-Prop nutzt prozedurale Normalmap")
	assert_not_null(mat.normal_texture, "Metall-Normalmap gesetzt")

	var tn := TransitNetwork.new()
	tn.enabled = false
	add_child_autofree(tn)
	tn.carve_rects = [Rect2(10.0, 20.0, 12.0, 8.0)]
	assert_true(ChunkPropSpawner.inside_transit_carve(tn, Vector3(15.0, 0.0, 24.0), 0.5),
		"Punkt im Zugangsgraben blockiert Prop-Spawn")
	assert_false(ChunkPropSpawner.inside_transit_carve(tn, Vector3(120.0, 0.0, 120.0), 0.5),
		"Punkt weit ausserhalb bleibt frei")

	var chunk := Node3D.new()
	chunk.name = "Chunk_0_0"
	var ground := StaticBody3D.new()
	ground.name = "GroundBody_0_0"
	var gcs := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(20.0, 1.0, 20.0)
	gcs.shape = gbox
	ground.add_child(gcs)
	chunk.add_child(ground)

	var bldg := StaticBody3D.new()
	bldg.name = "Building_Test"
	bldg.position = Vector3(30.0, 4.0, 40.0)
	var bcs := CollisionShape3D.new()
	var bbox := BoxShape3D.new()
	bbox.size = Vector3(10.0, 8.0, 12.0)
	bcs.shape = bbox
	bldg.add_child(bcs)
	chunk.add_child(bldg)
	add_child_autofree(chunk)

	var fps: Array[AABB] = ChunkPropSpawner.chunk_footprints(chunk)
	assert_eq(fps.size(), 1, "GroundBody ignoriert, Gebaeude-Grundriss erkannt")
	assert_true(ChunkPropSpawner.overlaps_footprint(fps, Vector3(30.0, 0.0, 40.0), 0.5),
		"Mittelpunkt im Gebaeude erkannt")
	assert_false(ChunkPropSpawner.overlaps_footprint(fps, Vector3(50.0, 0.0, 50.0), 0.5),
		"Freie Flaeche ausserhalb erkannt")


func test_city_life_dog_petting_and_fox_flee_and_relocation() -> void:
	var actor := _TestInteractor.new()
	add_child_autofree(actor)
	var director := CityLifeDirector.new()
	add_child_autofree(director)
	director.setup(actor)
	await get_tree().process_frame

	var walkers: Array = director.get("_walkers") as Array
	assert_gt(walkers.size(), 0, "Mindestens ein Hundegespann gespawnt")
	var first_dog: Node3D = (walkers[0] as Dictionary)["dog"] as Node3D
	var interact_body: Node = first_dog.find_child("AnimalInteract_*", false, false)
	assert_not_null(interact_body, "Hund traegt Interaktions-Collider")
	assert_eq(NpcDialogueHelper.interact_hint_for_node(interact_body),
		"[E] Hund streicheln", "Passender Interaktions-Hinweis am Hund")

	var handler: Variant = interact_body.get_meta(&"on_interact", Callable())
	assert_true(handler is Callable and (handler as Callable).is_valid(),
		"Hund traegt gueltiges Streichel-Callable")
	(handler as Callable).call(actor)
	assert_gt(actor.stamina, 50.0, "Hund streicheln gibt Ausdauer-Bonus")
	assert_gt(float(first_dog.get_meta(&"pet_bounce_t", 0.0)), 0.0,
		"Hund reagiert mit Freudensprung")

	var foxes: Array = director.get("_foxes") as Array
	assert_gt(foxes.size(), 0, "Berliner Stadtfuechse gespawnt")
	var fx: Dictionary = foxes[0] as Dictionary
	var fnode: Node3D = fx["node"] as Node3D
	actor.global_position = fnode.global_position + Vector3(2.0, 0.0, 0.0)
	actor.velocity = Vector3(6.5, 0.0, 0.0)
	var old_pos: Vector3 = fnode.global_position
	director.call("_tick_foxes", 0.2)
	assert_gt(float(fx.get("flee_timer", 0.0)), 3.0,
		"Fuchs geht bei schnellem Spieler in Fluchtmodus")
	assert_gt(fnode.global_position.distance_to(old_pos), 0.3,
		"Fuchs bewegt sich waehrend Flucht deutlich vom Ausgangspunkt weg")

	actor.global_position = Vector3(850.0, 0.0, 850.0)
	director.call("_relocate_distant_entities")
	assert_lt(fnode.global_position.distance_to(actor.global_position), 140.0,
		"Entfernter Fuchs zieht in den neuen Bezirk des Spielers um")

	# Alle 13 Tierarten im CityLifeDirector + Welt-AABB-Hoehennormierung pruefen.
	assert_eq(CityLifeDirector.ANIMAL_MODELS.size(), 13, "Alle 13 CC0-Tiere registriert")
	var wildlife: Array = director.get("_wildlife") as Array
	assert_gte(wildlife.size(), 10, "Stadt- und Umland-Wildtiere gespawnt")
	var checked_kinds: Dictionary = {}
	for entry: Dictionary in wildlife:
		var wn: Node3D = entry["node"] as Node3D
		var kind: String = String(entry["kind"])
		checked_kinds[kind] = true
		var vis: Node3D = wn.get_child(0) as Node3D
		var scaled_aabb: AABB = CityLifeDirector.compute_world_aabb(vis)
		var world_h: float = scaled_aabb.size.y * vis.scale.y
		var target_h: float = float(wn.get_meta(&"target_height", 0.0))
		assert_almost_eq(world_h, target_h, 0.04,
			"Tier '%s' auf Zielhoehe %.2fm normiert (ist %.2fm)" % [kind, target_h, world_h])
		if kind == "cat":
			var cat_body: Node = wn.find_child("AnimalInteract_cat", false, false)
			assert_not_null(cat_body, "Katze traegt Interaktions-Collider")
			assert_eq(NpcDialogueHelper.interact_hint_for_node(cat_body),
				"[E] Katze streicheln", "Katze zeigt eigenen Streichel-Hinweis")
	assert_has(checked_kinds, "boar", "Wildschwein gespawnt")
	assert_has(checked_kinds, "rat", "Ratte gespawnt")
	assert_has(checked_kinds, "bird", "Vogel gespawnt")
	assert_has(checked_kinds, "deer", "Reh gespawnt")
	assert_has(checked_kinds, "stag", "Hirsch gespawnt")


func test_save_system_standalone_bind_state() -> void:
	var gs_script: GDScript = load("res://scripts/game/game_state.gd") as GDScript
	var gs: Node = gs_script.new()
	add_child_autofree(gs)
	gs.set("money", 3210)
	gs.set("wanted_level", 2)
	SaveSystem.bind_state_for_test(gs)
	assert_true(SaveSystem.save_game(PROBE_SLOT, Vector3(4.0, 1.0, -8.0)),
		"Speichern ueber gebundenen GameState funktioniert")
	gs.set("money", 1)
	gs.set("wanted_level", 0)
	assert_true(SaveSystem.load_game(PROBE_SLOT),
		"Laden ueber gebundenen GameState funktioniert")
	assert_eq(int(gs.get("money")), 3210, "Geld ueber Standalone-Binding wiederhergestellt")
	assert_eq(int(gs.get("wanted_level")), 2, "Fahndungsstufe ueber Standalone-Binding wiederhergestellt")
	SaveSystem.bind_state_for_test(null)
	SaveSystem.delete_save(PROBE_SLOT)
