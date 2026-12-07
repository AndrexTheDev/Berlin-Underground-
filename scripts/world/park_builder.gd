class_name ParkBuilder
extends Node3D
## Berlins echte Parks — Flaeche, Terrain, Vegetation, Wege und Kriminalitaet.
## Massstab 1:1, Daten aus `data/parks.json` (`tools/build_parks.py`).
##
## Warum das nicht `is_park()` aus `WorldBuilder` ist: das waren zwei 150-m-
## Chunks, also zwei leere Rechtecke. Hier stehen 12 echte Parks mit amtlicher
## Flaeche (Tiergarten 210 ha, Tempelhofer Feld 355 ha), Terrain (Kreuzberg
## 66 m, Bunkerberge 78/67 m), Vegetation und Ausstattung.
##
## Vier Schichten, jede abschaltbar: Terrain, Vegetation, Wege, Kriminalitaet.
##
## Aufwand pro Park bewusst klein: Terrain ein Mesh, Vegetation EIN MultiMesh,
## Wege EIN MultiMesh. 800 Baeume als Einzelknoten waeren 800 Draw Calls.

signal park_built(parks: int, hectare: float)
signal crime_zone_entered(park: Dictionary)

const DATA_PATH: String = "res://data/parks.json"
## Baumdichte je Hektar nach Parktyp. Ein Lenné-Park ist dichter als eine
## Freiflaeche; die Werte folgen der Vegetationsbeschreibung in den Daten.
const TREES_PER_HA: Dictionary = {
	"landschaftspark": 26,
	"volkspark": 20,
	"stadtpark": 15,
	"freiflaeche": 3,
	"stadtplatz": 9,
	"uferpark": 12,
}
## Sicherheitsbudget: mehr Baeume kosten Sekunden beim Start und bringen optisch
## nichts (unter 8 m Abstand verschmelzen sie zu einer Wand).
const MAX_TREES: int = 9000

@export var enabled: bool = true
@export var build_terrain: bool = true
@export var build_vegetation: bool = true
@export var build_paths: bool = true
@export var build_lighting: bool = true

var parks: Array[Dictionary] = []
var trees: int = 0
var hectare: float = 0.0
## Kriminalitaetszonen: {id, name, center, size, risk 0..1, drugs, violent}
var crime_zones: Array[Dictionary] = []
## Park, in dem der Spieler gerade steht ({} = keiner).
var current_park: Dictionary = {}

var _rng := RandomNumberGenerator.new()
var _player: Node3D = null
var _shared: Dictionary = {}


func _ready() -> void:
	if enabled and parks.is_empty():
		build()


func setup(player: Node3D) -> void:
	_player = player


func build() -> int:
	_reset()
	if not _load_data():
		return 0
	_rng.seed = 0xBE121
	for park: Dictionary in parks:
		_build_park(park)
		hectare += float(park.get("hectares", 0))
	_build_crime_zones()
	park_built.emit(parks.size(), hectare)
	return parks.size()


func _reset() -> void:
	for child in get_children():
		child.queue_free()
	parks.clear()
	crime_zones.clear()
	current_park = {}
	trees = 0
	hectare = 0.0
	_shared.clear()


