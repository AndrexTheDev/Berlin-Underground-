class_name GraphicsSettings
extends RefCounted
## Detaillierte Grafikeinstellungen mit 3 Presets (`low`, `medium`, `high`),
## JSON-Persistenz unter `user://graphics_settings.json` und renderer-sicherer
## Live-Anwendung fuer `mobile` und `gl_compatibility`.

const SAVE_PATH: String = "user://graphics_settings.json"

const PRESET_NAMES := {
	"low": "Leistung (Low)",
	"medium": "Ausgewogen (Medium)",
	"high": "Hoch (Detail)",
}

const PRESETS := {
	"low": {
		"preset": "low",
		"render_scale": 0.75,
		"shadow_quality": 1,   # 0=Aus, 1=Niedrig, 2=Mittel, 3=Hoch
		"anti_aliasing": 0,    # 0=Aus, 1=FXAA, 2=MSAA 2x, 3=MSAA 4x
		"view_distance": 0,    # 0=Nah(280m), 1=Mittel(440m), 2=Weit(640m)
		"fog_quality": 1,      # 0=Aus, 1=Leicht, 2=Voll
		"glow_mode": 0,        # 0=Aus, 1=Auto(Nacht), 2=Immer
		"ssao_quality": 0,     # 0=Aus, 1=Niedrig, 2=Hoch (nur non-mobile)
		"vsync": true,
		"traffic_density": 0.6,
		"brightness": 1.0,
		"contrast": 1.02,
		"style_preset": "berlin_film",
		"style_strength": 0.45,
	},
	"medium": {
		"preset": "medium",
		"render_scale": 1.0,
		"shadow_quality": 2,
		"anti_aliasing": 1,
		"view_distance": 1,
		"fog_quality": 2,
		"glow_mode": 1,
		"ssao_quality": 1,
		"vsync": true,
		"traffic_density": 1.0,
		"brightness": 1.0,
		"contrast": 1.04,
		"style_preset": "berlin_film",
		"style_strength": 0.75,
	},
	"high": {
		"preset": "high",
		"render_scale": 1.0,
		"shadow_quality": 3,
		"anti_aliasing": 2,
		"view_distance": 2,
		"fog_quality": 2,
		"glow_mode": 2,
		"ssao_quality": 2,
		"vsync": false,
		"traffic_density": 1.25,
		"brightness": 1.02,
		"contrast": 1.06,
		"style_preset": "berlin_film",
		"style_strength": 0.90,
	},
}

static var _current: Dictionary = {}
static var _loaded: bool = false


static func current() -> Dictionary:
	if not _loaded:
		load_settings()
	return _current


static func reset_to_preset(preset_key: String, save_after: bool = true) -> Dictionary:
	var base: Dictionary = PRESETS.get(preset_key, PRESETS["medium"]).duplicate(true)
	_current = base
	_loaded = true
	if save_after:
		save_settings()
	return _current


static func set_option(key: String, value: Variant, save_after: bool = true) -> void:
	if not _loaded:
		load_settings()
	_current[key] = value
	_current["preset"] = "custom"
	if save_after:
		save_settings()


static func load_settings() -> Dictionary:
	_current = PRESETS["medium"].duplicate(true)
	_loaded = true
	if FileAccess.file_exists(SAVE_PATH):
		var raw: String = FileAccess.get_file_as_string(SAVE_PATH)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			for k: Variant in (parsed as Dictionary).keys():
				_current[String(k)] = (parsed as Dictionary)[k]
	return _current


static func save_settings() -> bool:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(_current, "\t"))
	f.close()
	return true


## Wendet aktuelle Grafikeinstellungen sicher auf Viewport, Sun, WorldEnvironment,
## Kamera, Verkehr und den StyleHarmonizer-Layer an.
static func apply_to_scene(root: Node, style_layer: CanvasLayer = null) -> void:
	var cfg: Dictionary = current()
	var tree: SceneTree = root.get_tree() if root != null else null
	var vp: Viewport = root.get_viewport() if root != null else null
	var method: String = RenderingServer.get_current_rendering_method()
	if vp != null:
		var scale_val: float = clampf(float(cfg.get("render_scale", 1.0)), 0.55, 1.25)
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = scale_val
		var aa: int = int(cfg.get("anti_aliasing", 1))
		if method != "gl_compatibility":
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
		else:
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		match aa:
			2:
				vp.msaa_3d = Viewport.MSAA_2X
			3:
				vp.msaa_3d = Viewport.MSAA_4X
			_:
				vp.msaa_3d = Viewport.MSAA_DISABLED

	# VSync nur setzen, wenn echtes Fenster (Headless toleriert Mode-Abfrage)
	if DisplayServer.get_name() != "headless":
		var vsync_on: bool = bool(cfg.get("vsync", true))
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync_on else DisplayServer.VSYNC_DISABLED)

	if root == null:
		return
	var sun: DirectionalLight3D = root.get_node_or_null(NodePath("Sun")) as DirectionalLight3D
	var sq: int = clampi(int(cfg.get("shadow_quality", 2)), 0, 3)
	if sun != null:
		sun.shadow_enabled = sq > 0
		var dists: Array[float] = [0.0, 90.0, 145.0, 220.0]
		sun.directional_shadow_max_distance = dists[sq]
		sun.directional_shadow_mode = (
			DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if sq >= 3
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	var atlas_sizes: Array[int] = [1024, 1024, 2048, 4096]
	RenderingServer.directional_shadow_atlas_set_size(atlas_sizes[sq], sq >= 2)

	var we: WorldEnvironment = root.get_node_or_null(NodePath("WorldEnvironment")) as WorldEnvironment
	if we != null and we.environment != null:
		var env: Environment = we.environment
		var fq: int = clampi(int(cfg.get("fog_quality", 2)), 0, 2)
		if fq == 0:
			env.fog_enabled = false
		else:
			env.fog_enabled = true
			env.fog_density = 0.0008 if fq == 1 else 0.0016
		var gm: int = clampi(int(cfg.get("glow_mode", 1)), 0, 2)
		if gm == 0:
			env.glow_enabled = false
		elif gm == 2:
			env.glow_enabled = true
			env.glow_intensity = 0.72
		else:
			var nf: float = GameState.night_factor()
			env.glow_enabled = nf > 0.15
		var ssao_q: int = clampi(int(cfg.get("ssao_quality", 1)), 0, 2)
		if method == "mobile" or method == "gl_compatibility":
			env.ssao_enabled = false
		else:
			env.ssao_enabled = ssao_q > 0
			if env.ssao_enabled:
				env.ssao_intensity = 0.75 if ssao_q == 1 else 1.20
		env.adjustment_enabled = true
		env.adjustment_brightness = clampf(float(cfg.get("brightness", 1.0)), 0.7, 1.4)
		env.adjustment_contrast = clampf(float(cfg.get("contrast", 1.04)), 0.7, 1.4)

	var vd: int = clampi(int(cfg.get("view_distance", 1)), 0, 2)
	var far_vals: Array[float] = [300.0, 480.0, 720.0]
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam != null:
		cam.far = far_vals[vd]

	if tree != null:
		var traffic: Node = tree.get_first_node_in_group(&"traffic_manager")
		if traffic != null and traffic.has_method("set_density_scale"):
			traffic.call("set_density_scale", float(cfg.get("traffic_density", 1.0)))

	if style_layer != null:
		AssetStyleHarmonizer.apply_overlay_settings(
			style_layer,
			String(cfg.get("style_preset", "berlin_film")),
			float(cfg.get("style_strength", 0.75)),
			float(cfg.get("brightness", 1.0)),
			float(cfg.get("contrast", 1.04)))
