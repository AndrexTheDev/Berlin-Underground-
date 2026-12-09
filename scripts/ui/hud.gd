class_name GameHUD
extends CanvasLayer

const HudMinimapHelper := preload("res://scripts/ui/hud_minimap_helper.gd")

## GTA-HUD: HP-Balken, Munition, Euro, Fahndungssterne, Minimap, Missionszeile.
## Bewusst ohne Theme-Ressourcen und ohne Font-Importe (Low-End, 0 Byte Assets).

@export var minimap_size: Vector2 = Vector2(236.0, 148.0)
@export var minimap_world_radius: float = 190.0

var player: Node3D = null
var mission_system: MissionSystem = null
var police: PoliceDirector = null
## Zug-System (OePNV). Wird von `main.gd` gesetzt; null ist erlaubt.
var transit_ride: Node3D = null
var public_transit: PublicTransitSystem = null
## Gang-System (Rekrutierung). Wird von `main.gd` gesetzt; null ist erlaubt.
var gang: Node = null
## Nachtleben (`NightlifeBuilder`). Zeigt an, in welchem Club man steht.
var nightlife: Node = null
## Innenraum-System (`InteriorBuilder`). Zeichnet begehbare Orte auf der Minimap.
var interior_builder: Node = null
var train_surf: Node = null

const INTOX_SHADER_PATH := "res://shaders/intoxication.gdshader"

var _minimap: Control = null
var _hp_bar: ProgressBar = null
var _stamina_bar: ProgressBar = null
var _special_bar: ProgressBar = null
var _special_rect: ColorRect = null
var _special_label: Label = null
var _body_badge: Label = null
var _district_label: Label = null
var _intox_rect: ColorRect = null
var _intox_mat: ShaderMaterial = null
var rpg_panels: RpgPanels = null
var loot_panel: LootPanel = null
var city_map: CityMapPanel = null
var dual_wield_panel: DualWieldPanel = null
var graphics_menu: GraphicsMenuPanel = null
var poi_shop_panel: PoiShopPanel = null
var coop_panel: KoopLobbyPanel = null
var custom_waypoint: Vector3 = Vector3.INF
var _interact_label: Label = null
var _stars: Array[Label] = []
var _money_label: Label = null
var _ammo_label: Label = null
var _mission_label: Label = null
var _weapon_label: Label = null
var _swear_label: Label = null
var _vehicle_label: Label = null
var _weapon_wheel: GtaRadialWheel = null
var _swear_wheel: GtaRadialWheel = null
var _hint_label: Label = null
var _fps_label: Label = null
## Detailzeile, mit `toggle_debug` ein- und ausblendbar. Standard: aus — ein
## Dauer-Overlay stoert das Bild, und die FPS-Zeile allein reicht zum Spielen.
var _debug_label: Label = null
var _debug_visible: bool = false
var _clock_label: Label = null
var _compass_label: Label = null
## Laufender Kurzhinweis: bis wann er gilt und was vorher dastand.
var _toast_until: int = 0
var _toast_saved_text: String = ""
var _subtitle_panel: PanelContainer = null
var _subtitle_label: Label = null
var _subtitle_until: int = 0
var _subtitle_priority: int = 0
var _crosshair: Control = null
## Gang-Leiste (unten links ueber der HP): Name + Leben je Mitglied.
var _gang_label: Label = null
## Zeile fuer den OePNV-Zustand (am Bahnsteig / im Zug / naechster Halt).
var _transit_label: Label = null
## Zeile fuer das Nachtleben: Clubname, Stilrichtung, Tuerpolitik.
var _club_label: Label = null
## Wird vom Pausenmenue ausgeloest; `main.gd` haengt sich daran.
signal pause_save_requested()
signal pause_save_slot_requested(slot: String)
signal pause_load_slot_requested(slot: String)
## Missionsauswahl: `start_mission()` hatte vorher KEINEN Aufrufer ausserhalb
## der Tests. Vier Missionen lagen in `data/missions.json`, das HUD zeigte
## nichts davon, und der Spieler konnte keine einzige starten.
var _mission_panel: Control = null
var _mission_list: VBoxContainer = null
var _mission_open: bool = false
## Pausenmenue: `null`, solange es nicht aufgebaut wurde (erst beim ersten ESC).
var _pause_panel: Control = null
var _pause_help_box: Control = null
var _pause_load_btns: Dictionary = {}
var _save_slots_known: Dictionary = {"slot1": false, "slot2": false, "slot3": false}
var paused: bool = false


