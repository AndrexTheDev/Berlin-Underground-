extends GutTest

const HudStatusTextHelperScript := preload("res://scripts/ui/hud_status_text_helper.gd")

## Abnahme: HUD zeigt stimmige Werte, Audio spielt und positioniert.
##
## Befund: die FPS-Zeile gab `officer_count()` als "Autos" und
## `police_cars.size()` als "Beamte" aus — vertauscht — und die zivilen
## Fahrzeuge des Verkehrsmanagers fehlten ganz. Gemessen meldete sie
## "0 Autos", waehrend 6 Fahrzeuge fuhren.

var _main: Node


func before_each() -> void:
	GameState.reset_session()
	_main = load("res://scenes/main.tscn").instantiate()
	add_child_autofree(_main)
	for i in 90:
		await get_tree().process_frame
		if get_tree().get_nodes_in_group(&"physics_props").size() >= 40:
			break
	await get_tree().process_frame


func after_each() -> void:
	GameState.reset_session()


func test_hud_builds_its_widgets() -> void:
	var hud: Node = _main.get("hud")
	assert_not_null(hud, "HUD existiert")
	assert_not_null(hud.get("_hp_bar"), "HP-Balken gebaut")
	assert_not_null(hud.get("_mission_label"), "Missionszeile gebaut")
	assert_not_null(hud.get("_fps_label"), "Statuszeile gebaut")
	assert_not_null(hud.get("_minimap"), "Minimap gebaut")
	assert_not_null(hud.get("_special_rect"), "Spezialeffekt-Overlay gebaut")
	assert_not_null(hud.get("_stamina_bar"), "Ausdauerbalken gebaut")
	assert_not_null(hud.get("_special_bar"), "Spezialbalken gebaut")
	assert_not_null(hud.get("_money_label"), "Geldanzeige gebaut")
	assert_not_null(hud.get("_ammo_label"), "Munitionsanzeige gebaut")
	assert_not_null(hud.get("_compass_label"), "Kompassanzeige gebaut")
	var stars: Array = hud.get("_stars")
	assert_eq(stars.size(), 5, "Fuenf Fahndungssterne gebaut")


func test_compass_helper_shows_heading_mission_and_waypoint() -> void:
	var missions: MissionSystem = _main.get("missions") as MissionSystem
	assert_true(missions.start_mission("alex_first_look"), "Mission startet")
	var player := Node3D.new()
	add_child_autofree(player)
	player.global_position = Vector3(0.0, 1.0, 100.0)
	var hud: Node = _main.get("hud")
	hud.set("player", player)
	hud.set("custom_waypoint", Vector3(100.0, 1.0, 100.0))
	hud.call("_update_compass")
	var compass: Label = hud.get("_compass_label") as Label
	assert_true(compass.text.contains("[ N 000° ]"), "Kompass zeigt Nordkurs")
	assert_true(compass.text.contains("Ziel: 100 m (N)"), "Kompass zeigt Missionsziel und Richtung")
	assert_true(compass.text.contains("GPS: 100 m (O)"), "Kompass zeigt GPS-Wegpunkt und Richtung")


func test_active_mission_position_helper_uses_current_stage_target() -> void:
	var missions: MissionSystem = _main.get("missions") as MissionSystem
	assert_true(missions.start_mission("alex_first_look"), "Mission startet")
	assert_eq(HudStatusTextHelperScript.active_mission_pos(missions), Vector3(0.0, 1.0, 0.0),
		"HUD-Helfer liest das Ziel der aktuellen Etappe")


func test_weapon_text_helper_shows_weapon_offhand_and_ammo() -> void:
	GameState.select_weapon(3)
	GameState.select_offhand_weapon(4)
	var weapon_label := Label.new()
	var ammo_label := Label.new()
	add_child_autofree(weapon_label)
	add_child_autofree(ammo_label)
	HudStatusTextHelperScript.update_weapon_text(
		weapon_label, ammo_label, _main.get("player") as Node3D)
	assert_true(weapon_label.text.contains("Pistole"), "HUD zeigt die Hauptwaffe")
	assert_true(weapon_label.text.contains("Links: Schrotflinte [RMB]"), "HUD zeigt die linke Waffe")
	assert_eq(ammo_label.text, "96", "HUD zeigt die Munition der Hauptwaffe")


