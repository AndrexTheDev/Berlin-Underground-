extends GutTest
## Abnahme-Test 5: Smoke-Test unter Mobile UND Compatibility — prueft, dass
## alle Gore-/Physik-Features ohne Shader-Compilerfehler und ohne
## Renderer-spezifische Nullpfade laufen.

const SHADER_PATH := "res://shaders/blood_splat.gdshader"


func test_rendering_method_reported() -> void:
	var method: String = RenderingServer.get_current_rendering_method()
	assert_true(method in ["mobile", "gl_compatibility", "forward_plus"],
		"Renderer ist einer der drei offiziell unterstuetzten Pfade (war: %s)" % method)


func test_blood_shader_compiles_for_current_renderer() -> void:
	var shader: Shader = load(SHADER_PATH)
	assert_not_null(shader, "Blut-Shader ladbar")
	if shader == null:
		return
	# Ein ShaderMaterial mit den echten Pool-Parametern erzwingt die Kompilierung.
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter(&"tint", Color(0.4, 0.02, 0.02))
	mat.set_shader_parameter(&"dryness", 0.5)
	mat.set_shader_parameter(&"seed", 3.0)
	mat.set_shader_parameter(&"splat_scale", 1.0)
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	mi.mesh = quad
	mi.material_override = mat
	add_child_autofree(mi)
	await get_tree().process_frame
	assert_eq(mi.material_override, mat, "Material bleibt zugewiesen (kein Fallback auf null)")


func test_gore_pool_works_without_gpu_particles() -> void:
	# CPUParticles3D statt GPUParticles3D ist die Kern-Fallback-Anforderung.
	var world := Node3D.new()
	add_child_autofree(world)
	GorePool.bind_world(world)
	GorePool.clear_all()
	GorePool.spawn_blood_burst(Vector3(0, 1, 0), Vector3.RIGHT, 1.0)
	GorePool.spawn_decal(Vector3(0, 0, 0), Vector3.UP, 1.0)
	await get_tree().process_frame
	var found_cpu_particles: bool = false
	var found_gpu_particles: bool = false
	for child in world.get_children():
		for sub in child.get_children():
			if sub is CPUParticles3D:
				found_cpu_particles = true
			if sub is GPUParticles3D:
				found_gpu_particles = true
	assert_true(found_cpu_particles, "Blutpartikel sind CPUParticles3D (Compatibility-sicher)")
	assert_false(found_gpu_particles, "Keine GPUParticles3D im Gore-Pool")
	GorePool.clear_all()


func test_no_decal_node_dependency() -> void:
	# Der Mobile-Renderer und Compatibility-Pfad unterstuetzen Decal-Nodes nicht
	# zuverlaessig -> Pool darf keine Decal-Nodes erzeugen.
	var world := Node3D.new()
	add_child_autofree(world)
	GorePool.bind_world(world)
	GorePool.clear_all()
	for i in 12:
		GorePool.spawn_decal(Vector3(float(i) * 0.2, 0, 0), Vector3.UP, 1.0)
	await get_tree().process_frame
	var decal_nodes: Array[Node] = world.find_children("*", "Decal", true, false)
	assert_eq(decal_nodes.size(), 0, "Keine Decal-Nodes (mesh-basierte Spritzer)")
	GorePool.clear_all()


func test_environment_builds_in_all_renderers() -> void:
	var holder := Node3D.new()
	add_child_autofree(holder)
	WorldEnvironmentSetup.build_into(holder)
	await get_tree().process_frame
	var we: WorldEnvironment = holder.get_node_or_null("WorldEnvironment")
	assert_not_null(we, "WorldEnvironment gebaut")
	if we != null and we.environment != null:
		assert_eq(we.environment.tonemap_mode, Environment.TONE_MAPPER_AGX, "AgX in jedem Renderer")
		var method: String = RenderingServer.get_current_rendering_method()
		if method == "mobile":
			assert_false(we.environment.ssao_enabled, "SSAO im Mobile-Renderer aus (nicht unterstuetzt)")
		if method == "gl_compatibility":
			assert_false(we.environment.sdfgi_enabled, "SDFGI im Compatibility-Renderer aus")
	assert_not_null(holder.get_node_or_null("Sun"), "DirectionalLight3D gebaut")

func test_projektdatei_setzt_keinen_upscaler_den_der_renderer_verwirft() -> void:
	# Godot warnt beim Start nur EINMAL ("FSR1 3D scaling is only available
	# when using the Forward+ renderer"), verwirft den Modus — und laesst
	# `scaling_3d/scale` stehen. Die Doku nennt `scale = 0.85` als
	# Performance-Hebel; mit einem verworfenen Modus wirkt er nicht.
	# Deshalb hier gegen die Projektdatei pruefen, nicht gegen den Lauf.
	var method: String = ProjectSettings.get_setting("rendering/renderer/rendering_method",
		"mobile") as String
	var mode: int = int(ProjectSettings.get_setting("rendering/scaling_3d/mode", 0))
	if method == "forward_plus":
		assert_true(mode >= 0 and mode <= 4,
			"Forward+ kennt alle Upscaler (war: %d)" % mode)
	else:
		assert_true(mode == 0 or mode == 5,
			"Renderer %s unterstuetzt nur Bilinear(0)/Nearest(5), nicht %d" % [method, mode])
