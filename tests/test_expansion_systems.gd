extends GutTest
## Vollstaendige Integrationstests fuer alle Systeme der Ausbaustufen 1–5:
##  * Stil-Harmonizer & Grafikmenue (`AssetStyleHarmonizer`, `GraphicsSettings`, `GraphicsMenuPanel`)
##  * Alkohol-Feuer, Schussfunken-Zuendung, Halte-Pinkeln & NPC-Ekel
##  * Dual-Wielding (`DualWieldSystem`, `DualWieldPanel`), Verlet-Lasso, Hogtie & Shop-Waffen
##  * Fahrzeug-Kofferraum (GLoot + Waffenfach + Save), 6 neue CC0-Fahrzeuge & S-Bahn-/Tram-Surfen
##  * UrbanDetailBuilder, erweiterte POIs (`armory`/`market`), PoiShopPanel & CityLifeDirector (Tiere/Angler)


func before_each() -> void:
	GameState.reset_session()


func after_each() -> void:
	GameState.reset_session()
	get_tree().paused = false


# --- Batch 1: Stil-Harmonizer & Grafik-Einstellungen -----------------------
func test_asset_style_harmonizer_und_overlay() -> void:
	AssetStyleHarmonizer.reset_cache()
	var host := Node3D.new()
	add_child_autofree(host)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(1.0, 0.0, 0.0)
	sm.roughness = 0.05
	sm.metallic = 0.95
	bm.material = sm
	mi.mesh = bm
	host.add_child(mi)

	var changed: int = AssetStyleHarmonizer.harmonize_tree(host, 0.85)
	assert_gte(changed, 1, "StandardMaterial3D wurde harmonisiert")
	assert_lt(sm.albedo_color.s, 0.99, "Grelle Primaerfarbe wurde entsaettigt")
	assert_gt(sm.roughness, 0.05, "Zu spiegelglatte Rauheit normalisiert")
	assert_eq(AssetStyleHarmonizer.harmonize_tree(host, 0.85), 0, "Harmonisierung ist idempotent")

	var layer: CanvasLayer = AssetStyleHarmonizer.ensure_overlay(host)
	assert_not_null(layer, "Style-Harmonizer-Layer angelegt")
	assert_eq(layer.layer, 1, "Overlay liegt auf Layer 1 unter dem HUD (Layer 10)")
	AssetStyleHarmonizer.apply_overlay_settings(layer, "brutalism", 0.75, 1.0, 1.08)
	var rect: ColorRect = layer.get_node_or_null(NodePath("StyleFilterRect")) as ColorRect
	assert_not_null(rect, "StyleFilterRect vorhanden")
	assert_true(rect.visible, "Overlay sichtbar bei Staerke > 0")


func test_graphics_settings_presets_und_menue() -> void:
	GraphicsSettings.reset_to_preset("low")
	var low_cfg: Dictionary = GraphicsSettings.current()
	assert_eq(String(low_cfg["preset"]), "low")
	assert_lt(float(low_cfg["traffic_density"]), 1.0, "Low senkt Verkehrsdichte")

	GraphicsSettings.reset_to_preset("high")
	var high_cfg: Dictionary = GraphicsSettings.current()
	assert_eq(String(high_cfg["preset"]), "high")
	assert_eq(int(high_cfg["shadow_quality"]), 3, "High setzt hoechste Schattenqualitaet")
	assert_gt(int(high_cfg["anti_aliasing"]), 0, "High aktiviert Anti-Aliasing")

	var panel := GraphicsMenuPanel.new()
	add_child_autofree(panel)
	panel.open_panel()
	assert_true(panel.visible, "Grafikmenue oeffnet")
	panel.close_panel()
	assert_false(panel.visible, "Grafikmenue schliesst sauber")
	GraphicsSettings.reset_to_preset("medium")


# --- Batch 2: Alkohol-Feuer, Funken-Zuendung & Urin/Ekel ------------------
func test_alkohol_feuer_und_schussfunken_zuendung() -> void:
	var host := Node3D.new()
	add_child_autofree(host)
	var floor_b := StaticBody3D.new()
	floor_b.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(120, 1, 120)
	cs.shape = bx
	cs.position = Vector3(0, -0.5, 0)
	floor_b.add_child(cs)
	host.add_child(floor_b)

	var player := PlayerController.new()
	host.add_child(player)
	await get_tree().physics_frame
	var fs: FireSystem = player.fire_system
	assert_not_null(fs, "FireSystem vorhanden")
	assert_eq(player.fuel_canisters, 0, "Benzinkanister startet weiter bei 0")
	assert_gte(player.alcohol_bottles, 1, "Alkohol-Flasche startet bereit")

	assert_true(fs.start_trail(FireSystem.FuelType.ALCOHOL), "Alkoholspur gestartet")
	for i in 6:
		player.global_position = Vector3(float(i) * 0.7, 0.0, 0.0)
		fs.tick(0.05)
	fs.stop_trail()
	assert_gte(fs.segment_count(), 3, "Alkoholflecken gelegt")

	# Funken-Zuendung nahe Segment 0.
	assert_true(fs.ignite_near_world(Vector3(0.1, 0.0, 0.0), 1.5),
		"Schussfunke zuendet Alkoholspur")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(fs.ignited, "Spur brennt")
	assert_gt(fs.burning_count(), 0, "Mindestens eine blaue Alkoholflamme aktiv")

	# Loeschen ueber extinguish_near.
	var cleared: int = fs.extinguish_near(Vector3(0.0, 0.0, 0.0), 3.0)
	assert_gt(cleared, 0, "Urin-/Wasserstrahl loescht brennende Segmente")


func test_urination_pitch_und_npc_ekelreaktion() -> void:
	var host := Node3D.new()
	add_child_autofree(host)
	var floor_b := StaticBody3D.new()
	floor_b.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(120, 1, 120)
	cs.shape = bx
	cs.position = Vector3(0, -0.5, 0)
	floor_b.add_child(cs)
	host.add_child(floor_b)
	var player := PlayerController.new()
	host.add_child(player)
	var npc := HumanoidActor.new()
	host.add_child(npc)
	npc.global_position = Vector3(0.0, 0.5, -2.5)
	await get_tree().physics_frame

	player.camera_pivot.rotation.x = 0.0
	assert_true(player.urination.try_start(), "Strahl startet horizontal")
	var dist_up: float = player.global_position.distance_to(player.urination._hit_point)
	player.urination.cancel()
	player.camera_pivot.rotation.x = -0.70
	assert_true(player.urination.try_start(), "Strahl startet steil nach unten")
	var dist_down: float = player.global_position.distance_to(player.urination._hit_point)
	player.urination.cancel()
	assert_gt(dist_up, dist_down, "Hochzielen vergroessert Urin-Reichweite")

	NpcStatusHelper.trigger_disgust_flee(npc, player.global_position)
	assert_gt(int(npc.get_meta(&"disgusted_until", 0)), 0, "NPC hat Ekel-Status gesetzt")


# --- Batch 3: Dual-Wielding, Verlet-Lasso, Hogtie & Shop-Waffen ----------
func test_dual_wield_lasso_hogtie_und_save_roundtrip() -> void:
	var host := Node3D.new()
	add_child_autofree(host)
	var player := PlayerController.new()
	host.add_child(player)
	await get_tree().physics_frame

	assert_eq(String(GameState.WEAPONS[9]["id"]), "lasso", "Lasso liegt auf Index 9")
	var unlock_res: Dictionary = GameState.unlock_shop_weapon("rifle")
	assert_true(bool(unlock_res["ok"]), "Sturmgewehr per Shop freigeschaltet")
	assert_false(GameState.weapon_by_id("rifle").is_empty(), "Sturmgewehr im Waffenrad")

	assert_true(GameState.set_dual_combo("rifle", "pistol"), "Dual-Wield-Kombi gesetzt")
	assert_eq(String(GameState.current_offhand_weapon().get("id", "")), "pistol", "Pistole in Offhand")
	assert_not_null(player.dual_wield.holder, "Offhand-Holder an Kamera vorhanden")
	assert_gt(player.dual_wield.holder.get_child_count(), 0, "Offhand-Sichtmodell gebaut")

	# Panel-Test ohne Orphans.
	var dwp := DualWieldPanel.new()
	add_child_autofree(dwp)
	dwp.open_panel()
	assert_true(dwp.visible, "Dual-Wield-Panel oeffnet")
	dwp.close_panel()
	assert_false(dwp.visible, "Dual-Wield-Panel schliesst")

	# Save/Load-Roundtrip fuer Offhand & Kaufwaffe.
	var slot: String = "gut_dual_save"
	assert_true(SaveSystem.save_game(slot, Vector3(1, 0, 2)), "Speichern klappt")
	GameState.reset_session()
	assert_true(GameState.weapon_by_id("rifle").is_empty(), "Reset entfernt Shop-Waffe wieder")
	assert_eq(GameState.offhand_weapon_index, -1, "Reset leert Offhand")
	assert_true(SaveSystem.load_game(slot, Callable()), "Laden klappt")
	assert_false(GameState.weapon_by_id("rifle").is_empty(), "Shop-Waffe nach Laden wieder da")
	assert_eq(String(GameState.current_offhand_weapon().get("id", "")), "pistol", "Offhand nach Laden wieder da")
	SaveSystem.delete_save(slot)

	# Lasso + Hogtie an einem NPC testen.
	var target := HumanoidActor.new()
	host.add_child(target)
	target.global_position = Vector3(0.0, 0.5, -2.0)
	await get_tree().physics_frame
	player.lasso.attach_to(target)
	assert_true(player.lasso.is_dragging(), "Lasso haelt Ziel")
	assert_true(target.lassoed, "NPC als lassoed markiert")
	assert_true(player.lasso.try_hogtie(), "Hogtie fesselt nahes Ziel")
	assert_true(target.hogtied, "NPC gefesselt (hogtied)")
	assert_false(player.lasso.is_active(), "Lasso nach Hogtie wieder eingeholt")


# --- Batch 4: Kofferraum, 6 neue CC0-Fahrzeuge & TrainSurfSystem ----------
func test_kofferraum_sechs_neue_autos_und_zugsurfen() -> void:
	for sk: StringName in [&"firetruck", &"sports", &"luxury_suv", &"delivery_flat", &"loader", &"race"]:
		var vc := VehicleController.new()
		vc.skin = sk
		add_child_autofree(vc)
		await get_tree().physics_frame
		assert_almost_eq(vc.chassis_size.x, 1.85, 0.01, "Breite fuer %s stimmt" % String(sk))
		assert_gt(vc.chassis_size.y, 0.4, "Hoehe > 0.4 fuer %s" % String(sk))
		assert_lt(vc.chassis_size.y, 1.0, "Hoehe < 1.0 fuer %s" % String(sk))

	# Kofferraum testen (GLoot + Waffenfach + Persistenz).
	var car := VehicleController.new()
	car.skin = &"suv"
	car.trunk_id = "test_suv_01"
	add_child_autofree(car)
	await get_tree().physics_frame
	var tr: VehicleTrunk = car.ensure_trunk()
	assert_not_null(tr, "VehicleTrunk erstellt")
	assert_gt(car.get_interact_prompt().length(), 10, "Kofferraum-Prompt vorhanden")

	var store_res: Dictionary = tr.store_player_weapon("shotgun")
	assert_true(bool(store_res["ok"]), "Schrotflinte in Kofferraum gelegt")
	assert_true(GameState.weapon_by_id("shotgun").is_empty(), "Schrotflinte aus Hand entfernt")
	assert_eq(tr.trunk_weapons.size(), 1, "1 Waffe im Kofferraum")
	var take_res: Dictionary = tr.take_weapon_to_player(0)
	assert_true(bool(take_res["ok"]), "Schrotflinte aus Kofferraum entnommen")
	assert_false(GameState.weapon_by_id("shotgun").is_empty(), "Schrotflinte wieder in Besitz")

	# TrainSurfSystem testen (Tram M10 & S5 Stadtbahn).
	var host := Node3D.new()
	add_child_autofree(host)
	var player := PlayerController.new()
	host.add_child(player)
	var surf := TrainSurfSystem.new()
	host.add_child(surf)
	surf.setup(player)
	await get_tree().physics_frame
	assert_eq(surf._trains.size(), 2, "Tram M10 und S5 Stadtbahn gebaut")
	player.global_position = (surf._trains[0]["cars"][0] as Node3D).global_position + Vector3(1.8, 0.2, 0.0)
	assert_true(surf.mount_nearest_train_roof(player), "[E] Klettern bringt Spieler aufs Zugdach")
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(surf.is_surfing, "TrainSurfSystem erkennt Dach-Surfen aktiv")
	assert_false(surf.get_hud_status().is_empty(), "Surf-HUD-Zeile befuellt")


