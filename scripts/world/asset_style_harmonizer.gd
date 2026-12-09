class_name AssetStyleHarmonizer
extends RefCounted
## Vereinheitlicht den visuellen Look ueber alle Asset-Quellen (Scitizia,
## Kenney Car/Weapon/Train, Quaternius Animals/Props, ambientCG PBR):
##   1) Material-Normalisierung: bremst zu grelle Primaerfarben, gleicht
##      Rauheit/Specular-Kurven auf das Berliner PBR-Niveau an.
##   2) Screen-Space-Color-Grading (`shaders/style_harmonizer.gdshader`):
##      ein einziger, renderer-sicherer (`mobile` + `gl_compatibility`)
##      CanvasLayer-Pass auf Layer 1 (unter dem HUD auf Layer 10).

const SHADER_PATH: String = "res://shaders/style_harmonizer.gdshader"
const META_APPLIED: StringName = &"style_harmonized"

const STYLE_PRESETS := {
	"berlin_film": {"id": 0.0, "label": "Berlin Film (Kalt/Warm)", "sat": 0.86, "contrast": 1.05, "grain": 0.016, "vig": 0.16},
	"brutalism": {"id": 1.0, "label": "Roh / Beton-Grau", "sat": 0.72, "contrast": 1.08, "grain": 0.022, "vig": 0.20},
	"night_neon": {"id": 2.0, "label": "Kiez Neon", "sat": 0.96, "contrast": 1.10, "grain": 0.012, "vig": 0.14},
	"original": {"id": 0.0, "label": "Original (Aus)", "sat": 1.00, "contrast": 1.00, "grain": 0.0, "vig": 0.0},
}

static var _seen_mats: Dictionary = {}


static func reset_cache() -> void:
	_seen_mats.clear()


## Normalisiert StandardMaterial3D-Instanzen eines 3D-Modells idempotent, damit
## flache Kenney-/Quaternius-Modelle und texturierte Figuren denselben Kontrast
## und Specular-Charakter teilen.
static func harmonize_tree(root: Node, strength: float = 0.75) -> int:
	if root == null or strength <= 0.01:
		return 0
	var count: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for c: Node in node.get_children():
			stack.append(c)
		if not (node is MeshInstance3D):
			continue
		var mi := node as MeshInstance3D
		if mi.material_override is StandardMaterial3D:
			if _normalize_material(mi.material_override as StandardMaterial3D, strength):
				count += 1
		if mi.mesh != null:
			for surf: int in mi.mesh.get_surface_count():
				var sm: Material = mi.mesh.surface_get_material(surf)
				if sm is StandardMaterial3D:
					if _normalize_material(sm as StandardMaterial3D, strength):
						count += 1
	return count


static func _normalize_material(mat: StandardMaterial3D, strength: float) -> bool:
	if mat == null:
		return false
	var key: int = mat.get_instance_id()
	if _seen_mats.has(key) or mat.has_meta(META_APPLIED):
		return false
	if mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return false
	_seen_mats[key] = true
	mat.set_meta(META_APPLIED, true)

	# 1) Uebermaessige Saettigung von Kunstharz-/Comicfarben leicht daempfen.
	var col: Color = mat.albedo_color
	var lum: float = col.r * 0.299 + col.g * 0.587 + col.b * 0.114
	var desat: float = clampf(0.24 * strength, 0.0, 0.45)
	var toned := Color(
		lerpf(col.r, lum * 0.96, desat),
		lerpf(col.g, lum * 0.97, desat),
		lerpf(col.b, lum * 1.00, desat),
		col.a)
	mat.albedo_color = toned

	# 2) Einheitliche Oberflaechen-Rauheit & Specular-Antwort: verhindert sowohl
	# kreidig-stumpfes 1.0 als auch plastik-glaenzendes 0.05.
	if mat.roughness < 0.22:
		mat.roughness = lerpf(mat.roughness, 0.34, strength * 0.8)
	elif mat.roughness > 0.96:
		mat.roughness = lerpf(mat.roughness, 0.88, strength * 0.7)
	mat.metallic_specular = lerpf(mat.metallic_specular, 0.44, strength * 0.65)
	return true


## Erstellt bzw. aktualisiert den Screen-Space-Grading-Layer unter dem HUD.
static func ensure_overlay(host: Node) -> CanvasLayer:
	if host == null:
		return null
	var existing: CanvasLayer = host.get_node_or_null(NodePath("StyleHarmonizerLayer")) as CanvasLayer
	if existing != null:
		return existing
	var layer := CanvasLayer.new()
	layer.name = "StyleHarmonizerLayer"
	layer.layer = 1
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var rect := ColorRect.new()
	rect.name = "StyleFilterRect"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(1.0, 1.0, 1.0, 0.0)
	var shader: Shader = load(SHADER_PATH) as Shader
	if shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		rect.material = mat
		layer.set_meta(&"shader_mat", mat)
	else:
		rect.visible = false
	layer.add_child(rect)
	host.add_child(layer)
	return layer


static func apply_overlay_settings(layer: CanvasLayer, style_key: String,
		strength: float, brightness: float, contrast: float) -> void:
	if layer == null:
		return
	var rect: ColorRect = layer.get_node_or_null(NodePath("StyleFilterRect")) as ColorRect
	if rect == null:
		return
	var mat: ShaderMaterial = layer.get_meta(&"shader_mat", null) as ShaderMaterial
	if style_key == "original" or strength <= 0.01 or mat == null:
		rect.visible = false
		return
	var spec: Dictionary = STYLE_PRESETS.get(style_key, STYLE_PRESETS["berlin_film"])
	rect.visible = true
	mat.set_shader_parameter(&"strength", clampf(strength, 0.0, 1.0))
	mat.set_shader_parameter(&"preset_id", float(spec.get("id", 0.0)))
	mat.set_shader_parameter(&"brightness", clampf(brightness, 0.6, 1.5))
	mat.set_shader_parameter(&"contrast", clampf(contrast * float(spec.get("contrast", 1.04)), 0.7, 1.5))
	mat.set_shader_parameter(&"saturation", float(spec.get("sat", 0.86)))
	mat.set_shader_parameter(&"grain_amount", float(spec.get("grain", 0.016)))
	mat.set_shader_parameter(&"vignette_amount", float(spec.get("vig", 0.16)))
