class_name GameHUD
extends CanvasLayer
## GTA-HUD: HP-Balken, Munition, Euro, Fahndungssterne, Minimap, Missionszeile.
## Bewusst ohne Theme-Ressourcen und ohne Font-Importe (Low-End, 0 Byte Assets).

@export var minimap_size: float = 168.0
@export var minimap_world_radius: float = 190.0

var player: Node3D = null
var mission_system: MissionSystem = null
var police: PoliceDirector = null
## Zug-System (OePNV). Wird von `main.gd` gesetzt; null ist erlaubt.
var transit_ride: Node3D = null
## Gang-System (Rekrutierung). Wird von `main.gd` gesetzt; null ist erlaubt.
var gang: Node = null
## Nachtleben (`NightlifeBuilder`). Zeigt an, in welchem Club man steht.
var nightlife: Node = null

var _minimap: Control = null
var _hp_bar: ProgressBar = null
var _stars: Array[Label] = []
var _money_label: Label = null
var _ammo_label: Label = null
var _mission_label: Label = null
var _weapon_label: Label = null
var _hint_label: Label = null
var _fps_label: Label = null
## Detailzeile, mit `toggle_debug` ein- und ausblendbar. Standard: aus — ein
## Dauer-Overlay stoert das Bild, und die FPS-Zeile allein reicht zum Spielen.
var _debug_label: Label = null
var _debug_visible: bool = false
var _clock_label: Label = null
## Laufender Kurzhinweis: bis wann er gilt und was vorher dastand.
var _toast_until: int = 0
var _toast_saved_text: String = ""
var _crosshair: Control = null
## Gang-Leiste (unten links ueber der HP): Name + Leben je Mitglied.
var _gang_label: Label = null
## Zeile fuer den OePNV-Zustand (am Bahnsteig / im Zug / naechster Halt).
var _transit_label: Label = null
## Zeile fuer das Nachtleben: Clubname, Stilrichtung, Tuerpolitik.
var _club_label: Label = null
## Wird vom Pausenmenue ausgeloest; `main.gd` haengt sich daran.
signal pause_save_requested()
## Missionsauswahl: `start_mission()` hatte vorher KEINEN Aufrufer ausserhalb
## der Tests. Vier Missionen lagen in `data/missions.json`, das HUD zeigte
## nichts davon, und der Spieler konnte keine einzige starten.
var _mission_panel: Control = null
var _mission_list: VBoxContainer = null
var _mission_open: bool = false
## Pausenmenue: `null`, solange es nicht aufgebaut wurde (erst beim ersten ESC).
var _pause_panel: Control = null
var paused: bool = false


func _ready() -> void:
	layer = 10
	_build_ui()
	GameState.money_changed.connect(_on_money_changed)
	GameState.wanted_level_changed.connect(_on_wanted_changed)
	GameState.weapon_changed.connect(_on_weapon_changed)
	_on_money_changed(GameState.money)
	_on_wanted_changed(GameState.wanted_level)
	_on_weapon_changed(GameState.weapon_index, GameState.current_weapon())