func test_hp_bar_follows_player_health_and_turns_red() -> void:
	var hud: Node = _main.get("hud")
	var player: Node = _main.get("player")
	player.set("health", 100.0)
	await get_tree().process_frame
	assert_almost_eq(float((hud.get("_hp_bar") as ProgressBar).value), 100.0, 1.0,
		"HP-Balken zeigt volle Gesundheit")
	player.set("health", 20.0)
	await get_tree().process_frame
	assert_almost_eq(float((hud.get("_hp_bar") as ProgressBar).value), 20.0, 1.0,
		"HP-Balken folgt dem Schaden")
	var modulate_color: Color = (hud.get("_hp_bar") as ProgressBar).modulate
	assert_gt(modulate_color.r, modulate_color.g, "unter 35 HP wird der Balken rot")


func test_mission_label_follows_the_mission_system() -> void:
	var hud: Node = _main.get("hud")
	var missions: Node = _main.get("missions")
	assert_true(missions.call("start_mission", "alex_first_look"), "Mission startet")
	await get_tree().process_frame
	var m_title: String = String((missions.get("active_mission") as Dictionary).get("title", "Alex"))
	assert_true(String((hud.get("_mission_label") as Label).text).contains(m_title),
		"HUD zeigt den Missionstitel")
	var player: Node3D = _main.get("player") as Node3D
	player.global_position = Vector3(0, 1.0, 0)
	missions.call("tick", 0.016)
	await get_tree().process_frame
	assert_true(String((hud.get("_mission_label") as Label).text).contains("erledigt"),
		"HUD meldet den Abschluss")


func test_status_line_counts_real_vehicles() -> void:
	# Der Verkehrsmanager muss auffindbar sein (Gruppe "traffic_manager"),
	# sonst zaehlt das HUD zivile Fahrzeuge als 0.
	var traffic: Node = get_tree().get_first_node_in_group(&"traffic_manager")
	assert_not_null(traffic, "Verkehrsmanager ist in der Gruppe auffindbar")
	var hud: Node = _main.get("hud")
	for i in 200:
		await get_tree().process_frame
		if int(traffic.call("get_active_count")) > 0:
			break
	await get_tree().process_frame
	var civilian_cars: int = int(traffic.call("get_active_count"))
	var police: Node = _main.get("police")
	var police_cars: Array = police.get("police_cars") as Array
	var total_cars: int = civilian_cars + police_cars.size()
	# Das HUD zaehlt beide Fahrzeuggruppen. Aktualisiere es aus demselben
	# synchronen Snapshot, damit ein Polizeiauto nicht zwischen Erwartungswert
	# und Label-Update auftaucht.
	hud.call("_process", 0.0)
	var line: String = String((hud.get("_fps_label") as Label).text)
	assert_true(line.contains("%d Autos" % total_cars),
		"Statuszeile nennt %d zivile und Polizeifahrzeuge: '%s'" % [total_cars, line])
	assert_true(line.contains("%d Beamte" % int(police.call("officer_count"))),
		"und die richtige Zahl Beamter: '%s'" % line)


func test_audio_has_streams_and_a_listener() -> void:
	assert_gt(AudioDirector.call("stream_count"), 5, "Sounds sind synthetisiert")
	var listener: Variant = AudioDirector.get("_listener")
	assert_not_null(listener, "Audio hat einen Listener (Kamera)" as String)
	assert_true(is_instance_valid(listener as Object), "Listener ist gueltig")


func test_play_at_starts_a_pool_player() -> void:
	var player: Node3D = _main.get("player") as Node3D
	AudioDirector.call("play_at", &"gunshot_pistol", player.global_position + Vector3(1, 0, 0), 0.8, 1.0)
	await get_tree().process_frame
	var playing: int = 0
	for p: AudioStreamPlayer3D in AudioDirector.get("_players"):
		if p.playing:
			playing += 1
	assert_gt(playing, 0, "play_at startet einen Pool-Player")


