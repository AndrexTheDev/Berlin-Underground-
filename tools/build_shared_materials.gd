extends SceneTree
## Erzeugt alle 15 zentralen `.tres`-Materialien in `assets/materials/shared/`.


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("res://assets/materials/shared")
	var specs: Array[Dictionary] = [
		{
			"name": "mat_asphalt_road",
			"color": Color(0.74, 0.74, 0.76),
			"albedo": "res://assets/textures/asphalt021_color.jpg",
			"normal": "res://assets/textures/asphalt021_normalgl.jpg",
			"rough_tex": "res://assets/textures/asphalt021_roughness.jpg",
			"rough": 0.78, "metal": 0.0, "spec": 0.38, "nscale": 0.85,
		},
		{
			"name": "mat_sidewalk_concrete",
			"color": Color(0.86, 0.86, 0.84),
			"albedo": "res://assets/textures/concrete012_color.jpg",
			"normal": "res://assets/textures/concrete012_normalgl.jpg",
			"rough_tex": "res://assets/textures/concrete012_roughness.jpg",
			"rough": 0.88, "metal": 0.0, "spec": 0.32, "nscale": 0.80,
		},
		{
			"name": "mat_road_marking",
			"color": Color(0.92, 0.90, 0.82),
			"albedo": "res://assets/textures/shared/roads/road_marking_atlas_color.png",
			"normal": "res://assets/textures/shared/roads/road_marking_atlas_normalgl.png",
			"rough": 0.82, "metal": 0.0, "spec": 0.35, "nscale": 0.50,
		},
		{
			"name": "mat_building_plaster",
			"color": Color(0.92, 0.88, 0.82),
			"albedo": "res://assets/textures/ground037_color.jpg",
			"normal": "res://assets/textures/ground037_normalgl.jpg",
			"rough_tex": "res://assets/textures/ground037_roughness.jpg",
			"rough": 0.86, "metal": 0.0, "spec": 0.30, "nscale": 0.65,
		},
		{
			"name": "mat_building_brick",
			"color": Color(0.88, 0.78, 0.74),
			"albedo": "res://assets/textures/bricks066_color.jpg",
			"normal": "res://assets/textures/bricks066_normalgl.jpg",
			"rough_tex": "res://assets/textures/bricks066_roughness.jpg",
			"rough": 0.84, "metal": 0.0, "spec": 0.34, "nscale": 0.95,
		},
		{
			"name": "mat_roof_tar",
			"color": Color(0.76, 0.75, 0.75),
			"albedo": "res://assets/textures/shared/buildings/roof_tar_color.png",
			"normal": "res://assets/textures/shared/buildings/roof_tar_normalgl.png",
			"rough": 0.88, "metal": 0.0, "spec": 0.30, "nscale": 0.85,
		},
		{
			"name": "mat_vehicle_body",
			"color": Color(0.86, 0.88, 0.90),
			"albedo": "res://assets/textures/shared/vehicles/vehicle_paint_color.png",
			"normal": "res://assets/textures/shared/vehicles/vehicle_paint_normalgl.png",
			"rough_tex": "res://assets/textures/metal063_roughness.jpg",
			"rough": 0.34, "metal": 0.55, "spec": 0.65, "nscale": 0.35,
		},
		{
			"name": "mat_vehicle_rubber_tire",
			"color": Color(0.85, 0.85, 0.88),
			"albedo": "res://assets/textures/shared/vehicles/tire_tread_color.png",
			"normal": "res://assets/textures/shared/vehicles/tire_tread_normalgl.png",
			"rough": 0.86, "metal": 0.0, "spec": 0.25, "nscale": 1.00,
		},
		{
			"name": "mat_glass_windows",
			"color": Color(0.72, 0.84, 0.92, 0.76),
			"albedo": "res://assets/textures/shared/buildings/window_glass_atlas_color.png",
			"normal": "res://assets/textures/shared/buildings/window_glass_atlas_normalgl.png",
			"rough": 0.12, "metal": 0.18, "spec": 0.85, "nscale": 0.30, "alpha": true,
		},
		{
			"name": "mat_metal_props",
			"color": Color(0.84, 0.86, 0.88),
			"albedo": "res://assets/textures/metal063_color.jpg",
			"normal": "res://assets/textures/metal063_normalgl.jpg",
			"rough_tex": "res://assets/textures/metal063_roughness.jpg",
			"rough": 0.46, "metal": 0.72, "spec": 0.55, "nscale": 0.70,
		},
		{
			"name": "mat_wood_props",
			"color": Color(0.92, 0.88, 0.84),
			"albedo": "res://assets/textures/shared/props/wood_grain_color.png",
			"normal": "res://assets/textures/shared/props/wood_grain_normalgl.png",
			"rough": 0.82, "metal": 0.0, "spec": 0.32, "nscale": 0.75,
		},
		{
			"name": "mat_foliage_bark",
			"color": Color(0.90, 0.88, 0.85),
			"albedo": "res://assets/textures/shared/props/tree_bark_color.png",
			"normal": "res://assets/textures/shared/props/tree_bark_normalgl.png",
			"rough": 0.92, "metal": 0.0, "spec": 0.20, "nscale": 1.00,
		},
		{
			"name": "mat_foliage_leaves",
			"color": Color(0.86, 0.92, 0.84),
			"albedo": "res://assets/textures/shared/props/foliage_leaves_color.png",
			"normal": "res://assets/textures/shared/props/foliage_leaves_normalgl.png",
			"rough": 0.84, "metal": 0.0, "spec": 0.24, "nscale": 0.65,
		},
		{
			"name": "mat_ground_park",
			"color": Color(0.84, 0.88, 0.80),
			"albedo": "res://assets/textures/grass004_color.jpg",
			"normal": "res://assets/textures/grass004_normalgl.jpg",
			"rough_tex": "res://assets/textures/grass004_roughness.jpg",
			"rough": 0.92, "metal": 0.0, "spec": 0.22, "nscale": 0.85,
		},
		{
			"name": "mat_emissive_lamp",
			"color": Color(0.98, 0.92, 0.72),
			"rough": 0.25, "metal": 0.0, "spec": 0.50, "emissive": Color(0.98, 0.88, 0.56),
		},
	]
	for spec: Dictionary in specs:
		var mat := StandardMaterial3D.new()
		var sname: String = String(spec["name"])
		mat.resource_name = sname
		mat.albedo_color = spec["color"] as Color
		mat.roughness = float(spec["rough"])
		mat.metallic = float(spec["metal"])
		mat.metallic_specular = float(spec["spec"])
		mat.vertex_color_use_as_albedo = true
		if spec.has("albedo"):
			var atex := load(String(spec["albedo"])) as Texture2D
			assert(atex != null, "Fehlende Albedo: %s" % spec["albedo"])
			mat.albedo_texture = atex
		if spec.has("normal"):
			var ntex := load(String(spec["normal"])) as Texture2D
			assert(ntex != null, "Fehlende Normal: %s" % spec["normal"])
			mat.normal_enabled = true
			mat.normal_texture = ntex
			mat.normal_scale = float(spec.get("nscale", 1.0))
		if spec.has("rough_tex"):
			var rtex := load(String(spec["rough_tex"])) as Texture2D
			if rtex != null:
				mat.roughness_texture = rtex
		if bool(spec.get("alpha", false)):
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if spec.has("emissive"):
			mat.emission_enabled = true
			mat.emission = spec["emissive"] as Color
			mat.emission_energy_multiplier = 1.6
		var out_path: String = "res://assets/materials/shared/%s.tres" % sname
		var err: Error = ResourceSaver.save(mat, out_path)
		assert(err == OK, "Konnte %s nicht speichern: %d" % [out_path, err])
		print("SAVED ", out_path)
	quit(0)