func setup(p: Node3D, missions: MissionSystem, police_dir: PoliceDirector) -> void:
	player = p
	mission_system = missions
	police = police_dir
	if mission_system != null:
		mission_system.mission_started.connect(_on_mission_started)
		mission_system.objective_updated.connect(_on_objective_updated)
		mission_system.mission_completed.connect(_on_mission_completed)
		# Mehrstufige Ketten (`stages`): ohne diesen Haken blieb das HUD bei
		# "Ziel: 1 / 1" stehen, obwohl schon die zweite Etappe lief.
		mission_system.stage_advanced.connect(_on_stage_advanced)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- Minimap (unten links)
	_minimap = Control.new()
	_minimap.name = "Minimap"
	_minimap.custom_minimum_size = Vector2(minimap_size, minimap_size)
	_minimap.position = Vector2(24, 720 - minimap_size - 24)
	_minimap.size = Vector2(minimap_size, minimap_size)
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.draw.connect(_draw_minimap)
	root.add_child(_minimap)

	# --- HP-Balken (unten Mitte)
	_hp_bar = ProgressBar.new()
	_hp_bar.max_value = 100.0
	_hp_bar.value = 100.0
	_hp_bar.show_percentage = false
	_hp_bar.position = Vector2(24, 720 - minimap_size - 62)
	_hp_bar.size = Vector2(minimap_size, 14)
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hp_bar)

	# --- Fahndungssterne (oben rechts)
	for i in 5:
		var star := Label.new()
		star.text = "★"
		star.add_theme_font_size_override("font_size", 26)
		star.position = Vector2(1280 - 40 - i * 30, 20)
		star.modulate = Color(0.3, 0.3, 0.3)
		root.add_child(star)
		_stars.append(star)

	# --- Geld (oben links)
	_money_label = Label.new()
	_money_label.position = Vector2(24, 18)
	_money_label.add_theme_font_size_override("font_size", 24)
	_money_label.text = "750 €"
	root.add_child(_money_label)

	# --- Waffe & Munition (unten rechts)
	_weapon_label = Label.new()
	_weapon_label.position = Vector2(1280 - 320, 720 - 92)
	_weapon_label.size = Vector2(300, 32)
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weapon_label.add_theme_font_size_override("font_size", 22)
	root.add_child(_weapon_label)

	_ammo_label = Label.new()
	_ammo_label.position = Vector2(1280 - 320, 720 - 62)
	_ammo_label.size = Vector2(300, 40)
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_label.add_theme_font_size_override("font_size", 30)
	root.add_child(_ammo_label)

	# --- Missionszeile (oben Mitte)
	_mission_label = Label.new()
	_mission_label.position = Vector2(320, 62)
	_mission_label.size = Vector2(640, 32)
	_mission_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mission_label.add_theme_font_size_override("font_size", 20)
	root.add_child(_mission_label)

	_hint_label = Label.new()
	_hint_label.position = Vector2(320, 94)
	_hint_label.size = Vector2(640, 28)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 15)
	_hint_label.modulate = Color(0.85, 0.84, 0.72)
	root.add_child(_hint_label)

	_clock_label = Label.new()
	_clock_label.name = "Clock"
	_clock_label.position = Vector2(24, 66)
	_clock_label.add_theme_font_size_override("font_size", 26)
	_clock_label.modulate = Color(0.92, 0.90, 0.78)
	root.add_child(_clock_label)

	# --- Gang-Leiste (ueber dem HP-Balken, links)
	_gang_label = Label.new()
	_gang_label.name = "Gang"
	_gang_label.position = Vector2(24, 720 - minimap_size - 132)
	_gang_label.size = Vector2(300, 66)
	_gang_label.add_theme_font_size_override("font_size", 14)
	_gang_label.modulate = Color(0.78, 0.86, 0.95)
	root.add_child(_gang_label)

	# --- Nachtleben-Zeile (oben Mitte, unter dem Hinweis)
	_club_label = Label.new()
	_club_label.name = "Club"
	_club_label.position = Vector2(320, 120)
	_club_label.size = Vector2(640, 44)
	_club_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_club_label.add_theme_font_size_override("font_size", 17)
	_club_label.modulate = Color(0.95, 0.60, 0.85)
	root.add_child(_club_label)

	# --- OePNV-Zeile (unten Mitte, ueber der Missionszeile)
	_transit_label = Label.new()
	_transit_label.name = "Transit"
	_transit_label.position = Vector2(320, 640)
	_transit_label.size = Vector2(640, 26)
	_transit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_transit_label.add_theme_font_size_override("font_size", 16)
	_transit_label.modulate = Color(0.95, 0.85, 0.45)
	root.add_child(_transit_label)

	_fps_label = Label.new()
	_fps_label.position = Vector2(24, 46)
	_fps_label.add_theme_font_size_override("font_size", 14)
	_fps_label.modulate = Color(0.7, 0.75, 0.7)
	root.add_child(_fps_label)

	_debug_label = Label.new()
	_debug_label.position = Vector2(24, 66)
	_debug_label.add_theme_font_size_override("font_size", 13)
	_debug_label.modulate = Color(0.55, 0.85, 0.6)
	_debug_label.visible = false
	root.add_child(_debug_label)

	# --- Fadenkreuz
	_crosshair = Control.new()
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(func() -> void:
		var c: Vector2 = Vector2.ZERO
		var col := Color(1, 1, 1, 0.8)
		# Ego-Ansicht: geschlossenes Fadenkreuz mit Mittelpunkt (klassischer
		# Shooter-Look). Dritte Person: offener Punkt-Kreis, weil das Zielkreuz
		# dort auch die Trageposition markiert.
		if _is_first_person():
			_crosshair.draw_line(c + Vector2(-8, 0), c + Vector2(-2, 0), col, 1.5)
			_crosshair.draw_line(c + Vector2(2, 0), c + Vector2(8, 0), col, 1.5)
			_crosshair.draw_line(c + Vector2(0, -8), c + Vector2(0, -2), col, 1.5)
			_crosshair.draw_line(c + Vector2(0, 2), c + Vector2(0, 8), col, 1.5)
			_crosshair.draw_circle(c, 1.2, col)
		else:
			_crosshair.draw_line(c + Vector2(-9, 0), c + Vector2(-3, 0), col, 1.5)
			_crosshair.draw_line(c + Vector2(3, 0), c + Vector2(9, 0), col, 1.5)
			_crosshair.draw_line(c + Vector2(0, -9), c + Vector2(0, -3), col, 1.5)
			_crosshair.draw_line(c + Vector2(0, 3), c + Vector2(0, 9), col, 1.5)
	)
	root.add_child(_crosshair)