func _ready() -> void:
	layer = 10
	_build_ui()
	GameState.money_changed.connect(_on_money_changed)
	GameState.wanted_level_changed.connect(_on_wanted_changed)
	GameState.weapon_changed.connect(_on_weapon_changed)
	GameState.offhand_weapon_changed.connect(func(_i: int, _w: Dictionary) -> void:
		_update_weapon_text())
	GameState.rpg_state_changed.connect(_on_rpg_state_changed)
	GameState.subtitle_spoken.connect(_on_subtitle_spoken)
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
		mission_system.stage_advanced.connect(_on_stage_advanced)
	if rpg_panels != null:
		rpg_panels.setup(p)
	if loot_panel != null:
		loot_panel.setup(p)
	if poi_shop_panel != null:
		poi_shop_panel.setup(p)
	if city_map != null:
		city_map.setup(p, missions, police_dir, transit_ride, nightlife, interior_builder)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	if ResourceLoader.exists(INTOX_SHADER_PATH):
		var sh: Shader = load(INTOX_SHADER_PATH) as Shader
		if sh != null:
			_intox_rect = ColorRect.new()
			_intox_rect.name = "IntoxOverlay"
			_intox_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
			_intox_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_intox_mat = ShaderMaterial.new()
			_intox_mat.shader = sh
			_intox_rect.material = _intox_mat
			root.add_child(_intox_rect)

	_special_rect = ColorRect.new()
	_special_rect.name = "SpecialVignette"
	_special_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_special_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_special_rect.color = Color(0.18, 0.72, 0.98, 0.0)
	_special_rect.visible = false
	root.add_child(_special_rect)

	# --- GTA-5 Rechteckiges Radar (unten links) + 3er Statusleiste darunter
	var map_y: float = 720.0 - minimap_size.y - 34.0
	_minimap = Control.new()
	_minimap.name = "Minimap"
	_minimap.custom_minimum_size = minimap_size
	_minimap.position = Vector2(24.0, map_y)
	_minimap.size = minimap_size
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.draw.connect(_draw_minimap)
	root.add_child(_minimap)

	var bar_y: float = 720.0 - 28.0
	_hp_bar = ProgressBar.new()
	_hp_bar.max_value = 100.0
	_hp_bar.value = 100.0
	_hp_bar.show_percentage = false
	_hp_bar.position = Vector2(24.0, bar_y)
	_hp_bar.size = Vector2(116.0, 12.0)
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hp_bar)

	_stamina_bar = ProgressBar.new()
	_stamina_bar.max_value = 100.0
	_stamina_bar.value = 100.0
	_stamina_bar.show_percentage = false
	_stamina_bar.position = Vector2(143.0, bar_y)
	_stamina_bar.size = Vector2(58.0, 12.0)
	_stamina_bar.modulate = Color(0.28, 0.78, 0.96)
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_stamina_bar)

	_special_bar = ProgressBar.new()
	_special_bar.name = "SpecialBar"
	_special_bar.max_value = 100.0
	_special_bar.value = 100.0
	_special_bar.show_percentage = false
	_special_bar.position = Vector2(204.0, bar_y)
	_special_bar.size = Vector2(56.0, 12.0)
	_special_bar.modulate = Color(0.96, 0.80, 0.24)
	_special_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_special_bar)

	_special_label = Label.new()
	_special_label.name = "SpecialLabel"
	_special_label.position = Vector2(24.0, map_y - 38.0)
	_special_label.size = Vector2(360, 18)
	_special_label.add_theme_font_size_override("font_size", 12)
	_special_label.modulate = Color(0.98, 0.85, 0.35)
	root.add_child(_special_label)

	_body_badge = Label.new()
	_body_badge.position = Vector2(24.0, map_y - 20.0)
	_body_badge.size = Vector2(360, 18)
	_body_badge.add_theme_font_size_override("font_size", 12)
	_body_badge.modulate = Color(0.96, 0.56, 0.34)
	root.add_child(_body_badge)

	# --- GTA-5 Ecke oben rechts: Sterne -> Geld -> Waffe & Munition -> Fluch
	for i in 5:
		var star := Label.new()
		KenneyIcons.apply_to_label(star, KenneyIcons.STAR, 22, Color(0.28, 0.28, 0.30), "★")
		star.position = Vector2(1280.0 - 46.0 - float(i) * 28.0, 16.0)
		root.add_child(star)
		_stars.append(star)

	_money_label = Label.new()
	_money_label.position = Vector2(1280.0 - 344.0, 46.0)
	_money_label.size = Vector2(320.0, 32.0)
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_money_label.add_theme_font_size_override("font_size", 26)
	_money_label.modulate = Color(0.42, 0.90, 0.50)
	_money_label.text = "750 €"
	root.add_child(_money_label)

	_weapon_label = Label.new()
	_weapon_label.position = Vector2(1280.0 - 384.0, 80.0)
	_weapon_label.size = Vector2(360.0, 26.0)
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weapon_label.add_theme_font_size_override("font_size", 18)
	_weapon_label.modulate = Color(0.94, 0.96, 0.98)
	root.add_child(_weapon_label)

	_ammo_label = Label.new()
	_ammo_label.position = Vector2(1280.0 - 344.0, 104.0)
	_ammo_label.size = Vector2(320.0, 34.0)
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_label.add_theme_font_size_override("font_size", 26)
	_ammo_label.modulate = Color(0.84, 0.90, 0.96)
	root.add_child(_ammo_label)

	_swear_label = Label.new()
	_swear_label.name = "SwearBadge"
	_swear_label.position = Vector2(1280.0 - 344.0, 138.0)
	_swear_label.size = Vector2(320.0, 22.0)
	_swear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_swear_label.add_theme_font_size_override("font_size", 12)
	_swear_label.modulate = Color(0.96, 0.62, 0.42)
	_swear_label.text = "[P/Z] Mittelfinger · [5/MMB] Waffenrad"
	root.add_child(_swear_label)

	_vehicle_label = Label.new()
	_vehicle_label.name = "VehicleGauge"
	_vehicle_label.position = Vector2(1280.0 - 544.0, 720.0 - 44.0)
	_vehicle_label.size = Vector2(520.0, 26.0)
	_vehicle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_vehicle_label.add_theme_font_size_override("font_size", 14)
	_vehicle_label.modulate = Color(0.75, 0.92, 0.98)
	root.add_child(_vehicle_label)

	# --- Kompass & Missionszeile (oben Mitte)
	_compass_label = Label.new()
	_compass_label.name = "Compass"
	_compass_label.position = Vector2(360, 18)
	_compass_label.size = Vector2(560, 26)
	_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_label.add_theme_font_size_override("font_size", 15)
	_compass_label.modulate = Color(0.90, 0.88, 0.72)
	root.add_child(_compass_label)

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
	_clock_label.position = Vector2(24, 38)
	_clock_label.add_theme_font_size_override("font_size", 16)
	_clock_label.modulate = Color(0.92, 0.90, 0.78)
	root.add_child(_clock_label)

	_district_label = Label.new()
	_district_label.name = "District"
	_district_label.position = Vector2(24, 58)
	_district_label.add_theme_font_size_override("font_size", 13)
	_district_label.modulate = Color(0.76, 0.84, 0.78)
	root.add_child(_district_label)

	rpg_panels = RpgPanels.new()
	rpg_panels.name = "RpgPanels"
	rpg_panels.save_requested.connect(func() -> void: pause_save_requested.emit())
	add_child(rpg_panels)

	loot_panel = LootPanel.new()
	loot_panel.name = "LootPanel"
	add_child(loot_panel)

	city_map = CityMapPanel.new()
	city_map.name = "CityMapPanel"
	city_map.waypoint_changed.connect(func(pos: Vector3) -> void:
		custom_waypoint = pos
		_update_compass()
		if _minimap != null:
			_minimap.queue_redraw())
	city_map.closed.connect(func() -> void:
		if not paused and not _mission_open:
			get_tree().paused = false
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	add_child(city_map)

	dual_wield_panel = DualWieldPanel.new()
	dual_wield_panel.name = "DualWieldPanel"
	dual_wield_panel.combo_applied.connect(func() -> void:
		_update_weapon_text()
		if player != null and player.has_method("refresh_view_model"):
			player.call("refresh_view_model"))
	dual_wield_panel.closed.connect(func() -> void:
		if not paused and not _mission_open:
			get_tree().paused = false
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	add_child(dual_wield_panel)

	graphics_menu = GraphicsMenuPanel.new()
	graphics_menu.name = "GraphicsMenuPanel"
	add_child(graphics_menu)

	poi_shop_panel = PoiShopPanel.new()
	poi_shop_panel.name = "PoiShopPanel"
	add_child(poi_shop_panel)

	coop_panel = KoopLobbyPanel.new()
	coop_panel.name = "KoopLobbyPanel"
	add_child(coop_panel)

	_interact_label = Label.new()
	_interact_label.name = "InteractPrompt"
	_interact_label.position = Vector2(360, 392)
	_interact_label.size = Vector2(560, 26)
	_interact_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interact_label.add_theme_font_size_override("font_size", 15)
	_interact_label.modulate = Color(0.98, 0.90, 0.45)
	root.add_child(_interact_label)

	# --- Gang-Leiste (ueber dem GTA-5-Radar + Statuslabels, links)
	_gang_label = Label.new()
	_gang_label.name = "Gang"
	_gang_label.position = Vector2(24, map_y - 114.0)
	_gang_label.size = Vector2(300, 56)
	_gang_label.add_theme_font_size_override("font_size", 13)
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

	# --- Live-Untertitel-Leiste fuer Simlish-Uebersetzungen (unten zentriert, frei vom Radar)
	_subtitle_panel = PanelContainer.new()
	_subtitle_panel.name = "SubtitlePanel"
	_subtitle_panel.position = Vector2(280, 666)
	_subtitle_panel.size = Vector2(720, 42)
	_subtitle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_panel.visible = false
	var sub_sb := StyleBoxFlat.new()
	sub_sb.bg_color = Color(0.04, 0.05, 0.08, 0.84)
	sub_sb.border_color = Color(0.75, 0.78, 0.86, 0.42)
	sub_sb.set_border_width_all(1)
	sub_sb.set_corner_radius_all(6)
	sub_sb.content_margin_left = 14
	sub_sb.content_margin_right = 14
	sub_sb.content_margin_top = 6
	sub_sb.content_margin_bottom = 6
	_subtitle_panel.add_theme_stylebox_override("panel", sub_sb)
	root.add_child(_subtitle_panel)

	_subtitle_label = Label.new()
	_subtitle_label.name = "SubtitleLabel"
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.add_theme_font_size_override("font_size", 15)
	_subtitle_label.modulate = Color(0.98, 0.96, 0.88)
	_subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_panel.add_child(_subtitle_label)

	_fps_label = Label.new()
	_fps_label.position = Vector2(24, 18)
	_fps_label.add_theme_font_size_override("font_size", 13)
	_fps_label.modulate = Color(0.7, 0.75, 0.7)
	root.add_child(_fps_label)

	_debug_label = Label.new()
	_debug_label.position = Vector2(24, 78)
	_debug_label.add_theme_font_size_override("font_size", 13)
	_debug_label.modulate = Color(0.55, 0.85, 0.6)
	_debug_label.visible = false
	root.add_child(_debug_label)

	# --- GTA-5 Radialräder (Waffenrad + Fluch-/Gestenrad)
	_weapon_wheel = GtaRadialWheel.new()
	_weapon_wheel.name = "GtaWeaponWheel"
	_weapon_wheel.position = Vector2(640.0 - 260.0, 360.0 - 260.0)
	_weapon_wheel.item_chosen.connect(_on_weapon_wheel_chosen)
	root.add_child(_weapon_wheel)

	_swear_wheel = GtaRadialWheel.new()
	_swear_wheel.name = "GtaSwearWheel"
	_swear_wheel.position = Vector2(640.0 - 260.0, 360.0 - 260.0)
	_swear_wheel.item_chosen.connect(_on_swear_wheel_chosen)
	root.add_child(_swear_wheel)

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


func current_subtitle_text() -> String:
	if _subtitle_label == null or _subtitle_panel == null or not _subtitle_panel.visible:
		return ""
	return _subtitle_label.text


func _on_subtitle_spoken(speaker: String, translation: String, mood: String,
		duration: float, world_pos: Vector3) -> void:
	if _subtitle_panel == null or _subtitle_label == null or translation.is_empty():
		return
	var is_urgent: bool = mood in ["police", "hostage", "surrender", "threat", "alarm", "panic", "mission", "deal", "taunt", "cop_taunt"]
	var max_dist: float = 48.0 if is_urgent else 24.0
	if world_pos != Vector3.ZERO and player != null and is_instance_valid(player):
		if player.global_position.distance_to(world_pos) > max_dist:
			return
	var prio: int = 2 if is_urgent else 1
	var now: int = Time.get_ticks_msec()
	if _subtitle_panel.visible and now < _subtitle_until and prio < _subtitle_priority:
		return
	var meta: Dictionary = SimlishVoice.MOOD_META.get(mood, SimlishVoice.MOOD_META["neutral"]) as Dictionary
	var icon: String = String(meta.get("icon", "💬"))
	_subtitle_label.text = "%s %s: „%s“" % [icon, speaker, translation]
	_subtitle_priority = prio
	_subtitle_until = now + int(clampf(duration, 1.5, 4.5) * 1000.0)
	_subtitle_panel.visible = true


func _is_first_person() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var fp: Variant = player.get("first_person")
	return fp is bool and (fp as bool)


func _process(delta: float) -> void:
	# Uhrzeit aus dem Tag/Nacht-Zyklus (Sky3D). Ohne Addon bleibt das Feld
	# leer — kein erfundener Wert.
	var sky_node: Node = get_tree().get_first_node_in_group(&"sky3d")
	var w_node: Node = get_tree().get_first_node_in_group(&"weather_system")
	if _clock_label != null:
		var t_str: String = String(sky_node.get("game_time")).substr(0, 5) if sky_node != null else ""
		var w_str: String = String(w_node.call("forecast_summary")) if w_node != null and w_node.has_method("forecast_summary") else ""
		_clock_label.text = "%s  ·  %s" % [t_str, w_str] if (not t_str.is_empty() and not w_str.is_empty()) else (t_str if not t_str.is_empty() else w_str)
	# Kurzhinweis abgelaufen -> vorherigen Text zurueckholen.
	if _toast_until > 0 and Time.get_ticks_msec() >= _toast_until:
		_toast_until = 0
		if _hint_label != null:
			_hint_label.text = _toast_saved_text
	if _subtitle_until > 0 and Time.get_ticks_msec() >= _subtitle_until:
		_subtitle_until = 0
		_subtitle_priority = 0
		if _subtitle_panel != null:
			_subtitle_panel.visible = false
	if player != null and is_instance_valid(player):
		var hp_val: Variant = player.get("health")
		var hp: float = float(hp_val) if hp_val != null else 100.0
		_hp_bar.value = hp
		_hp_bar.modulate = Color(0.9, 0.2, 0.2) if hp < 35.0 else Color(0.3, 0.85, 0.4)
		_update_rpg_hud(player)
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
	var coop_txt: String = ""
	var coop_mgr: Node = get_tree().current_scene.get("coop") as Node if get_tree().current_scene != null else null
	if coop_mgr != null and coop_mgr.call("is_coop_active") == true:
		coop_txt = " | Koop: %d" % int(coop_mgr.call("peer_count"))
	_fps_label.text = "%.0f FPS | %d Chunks | %d Autos | %d Beamte%s" % [
		Engine.get_frames_per_second(),
		ChunkStreamer.loaded_chunk_count(),
		civilian_cars + police_cars,
		police_officers,
		coop_txt,
	]
	_update_weapon_text()
	_update_vehicle_text()
	_update_gang_text()
	_update_transit_text()
	_update_debug_text()
	_update_club_text()
	_update_compass()
	_update_wanted_stars_flash()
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
	var txt: String = ""
	if player != null and is_instance_valid(player):
		var cur_veh: Variant = player.get("current_vehicle")
		if cur_veh is TransitVehicle:
			txt = (cur_veh as TransitVehicle).get_transit_hud_line()
	if txt.is_empty() and train_surf != null and is_instance_valid(train_surf) and bool(train_surf.get("is_surfing")):
		txt = String(train_surf.call("get_hud_status"))
	if txt.is_empty() and public_transit != null and is_instance_valid(public_transit) and player != null and is_instance_valid(player):
		txt = public_transit.get_nearest_prompt(player.global_position)
	if txt.is_empty() and transit_ride != null and is_instance_valid(transit_ride):
		var state: String = String(transit_ride.get("state"))
		if state == "moving":
			txt = "U-Bahn faehrt — naechster Halt ..."
		elif state == "dwell" and transit_ride.get("rider") != null:
			txt = "U-Bahn haelt — F zum Aussteigen"
		elif player != null and is_instance_valid(player):
			var line: String = String(transit_ride.call("line_at", player.global_position))
			if not line.is_empty():
				txt = "Linie %s — F zum Einsteigen" % line
	_transit_label.text = txt


func _update_weapon_text() -> void:
	var w: Dictionary = GameState.current_weapon()
	var title: String = String(w.get("name", ""))
	if String(w.get("id", "")) == "sandbox_tool" and player != null:
		var st: Variant = player.get("sandbox_tool")
		if st is GmodSandboxTool:
			title = (st as GmodSandboxTool).get_hud_status()
	var oh: Dictionary = GameState.current_offhand_weapon()
	if not oh.is_empty():
		title += "  +  Links: %s [RMB]" % String(oh.get("name", ""))
	if player != null and is_instance_valid(player) and player.get("active_fuel_kind") != null:
		var fk: int = int(player.get("active_fuel_kind"))
		var ab_v: Variant = player.get("alcohol_bottles")
		var fc_v: Variant = player.get("fuel_canisters")
		var fcnt: int = int(ab_v) if (fk == 1 and ab_v != null) else (int(fc_v) if fc_v != null else 0)
		title += "  |  %s:%d [T]" % ["Alk" if fk == 1 else "Bzn", fcnt]
	_weapon_label.text = title
	var ammo: int = int(w.get("ammo", -1))
	_ammo_label.text = "∞" if ammo < 0 else str(ammo)


func _update_vehicle_text() -> void:
	if _vehicle_label == null:
		return
	if player == null or not is_instance_valid(player):
		_vehicle_label.text = ""
		return
	var veh: Variant = player.get("current_vehicle")
	if veh == null or not (veh is Node):
		_vehicle_label.text = ""
		return
	if veh is TransitVehicle:
		_vehicle_label.text = (veh as TransitVehicle).get_transit_hud_line()
		return
	if veh is VehicleController:
		var vc := veh as VehicleController
		var spd: float = vc.current_speed_kmh
		var ltxt: String = "Licht AN" if vc.headlights_on else "Licht AUS"
		var rtxt: String = vc.radio_name()
		var hp_txt: String = " | %.0f%% [R] Rep." % vc.vehicle_health if vc.vehicle_health < 99.0 else ""
		_vehicle_label.text = "%.0f km/h%s  ·  %s  ·  Radio: %s  [L/Q/N]  ·  [P] Mittelfinger" % [
			spd, hp_txt, ltxt, rtxt]
	elif veh is TransitRide:
		_vehicle_label.text = (veh as TransitRide).status_line()
	else:
		_vehicle_label.text = "Unterwegs mit U-Bahn  [F] Aussteigen"


func _draw_minimap() -> void:
	HudMinimapHelper.draw_minimap(
		_minimap, player, police, interior_builder,
		_active_mission_pos(), custom_waypoint, minimap_size, minimap_world_radius,
		public_transit)


func _active_mission_pos() -> Vector3:
	if mission_system == null or not is_instance_valid(mission_system):
		return Vector3.INF
	if mission_system.active_mission.is_empty():
		return Vector3.INF
	var stage: Variant = mission_system.call("_current_stage")
	if stage is Dictionary:
		var tp: Variant = (stage as Dictionary).get("target_pos", null)
		if tp is Array and (tp as Array).size() >= 3:
			var arr := tp as Array
			return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3.INF


func _cardinal_from_deg(deg: float) -> String:
	const DIRS := ["N", "NO", "O", "SO", "S", "SW", "W", "NW"]
	var idx: int = int(floor((fposmod(deg + 22.5, 360.0)) / 45.0)) % 8
	return DIRS[idx]


func _update_compass() -> void:
	if _compass_label == null:
		return
	if player == null or not is_instance_valid(player):
		_compass_label.text = ""
		return
	var fwd: Vector3 = -player.global_transform.basis.z
	var deg: float = fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0)
	const DIRS := ["N", "NO", "O", "SO", "S", "SW", "W", "NW"]
	var idx: int = int(floor((fposmod(deg + 22.5, 360.0)) / 45.0)) % 8
	var left_dir: String = DIRS[(idx + 7) % 8]
	var cur_dir: String = DIRS[idx]
	var right_dir: String = DIRS[(idx + 1) % 8]
	var text: String = "%s  ·  [ %s %03d° ]  ·  %s" % [left_dir, cur_dir, int(round(deg)) % 360, right_dir]
	var mpos: Vector3 = _active_mission_pos()
	if mpos != Vector3.INF:
		var dv := Vector2(mpos.x - player.global_position.x, mpos.z - player.global_position.z)
		var dist: int = int(round(dv.length()))
		var m_deg: float = fposmod(rad_to_deg(atan2(dv.x, -dv.y)), 360.0)
		text += "   |   Ziel: %d m (%s)" % [dist, _cardinal_from_deg(m_deg)]
	if custom_waypoint != Vector3.INF:
		var gdv := Vector2(custom_waypoint.x - player.global_position.x, custom_waypoint.z - player.global_position.z)
		var gdist: int = int(round(gdv.length()))
		var g_deg: float = fposmod(rad_to_deg(atan2(gdv.x, -gdv.y)), 360.0)
		text += "   |   GPS: %d m (%s)" % [gdist, _cardinal_from_deg(g_deg)]
	_compass_label.text = text


# ------------------------------------------------------------------ Signale
func _on_money_changed(amount: int) -> void:
	if _money_label == null:
		return
	var dirty: int = GameState.inventory.dirty_cash if GameState.inventory != null else 0
	if dirty > 0:
		_money_label.text = "%d €  |  %d € Schwarz" % [amount, dirty]
	else:
		_money_label.text = "%d €" % amount


func _on_rpg_state_changed() -> void:
	_on_money_changed(GameState.money)


func _update_rpg_hud(p: Node3D) -> void:
	if GameState.body_status != null:
		var bs: BodyStatusSystem = GameState.body_status
		var buzz_val: Variant = p.get("buzz")
		var buzz_f: float = float(buzz_val) if buzz_val != null else 0.0
		if _stamina_bar != null:
			_stamina_bar.value = bs.stamina
		if _body_badge != null:
			var tags: PackedStringArray = []
			if bs.leg_injury > 0.20:
				tags.append("Humpelt")
			if bs.bleeding > 0.12:
				tags.append("Blutung [1]")
			if bs.stim_level > 0.15:
				tags.append("Koka/Pep")
			if bs.weed_level > 0.15:
				tags.append("Joint")
			if bs.ecstasy_level > 0.15:
				tags.append("MDMA")
			if bs.tobacco_level > 0.15:
				tags.append("Kippe")
			if bs.alc_level > 0.15 or buzz_f > 0.15:
				tags.append("Rausch")
			if bs.hangover > 0.15:
				tags.append("Kater")
			_body_badge.text = " · ".join(tags)
		if _intox_mat != null:
			_intox_mat.set_shader_parameter(&"stim_intensity", bs.stim_level)
			_intox_mat.set_shader_parameter(&"alc_intensity", maxf(bs.alc_level, buzz_f))
			_intox_mat.set_shader_parameter(&"calm_intensity", bs.calm_level)
			_intox_mat.set_shader_parameter(&"weed_intensity", bs.weed_level)
			_intox_mat.set_shader_parameter(&"ecstasy_intensity", bs.ecstasy_level)
			_intox_mat.set_shader_parameter(&"hangover_intensity", bs.hangover)
			_intox_mat.set_shader_parameter(&"bleed_intensity", bs.bleeding)
	if _district_label != null and GameState.factions != null:
		var dname: String = GameState.factions.district_at(p.global_position).capitalize()
		var fid: String = GameState.factions.controlling_faction_at(p.global_position)
		var m_tags: Array[String] = GameState.wardrobe.milieu_tags() if GameState.wardrobe != null else []
		var tier: String = GameState.factions.tier_of(fid, m_tags) if not fid.is_empty() else "neutral"
		var fname: String = GameState.factions.faction_name(fid) if not fid.is_empty() else "Frei"
		var pack_txt: String = ""
		if GameState.loot_inventory != null:
			pack_txt = "  |  Beutel %.1f/%.0f kg" % [
				GameState.loot_inventory.current_weight_kg(),
				GameState.loot_inventory.max_weight_kg()]
		_district_label.text = "%s · %s (%s)%s  [I] Beutel · [K] Kiez · [M] Karte" % [
			dname, fname, tier, pack_txt]
	if _interact_label != null:
		var blocked: bool = is_rpg_open() or is_inventory_open() or is_city_map_open() or _mission_open
		if not blocked and p.has_method("get_interact_hint"):
			_interact_label.text = String(p.call("get_interact_hint"))
		else:
			_interact_label.text = ""
	var sa: Variant = p.get("special_ability")
	if sa != null and is_instance_valid(sa):
		var sa_b: float = float(sa.get("blend"))
		var sa_c: Color = sa.call("tint_color") as Color
		if _special_bar != null:
			_special_bar.value = float(sa.get("energy"))
			_special_bar.modulate = sa_c if sa.get("active") == true else Color(0.92, 0.76, 0.24)
		if _special_rect != null:
			_special_rect.visible = sa_b > 0.02
			_special_rect.color = Color(sa_c.r, sa_c.g, sa_c.b, sa_b * 0.14)
		if _special_label != null:
			_special_label.text = "ZEITLUPE: %s [Y]" % String(sa.call("mode_label")) if sa.get("active") == true else "[Y] Zeitlupe"


func toggle_inventory_menu() -> bool:
	if loot_panel == null:
		return false
	return loot_panel.toggle_inventory()


func is_inventory_open() -> bool:
	return loot_panel != null and loot_panel.is_open()


func close_inventory_menu() -> void:
	if loot_panel != null:
		loot_panel.close()


func toggle_city_map() -> bool:
	if city_map == null:
		return false
	city_map.setup(player, mission_system, police, transit_ride, nightlife, interior_builder, public_transit)
	var opened: bool = city_map.toggle_map()
	if not paused and not _mission_open:
		get_tree().paused = opened
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if opened else Input.MOUSE_MODE_CAPTURED
	return opened


func is_city_map_open() -> bool:
	return city_map != null and city_map.visible


func close_city_map() -> void:
	if city_map != null and city_map.visible:
		city_map.close_map()


func toggle_rpg_menu() -> bool:
	if rpg_panels == null:
		return false
	return rpg_panels.toggle_rpg_menu()


func open_fence_menu(fence_id: String) -> void:
	if rpg_panels != null:
		rpg_panels.open_fence(fence_id)


func open_safehouse_menu(safehouse_id: String) -> void:
	if rpg_panels != null:
		rpg_panels.open_safehouse(safehouse_id)


func open_wardrobe_menu() -> void:
	if rpg_panels != null:
		rpg_panels.open_wardrobe()


func is_rpg_open() -> bool:
	return rpg_panels != null and rpg_panels.is_open()


func close_rpg_menu() -> void:
	if rpg_panels != null:
		rpg_panels.close()


func open_vehicle_trunk(vc: Node) -> void:
	if loot_panel != null and vc != null:
		loot_panel.open_with_trunk(vc)


func open_poi_shop(title: String, kind: String) -> void:
	if poi_shop_panel != null:
		poi_shop_panel.open_shop(title, kind)


func toggle_dual_wield_menu() -> bool:
	if dual_wield_panel == null:
		return false
	if dual_wield_panel.visible:
		dual_wield_panel.close_panel()
	else:
		dual_wield_panel.open_panel()
		if not paused and not _mission_open:
			get_tree().paused = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return dual_wield_panel.visible


func toggle_graphics_menu() -> bool:
	if graphics_menu == null:
		return false
	if graphics_menu.visible:
		graphics_menu.close_panel()
	else:
		graphics_menu.open_panel()
	return graphics_menu.visible


func _on_wanted_changed(level: int) -> void:
	for i in _stars.size():
		_stars[i].modulate = Color(1.0, 0.86, 0.20) if i < level else Color(0.28, 0.28, 0.30)


func _update_wanted_stars_flash() -> void:
	if GameState.wanted_level <= 0:
		return
	var blue_phase: bool = (Time.get_ticks_msec() / 280) % 2 == 0
	var active_col: Color = Color(0.32, 0.62, 1.0) if blue_phase else Color(1.0, 0.24, 0.22)
	for i in _stars.size():
		_stars[i].modulate = active_col if i < GameState.wanted_level else Color(0.25, 0.25, 0.28)


func open_weapon_wheel() -> void:
	if _weapon_wheel == null or paused or _mission_open or is_city_map_open():
		return
	_weapon_wheel.open_weapons(GameState.weapon_index)


func close_weapon_wheel(confirm: bool = true) -> void:
	if _weapon_wheel == null or not _weapon_wheel.visible:
		return
	_weapon_wheel.close_wheel(confirm)


func _on_weapon_wheel_chosen(index: int, _item_id: String) -> void:
	GameState.select_weapon(index)
	_update_weapon_text()
	AudioDirector.play_ui(&"ui_confirm", 0.35)


func open_swear_wheel() -> void:
	if _swear_wheel == null or paused or _mission_open or is_city_map_open():
		return
	var idx: int = 0
	if player != null and is_instance_valid(player):
		var sw: Variant = player.get("swear_system")
		if sw != null:
			idx = int(sw.get("selected_style_idx"))
	_swear_wheel.open_swears(idx)


func close_swear_wheel(confirm: bool = true) -> void:
	if _swear_wheel == null or not _swear_wheel.visible:
		return
	_swear_wheel.close_wheel(confirm)


func _on_swear_wheel_chosen(_index: int, item_id: String) -> void:
	if _swear_label != null:
		var lbl: String = item_id
		for st: Dictionary in SwearSystem.STYLES:
			if String(st.get("id", "")) == item_id:
				lbl = String(st.get("label", item_id))
				break
		_swear_label.text = "[P/Z] %s · [5/MMB] Waffenrad" % lbl
	if player != null and is_instance_valid(player) and player.has_method("trigger_swear"):
		player.call("trigger_swear", item_id)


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
	layer.color = Color(0.02, 0.025, 0.035, 0.80)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(layer)

	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(500, 0)
	frame.position = Vector2(640 - 250, 140)
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0.05, 0.065, 0.09, 0.96)
	fsb.border_color = Color(0.24, 0.62, 0.96, 0.88)
	fsb.set_border_width_all(2)
	fsb.set_corner_radius_all(6)
	fsb.content_margin_left = 20
	fsb.content_margin_right = 20
	fsb.content_margin_top = 16
	fsb.content_margin_bottom = 18
	frame.add_theme_stylebox_override("panel", fsb)
	layer.add_child(frame)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(460, 0)
	box.add_theme_constant_override("separation", 10)
	frame.add_child(box)

	var title := Label.new()
	title.text = "AUFTRÄGE & KONTAKTE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = Color(0.40, 0.80, 1.0)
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
		var m_title: String = String(mission_system.active_mission.get("title", mission_id))
		show_toast("Auftrag angenommen: %s" % m_title, 2.0)