func test_audio_skips_sounds_out_of_range() -> void:
	var player: Node3D = _main.get("player") as Node3D
	var before: int = 0
	for p: AudioStreamPlayer3D in AudioDirector.get("_players"):
		if p.playing:
			before += 1
	# 5 km entfernt: darf nicht abgespielt werden.
	var weit: Vector3 = player.global_position + Vector3(5000, 0, 0)
	AudioDirector.call("play_at", &"gunshot_pistol", weit, 1.0, 1.0)
	await get_tree().process_frame
	# Geprueft wird, WO die spielenden Player stehen — nicht, wie VIELE spielen.
	# Die alte Zaehlung (before == after) war sporadisch rot, weil ein anderer
	# Sound im selben Frame natuerlich zu Ende ging: gemessen 1 von 4 Laeufen.
	# Der Test hat dann die Wiedergabe anderswo gemeldet, obwohl `play_at` die
	# ferne Position korrekt verworfen hatte.
	var fern: int = 0
	for p: AudioStreamPlayer3D in AudioDirector.get("_players"):
		if p.playing and p.global_position.distance_to(weit) < 100.0:
			fern += 1
	assert_eq(fern, 0, "Schaeden ausserhalb der Hoerweite starten keinen Player")
	assert_gte(before, 0, "Vorher-Zaehlung bleibt als Diagnose erhalten")


# --- Pausenmenue -------------------------------------------------------------
# Vorher tat ESC nur die Maus umschalten; einen Weg, das Spiel zu beenden oder
# zu pausieren, gab es nicht. Fuer eine Release-Fassung ist das ein Blocker.

func test_escape_toggles_pause_and_restores_time() -> void:
	var hud: Node = _main.get("hud")
	assert_not_null(hud, "HUD existiert")
	if hud == null:
		return
	assert_false(get_tree().paused, "das Spiel startet ungepausiert")
	assert_true(bool(hud.call("toggle_pause")), "ESC pausiert")
	assert_true(get_tree().paused, "der Baum ist pausiert")
	assert_false(bool(hud.call("toggle_pause")), "zweites ESC setzt fort")
	assert_false(get_tree().paused, "der Baum laeuft wieder")
	# Aufraeumen: ein pausierter Baum wuerde jeden folgenden Test einfrieren.
	get_tree().paused = false


func test_pause_panel_reacts_while_the_tree_is_paused() -> void:
	var hud: Node = _main.get("hud")
	assert_not_null(hud, "HUD existiert")
	if hud == null:
		return
	hud.call("toggle_pause")
	# Die Falle beim Bau eines Pausenmenues: steht das Panel auf dem
	# Standard-`process_mode`, pausiert der Baum auch das Menue — die Knoepfe
	# reagieren dann nicht mehr und man kommt aus der Pause nicht heraus.
	var panel: Control = hud.get("_pause_panel") as Control
	assert_not_null(panel, "Panel wurde gebaut")
	if panel != null:
		assert_eq(panel.process_mode, Node.PROCESS_MODE_ALWAYS,
			"das Menue verarbeitet auch im pausierten Baum")
		assert_true(panel.visible, "und ist sichtbar")
	assert_true(hud.has_signal("pause_save_requested"),
		"das Speichern laeuft ueber ein Signal, nicht ueber SaveSystem im HUD")
	get_tree().paused = false


# --- Audio-Bus ---------------------------------------------------------------
# `project.godot` verwies auf `res://assets/audio/default_bus_layout.tres`.
# Die Datei liegt unter `/assets/**` (gitignored) und wurde von nichts
# erzeugt — im frischen Klon fehlt sie. Dann gibt es nur `Master`, und
# `AudioStreamPlayer3D.bus = "SFX"` zeigt ins Leere: Godot schaltet den
# Player stumm und schreibt nur eine Warnung.

func test_sfx_bus_existiert_und_die_pool_player_haengen_daran() -> void:
	var idx: int = AudioServer.get_bus_index(&"SFX")
	assert_ne(idx, -1, "Audio-Bus 'SFX' existiert (wird prozedural angelegt)")
	var krumm: Array[String] = []
	for p: AudioStreamPlayer3D in AudioDirector.get("_players"):
		if p.bus != &"SFX":
			krumm.append(String(p.bus))
	assert_eq(krumm.size(), 0,
		"alle Pool-Player haengen am SFX-Bus, nicht: %s" % str(krumm))
	if idx != -1:
		var send: StringName = AudioServer.get_bus_send(idx)
		assert_eq(String(send), "Master", "SFX sendet an Master (hoerbar)")


func test_projektdatei_verweist_nur_auf_vorhandene_pfade() -> void:
	# Ein `res://`-Pfad in project.godot, der nicht existiert, faellt beim
	# Start nur als stille Warnung auf — und in einem gitignorierten Ordner
	# ist er im frischen Klon IMMER tot.
	var raw: String = FileAccess.get_file_as_string("res://project.godot")
	var tot: Array[String] = []
	var start: int = 0
	while true:
		var at: int = raw.find("\"res://", start)
		if at == -1:
			break
		var end: int = raw.find("\"", at + 1)
		if end == -1:
			break
		start = end + 1
		var path: String = raw.substr(at + 1, end - at - 1)
		# Nur Dateien pruefen, keine Verzeichnisse: `ResourceLoader.exists()`
		# ist bei noch nicht importierten Assets unzuverlaessig.
		if path.ends_with("/") or path.contains(",") or path.contains(" "):
			continue
		if not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(
				ProjectSettings.globalize_path(path)):
			tot.append(path)
	assert_eq(tot.size(), 0,
		"project.godot verweist auf fehlende Dateien: %s" % str(tot))


func test_missionsmenue_listet_und_startet_einen_auftrag() -> void:
	# Vorher hatte `start_mission()` ausserhalb der Tests KEINEN Aufrufer:
	# vier Auftraege lagen in `data/missions.json`, das HUD zeigte keinen
	# davon, und das Spiel war nicht durchspielbar.
	var hud: Node = _main.get("hud")
	var missions: Node = _main.get("missions")
	assert_not_null(hud, "HUD existiert")
	assert_not_null(missions, "Missionssystem existiert")
	assert_gt(missions.call("available_missions").size(), 0,
		"mindestens ein Auftrag ist von Anfang an verfuegbar")
	var offen: bool = hud.call("toggle_mission_menu")
	assert_true(offen, "Tab oeffnet die Auswahl")
	assert_true(hud.get("_mission_open"), "Zustand offen")
	var panel: Control = hud.get("_mission_panel") as Control
	assert_not_null(panel, "Mission-Panel gebaut")
	if panel != null:
		assert_true(panel.visible, "Panel wird sichtbar")
		assert_eq(panel.process_mode, Node.PROCESS_MODE_ALWAYS,
			"Mission-Panel reagiert bei pausiertem Baum")
	var liste: Node = hud.get("_mission_list")
	assert_not_null(liste, "Liste gebaut")
	assert_gt(liste.get_child_count(), 0, "Liste hat Eintraege")
	# Ersten Eintrag klicken wie ein Spieler.
	var knopf: Button = null
	for child: Node in liste.get_children():
		if child is Button:
			knopf = child as Button
			break
	assert_not_null(knopf, "mindestens ein Auftragsknopf")
	var vorher: int = missions.call("available_missions").size()
	knopf.pressed.emit()
	await get_tree().process_frame
	assert_false(missions.get("active_mission").is_empty(),
		"nach dem Klick laeuft ein Auftrag")
	assert_eq(missions.call("available_missions").size(), vorher,
		"ein laufender Auftrag verschwindet nicht aus der Liste")
	assert_false(hud.get("_mission_open"), "Auswahl schliesst nach dem Start")
	assert_true(bool(hud.call("toggle_mission_menu")), "Menue laesst sich erneut oeffnen")
	assert_true(hud.get("_mission_open"), "Zustand ist erneut offen")
	if panel != null:
		assert_true(panel.visible, "Panel wird erneut sichtbar")
	assert_gt(liste.get_child_count(), 0, "Auftragsliste bleibt nach erneutem Oeffnen gefuellt")
	assert_false(bool(hud.call("toggle_mission_menu")), "Menue laesst sich wieder schliessen")
	assert_false(hud.get("_mission_open"), "Zustand bleibt geschlossen")
	if panel != null:
		assert_false(panel.visible, "Panel wird wieder ausgeblendet")
	get_tree().paused = false


