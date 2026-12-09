class_name PoiFacadeBuilder
extends RefCounted
## Schmueckt begehbare Gebaeude-Fassaden (`InteriorBuilder`) mit einladenden
## CC0-Strassenschildern (`Sign_1..4.glb`, `Sign_Small_1..2.glb`), Neon-Vordach,
## Eingangslicht und Aussen-Requisiten (`WaterBottle_1.glb`, `Can_Red.glb`, `Lootbox.glb`).

const SIGN_MODELS: Dictionary = {
	"armory": "res://assets/props/poi/Sign_1.glb",
	"spaeti": "res://assets/props/poi/Sign_2.glb",
	"medical": "res://assets/props/poi/Sign_3.glb",
	"workshop": "res://assets/props/poi/Sign_4.glb",
	"market": "res://assets/props/poi/Sign_Small_1.glb",
	"safehouse": "res://assets/props/poi/Sign_Small_2.glb",
	"stash": "res://assets/props/poi/Sign_Small_1.glb",
}

static var _cache: Dictionary = {}


static func decorate_facade(body: Node3D, entry: Dictionary, height: float, sx: float) -> void:
	if body == null:
		return
	var kind: String = String(entry.get("kind", "apartment"))
	var c_arr: Array = entry.get("color", [0.4, 0.7, 0.9]) as Array
	var accent := Color(
		float(c_arr[0]) if c_arr.size() > 0 else 0.5,
		float(c_arr[1]) if c_arr.size() > 1 else 0.7,
		float(c_arr[2]) if c_arr.size() > 2 else 0.9)

	# Einladendes Vordach ueber dem Eingang (z = +0.55 nach aussen).
	var awning := MeshInstance3D.new()
	awning.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/props/poi_awning_canopy.glb",
		"", Vector3(minf(sx * 0.65, 3.2), 0.24, 1.1), false, false, true)
	var amat := StandardMaterial3D.new()
	amat.albedo_color = accent.darkened(0.25)
	amat.emission_enabled = true
	amat.emission = accent
	amat.emission_energy_multiplier = 0.65
	awning.material_override = amat
	awning.position = Vector3(0.0, minf(height - 0.55, 2.48), 0.55)
	awning.visibility_range_end = 115.0
	awning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(awning)

	# CC0-Ladenschild neben/ueber der Tuer.
	var sign_path: String = String(SIGN_MODELS.get(kind, "res://assets/props/poi/Sign_Small_2.glb"))
	var sign_vis: Node3D = _load_mesh(sign_path, Vector3.ONE * 0.48, 115.0)
	if sign_vis != null:
		sign_vis.position = Vector3(1.55, minf(height - 0.7, 2.15), 0.25)
		sign_vis.rotation.y = 0.2
		body.add_child(sign_vis)

	# Aussen-Deko (Kisten / Dosen / Wasserflaschen neben dem Eingang).
	if kind == "spaeti" or kind == "market":
		var b1: Node3D = _load_mesh("res://assets/props/survival/WaterBottle_1.glb", Vector3.ONE * 0.20, 80.0)
		if b1 != null:
			b1.position = Vector3(-1.35, 0.58, 0.42)
			body.add_child(b1)
		var c1: Node3D = _load_mesh("res://assets/props/survival/Can_Red.glb", Vector3.ONE * 0.40, 80.0)
		if c1 != null:
			c1.position = Vector3(-1.15, 0.55, 0.45)
			body.add_child(c1)
		var bsk: Node3D = _load_mesh("res://assets/props/berlin_city/mini_market/shopping-basket.glb", Vector3.ONE * 0.85, 80.0)
		if bsk != null:
			bsk.position = Vector3(-1.65, 0.02, 0.48)
			body.add_child(bsk)
		var bnc: Node3D = _load_mesh("res://assets/props/berlin_city/retro_urban/detail-bench.glb", Vector3.ONE * 1.9, 80.0)
		if bnc != null:
			bnc.position = Vector3(1.85, 0.02, 0.62)
			body.add_child(bnc)
	elif kind == "armory" or kind == "workshop":
		var crate: Node3D = _load_mesh("res://assets/props/poi/Lootbox.glb", Vector3.ONE * 0.46, 80.0)
		if crate != null:
			crate.position = Vector3(-1.6, 0.02, 0.42)
			body.add_child(crate)
		var pal: Node3D = _load_mesh("res://assets/props/berlin_city/retro_urban/pallet.glb", Vector3.ONE * 0.85, 80.0)
		if pal != null:
			pal.position = Vector3(1.7, 0.02, 0.52)
			body.add_child(pal)
		var cone: Node3D = _load_mesh("res://assets/props/berlin_city/city_roads/construction-cone.glb", Vector3.ONE * 7.0, 80.0)
		if cone != null:
			cone.position = Vector3(2.25, 0.02, 0.62)
			body.add_child(cone)


static func _load_mesh(path: String, scl: Vector3, vis_end: float = 95.0) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = _cache.get(path) as PackedScene
	if ps == null:
		ps = load(path) as PackedScene
		if ps != null:
			_cache[path] = ps
	if ps == null:
		return null
	var inst: Node3D = ps.instantiate() as Node3D
	if inst != null:
		inst.scale = scl
		AssetStyleHarmonizer.harmonize_tree(inst, 0.65)
		for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_end = vis_end
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst
