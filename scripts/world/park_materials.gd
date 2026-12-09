class_name ParkMaterials
extends RefCounted
## Geteilte Materialien und Farbfunktionen fuer `ParkBuilder`.


static func _mat(shared: Dictionary, key: String, color: Color, rough: float) -> StandardMaterial3D:
	if shared.has(key):
		return shared[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	shared[key] = m
	return m


static func park_ground_material(shared: Dictionary, kind: String) -> StandardMaterial3D:
	if kind == "freiflaeche":
		return _mat(shared, "ground_asphalt", Color(0.28, 0.28, 0.27), 0.95)
	return _mat(shared, "ground_grass", Color(0.24, 0.34, 0.16), 0.98)


static func path_material(shared: Dictionary) -> StandardMaterial3D:
	return _mat(shared, "path", Color(0.52, 0.49, 0.42), 0.9)


static func metal_material(shared: Dictionary) -> StandardMaterial3D:
	return _mat(shared, "metal", Color(0.22, 0.23, 0.24), 0.5)


static func vertex_metal_material(shared: Dictionary) -> StandardMaterial3D:
	var m := _mat(shared, "vertex_metal", Color.WHITE, 0.55)
	m.vertex_color_use_as_albedo = true
	m.metallic = 0.35
	return m


static func vertex_wood_material(shared: Dictionary) -> StandardMaterial3D:
	var m := _mat(shared, "vertex_wood", Color.WHITE, 0.78)
	m.vertex_color_use_as_albedo = true
	return m


static func water_material(shared: Dictionary) -> Material:
	if shared.has("park_water"):
		return shared["park_water"]
	var sh: Shader = load("res://shaders/hl2_water.gdshader") as Shader
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter(&"night_amount", 0.0)
		shared["park_water"] = sm
		return sm
	var m := _mat(shared, "park_water", Color(0.10, 0.17, 0.20), 0.15)
	m.metallic = 0.4
	return m


static func ground_mesh(outline: Array, center: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var poly := PackedVector2Array()
	for pt: Variant in outline:
		poly.append(Vector2(float(pt[0]), float(pt[1])))
	var mid := Vector2.ZERO
	for p: Vector2 in poly:
		mid += p
	mid /= float(poly.size())
	var seg: int = 24
	var n: int = poly.size()
	for i in seg:
		var a: Vector2 = poly[i * n / seg]
		var b: Vector2 = poly[(i + 1) * n / seg % n]
		var m: Vector2 = (a + b) * 0.5
		var ya: float = BerlinGeo.elevation(a.x, a.y)
		var yb: float = BerlinGeo.elevation(b.x, b.y)
		var ym: float = BerlinGeo.elevation(m.x, m.y)
		var yc: float = BerlinGeo.elevation(mid.x, mid.y)
		_add_tri(st, mid, yc, a, ya, m, ym, center)
		_add_tri(st, mid, yc, m, ym, b, yb, center)
	return st.commit()


static func _add_tri(st: SurfaceTool, a: Vector2, ya: float, b: Vector2, yb: float,
		c: Vector2, yc: float, center: Vector3) -> void:
	for p: Array in [[a, ya], [b, yb], [c, yc]]:
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(
			(p[0] as Vector2).x - center.x, float(p[1]),
			(p[0] as Vector2).y - center.z))


static func point_in_poly(p: Vector2, poly: PackedVector2Array) -> bool:
	var inside: bool = false
	var n: int = poly.size()
	var j: int = n - 1
	for i in n:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[j]
		if ((a.y > p.y) != (b.y > p.y)) \
				and (p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x):
			inside = not inside
		j = i
	return inside