func test_steal_vehicle_ziel_ist_erreichbar() -> void:
	# `taxi_wars` hat das Objective `steal_vehicle`. Es gab keinen einzigen
	# Aufruf von `report_event("steal_vehicle", ...)` im Spiel — die Mission
	# liess sich starten und nie abschliessen.
	var missions: Node = _main.get("missions")
	var player: Node = _main.get("player")
	assert_true(missions.call("start_mission", "alex_first_look"),
		"erste Mission startet")
	# `taxi_wars` verlangt `requires: ["alex_first_look"]` — also erst die
	# Reach-Mission abschliessen (Ziel (0,1,0), Radius 26 m).
	player.global_position = Vector3(0.0, 1.0, 0.0)
	missions.call("tick", 0.016)
	assert_true(missions.call("is_completed", "alex_first_look"),
		"Alex-Mission ist abgeschlossen (Vorbedingung fuer taxi_wars)")
	assert_true(missions.call("start_mission", "taxi_wars"),
		"taxi_wars startet nach erfuellter Vorbedingung")
	assert_eq(String(missions.get("active_mission").get("id", "")), "taxi_wars",
		"taxi_wars laeuft")
	# Den echten Signalweg nehmen, nicht `report_event` direkt: genau der
	# fehlende Anschluss war der Fehler.
	var auto := Node3D.new()
	auto.name = "TestAuto"
	add_child_autofree(auto)
	player.emit_signal("entered_vehicle", auto)
	await get_tree().process_frame
	assert_true(missions.call("is_completed", "taxi_wars"),
		"Einsteigen schliesst steal_vehicle ab")
	assert_gt(GameState.money, 0, "Belohnung gutgeschrieben")


func test_hud_zeigt_etappen_einer_mehrstufigen_mission() -> void:
	# Roadmap 3.6: das HUD kannte nur `mission_started` und
	# `objective_updated`. Bei einer Kette blieb es auf "Ziel: 1 / 1" stehen,
	# obwohl schon die naechste Etappe lief — der Spieler sah also einen
	# Fortschritt, den es nicht mehr gab.
	var hud: Node = _main.get("hud")
	var missions: Node = _main.get("missions")
	(GameState.missions).clear()
	(missions.get("completed") as Dictionary)["kotti_prophet"] = true
	assert_true(missions.call("start_mission", "fernsehturm_heist"), "Heist startet")
	await get_tree().process_frame
	var player: Node3D = _main.get("player") as Node3D
	# Ziel aus den Daten lesen statt wiederholen — die Turmposition wurde von
	# (4, 1, -6) auf die echte (-279, 1, 79) korrigiert.
	var stages: Array = (missions.call("mission_stages",
		missions.get("active_mission")) as Array)
	var tp: Array = (stages[0] as Dictionary)["target_pos"]
	player.global_position = Vector3(float(tp[0]), float(tp[1]), float(tp[2]))
	missions.call("tick", 0.016)
	await get_tree().process_frame
	var hint: String = String((hud.get("_hint_label") as Label).text)
	# Nach dem ersten Wechsel laeuft Etappe 2 (Index 1) — das HUD zeigt
	# 1-basiert, also "2 / 3".
	assert_true(hint.contains("2 / 3"), "HUD nennt Etappe 2 von 3 (war '%s')" % hint)
	var stage2_title: String = String((stages[1] as Dictionary).get("title", ""))
	assert_true(hint.contains(stage2_title), "HUD nennt den Etappentitel (war '%s')" % hint)
	missions.call("report_event", "kill_count", 4)
	await get_tree().process_frame
	hint = String((hud.get("_hint_label") as Label).text)
	assert_true(hint.contains("3 / 3"), "HUD springt auf Etappe 3 (war '%s')" % hint)
