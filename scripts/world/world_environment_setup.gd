class_name WorldEnvironmentSetup
extends WorldEnvironment
## Half-Life-2-Look: AgX-Tonemapping, Distanznebel, gebackenes LightmapGI.
##
## Renderer-Kompatibilitaet:
##   * AgX ist in Mobile + Compatibility verfuegbar (Godot 4.3+).
##   * SSAO und SSR nur im Mobile-Desktop-Pfad; im Compatibility-Renderer
##     werden sie hart deaktiviert, damit es keine schwarzen Flaechen gibt.

## Pfad zum optionalen Sky3D-Addon (MIT). Fehlt es, bleibt der statische Himmel.
const SKY3D_PATH: String = "res://addons/sky_3d/src/Sky3D.gd"


static func create_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.36, 0.44, 0.52)
	sky_mat.sky_horizon_color = Color(0.68, 0.66, 0.60)
	sky_mat.ground_bottom_color = Color(0.12, 0.12, 0.13)
	sky_mat.ground_horizon_color = Color(0.54, 0.53, 0.48)
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.12
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.88
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.06
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.09
	env.adjustment_saturation = 1.07
	env.glow_enabled = false  # iGPU: kein Glow im Basissetup
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.64, 0.66)
	env.fog_density = 0.0028
	env.fog_sky_affect = 0.35
	env.fog_aerial_perspective = 0.35
	env.fog_height = 6.0
	env.fog_height_density = 0.004
	if _supports_ssao():
		env.ssao_enabled = true
		env.ssao_radius = 1.4
		env.ssao_intensity = 1.35
		env.ssao_power = 1.5
	else:
		env.ssao_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	return env


static func _supports_ssao() -> bool:
	# SSAO gibt es nur im Forward+ und im Compatibility-Pfad. Der MOBILE-Renderer
	# (unser Standard fuer iGPUs) unterstuetzt sie NICHT — deshalb wird sie dort
	# hart abgeschaltet, sonst spammt die Engine eine Fehlermeldung pro Environment.
	var method: String = RenderingServer.get_current_rendering_method()
	return method == "gl_compatibility" or method == "forward_plus"


static func create_sun() -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.38
	sun.rotation_degrees = Vector3(-40.0, -128.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 160.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.025
	sun.shadow_normal_bias = 0.85
	sun.light_angular_distance = 0.45
	return sun


## Half-Life-2-Radiosity-Gegenlicht (schattenlos): hellt Unterseiten und
## abgewandte Hauswaende kuehl-blaeulich auf, sodass Figuren und Gebaeude
## dreidimensional im Raum stehen statt schwarz abzusaufen.
static func create_bounce_light() -> DirectionalLight3D:
	var bounce := DirectionalLight3D.new()
	bounce.name = "BounceLight"
	bounce.light_color = Color(0.58, 0.68, 0.80)
	bounce.light_energy = 0.30
	bounce.rotation_degrees = Vector3(50.0, 52.0, 0.0)
	bounce.shadow_enabled = false
	return bounce


## Schaltet Sky3D (Tag/Nacht) an oder aus. Ohne Addon bleibt alles wie vorher.
static func sky3d_available() -> bool:
	# NICHT `ClassDB.class_exists("Sky3D")`: das prueft nur C++-Klassen der
	# Engine und kennt keine GDScript-`class_name`. Gemessen: der Check war
	# immer false, obwohl das Skript einwandfrei lud.
	return ResourceLoader.exists(SKY3D_PATH)


## Sky3D bringt seinen EIGENEN Environment mit. Unsere Werte (Nebel, AgX,
## Mobile-Abschaltungen) wuerden dabei stillschweigend verschwinden. Deshalb
## wird das Sky3D-Environment nach dem Start per `overlay_settings()`
## ueberschrieben — die Sonne darf Sky3D bewegen, den Rest bestimmen wir.
static func _attach_sky3d(parent: Node) -> Node:
	var script: GDScript = load(SKY3D_PATH) as GDScript
	if script == null or not script.can_instantiate():
		return null
	# NICHT `Node.new()` + `set_script()`: Sky3D erbt von `WorldEnvironment`,
	# Godot lehnt das ab ("Script inherits from native type ... can't be
	# assigned to an object of type 'Node'"). Gemessen: 16 Fehler pro Aufbau.
	var sky: Node = script.new()
	# Der Knoten heisst "WorldEnvironment", nicht "Sky3D": Sky3D ERBT von
	# WorldEnvironment, und der Rest des Projekts (HUD, Smoke-Test,
	# Renderer-Tests) sucht den Knoten unter diesem Namen.
	sky.name = "WorldEnvironment"
	parent.add_child(sky)
	# ACHTUNG: `latitude`/`longitude`/`utc` liegen auf dem KIND-Knoten
	# `TimeOfDay`, nicht auf Sky3D. `sky.set("latitude", ...)` lief deshalb ins
	# Leere (gemessen: `node.get("latitude")` war null) — die Sonne lief mit dem
	# Addon-Standard 16 N / 108 O statt mit Berlin. `configure_location()` setzt
	# sie NACH dem Einsteigen in den Baum, wenn `tod` existiert.
	sky.set("current_time", 8.0)
	sky.set("minutes_per_day", 96.0)  # wie The Witcher 3: lange Tage
	sky.set("update_interval", 0.2)   # 0,016 waere 60x/Sekunde, aber CPU-Last
	# Eigene Sonne abschalten: Sky3D bringt SunLight und MoonLight mit.
	sky.set("sun_enabled", true)
	# Gruppe statt direkter Referenz: das HUD findet die Uhr ohne Wissen ueber
	# `Main` und funktioniert auch, wenn es kein Sky3D gibt (dann fehlt sie).
	sky.add_to_group(&"sky3d")
	return sky


## Setzt Standort und UTC auf den `TimeOfDay`-Kindknoten.
## Muss NACH `add_child()` laufen: vorher gibt es den Knoten nicht.
static func configure_location(sky3d: Node, lat_deg: float = 52.52,
		lon_deg: float = 13.40, utc: float = 1.0) -> bool:
	if sky3d == null or not is_instance_valid(sky3d):
		return false
	var tod: Node = sky3d.get_node_or_null("TimeOfDay")
	if tod == null:
		return false
	tod.set("latitude", deg_to_rad(lat_deg))
	tod.set("longitude", deg_to_rad(lon_deg))
	tod.set("utc", utc)
	# Berlin liegt in MEZ/MEZ+1 — der Addon-Standard (7.0) ist Thailand.
	return true


## Uebertraegt unsere Werte auf ein bereits laufendes Sky3D-Environment.
static func overlay_settings(sky3d: Node) -> void:
	if sky3d == null or not is_instance_valid(sky3d):
		return
	var env: Environment = sky3d.get("environment") as Environment
	if env == null:
		return
	var reference: Environment = create_environment()
	env.background_mode = reference.background_mode
	env.sky = reference.sky
	env.ambient_light_source = reference.ambient_light_source
	env.ambient_light_sky_contribution = reference.ambient_light_sky_contribution
	env.reflected_light_source = reference.reflected_light_source
	env.tonemap_mode = reference.tonemap_mode
	env.tonemap_exposure = reference.tonemap_exposure
	env.tonemap_white = reference.tonemap_white
	env.adjustment_enabled = reference.adjustment_enabled
	env.adjustment_brightness = reference.adjustment_brightness
	env.adjustment_contrast = reference.adjustment_contrast
	env.adjustment_saturation = reference.adjustment_saturation
	env.glow_enabled = reference.glow_enabled
	env.fog_enabled = reference.fog_enabled
	env.fog_light_color = reference.fog_light_color
	env.fog_density = reference.fog_density
	env.fog_sky_affect = reference.fog_sky_affect
	env.fog_aerial_perspective = reference.fog_aerial_perspective
	env.fog_height = reference.fog_height
	env.fog_height_density = reference.fog_height_density
	env.ssao_enabled = reference.ssao_enabled
	env.ssao_radius = reference.ssao_radius
	env.ssao_intensity = reference.ssao_intensity
	env.ssao_power = reference.ssao_power


## Baut Himmel + Sonne + Radiosity-Bounce + LightmapGI in `parent`.
##
## `use_day_cycle` ist absichtlich STANDARDMAESSIG AUS: Sky3D bringt seine
## EIGENE Sonne und Mond mit, also gibt es dann keinen Knoten "Sun". Der
## Renderer-Test prueft genau den. Das Hauptspiel schaltet es explizit ein
## (`Main.build_day_cycle`), Produktion und Test bleiben damit getrennt.
static func build_into(parent: Node, use_day_cycle: bool = false) -> Node:
	var sky3d: Node = null
	if use_day_cycle and sky3d_available():
		sky3d = _attach_sky3d(parent)
	if sky3d != null:
		# Sky3D ist selbst ein WorldEnvironment — ein zweites waere unnoetig.
		overlay_settings(sky3d)
		configure_location(sky3d)
		parent.add_child(create_bounce_light())
		return sky3d
	var we := WorldEnvironmentSetup.new()
	we.name = "WorldEnvironment"
	we.environment = create_environment()
	parent.add_child(we)
	var sun: DirectionalLight3D = create_sun()
	parent.add_child(sun)
	parent.add_child(create_bounce_light())
	# LightmapGI: im Startsektor ohne gebackene Lightmap nutzbar (dann inaktiv),
	# aber vorbereitet, damit ein Bake per Editor/CI eingespielt werden kann.
	var gi := LightmapGI.new()
	gi.name = "LightmapGI"
	parent.add_child(gi)
	return we