## Ist der Spieler gerade in der Ego-Ansicht? Das Zielkreuz wechselt dann die
## Form (Fadenkreuz mit Mittelpunkt statt offenem Punkt-Kreis).
## Kurze Rueckmeldung (Spiel gespeichert/geladen). Nutzt die vorhandene
## Hinweiszeile statt eines neuen UI-Elements — ein Label weniger im HUD.
func show_toast(text: String, seconds: float = 2.5) -> void:
	if _hint_label == null:
		return
	_toast_until = Time.get_ticks_msec() + int(seconds * 1000.0)
	_toast_saved_text = _hint_label.text
	_hint_label.text = text


func _is_first_person() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	return bool(player.get("first_person"))


func _process(delta: float) -> void:
	# Uhrzeit aus dem Tag/Nacht-Zyklus (Sky3D). Ohne Addon bleibt das Feld
	# leer — kein erfundener Wert.
	var sky_node: Node = get_tree().get_first_node_in_group(&"sky3d")
	if sky_node != null and _clock_label != null:
		_clock_label.text = String(sky_node.get("game_time")).substr(0, 5)
	# Kurzhinweis abgelaufen -> vorherigen Text zurueckholen.
	if _toast_until > 0 and Time.get_ticks_msec() >= _toast_until:
		_toast_until = 0
		if _hint_label != null:
			_hint_label.text = _toast_saved_text
	if player != null and is_instance_valid(player):
		var hp: float = float(player.get("health"))
		_hp_bar.value = hp
		_hp_bar.modulate = Color(0.9, 0.2, 0.2) if hp < 35.0 else Color(0.3, 0.85, 0.4)
	# Reihenfolge war vertauscht: "Autos" zeigte officer_count() (also die
	# Beamten zu Fuss) und "Beamte" die Polizeifahrzeuge. Zusaetzlich fehlten
	# die zivilen Fahrzeuge des Verkehrsmanagers ganz. Gemessen: die Zeile
	# meldete "0 Autos", waehrend 6 Fahrzeuge fuhren.
	var civilian_cars: int = 0
	var traffic: Node = get_tree().get_first_node_in_group(&"traffic_manager")
	if traffic != null and traffic.has_method("get_active_count"):
		civilian_cars = int(traffic.call("get_active_count"))
	var police_officers: int = police.officer_count() if police != null else 0
	var police_cars: int = police.police_cars.size() if police != null else 0
	_fps_label.text = "%.0f FPS | %d Chunks | %d Autos | %d Beamte" % [
		Engine.get_frames_per_second(),
		ChunkStreamer.loaded_chunk_count(),
		civilian_cars + police_cars,
		police_officers,
	]
	_update_weapon_text()
	_update_gang_text()
	_update_transit_text()
	_update_debug_text()
	_update_club_text()
	_minimap.queue_redraw()


## Gang-Leiste: je Mitglied Name, Leben und Abschuesse. Ohne Gang bleibt die
## Zeile leer (kein Platzhalter — das HUD soll nicht rauschen).
## `toggle_debug` ein-/ausblenden. Die Action war definiert und nie gelesen.
## Das Overlay zeigt, was beim Messen hilft: Frame-Zeit, Draw Calls, Objekte
## und den Chunk-Status — Dinge, die man nicht raten kann.
func toggle_debug() -> void:
	_debug_visible = not _debug_visible
	if _debug_label != null:
		_debug_label.visible = _debug_visible