# --- Batch 5: UrbanDetailBuilder, POI-Shops & CityLifeDirector -------------
func test_urban_details_poi_shops_und_city_life() -> void:
	var host := Node3D.new()
	add_child_autofree(host)
	var chunk_mock := Node3D.new()
	chunk_mock.name = "Chunk_0_0"
	host.add_child(chunk_mock)
	var sf := StreetFurniture.new()
	chunk_mock.add_child(sf)
	var udb := UrbanDetailBuilder.new()
	udb.build_for_chunk(chunk_mock, Vector2i.ZERO)
	assert_not_null(chunk_mock.get_node_or_null(NodePath("UrbanDetails")),
		"UrbanDetails als eigenes Kind neben StreetFurniture erzeugt")
	assert_eq(sf.get_child_count(), 0, "StreetFurniture bleibt unangetastet")

	# PoiShopPanel kauft Waffe & Benzin/Alkohol.
	var player := PlayerController.new()
	host.add_child(player)
	var shop := PoiShopPanel.new()
	add_child_autofree(shop)
	shop.setup(player)
	shop.open_shop("Alex Waffen- & Taktik-Depot", "armory")
	assert_true(shop.is_open(), "PoiShopPanel oeffnet fuer Waffenladen")
	shop.close_shop()
	assert_false(shop.is_open(), "PoiShopPanel schliesst sauber")

	# CityLifeDirector spawnt Hunde/Fuechse ohne Fern-Spawn-Fehler.
	var life := CityLifeDirector.new()
	host.add_child(life)
	life.setup(player)
	await get_tree().physics_frame
	assert_gte(life._walkers.size(), 2, "Mindestens 2 Hundehalter mit Hunden gespawnt")
	assert_gte(life._foxes.size(), 2, "Mindestens 2 Berliner Stadtfuechse gespawnt")


func test_verlet_lasso_physics_drag_and_release() -> void:
	var host := Node3D.new()
	add_child_autofree(host)
	var floor_b := StaticBody3D.new()
	floor_b.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(120, 1, 120)
	cs.shape = bx
	cs.position = Vector3(0, -0.5, 0)
	floor_b.add_child(cs)
	host.add_child(floor_b)

	var player := PlayerController.new()
	host.add_child(player)
	var target := HumanoidActor.new()
	host.add_child(target)
	target.global_position = Vector3(0.0, 0.5, -5.0)
	await get_tree().physics_frame

	player.lasso.throw_lasso(player.global_position + Vector3(0, 1.3, 0), Vector3(0, 0, -1))
	assert_true(player.lasso.is_active(), "Lasso fliegt nach Wurf")
	player.lasso.attach_to(target)
	var start_dist: float = player.global_position.distance_to(target.global_position)
	player.global_position = Vector3(0.0, 0.0, 5.0)
	for _i in 12:
		await get_tree().physics_frame
	assert_true(player.lasso.is_dragging(), "Verlet-Seil schleppt Ziel mit")
	assert_lt(player.global_position.distance_to(target.global_position), start_dist + 4.5,
		"Ziel folgt Spieler innerhalb Seillaenge")
	for pt: Vector3 in player.lasso._pts:
		assert_false(is_nan(pt.x) or is_nan(pt.y) or is_nan(pt.z), "Keine NaN-Seilpunkte")
	player.lasso.release_lasso()
	assert_false(target.lassoed, "Freilassen hebt lassoed auf")