func set_hp(value: float) -> void:
	if _hp_bar != null:
		_hp_bar.value = value


# --- Pausenmenue -------------------------------------------------------------
# Vorher tat ESC nur die Maus umschalten — es gab keinen Weg, das Spiel zu
# beenden oder zu pausieren. Fuer eine Release-Fassung ist das ein Blocker.
# Bewusst EIN Panel mit drei Knoepfen statt eines eigenen Menue-Systems: das
# HUD hat keine Theme-Ressourcen und soll keine bekommen (0 Byte Assets).

func set_save_slots_status(slots: Dictionary) -> void:
	for k: Variant in slots.keys():
		_save_slots_known[String(k)] = bool(slots[k])
	if _pause_panel is PauseMenuPanel:
		(_pause_panel as PauseMenuPanel).set_save_slots_status(_save_slots_known)


## Oeffnet/schliesst das Pausenmenue. Gibt den neuen Zustand zurueck.
func toggle_pause() -> bool:
	if _pause_panel == null:
		_build_pause_panel()
	paused = not paused
	if not paused and coop_panel != null and coop_panel.visible:
		coop_panel.close_panel()
	_pause_panel.visible = paused
	if paused:
		if _pause_panel is PauseMenuPanel:
			(_pause_panel as PauseMenuPanel).refresh_header()
		set_save_slots_status(_save_slots_known)
		AudioDirector.play_ui(&"ui_open", 0.40)
	else:
		AudioDirector.play_ui(&"ui_close", 0.35)
	# `process_mode` auf ALWAYS: sonst friert das Menue sich selbst ein, weil
	# der Baum pausiert wird.
	get_tree().paused = paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
	return paused