func _load_data() -> bool:
	if not FileAccess.file_exists(DATA_PATH):
		return false
	var raw: String = FileAccess.get_file_as_string(DATA_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if not parsed is Dictionary:
		return false
	for p: Variant in (parsed as Dictionary).get("parks", []):
		if p is Dictionary:
			parks.append(p)
	return not parks.is_empty()


# ------------------------------------------------------------------ Aufbau
func _build_park(park: Dictionary) -> void:
	var outline: Array = park.get("outline", [])
	if outline.size() < 3:
		return
	var center := Vector3(float(park["center_x"]), 0.0, float(park["center_z"]))
	var kind: String = String(park.get("kind", "stadtpark"))
	var ha: float = float(park.get("hectares", 1))
	var root := Node3D.new()
	root.name = "Park_%s" % String(park.get("id", "?"))
	root.position = center
	add_child(root)

	if build_terrain:
		_build_terrain(root, park, outline, center)
	if build_paths:
		_build_paths(root, park, kind)
	if build_vegetation:
		_build_vegetation(root, park, outline, kind, ha)
	_build_water(root, park)
	if build_lighting:
		_build_lighting(root, park)
	_build_ground_collision(root, park)


## Terrain aus dem Parkumriss. Bewusst mit Hoehen: der Viktoriapark hat 66 m
## auf 300 m Kantenlaenge, eine ebene Platte wuerde den Berg verschlucken.
func _build_terrain(root: Node3D, park: Dictionary, outline: Array,
		center: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = _ground_mesh(outline, center)
	mi.material_override = _park_ground_material(String(park.get("kind", "")))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


func _ground_mesh(outline: Array, center: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var poly := PackedVector2Array()
	for pt: Variant in outline:
		poly.append(Vector2(float(pt[0]), float(pt[1])))
	var mid := Vector2.ZERO
	for p: Vector2 in poly:
		mid += p
	mid /= float(poly.size())
	# Fächer mit 24 Segmenten; jeder Punkt bekommt die Hoehe aus
	# `BerlinGeo.elevation()` — so liegt der Berg im Park, nicht nur daneben.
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


func _add_tri(st: SurfaceTool, a: Vector2, ya: float, b: Vector2, yb: float,
		c: Vector2, yc: float, center: Vector3) -> void:
	for p: Array in [[a, ya], [b, yb], [c, yc]]:
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(
			(p[0] as Vector2).x - center.x, float(p[1]),
			(p[0] as Vector2).y - center.z))


## Wegenetz je Parktyp — der Unterschied, den man von oben sieht:
##   * Landschaftspark (Lenné): geschwungen, kein Raster
##   * Freiflaeche (Tempelhof): die zwei Startbahnen, sonst offen
##   * Stadtplatz (Boxi, Monbijou): gerade Achsen, Kreuzungen
func _build_paths(root: Node3D, park: Dictionary, kind: String) -> void:
	var w: float = float(park.get("size_x", 100))
	var d: float = float(park.get("size_z", 100))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var quad := PlaneMesh.new()
	quad.size = Vector2(1, 1)
	quad.orientation = PlaneMesh.FACE_Y
	mm.mesh = quad
	var transforms: Array[Transform3D] = []
	match kind:
		"freiflaeche":
			# Zwei Startbahnen 09L/27R: 1900 m lang, 45 m breit, 8 Grad aus der
			# Achse — die echte Bahn liegt so, nicht gerade.
			for i in 2:
				var t := Transform3D()
				t = t.rotated(Vector3.UP, deg_to_rad(-8.0))
				t.origin = Vector3(0, 0.05, (float(i) - 0.5) * 640.0)
				transforms.append(t.scaled(Vector3(w * 0.95, 1.0, 45.0)))
			# Ringweg: die 6-km-Rundstrecke um das Feld.
			transforms.append(_plane_xform(Vector3(0, 0.05, -d * 0.42),
				Vector3(w * 0.86, 1.0, 8.0)))
			transforms.append(_plane_xform(Vector3(0, 0.05, d * 0.42),
				Vector3(w * 0.86, 1.0, 8.0)))
			transforms.append(_plane_xform(Vector3(-w * 0.42, 0.05, 0),
				Vector3(8.0, 1.0, d * 0.86)))
			transforms.append(_plane_xform(Vector3(w * 0.42, 0.05, 0),
				Vector3(8.0, 1.0, d * 0.86)))
		"landschaftspark", "volkspark", "uferpark":
			var lanes: int = 5 if kind == "landschaftspark" else 4
			for i in lanes:
				var phase: float = float(i) * 1.7
				var segmente: int = 26
				for k in segmente:
					var t: float = float(k) / float(segmente)
					var px: float = (t - 0.5) * w * 0.85
					var pz: float = sin(t * PI * 2.0 + phase) * d * 0.34
					transforms.append(_plane_xform(Vector3(px, 0.06, pz),
						Vector3(7.0, 1.0, 7.0)))
			transforms.append(_plane_xform(Vector3(0, 0.07, 0),
				Vector3(w * 0.92, 1.0, 11.0)))
		_:
			for i in 3:
				var off: float = (float(i) - 1.0) * 0.5
				transforms.append(_plane_xform(
					Vector3(off * w, 0.05, 0), Vector3(6.0, 1.0, d * 0.9)))
				transforms.append(_plane_xform(
					Vector3(0, 0.05, off * d), Vector3(w * 0.9, 1.0, 6.0)))
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Paths"
	mmi.multimesh = mm
	mmi.material_override = _path_material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)


## Baeume und Kronen als zwei MultiMesh-Instanzen pro Park. Der Tiergarten
## bekommt 5460 Baeume — mehr, als das Auge bei 1:1 unterscheiden kann.
func _build_vegetation(root: Node3D, park: Dictionary, outline: Array,
		kind: String, ha: float) -> void:
	var poly := PackedVector2Array()
	for pt: Variant in outline:
		poly.append(Vector2(float(pt[0]), float(pt[1])))
	var minp := Vector2(INF, INF)
	var maxp := Vector2(-INF, -INF)
	for p: Vector2 in poly:
		minp = Vector2(minf(minp.x, p.x), minf(minp.y, p.y))
		maxp = Vector2(maxf(maxp.x, p.x), maxf(maxp.y, p.y))
	var je_ha: int = int(TREES_PER_HA.get(kind, 12))
	var ziel: int = mini(int(float(je_ha) * ha), MAX_TREES - trees)
	if ziel <= 0:
		return
	var center := Vector3(float(park["center_x"]), 0.0, float(park["center_z"]))
	var trunks := MultiMesh.new()
	trunks.transform_format = MultiMesh.TRANSFORM_3D
	trunks.use_colors = true
	# Stamm: 10 statt 6 Segmente. Bei 0.42 m Radius ist ein Sechseck mit
	# 0.44-m-Kanten deutlich kantig, und Parkbaeume stehen oft in der
	# Nahsicht (die Krone schattet auf den Weg, an dem der Spieler laeuft).
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.28
	trunk.bottom_radius = 0.42
	trunk.height = 9.0
	trunk.radial_segments = 10
	trunk.rings = 2
	trunks.mesh = trunk
	var crowns := MultiMesh.new()
	crowns.transform_format = MultiMesh.TRANSFORM_3D
	crowns.use_colors = true
	# Krone: 12 x 6 statt 8 x 4. Eine 8.4-m-Kugel aus 8 Segmenten hat Facetten
	# von ueber einem Meter — aus der Naehe sieht das nach einem Ballon aus,
	# nicht nach einer Baumkrone. 12 x 6 kostet das 2,4-fache an Dreiecken
	# (144 statt 60 je Baum) und ist der Punkt, an dem Parkbaeume glaubwuerdig
	# werden.
	var crown := SphereMesh.new()
	crown.radius = 4.2
	crown.height = 7.5
	crown.radial_segments = 12
	crown.rings = 6
	crowns.mesh = crown
	var gesetzt: int = 0
	var versuche: int = 0
	while gesetzt < ziel and versuche < ziel * 6:
		versuche += 1
		var px: float = _rng.randf_range(minp.x, maxp.x)
		var pz: float = _rng.randf_range(minp.y, maxp.y)
		if not _point_in_poly(Vector2(px, pz), poly):
			continue
		if BerlinGeo.is_water(px, pz):
			continue
		var hoehe: float = BerlinGeo.elevation(px, pz)
		var sc: float = _rng.randf_range(0.75, 1.45)
		var t := Transform3D()
		t.origin = Vector3(px - center.x, hoehe + 4.5 * sc, pz - center.z)
		t = t.rotated(Vector3.UP, _rng.randf() * TAU)
		t = t.scaled(Vector3(sc, sc, sc))
		trunks.set_instance_count(gesetzt + 1)
		trunks.set_instance_transform(gesetzt, t)
		trunks.set_instance_color(gesetzt, _bark_color())
		var k := Transform3D()
		k.origin = Vector3(px - center.x, hoehe + 10.5 * sc, pz - center.z)
		k = k.scaled(Vector3(sc, sc, sc))
		crowns.set_instance_count(gesetzt + 1)
		crowns.set_instance_transform(gesetzt, k)
		crowns.set_instance_color(gesetzt, _leaf_color())
		gesetzt += 1
	trees += gesetzt
	var mi := MultiMeshInstance3D.new()
	mi.name = "Trees"
	mi.multimesh = trunks
	mi.material_override = _bark_material()
	root.add_child(mi)
	var ki := MultiMeshInstance3D.new()
	ki.name = "Crowns"
	ki.multimesh = crowns
	ki.material_override = _leaf_material()
	root.add_child(ki)


## Gewaesser im Park (Neuer See im Tiergarten, Karpfenteich in Treptow).
func _build_water(root: Node3D, park: Dictionary) -> void:
	var water: Variant = park.get("water", {})
	if not (water is Dictionary) or (water as Dictionary).is_empty():
		return
	var radius: float = float((water as Dictionary).get("radius_m", 40))
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius * 0.9
	cyl.height = 0.12
	cyl.radial_segments = 20
	mi.mesh = cyl
	mi.position = Vector3(0.0, 0.04, 0.0)
	mi.material_override = _water_material()
	root.add_child(mi)


## Parkbeleuchtung & Baenke: echte Laternen und Parkbaenke entlang der Wege.
## Bewusst wenige Lichter — ein Park ist nachts dunkel, und das ist Teil der
## Kriminalitaetsmechanik, kein Fehler.
func _build_lighting(root: Node3D, park: Dictionary) -> void:
	var w: float = float(park.get("size_x", 100))
	var d: float = float(park.get("size_z", 100))
	var anzahl: int = clampi(int(float(park.get("hectares", 1)) / 8.0), 2, 24)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var lamp_mesh: Mesh = StreetFurniture.bake_glb(
		"res://assets/props/street/Streetlight_Single.glb", 4.6, "park_lamp_glb")
	var hat_modell: bool = lamp_mesh != null
	if not hat_modell:
		var pole := CylinderMesh.new()
		pole.top_radius = 0.09
		pole.bottom_radius = 0.13
		pole.height = 4.6
		pole.radial_segments = 5
		lamp_mesh = pole
	mm.mesh = lamp_mesh
	mm.instance_count = anzahl
	for i in anzahl:
		var t: float = (float(i) + 0.5) / float(anzahl)
		var xf := Transform3D()
		xf.origin = Vector3((t - 0.5) * w * 0.86,
			0.0 if hat_modell else 2.3, sin(t * PI * 2.0) * d * 0.3)
		mm.set_instance_transform(i, xf)
	var mi := MultiMeshInstance3D.new()
	mi.name = "LampPoles"
	mi.multimesh = mm
	mi.material_override = _vertex_metal_material() if hat_modell else _metal_material()
	root.add_child(mi)
	var bank_mesh: Mesh = StreetFurniture.bake_glb(
		"res://assets/props/city/banco_praca.glb", 0.85, "park_bench_glb")
	if bank_mesh != null:
		var b_mm := MultiMesh.new()
		b_mm.transform_format = MultiMesh.TRANSFORM_3D
		b_mm.mesh = bank_mesh
		var baenke: int = mini(anzahl, 8)
		b_mm.instance_count = baenke
		for i in baenke:
			var t: float = (float(i) + 0.3) / float(baenke)
			var xf := Transform3D(Basis.IDENTITY.rotated(Vector3.UP, float(i % 2) * PI * 0.5),
				Vector3((t - 0.5) * w * 0.72, 0.0, sin(t * PI * 2.0) * d * 0.25 + 2.5))
			b_mm.set_instance_transform(i, xf)
		var bmi := MultiMeshInstance3D.new()
		bmi.name = "ParkBenches"
		bmi.multimesh = b_mm
		bmi.material_override = _vertex_wood_material()
		root.add_child(bmi)
	# EIN Licht statt 24: Godot rendert nur 8 gleichzeitig, 24 unsichtbare
	# waeren eine Luege im Code.
	var light := OmniLight3D.new()
	light.name = "ParkLight"
	light.light_energy = 1.4
	light.omni_range = maxf(w, d) * 0.55
	light.light_color = Color(1.0, 0.86, 0.62)
	light.position = Vector3(0, 6.0, 0)
	root.add_child(light)


## Kollision: flache Box ueber die Parkflaeche. Ohne sie faellt der Spieler im
## Park durch, weil das Strassenraster dort keine Bodenplatte baut (Parks sind
## von `WorldBuilder.can_build_at()` ausgenommen).
func _build_ground_collision(root: Node3D, park: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.name = "ParkGround"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(float(park.get("size_x", 10)), 0.4,
		float(park.get("size_z", 10)))
	shape.shape = box
	shape.position = Vector3(0.0, -0.2, 0.0)
	body.add_child(shape)
	root.add_child(body)


# -------------------------------------------------------------- Kriminalitaet
## Aus den PKS-Zahlen eine Zonenwahrscheinlichkeit. Die Rechnung ist offen:
## `risk` = Straftaten je Hektar und Jahr, normiert auf den hoechsten Wert.
## Goerlitzer Park (2097 auf 14 ha = 150/ha) wird 1,0; Tiergarten (1420 auf
## 210 ha = 6,8/ha) liegt bei 0,045.
##
## Warum nicht die absolute Zahl: der Tiergarten hat mehr Straftaten als der
## Goerli, ist aber 15x groesser. Fuer „wie gefaehrlich ist es HIER" zaehlt die
## Dichte — genau der Punkt der Senatsantwort vom 25.03.2026.
func _build_crime_zones() -> void:
	var hoechste: float = 0.01
	for park: Dictionary in parks:
		hoechste = maxf(hoechste, float(park.get("crimes_per_ha", 0.0)))
	for park: Dictionary in parks:
		crime_zones.append({
			"id": String(park.get("id", "")),
			"name": String(park.get("name", "")),
			"center": Vector3(float(park["center_x"]), 0.0, float(park["center_z"])),
			"size": Vector2(float(park.get("size_x", 10)), float(park.get("size_z", 10))),
			"risk": clampf(float(park.get("crimes_per_ha", 0.0)) / hoechste, 0.0, 1.0),
			"drugs": float(park.get("drug_share", 0.0)),
			"violent": int(park.get("violent", 0)),
			"crimes": int(park.get("crimes", 0)),
			"opening": String(park.get("opening", "")),
		})


## Risiko an einer Weltposition (0..1). Nachts hoeher — das ist keine
## Erfindung, sondern der Grund fuer die Schliessungen 2026.
func risk_at(pos: Vector3, night: float) -> float:
	var zone: Dictionary = park_at(pos)
	if zone.is_empty():
		return 0.0
	return clampf(float(zone["risk"]) * (0.55 + 0.45 * night) * 1.4, 0.0, 1.0)


## Park an einer Position ({} = keiner).
func park_at(pos: Vector3) -> Dictionary:
	for zone: Dictionary in crime_zones:
		var c: Vector3 = zone["center"]
		var s: Vector2 = zone["size"]
		if absf(pos.x - c.x) <= s.x * 0.5 and absf(pos.z - c.z) <= s.y * 0.5:
			return zone
	return {}


func tick(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var hier: Dictionary = park_at(_player.global_position)
	var war: bool = not current_park.is_empty()
	if not hier.is_empty() and not war:
		current_park = hier
		crime_zone_entered.emit(hier)
	elif hier.is_empty() and war:
		current_park = {}


# ------------------------------------------------------------------ Helfer
func _plane_xform(pos: Vector3, size: Vector3) -> Transform3D:
	var t := Transform3D()
	t.origin = pos
	return t.scaled(size)


func _point_in_poly(p: Vector2, poly: PackedVector2Array) -> bool:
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


func _bark_color() -> Color:
	return Color(0.30, 0.24, 0.19).lerp(Color(0.42, 0.34, 0.26), _rng.randf())


func _leaf_color() -> Color:
	# Linden hell, Eichen dunkel, im Herbst gelb.
	return Color(0.16, 0.30, 0.12).lerp(Color(0.34, 0.46, 0.18), _rng.randf())


func _mat(key: String, color: Color, rough: float) -> StandardMaterial3D:
	if _shared.has(key):
		return _shared[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	_shared[key] = m
	return m


func _park_ground_material(kind: String) -> StandardMaterial3D:
	if kind == "freiflaeche":
		return _mat("ground_asphalt", Color(0.28, 0.28, 0.27), 0.95)
	return _mat("ground_grass", Color(0.24, 0.34, 0.16), 0.98)


func _path_material() -> StandardMaterial3D:
	return _mat("path", Color(0.52, 0.49, 0.42), 0.9)


func _bark_material() -> StandardMaterial3D:
	var m := _mat("bark", Color.WHITE, 0.95)
	m.vertex_color_use_as_albedo = true
	return m


func _leaf_material() -> StandardMaterial3D:
	var m := _mat("leaf", Color.WHITE, 0.9)
	m.vertex_color_use_as_albedo = true
	return m


func _metal_material() -> StandardMaterial3D:
	return _mat("metal", Color(0.22, 0.23, 0.24), 0.5)


func _vertex_metal_material() -> StandardMaterial3D:
	var m := _mat("vertex_metal", Color.WHITE, 0.55)
	m.vertex_color_use_as_albedo = true
	m.metallic = 0.35
	return m


func _vertex_wood_material() -> StandardMaterial3D:
	var m := _mat("vertex_wood", Color.WHITE, 0.78)
	m.vertex_color_use_as_albedo = true
	return m


func _water_material() -> Material:
	if _shared.has("park_water"):
		return _shared["park_water"]
	var sh: Shader = load("res://shaders/hl2_water.gdshader") as Shader
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter(&"night_amount", 0.0)
		_shared["park_water"] = sm
		return sm
	var m := _mat("park_water", Color(0.10, 0.17, 0.20), 0.15)
	m.metallic = 0.4
	return m