func test_poi_shop_kaufbuttons_und_spaeti_inventar() -> void:
	var host := Node3D.new()
	add_child_autofree(host)
	var player := PlayerController.new()
	host.add_child(player)
	GameState.money = 2500
	var shop := PoiShopPanel.new()
	add_child_autofree(shop)
	shop.setup(player)
	shop.open_shop("Kiez-Spaeti", "market")
	assert_true(shop.is_open(), "Spaeti-Shop offen")

	var clicked: int = 0
	for ch: Node in shop._items_box.get_children():
		if ch is Button and (ch as Button).text.contains("Alkohol"):
			(ch as Button).pressed.emit()
			clicked += 1
			break
	assert_eq(clicked, 1, "Alkohol-Kaufbutton gefunden und gedrueckt")
	assert_gte(player.alcohol_bottles, 2, "Alkohol-Flaschen durch Kauf erhoeht")
	assert_lt(GameState.money, 2500, "Geld abgezogen")
	shop.close_shop()


func test_graphics_save_load_und_apply_to_scene() -> void:
	var host := Node3D.new()
	add_child_autofree(host)
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = Environment.new()
	host.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	host.add_child(sun)
	var layer: CanvasLayer = AssetStyleHarmonizer.ensure_overlay(host)

	GraphicsSettings.reset_to_preset("low")
	GraphicsSettings.set_option("style_preset", "night_neon", true)
	assert_true(GraphicsSettings.save_settings(), "Grafik-JSON gespeichert")
	var loaded: Dictionary = GraphicsSettings.load_settings()
	assert_eq(String(loaded.get("style_preset", "")), "night_neon", "Style-Preset ueberlebt Disk-Save")
	GraphicsSettings.apply_to_scene(host, layer)
	assert_true(we.environment.fog_enabled, "Nebel auf Low aktiviert")
	GraphicsSettings.reset_to_preset("medium")
	GraphicsSettings.save_settings()


func test_vehicle_trunk_save_roundtrip_und_loot_panel() -> void:
	var vc := VehicleController.new()
	vc.skin = &"sedan"
	vc.trunk_id = "roundtrip_sedan_1"
	add_child_autofree(vc)
	await get_tree().physics_frame
	var tr: VehicleTrunk = vc.ensure_trunk()
	assert_not_null(tr, "Trunk erstellt")
	assert_true(bool(tr.store_player_weapon("smg")["ok"]), "MP5 in Kofferraum verstaut")

	var slot: String = "gut_trunk_save"
	assert_true(SaveSystem.save_game(slot, Vector3.ZERO), "Trunk-Save geschrieben")
	GameState.reset_session()
	assert_true(SaveSystem.load_game(slot, Callable()), "Trunk-Save geladen")
	var restored: Dictionary = GameState.vehicle_trunks.get("roundtrip_sedan_1", {}) as Dictionary
	assert_eq((restored.get("weapons", []) as Array).size(), 1, "Waffe im Kofferraum ueberlebt Save/Load")
	SaveSystem.delete_save(slot)
	var lp := LootPanel.new()
	add_child_autofree(lp)
	lp.open_with_trunk(vc)
	assert_true(lp.is_open(), "LootPanel oeffnet fuer Fahrzeug-Kofferraum")
	lp.close()
	assert_false(lp.is_open(), "LootPanel schliesst sauber")