func _build_pause_panel() -> void:
	var panel := PauseMenuPanel.new()
	panel.setup(player, _save_slots_known)
	panel.resume_requested.connect(_on_resume_pressed)
	panel.save_requested.connect(_on_save_pressed)
	panel.save_slot_requested.connect(func(slot_id: String) -> void:
		pause_save_slot_requested.emit(slot_id))
	panel.load_slot_requested.connect(func(slot_id: String) -> void:
		pause_load_slot_requested.emit(slot_id))
	panel.open_graphics_requested.connect(func() -> void:
		if graphics_menu != null:
			graphics_menu.open_panel())
	panel.open_coop_requested.connect(func() -> void:
		if coop_panel != null:
			coop_panel.open_panel())
	panel.open_map_requested.connect(_on_pause_open_map)
	panel.play_cutscene_requested.connect(_on_pause_play_cutscene)
	panel.toast_requested.connect(show_toast)
	panel.quit_requested.connect(_on_quit_pressed)
	add_child(panel)
	_pause_panel = panel
	_pause_help_box = panel.help_box
	_pause_load_btns = panel.load_buttons


func _on_pause_open_map() -> void:
	if paused:
		toggle_pause()
	toggle_city_map()


func _on_pause_play_cutscene() -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	if paused:
		toggle_pause()
	if mission_system != null and not mission_system.active_mission.is_empty() \
			and root.has_method("play_mission_cutscene"):
		root.call("play_mission_cutscene", mission_system.active_mission)
		return
	if root.has_method("play_cutscene"):
		var ids: Array[String] = CutsceneDirector.list_cutscenes()
		var chosen: String = ids[randi() % ids.size()] if not ids.is_empty() else "alex_intro"
		root.call("play_cutscene", chosen)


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