func is_debug_visible() -> bool:
	return _debug_visible


func _update_debug_text() -> void:
	if _debug_label == null or not _debug_visible:
		return
	var frame_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var objects: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var draw_calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var mem_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	_debug_label.text = "%.2f ms Frame | %d Nodes | %d Draws | %.1f MB" % [
		frame_ms, objects, draw_calls, mem_mb]


func _update_gang_text() -> void:
	if _gang_label == null:
		return
	if gang == null or not is_instance_valid(gang) or not gang.has_method("roster"):
		_gang_label.text = ""
		return
	var rows: Array = gang.call("roster")
	if rows.is_empty():
		_gang_label.text = "Gang: - (G rekrutiert, %d EUR)" % int(GangSystem.COST)
		return
	var lines: Array[String] = ["Gang (%d/%d):" % [rows.size(), int(GangSystem.MAX_MEMBERS)]]
	for row: Dictionary in rows:
		lines.append("  %s  %d HP  %d Kills" % [
			String(row.get("name", "")),
			int(round(float(row.get("health", 0.0)))),
			int(row.get("kills", 0)),
		])
	_gang_label.text = "\n".join(lines)


## Nachtleben-Zeile: Name, Stilrichtung und Tuerpolitik des Clubs, in dem der
## Spieler steht. Ohne Club in Reichweite bleibt sie leer — das HUD soll nicht
## dauerhaft "berghain" anzeigen, waehrend man am Alex steht.
##
## Die Tuerpolitik ist der einzige Spielwert, den ein Club aus den Daten hat,
## ohne dass es dafuer eine Mechanik gibt (Tueren filtern nicht). Sie steht
## hier als Text, NICHT als erfundene Zahl — ehrlicher als ein "Erfolgsquote
## 20 %"-Balken, der nichts tut.
func _update_club_text() -> void:
	if _club_label == null:
		return
	if nightlife == null or not is_instance_valid(nightlife):
		_club_label.text = ""
		return
	if player == null or not is_instance_valid(player):
		_club_label.text = ""
		return
	var here: Dictionary = nightlife.call("venue_at", player.global_position)
	if here.is_empty():
		_club_label.text = ""
		return
	# Der Name, die Musikrichtung und - wenn man drin steht - der Tresen. Der
	# Tresen-Hinweis haengt an `is_inside()`: ein Clubname ueber der Strasse
	# soll nicht "E = bestellen" versprechen, wo keine Theke steht.
	var zusatz: String = ""
	if bool(nightlife.call("is_inside")):
		zusatz = "   [E] Getraenk"
	_club_label.text = "%s  ·  %s%s" % [
		String(here.get("name", "")), String(here.get("music", "")).left(48), zusatz]


## OePNV-Zeile: im Zug den naechsten Halt, am Bahnsteig die Einladung
## einzusteigen. Ausserhalb des Netzes bleibt sie leer — der Spieler soll
## nicht dauerhaft "U-Bahn" lesen, wenn keine in der Naehe ist.
func _update_transit_text() -> void:
	if _transit_label == null:
		return
	if transit_ride == null or not is_instance_valid(transit_ride):
		_transit_label.text = ""
		return
	var state: String = String(transit_ride.get("state"))
	if state == "moving":
		_transit_label.text = "U-Bahn faehrt — naechster Halt ..."
		return
	if state == "dwell" and transit_ride.get("rider") != null:
		_transit_label.text = "U-Bahn haelt — F zum Aussteigen"
		return
	if player == null or not is_instance_valid(player):
		_transit_label.text = ""
		return
	var line: String = String(transit_ride.call("line_at", player.global_position))
	if line.is_empty():
		_transit_label.text = ""
	else:
		_transit_label.text = "Linie %s — F zum Einsteigen" % line


func _update_weapon_text() -> void:
	var w: Dictionary = GameState.current_weapon()
	_weapon_label.text = String(w.get("name", ""))
	var ammo: int = int(w.get("ammo", -1))
	_ammo_label.text = "∞" if ammo < 0 else str(ammo)


