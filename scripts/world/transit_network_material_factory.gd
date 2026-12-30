class_name TransitNetworkMaterialFactory
extends RefCounted
## Kapselt Transitlinienfarben sowie gemeinsam genutzte Visual-Materialien.

static var _materials: Dictionary = {}


## Material fuer Rolltreppenstufen mit optionalem Scroll-Shader.
static func _escalator_mat() -> Material:
	if _materials.has("__escalator"):
		return _materials["__escalator"] as Material
	var mat: Material = _mat(Color(0.32, 0.34, 0.37))
	if ResourceLoader.exists("res://shaders/escalator_scroll.gdshader"):
		var sh: Shader = load("res://shaders/escalator_scroll.gdshader") as Shader
		if sh != null:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			mat = sm
	_materials["__escalator"] = mat
	return mat


## Halbtransparentes Leuchtmaterial fuer Aufzug-Beacons.
static func _lift_mat() -> Material:
	if _materials.has("__lift"):
		return _materials["__lift"] as Material
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.72, 0.92, 0.65)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.24, 0.78, 0.96)
	mat.emission_energy_multiplier = 1.4
	_materials["__lift"] = mat
	return mat


## Berliner Linienfarben mit neutralem Fallback fuer unbekannte Linien.
static func _line_color(line: String) -> Color:
	const LINE_COLORS: Dictionary = {
		"U1": Color(0.51, 0.72, 0.35),
		"U2": Color(0.85, 0.20, 0.20),
		"U5": Color(0.56, 0.36, 0.20),
		"U8": Color(0.15, 0.40, 0.75),
		"S5": Color(0.35, 0.45, 0.60),
	}
	return LINE_COLORS.get(line, Color(0.45, 0.45, 0.47)) as Color


## Erstellt pro Farbe ein raues Standardmaterial und verwendet es wieder.
static func _mat(color: Color) -> StandardMaterial3D:
	if _materials.has(color):
		return _materials[color] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	_materials[color] = mat
	return mat
