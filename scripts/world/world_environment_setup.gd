class_name WorldEnvironmentSetup
extends WorldEnvironment
## Half-Life-2-Look: AgX-Tonemapping, Distanznebel, gebackenes LightmapGI.
##
## Renderer-Kompatibilitaet:
##   * AgX ist in Mobile + Compatibility verfuegbar (Godot 4.3+).
##   * SSAO und SSR nur im Mobile-Desktop-Pfad; im Compatibility-Renderer
##     werden sie hart deaktiviert, damit es keine schwarzen Flaechen gibt.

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
	env.ambient_light_energy = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.02
	env.tonemap_white = 6.0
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
		env.ssao_radius = 1.6
		env.ssao_intensity = 1.1
		env.ssao_power = 1.4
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
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.15
	sun.rotation_degrees = Vector3(-42.0, -128.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 180.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.4
	sun.light_angular_distance = 0.4
	return sun


static func build_into(parent: Node) -> Node:
	var we := WorldEnvironmentSetup.new()
	we.name = "WorldEnvironment"
	we.environment = create_environment()
	parent.add_child(we)
	var sun: DirectionalLight3D = create_sun()
	parent.add_child(sun)
	# LightmapGI: im Startsektor ohne gebackene Lightmap nutzbar (dann inaktiv),
	# aber vorbereitet, damit ein Bake per Editor/CI eingespielt werden kann.
	var gi := LightmapGI.new()
	gi.name = "LightmapGI"
	parent.add_child(gi)
	return we