func _draw_minimap() -> void:
	var center: Vector2 = Vector2(minimap_size, minimap_size) * 0.5
	var scale: float = (minimap_size * 0.5) / minimap_world_radius
	_minimap.draw_circle(center, minimap_size * 0.5 - 2.0, Color(0.06, 0.07, 0.08, 0.82))
	# Strassenraster relativ zum Spieler
	var origin: Vector3 = player.global_position if player != null else Vector3.ZERO
	var step: float = WorldBuilder.get_chunk_size()
	var half: float = step * float(WorldBuilder.get_grid_dim()) * 0.5
	var start_x: float = floor((origin.x - minimap_world_radius + half) / step) * step - half
	var x: float = start_x
	while x < origin.x + minimap_world_radius:
		var px: float = center.x + (x - origin.x) * scale
		_minimap.draw_line(Vector2(px, 0), Vector2(px, minimap_size), Color(0.4, 0.42, 0.40, 0.55), 2.0)
		x += step
	var start_z: float = floor((origin.z - minimap_world_radius + half) / step) * step - half
	var z: float = start_z
	while z < origin.z + minimap_world_radius:
		var py: float = center.y + (z - origin.z) * scale
		_minimap.draw_line(Vector2(0, py), Vector2(minimap_size, py), Color(0.4, 0.42, 0.40, 0.55), 2.0)
		z += step
	# Fluss
	var prev: Vector2 = Vector2.ZERO
	var first: bool = true
	var rx: float = origin.x - minimap_world_radius
	while rx <= origin.x + minimap_world_radius:
		var rz: float = WorldBuilder.river_center_z(rx)
		var p: Vector2 = center + Vector2((rx - origin.x) * scale, (rz - origin.z) * scale)
		if not first:
			_minimap.draw_line(prev, p, Color(0.18, 0.34, 0.55, 0.85), 5.0)
		prev = p
		first = false
		rx += 12.0
	# Polizei
	if police != null:
		for c in police.police_cars:
			if c == null or not is_instance_valid(c):
				continue
			var pv: Vector2 = center + Vector2((c.global_position.x - origin.x) * scale, (c.global_position.z - origin.z) * scale)
			_minimap.draw_circle(pv, 3.0, Color(0.3, 0.55, 1.0))
	# Spieler
	_minimap.draw_circle(center, 4.0, Color(0.95, 0.85, 0.2))
	_minimap.draw_arc(center, minimap_size * 0.5 - 2.0, 0, TAU, 48, Color(0.95, 0.85, 0.2, 0.7), 2.0)


# ------------------------------------------------------------------ Signale
func _on_money_changed(amount: int) -> void:
	if _money_label != null:
		_money_label.text = "%d €" % amount


func _on_wanted_changed(level: int) -> void:
	for i in _stars.size():
		_stars[i].modulate = Color(1.0, 0.82, 0.15) if i < level else Color(0.28, 0.28, 0.30)


func _on_weapon_changed(_index: int, _weapon: Dictionary) -> void:
	_update_weapon_text()


func _on_mission_started(mission: Dictionary) -> void:
	_mission_label.text = String(mission.get("title", ""))
	_hint_label.text = String(mission.get("briefing", ""))


func _on_objective_updated(_id: String, progress: int, target: int) -> void:
	if mission_system == null:
		return
	_hint_label.text = "Ziel: %d / %d" % [progress, target]


## Etappenwechsel einer mehrstufigen Mission. `index` ist die NEUE Etappe
## (0-basiert). Das HUD nennt Etappe und Ziel, damit "Ziel: 0 / 4" nicht wie
## ein Rueckschritt aussieht.
func _on_stage_advanced(id: String, index: int, total: int) -> void:
	if mission_system == null:
		return
	var stages: Array = mission_system.call("mission_stages",
		mission_system.get("active_mission"))
	if index < 0 or index >= stages.size():
		return
	var stage: Dictionary = stages[index]
	var title: String = String(stage.get("title", ""))
	var target: int = int(stage.get("objective_value", 1))
	if title == "":
		title = "Etappe %d / %d" % [index + 1, total]
	else:
		title = "%s (%d / %d)" % [title, index + 1, total]
	_hint_label.text = "%s — Ziel: 0 / %d" % [title, target]
	# Die Missionszeile behaelt den Missionstitel, damit man nicht vergisst,
	# WELCHER Auftrag gerade laeuft.
	if String(_mission_label.text).begins_with("Auftrag erledigt"):
		return
	_mission_label.text = title


func _on_mission_completed(mission: Dictionary) -> void:
	_mission_label.text = "Auftrag erledigt: %s (+%d €)" % [String(mission.get("title", "")), int(mission.get("reward_eur", 0))]
	_hint_label.text = ""


# --- Missionsauswahl ---------------------------------------------------------
# Tab oeffnet eine Liste der Auftraege, deren `requires` erfuellt sind. Ein
# Klick startet die Mission. Bewusst eine schlichte VBox statt eines
# Rad-Menues: keine Texturen, keine Kurven, im Test klickbar.

## Oeffnet/schliesst die Auswahl. Gibt den neuen Zustand zurueck.
func toggle_mission_menu() -> bool:
	if mission_system == null:
		return false
	if _mission_panel == null:
		_build_mission_panel()
	_mission_open = not _mission_open
	_mission_panel.visible = _mission_open
	if _mission_open:
		_refresh_mission_list()
	# Das Menue haelt den Baum an, damit der Spieler nicht waehrend der
	# Auswahl beschossen wird — wie beim Pausenmenue.
	if not paused:
		get_tree().paused = _mission_open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _mission_open else Input.MOUSE_MODE_CAPTURED
	return _mission_open


func _build_mission_panel() -> void:
	var layer := ColorRect.new()
	layer.name = "MissionPanel"
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.color = Color(0.02, 0.02, 0.03, 0.72)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(layer)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(420, 0)
	box.position = Vector2(640 - 210, 220)
	box.add_theme_constant_override("separation", 8)
	layer.add_child(box)

	var title := Label.new()
	title.text = "Auftraege"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	box.add_child(title)

	_mission_list = VBoxContainer.new()
	_mission_list.add_theme_constant_override("separation", 6)
	box.add_child(_mission_list)

	_mission_panel = layer
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.visible = false


func _refresh_mission_list() -> void:
	if _mission_list == null or mission_system == null:
		return
	for child: Node in _mission_list.get_children():
		child.queue_free()
	var offen: Array[Dictionary] = mission_system.available_missions()
	if offen.is_empty():
		var leer := Label.new()
		leer.text = "Keine offenen Auftraege."
		leer.add_theme_font_size_override("font_size", 18)
		_mission_list.add_child(leer)
		return
	for m: Dictionary in offen:
		var id: String = String(m.get("id", ""))
		var b := Button.new()
		b.text = "%s  ·  %d EUR" % [String(m.get("title", id)), int(m.get("reward_eur", 0))]
		b.custom_minimum_size = Vector2(420, 40)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(_on_mission_button_pressed.bind(id))
		_mission_list.add_child(b)


func _on_mission_button_pressed(mission_id: String) -> void:
	if mission_system == null:
		return
	if mission_system.start_mission(mission_id):
		toggle_mission_menu()
		show_toast("Auftrag angenommen: %s" % mission_id, 2.0)


func set_hp(value: float) -> void:
	if _hp_bar != null:
		_hp_bar.value = value


# --- Pausenmenue -------------------------------------------------------------
# Vorher tat ESC nur die Maus umschalten — es gab keinen Weg, das Spiel zu
# beenden oder zu pausieren. Fuer eine Release-Fassung ist das ein Blocker.
# Bewusst EIN Panel mit drei Knoepfen statt eines eigenen Menue-Systems: das
# HUD hat keine Theme-Ressourcen und soll keine bekommen (0 Byte Assets).

## Oeffnet/schliesst das Pausenmenue. Gibt den neuen Zustand zurueck.
func toggle_pause() -> bool:
	if _pause_panel == null:
		_build_pause_panel()
	paused = not paused
	_pause_panel.visible = paused
	# `process_mode` auf ALWAYS: sonst friert das Menue sich selbst ein, weil
	# der Baum pausiert wird.
	get_tree().paused = paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
	return paused


