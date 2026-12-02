class_name GeoLod2Import
extends RefCounted
## Import-Pipeline fuer Berlin Open Data LoD2 (CityGML) bzw. GeoJSON-Fallback.
##
## Reale Lage: Der Berliner ATOM-Download-Dienst liefert CityGML-ZIPs, die pro
## Kachel oft > 200 MB gross sind. Fuer ein 8-GB-Zielgeraet ist das unbrauchbar,
## wenn man die ganze Stadt laedt. Diese Klasse macht zwei Dinge:
##
##  1. parse_lod2_citygml(text) -> Array[Dictionary]
##     Minimaler, abhaengigkeitsfreier CityGML-Reader fuer die Berliner Struktur
##     (<bldg:Building> / <bldg:lod2Solid> / <gml:posList>), liefert
##     {footprint: PackedVector2Array, roof_z: float, ground_z: float}.
##     Bewusst kein vollstaendiger XML-Parser: Streaming per Regex auf den
##     relevanten Bloecken, weil CityGML-Dateien zu gross fuer DOM sind.
##
##  2. simplify_footprint(points, max_vertices) -> PackedVector2Array
##     Douglas-Peucker + Vertex-Limit. Ein Altbaublock hat oft 40+ Ecken;
##     fuer eine 150-m-Kachel reichen 8-16.
##
##  3. build_mesh_specs() -> Array[Dictionary]
##     Konvertiert Fussabdruck + Hoehen in Mesh-Spezifikationen, die der
##     Chunk-Generator als Extrusion rendert (kein Blender noetig, kein GLB).
##
## Fallback-Kette (dokumentiert in CHANGELOG_AUTONOMOUS.md):
##     CityGML LoD2  ->  OSM/Blosm GeoJSON  ->  prozedurale Parzellen
##                      (scripts/world/world_builder.gd)

static func parse_lod2_citygml(text: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var building_re := RegEx.new()
	building_re.compile("<bldg:Building[\\s\\S]*?</bldg:Building>")
	var poslist_re := RegEx.new()
	poslist_re.compile("<gml:posList[^>]*>([\\s\\S]*?)</gml:posList>")
	var lower_corner_re := RegEx.new()
	lower_corner_re.compile("<gml:lowerCorner>([\\s\\S]*?)</gml:lowerCorner>")
	var upper_corner_re := RegEx.new()
	upper_corner_re.compile("<gml:upperCorner>([\\s\\S]*?)</gml:upperCorner>")
	for bmatch in building_re.search_all(text):
		var block: String = bmatch.get_string()
		var ground_z: float = 0.0
		var roof_z: float = 0.0
		var lower := lower_corner_re.search(block)
		var upper := upper_corner_re.search(block)
		if lower != null and upper != null:
			var lc: PackedFloat64Array = _floats(lower.get_string(1))
			var uc: PackedFloat64Array = _floats(upper.get_string(1))
			if lc.size() >= 3 and uc.size() >= 3:
				ground_z = lc[2]
				roof_z = uc[2]
		for pmatch in poslist_re.search_all(block):
			var pts: PackedVector2Array = _footprint(_floats(pmatch.get_string(1)))
			if pts.size() < 3:
				continue
			result.append({
				"footprint": pts,
				"ground_z": ground_z,
				"roof_z": roof_z if roof_z > ground_z else ground_z + 12.0,
			})
	return result


static func _floats(raw: String) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for token in raw.strip_edges().split(" ", false):
		if token.is_valid_float():
			out.append(token.to_float())
	return out


static func _footprint(coords: PackedFloat64Array) -> PackedVector2Array:
	# posList: x y z x y z ... -> 2D-Fussabdruck (x, z)
	if coords.size() < 9:
		return PackedVector2Array()
	var pts := PackedVector2Array()
	var i: int = 0
	while i + 2 < coords.size():
		pts.append(Vector2(coords[i], coords[i + 2]))
		i += 3
	if pts.size() > 2 and pts[0].distance_to(pts[pts.size() - 1]) < 0.01:
		pts.remove_at(pts.size() - 1)
	return pts


## Douglas-Peucker mit hartem Vertex-Limit (Low-Poly-Ziel: <= 12 Ecken).
static func simplify_footprint(points: PackedVector2Array, max_vertices: int = 12) -> PackedVector2Array:
	var epsilon: float = 0.35
	var simplified: PackedVector2Array = _douglas_peucker(points, epsilon)
	var guard: int = 0
	while simplified.size() > max_vertices and guard < 8:
		epsilon *= 1.8
		simplified = _douglas_peucker(points, epsilon)
		guard += 1
	if simplified.size() > max_vertices:
		# Notfall-Dezimierung per Stride.
		var strided := PackedVector2Array()
		var step: float = float(simplified.size()) / float(max_vertices)
		var f: float = 0.0
		while int(f) < simplified.size():
			strided.append(simplified[int(f)])
			f += step
		return strided
	return simplified


static func _douglas_peucker(points: PackedVector2Array, epsilon: float) -> PackedVector2Array:
	if points.size() < 3:
		return points
	var dmax: float = 0.0
	var index: int = 0
	var first: Vector2 = points[0]
	var last: Vector2 = points[points.size() - 1]
	for i in range(1, points.size() - 1):
		var d: float = _perp_distance(points[i], first, last)
		if d > dmax:
			dmax = d
			index = i
	if dmax > epsilon:
		var rec_a: PackedVector2Array = _douglas_peucker(points.slice(0, index + 1), epsilon)
		var rec_b: PackedVector2Array = _douglas_peucker(points.slice(index), epsilon)
		var out := PackedVector2Array()
		out.append_array(rec_a.slice(0, rec_a.size() - 1))
		out.append_array(rec_b)
		return out
	return PackedVector2Array([first, last])


static func _perp_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq < 0.000001:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Erzeugt aus geparsten LoD2-Gebaeuden Mesh-Specs fuer den Chunk-Generator.
## `origin` verschiebt die grossen UTM-Koordinaten in den lokalen Weltraum.
static func build_mesh_specs(buildings: Array[Dictionary], origin: Vector2, height_scale: float = 1.0) -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	for b in buildings:
		var fp: PackedVector2Array = simplify_footprint(b["footprint"], 12)
		if fp.size() < 3:
			continue
		var local := PackedVector2Array()
		var centroid := Vector2.ZERO
		for p in fp:
			var shifted: Vector2 = p - origin
			local.append(shifted)
			centroid += shifted
		centroid /= float(local.size())
		specs.append({
			"footprint": local,
			"center": centroid,
			"height": maxf((float(b["roof_z"]) - float(b["ground_z"])) * height_scale, 4.0),
			"ground_z": float(b["ground_z"]),
			"style": &"lod2",
		})
	return specs