var _wb_panel: WorkbenchPanel = null
var _wb: Workbench = null
var _wb_tab: String = "attachments"


## Oeffnet/schliesst die Werkbank. `wb` kommt von `main.gd`.
func toggle_workbench_menu(wb: Workbench = null) -> bool:
	if wb != null:
		_wb = wb
	if _wb == null:
		return false
	if _wb_panel == null:
		_wb_panel = WorkbenchPanel.new()
		_wb_panel.view_model_refresh_requested.connect(_refresh_view_model)
		_wb_panel.toast_requested.connect(show_toast)
		_wb_panel.close_requested.connect(_on_wb_close_pressed)
		add_child(_wb_panel)
	if _wb_panel.visible:
		_wb_panel.close_panel()
	else:
		_wb_panel.current_tab = _wb_tab
		_wb_panel.open_with(_wb)
	_refresh_view_model()
	return _wb_panel.visible


func _on_wb_close_pressed() -> void:
	toggle_workbench_menu()


func _set_wb_tab(tab: String) -> void:
	_wb_tab = tab
	if _wb_panel != null:
		_wb_panel.set_tab(tab)


func _on_wb_mount(weapon_id: String, attachment_id: String) -> void:
	if _wb_panel != null:
		_wb_panel.mount_attachment(weapon_id, attachment_id)


## Nach jeder Werkbank-Aenderung muss die Waffe in der Hand neu gebaut werden
## (Aufsaetze sitzen an Markern). Das HUD kennt den Player nicht direkt,
## deshalb ueber das Signal, das `main.gd` verbindet.
signal view_model_refresh_requested()


func _refresh_view_model() -> void:
	view_model_refresh_requested.emit()