func _build_pause_panel() -> void:
	var layer := ColorRect.new()
	layer.name = "PausePanel"
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.color = Color(0.02, 0.02, 0.03, 0.72)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(layer)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(280, 0)
	box.position = Vector2(640 - 140, 300)
	box.add_theme_constant_override("separation", 10)
	layer.add_child(box)

	var title := Label.new()
	title.text = "Pause"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	box.add_child(title)

	# Euro und Spielzeit als Standanzeige — das Menue soll nicht leer wirken.
	var stats := Label.new()
	stats.text = "%.0f EUR  ·  %s" % [
		float(GameState.money),
		Time.get_time_string_from_system()]
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(stats)

	for entry: Array in [["Weiterspielen", "_on_resume_pressed"],
			["Speichern", "_on_save_pressed"],
			["Beenden", "_on_quit_pressed"]]:
		var b := Button.new()
		b.text = String(entry[0])
		b.custom_minimum_size = Vector2(280, 44)
		b.pressed.connect(Callable(self, String(entry[1])))
		box.add_child(b)

	_pause_panel = layer
	layer.visible = false
	# Der Baum pausiert bei ESC; ohne ALWAYS wuerde der Knopf nicht reagieren.
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.visible = false


func _on_resume_pressed() -> void:
	toggle_pause()


func _on_save_pressed() -> void:
	# Ueber den Besitzer statt direkt: das HUD kennt SaveSystem nicht und soll
	# es nicht kennen (Testbarkeit ohne Autoload).
	pause_save_requested.emit()


func _on_quit_pressed() -> void:
	get_tree().paused = false
	get_tree().quit()



# --- Werkbank ----------------------------------------------------------------
# Zwei Reiter in einem Panel: "Aufsaetze" (Gunsmith) und "Kombi" (Nahkampf).
# Bewusst schlichte Buttons statt Drag&Drop — auf einer Onboard-GPU und mit
# Gamepad ist eine Liste schneller bedienbar als ein 3D-Baukasten, und sie
# laesst sich im Test klicken.

var _wb_panel: Control = null
var _wb_body: VBoxContainer = null
var _wb_status: Label = null
var _wb: Workbench = null
var _wb_tab: String = "attachments"


## Oeffnet/schliesst die Werkbank. `wb` kommt von `main.gd`.
func toggle_workbench_menu(wb: Workbench = null) -> bool:
	if wb != null:
		_wb = wb
	if _wb == null:
		return false
	if _wb_panel == null:
		_build_workbench_panel()
	var zu: bool = _wb_panel.visible
	_wb_panel.visible = not zu
	if _wb_panel.visible:
		_refresh_workbench()
	else:
		if _wb != null:
			_wb.close()
	_refresh_view_model()
	return _wb_panel.visible


func _build_workbench_panel() -> void:
	var layer := ColorRect.new()
	layer.name = "WorkbenchPanel"
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.color = Color(0.03, 0.03, 0.04, 0.82)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(layer)
	var box := VBoxContainer.new()
	box.position = Vector2(420, 120)
	box.custom_minimum_size = Vector2(440, 0)
	box.add_theme_constant_override("separation", 8)
	layer.add_child(box)
	var title := Label.new()
	title.text = "Werkbank"
	title.add_theme_font_size_override("font_size", 30)
	box.add_child(title)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	box.add_child(tabs)
	for entry: Array in [["Aufsaetze", "attachments"], ["Kombi", "combo"]]:
		var b := Button.new()
		b.text = String(entry[0])
		b.custom_minimum_size = Vector2(160, 34)
		b.pressed.connect(_set_wb_tab.bind(String(entry[1])))
		tabs.add_child(b)
	_wb_body = VBoxContainer.new()
	_wb_body.add_theme_constant_override("separation", 4)
	box.add_child(_wb_body)
	_wb_status = Label.new()
	_wb_status.add_theme_font_size_override("font_size", 14)
	_wb_status.modulate = Color(0.85, 0.84, 0.72)
	box.add_child(_wb_status)
	var close_btn := Button.new()
	close_btn.text = "Schliessen (E)"
	close_btn.custom_minimum_size = Vector2(440, 34)
	close_btn.pressed.connect(_on_wb_close_pressed)
	box.add_child(close_btn)
	_wb_panel = layer
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.visible = false


func _on_wb_close_pressed() -> void:
	toggle_workbench_menu()


func _set_wb_tab(tab: String) -> void:
	_wb_tab = tab
	_refresh_workbench()


func _clear_wb_body() -> void:
	if _wb_body == null:
		return
	for child: Node in _wb_body.get_children():
		child.queue_free()


func _refresh_workbench() -> void:
	if _wb == null or _wb_body == null:
		return
	_clear_wb_body()
	if _wb_tab == "combo":
		_refresh_workbench_combo()
	else:
		_refresh_workbench_attachments()


func _refresh_workbench_attachments() -> void:
	var weapon: Dictionary = GameState.current_weapon()
	var id: String = String(weapon.get("id", ""))
	var kopf := Label.new()
	kopf.add_theme_font_size_override("font_size", 18)
	kopf.text = "Waffe: %s   (Geld: %d EUR)" % [String(weapon.get("name", id)), GameState.money]
	_wb_body.add_child(kopf)
	if not _wb.is_gunsmith_weapon(id):
		var hinweis := Label.new()
		hinweis.text = "Diese Waffe hat keine Aufsatz-Slots. Pistole, Schrotflinte oder SMG waehlen."
		hinweis.add_theme_font_size_override("font_size", 15)
		_wb_body.add_child(hinweis)
		return
	for slot: String in _wb.database.slots:
		var zeile := HBoxContainer.new()
		zeile.add_theme_constant_override("separation", 6)
		var label := Label.new()
		label.custom_minimum_size = Vector2(110, 0)
		label.text = "%s:" % slot.capitalize()
		zeile.add_child(label)
		var montiert: Dictionary = _wb.mounted.get(id, {})
		if montiert.has(slot):
			var ab := Button.new()
			ab.text = "%s  [abnehmen]" % String(_wb.database.attachment(String(montiert[slot])).get("name", ""))
			ab.custom_minimum_size = Vector2(300, 30)
			ab.pressed.connect(_on_wb_remove.bind(id, slot))
			zeile.add_child(ab)
		else:
			for a: Dictionary in _wb.database.attachments_for_slot(slot):
				var b := Button.new()
				b.text = "%s  (%d EUR)" % [String(a.get("name", "")), int(a.get("craft_cost", 0))]
				b.custom_minimum_size = Vector2(300, 30)
				b.pressed.connect(_on_wb_mount.bind(id, String(a.get("id", ""))))
				zeile.add_child(b)
				break
		_wb_body.add_child(zeile)
	var bilanz := Label.new()
	bilanz.add_theme_font_size_override("font_size", 14)
	bilanz.text = WeaponStats.summary(weapon, _wb.attachment_data(id))
	_wb_status.text = bilanz.text


func _refresh_workbench_combo() -> void:
	var kopf := Label.new()
	kopf.add_theme_font_size_override("font_size", 18)
	kopf.text = "Kombiwaffen bauen"
	_wb_body.add_child(kopf)
	for c: Dictionary in _wb.craftable_combos():
		var b := Button.new()
		b.text = "%s  (%s + %s)%s" % [
			String(c.get("name", "")),
			String(_wb.database.part(String(c.get("handle", ""))).get("name", "?")),
			String(_wb.database.part(String(c.get("head", ""))).get("name", "?")),
			"" if bool(c.get("ok", false)) else "  — Teil fehlt",
		]
		b.custom_minimum_size = Vector2(440, 32)
		b.disabled = not bool(c.get("ok", false))
		b.pressed.connect(_on_wb_craft.bind(String(c.get("handle", "")), String(c.get("head", ""))))
		_wb_body.add_child(b)
	_wb_status.text = "Eigene Kombination: Griff und Kopf frei waehlen (siehe Signale)."


func _on_wb_mount(weapon_id: String, attachment_id: String) -> void:
	if _wb.mount(weapon_id, attachment_id):
		_refresh_workbench()
		_refresh_view_model()
	else:
		_wb_status.text = "Nicht montiert (Geld oder Slot)."


func _on_wb_remove(weapon_id: String, slot: String) -> void:
	if _wb.remove(weapon_id, slot):
		_refresh_workbench()
		_refresh_view_model()


func _on_wb_craft(handle_id: String, head_id: String) -> void:
	var waffe: Dictionary = _wb.craft_combo(handle_id, head_id)
	if waffe.is_empty():
		_wb_status.text = "Kombi fehlgeschlagen."
		return
	_refresh_workbench()
	_refresh_view_model()
	show_toast("Gebaut: %s" % String(waffe.get("name", "")), 2.5)


## Nach jeder Werkbank-Aenderung muss die Waffe in der Hand neu gebaut werden
## (Aufsaetze sitzen an Markern). Das HUD kennt den Player nicht direkt,
## deshalb ueber das Signal, das `main.gd` verbindet.
signal view_model_refresh_requested()


func _refresh_view_model() -> void:
	view_model_refresh_requested.emit()
