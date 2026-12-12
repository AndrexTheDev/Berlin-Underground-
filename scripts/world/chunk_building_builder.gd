class_name ChunkBuildingBuilder
extends RefCounted
## Baut Gebaeude-Visualisierung, Fassadendetails und Kollision fuer einen Chunk.
##
## `ChunkGenerator` bleibt die kompatible Fassade und liefert seine geteilten
## Ressourcen sowie die vorhandenen MultiMesh-/GLB-Fabriken als Callables.

const GEN_FACADE_GLB := "res://assets/models/generated/buildings/facade_block_unit.glb"
const GEN_WINDOW_QUAD_GLB := "res://assets/models/generated/buildings/window_quad_unit.glb"
const GEN_UNIT_BOX_GLB := "res://assets/models/generated/buildings/unit_box_beveled.glb"

const FENSTER_BREITE: float = 1.15
const FENSTER_HOEHE: float = 1.55
const FENSTER_ABSTAND_X: float = 2.9
const GESCHOSS_HOEHE: float = 3.2
const SOCKEL_HOEHE: float = 0.9
const ATTIKA_HOEHE: float = 0.45
const FENSTER_TIEFE: float = 0.06


## Baut Haus-MultiMeshes, Fassadendetails und die bestehenden Box-Kollisionen.
## Gibt die Zahl der im Club-Grundriss gekappten Haeuser fuer die Diagnose zurueck.
static func build(chunk_root: Node3D, coord: Vector2i, parcels: Array,
		shared_materials: Dictionary, shared_meshes: Dictionary,
		add_multimesh: Callable, build_model: Callable,
		vertex_material: Callable, lod_near: float, lod_far: float) -> int:
	# Gruppierung nach Stil -> je ein MultiMesh (1 Draw Call pro Stil).
	var by_style: Dictionary = {}
	for p: Dictionary in parcels:
		var style: StringName = p["style"]
		if not by_style.has(style):
			by_style[style] = []
		by_style[style].append(p)

	# Gebaeude, die in einem CLUB stehen, bekommen kein Dach: sie werden sonst
	# zu einer Bodenplatte ueber dem Innenraum und der Spieler steckt im Club
	# unter einem fremden Haus. Sie bleiben als Fassade stehen (Berliner
	# Hinterhof-Logik: der Club ist im Erdgeschoss eines Wohnhauses), aber nur
	# bis zur Clubhoehe — darueber ist offener Himmel.
	#
	# Gezaehlt wird das getrennt, damit die Bake-Referenz-Tests weiter die
	# Gesamtzahl aller Parzellen sehen.
	var capped: int = 0
	for p: Dictionary in parcels:
		var limit: float = WorldBuilder.club_height_limit(
			float(p["center"]["x"]), float(p["center"]["z"]),
			float(p["size"].x) * 0.5, float(p["size"].y) * 0.5)
		if limit > 0.0 and float(p["height"]) > limit:
			p["height"] = limit
			capped += 1

	for style: StringName in by_style.keys():
		var list: Array = by_style[style]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		# Fassaden-Mesh statt BoxMesh: das Mesh wird aus dem MITTLEREN Gebaeude
		# dieses Stils gebaut, damit die Fensterdichte stimmt. Es bleibt auf
		# 1x1x1 normiert — das Instanz-Transform skaliert es weiterhin auf
		# jede Parzelle, deshalb passt ein Mesh fuer alle Haeuser desselben
		# Stils.
		mm.mesh = facade_mesh_for(list, style, shared_meshes)
		mm.instance_count = list.size()
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector2i(coord.x * 31 + 7, coord.y * 17 + 3))
		for i in list.size():
			var p: Dictionary = list[i]
			var size: Vector2 = p["size"]
			var height: float = p["height"]
			var xf := Transform3D()
			xf.origin = Vector3(float(p["center"]["x"]), height * 0.5, float(p["center"]["z"]))
			xf = xf.rotated(Vector3.UP, float(p["yaw"]))
			xf = xf.scaled(Vector3(size.x, height, size.y))
			mm.set_instance_transform(i, xf)
			mm.set_instance_color(i, facade_color(style, rng))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Buildings_%s" % String(style)
		mmi.multimesh = mm
		mmi.material_override = facade_material(style, shared_materials)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		chunk_root.add_child(mmi)

	build_facade_details(coord, parcels, shared_materials, shared_meshes,
		add_multimesh, build_model, vertex_material, lod_near, lod_far)

	# Kollision: pro Gebaeude eine Box (bewusst StaticBody pro Gebaeude,
	# weil Jolt so die breite Phase ideal beschneidet).
	var bodies := Node3D.new()
	bodies.name = "BuildingCollision"
	chunk_root.add_child(bodies)
	for p: Dictionary in parcels:
		var size: Vector2 = p["size"]
		var height: float = p["height"]
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = Vector3(float(p["center"]["x"]), height * 0.5, float(p["center"]["z"]))
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(size.x, height, size.y)
		cs.shape = shape
		body.add_child(cs)
		bodies.add_child(body)
	return capped


## Fassaden-Mesh statt nackter Quader, mit metrisch gekachelten UVs.
static func build_facade_mesh(tiefe: float, breite: float, hoehe: float,
		style: StringName) -> ArrayMesh:
	var base: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		GEN_FACADE_GLB, "", Vector3.ONE, false, false, true)
	if base == null or base.get_surface_count() == 0:
		return ArrayMesh.new()
	var kachel: float = fassade_kachel(style)
	var kx: float = breite / kachel
	var kz: float = tiefe / kachel
	var ky: float = hoehe / kachel
	var arr: Array = base.surface_get_arrays(0)
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = (arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array).duplicate()
	for i in uvs.size():
		var n: Vector3 = norms[i]
		if absf(n.y) >= absf(n.x) and absf(n.y) >= absf(n.z):
			uvs[i] = Vector2(uvs[i].x * kx, uvs[i].y * kz)
		elif absf(n.x) >= absf(n.z):
			uvs[i] = Vector2(uvs[i].x * kz, uvs[i].y * ky)
		else:
			uvs[i] = Vector2(uvs[i].x * kx, uvs[i].y * ky)
	arr[Mesh.ARRAY_TEX_UV] = uvs
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


## Ein Mesh pro Stil reicht: die Fensterdichte haengt an der Zahl der Fenster,
## nicht an der exakten Gebaeudegroesse.
static func facade_mesh_for(list: Array, style: StringName,
		shared_meshes: Dictionary) -> Mesh:
	var cache_key: String = "facade_mesh_%s" % String(style)
	if shared_meshes.has(cache_key):
		return shared_meshes[cache_key] as Mesh
	var bs: float = 0.0
	var ts: float = 0.0
	var hs: float = 0.0
	for p: Dictionary in list:
		bs += float(p["size"].x)
		ts += float(p["size"].y)
		hs += float(p["height"])
	var n: float = maxf(1.0, float(list.size()))
	var mesh: ArrayMesh = build_facade_mesh(ts / n, bs / n, hs / n, style)
	shared_meshes[cache_key] = mesh
	return mesh


## Fenster, Sockel, Attika und Dachdetails als gebuendelte MultiMeshes.
static func build_facade_details(coord: Vector2i, parcels: Array,
		shared_materials: Dictionary, shared_meshes: Dictionary,
		add_multimesh: Callable, build_model: Callable,
		vertex_material: Callable, lod_near: float, lod_far: float) -> void:
	if parcels.is_empty():
		return
	var fenster: Array[Transform3D] = []
	var sockel: Array[Transform3D] = []
	var attika: Array[Transform3D] = []
	var roof_ac: Array[Transform3D] = []
	var roof_ant: Array[Transform3D] = []
	var roof_chim: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(coord.x * 43 + 11, coord.y * 29 + 5))
	for p: Dictionary in parcels:
		var c: Vector3 = p["center"]
		var size: Vector2 = p["size"]
		var h: float = float(p["height"])
		var yaw: float = float(p["yaw"])
		var basis := Basis.IDENTITY.rotated(Vector3.UP, yaw)
		# Sockel: umlaufendes Band im Erdgeschoss.
		# Das Mesh ist ein Einheitswuerfel (1 x 1 x 1) — die Skalierung IST die
		# Groesse in Metern. Vorher stand hier eine Division durch die
		# Hausmasse, was einen 1-m-Sockel auf 1/h geschrumpft haette.
		var sockel_h: float = minf(SOCKEL_HOEHE, h * 0.25)
		sockel.append(Transform3D(basis.scaled(Vector3(size.x + 0.12, sockel_h, size.y + 0.12)),
			Vector3(c.x, sockel_h * 0.5, c.z)))
		# Attika: umlaufende Kante oben.
		var att: float = minf(ATTIKA_HOEHE, h * 0.08)
		attika.append(Transform3D(basis.scaled(Vector3(size.x + 0.24, att, size.y + 0.24)),
			Vector3(c.x, h - att * 0.5, c.z)))
		# Dachdetails (Klima, Antennen, Schornsteine) auf Nicht-Club-Daechern
		if h >= 8.5 and WorldBuilder.club_height_limit(c.x, c.z, size.x * 0.5, size.y * 0.5) <= 0.0:
			var r_off_x: float = rng.randf_range(-size.x * 0.28, size.x * 0.28)
			var r_off_z: float = rng.randf_range(-size.y * 0.28, size.y * 0.28)
			var roof_pos: Vector3 = Vector3(c.x, h, c.z) + basis * Vector3(r_off_x, 0.0, r_off_z)
			if rng.randf() < 0.65:
				roof_ac.append(Transform3D(basis, roof_pos))
			if rng.randf() < 0.45:
				var ant_pos: Vector3 = Vector3(c.x, h, c.z) + basis * Vector3(-r_off_x * 0.8, 0.0, -r_off_z * 0.8)
				roof_ant.append(Transform3D(basis, ant_pos))
			if rng.randf() < 0.55:
				var ch_pos: Vector3 = Vector3(c.x, h, c.z) + basis * Vector3(size.x * 0.26, 0.0, -size.y * 0.24)
				roof_chim.append(Transform3D(basis, ch_pos))
		# Fenster: gleichmaessig ueber die vier Waende, je Geschoss eine Reihe.
		var geschosse: int = maxi(1, int(h / GESCHOSS_HOEHE) - 1)
		for g in geschosse:
			var y: float = SOCKEL_HOEHE + (float(g) + 0.6) * GESCHOSS_HOEHE
			if y + FENSTER_HOEHE * 0.5 > h - ATTIKA_HOEHE:
				continue
			# Zwei gegenueberliegende Laengsseiten (x-Richtung der Parzelle).
			var nx: int = maxi(1, int((size.x - FENSTER_BREITE) / FENSTER_ABSTAND_X))
			for i in nx:
				var fx: float = -size.x * 0.5 + (float(i) + 0.5) * (size.x / float(nx))
				for sz: float in [-1.0, 1.0]:
					# Das Quad zeigt nach +Z; fuer die -Z-Seite um 180 Grad drehen.
					var dreh := Basis.IDENTITY if sz > 0.0 else Basis(Vector3.UP, PI)
					var wand_basis: Basis = basis * dreh * Basis.IDENTITY.scaled(
						Vector3(FENSTER_BREITE, FENSTER_HOEHE, 1.0))
					fenster.append(Transform3D(wand_basis,
						Vector3(c.x, y, c.z) + basis * Vector3(fx, 0.0, sz * (size.y * 0.5 + 0.02))))
			# Zwei Querseiten (z-Richtung).
			var nz: int = maxi(1, int((size.y - FENSTER_BREITE) / FENSTER_ABSTAND_X))
			for i in nz:
				var fz: float = -size.y * 0.5 + (float(i) + 0.5) * (size.y / float(nz))
				for sx: float in [-1.0, 1.0]:
					# Querwand: Quad um 90 Grad um Y drehen, dann spiegeln.
					var quer: Basis = Basis(Vector3.UP, PI * 0.5 * sx)
					var wand_basis: Basis = basis * quer * Basis.IDENTITY.scaled(
						Vector3(FENSTER_BREITE, FENSTER_HOEHE, 1.0))
					fenster.append(Transform3D(wand_basis,
						Vector3(c.x, y, c.z) + basis * Vector3(sx * (size.x * 0.5 + 0.02), 0.0, fz)))
	add_multimesh.call("Fenster", fenster, unit_quad(shared_meshes),
		window_material(shared_materials), 0.0, lod_near)
	add_multimesh.call("Sockel", sockel, unit_box(shared_meshes),
		sockel_material(shared_materials), 0.0, lod_far)
	add_multimesh.call("Attika", attika, unit_box(shared_meshes),
		attika_material(shared_materials), 0.0, lod_far)
	var ac_m: Mesh = build_model.call(
		"res://assets/props/berlin_city/quaternius_detail/AC.glb", 0.95, "roof_ac_glb") as Mesh
	if ac_m != null:
		add_multimesh.call("RoofAC", roof_ac, ac_m,
			vertex_material.call(Color.WHITE, 0.65, 0.35) as Material, 0.0, lod_near)
	var ant_m: Mesh = build_model.call(
		"res://assets/props/berlin_city/quaternius_detail/Antenna_1.glb", 2.4, "roof_ant_glb") as Mesh
	if ant_m != null:
		add_multimesh.call("RoofAntennas", roof_ant, ant_m,
			vertex_material.call(Color.WHITE, 0.50, 0.65) as Material, 0.0, lod_far)
	var chim_m: Mesh = build_model.call(
		"res://assets/props/berlin_city/city_industrial/chimney-small.glb", 1.85, "roof_chim_glb") as Mesh
	if chim_m != null:
		add_multimesh.call("RoofChimneys", roof_chim, chim_m,
			vertex_material.call(Color.WHITE, 0.85, 0.08) as Material, 0.0, lod_far)


## Von aussen zu sehender Grundfarbton je Stil.
static func facade_base_color(style: StringName) -> Color:
	match style:
		&"altbau":
			return Color(0.82, 0.76, 0.66)
		&"klinker":
			return Color(0.42, 0.19, 0.14)
		&"plattenbau":
			return Color(0.66, 0.64, 0.60)
		_:
			return Color(0.62, 0.61, 0.59)


## Anteil des Umfangs, den eine Wand einnimmt — fuer gleichmaessige Fenster.
static func fenster_je_wand(breite: float) -> int:
	return maxi(1, int((breite - FENSTER_BREITE) / FENSTER_ABSTAND_X))


## Fensterfarbe/-shader, geteilt ueber alle Chunk-Instanzen.
static func window_material(shared_materials: Dictionary) -> Material:
	if shared_materials.has("window"):
		return shared_materials["window"] as Material
	var sh: Shader = load("res://shaders/hl2_window.gdshader") as Shader
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter(&"night_amount", 0.0)
		shared_materials["window"] = sm
		return sm
	var glas := StandardMaterial3D.new()
	glas.albedo_color = Color(0.10, 0.12, 0.15)
	glas.roughness = 0.18
	glas.metallic = 0.35
	shared_materials["window"] = glas
	return glas


static func sockel_material(shared_materials: Dictionary) -> StandardMaterial3D:
	if shared_materials.has("sockel"):
		return shared_materials["sockel"] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	if not PbrTextures.apply(mat, "concrete012"):
		mat.albedo_texture = ProceduralTextures.plaster(128)
		mat.normal_enabled = true
		mat.normal_texture = ProceduralTextures.plaster_normal(128)
		mat.normal_scale = 0.55
	mat.albedo_color = Color(0.32, 0.31, 0.29)
	mat.roughness = 0.90
	mat.uv1_scale = Vector3(3.0, 1.0, 3.0)
	shared_materials["sockel"] = mat
	return mat


static func attika_material(shared_materials: Dictionary) -> StandardMaterial3D:
	if shared_materials.has("attika"):
		return shared_materials["attika"] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	if not PbrTextures.apply(mat, "concrete012"):
		mat.albedo_texture = ProceduralTextures.plaster(128)
		mat.normal_enabled = true
		mat.normal_texture = ProceduralTextures.plaster_normal(128)
		mat.normal_scale = 0.50
	mat.albedo_color = Color(0.56, 0.54, 0.51)
	mat.roughness = 0.85
	mat.uv1_scale = Vector3(4.0, 1.0, 4.0)
	shared_materials["attika"] = mat
	return mat


## Flaches Quad fuer Fenster: 2 Dreiecke statt 12 einer Box.
static func unit_quad(shared_meshes: Dictionary) -> Mesh:
	if shared_meshes.has("unit_quad"):
		return shared_meshes["unit_quad"] as Mesh
	var mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		GEN_WINDOW_QUAD_GLB, "", Vector3.ONE, false, false, true)
	shared_meshes["unit_quad"] = mesh
	return mesh


## Einheitswuerfel (beveled Blender-GLB), geteilt von Sockel und Attika.
static func unit_box(shared_meshes: Dictionary) -> Mesh:
	if shared_meshes.has("unit_box"):
		return shared_meshes["unit_box"] as Mesh
	var box: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		GEN_UNIT_BOX_GLB, "", Vector3.ONE, false, false, true)
	shared_meshes["unit_box"] = box
	return box


## Deterministische Farbvariation pro Fassadenstil.
static func facade_color(style: StringName, rng: RandomNumberGenerator) -> Color:
	match style:
		&"altbau":
			# Altbau-Putz: warme Cremetoene mit Variation.
			return Color(0.82, 0.76, 0.66).lerp(Color(0.72, 0.64, 0.55), rng.randf()).darkened(rng.randf() * 0.08)
		&"klinker":
			# Klinker: tiefes Rotbraun.
			return Color(0.42, 0.19, 0.14).lerp(Color(0.33, 0.16, 0.12), rng.randf())
		&"plattenbau":
			# Plattenbau: grau-beige Waschbeton.
			return Color(0.66, 0.64, 0.60).lerp(Color(0.55, 0.54, 0.52), rng.randf())
		&"lod2":
			return Color(0.70, 0.68, 0.65)
		_:
			return Color(0.58, 0.57, 0.55).lerp(Color(0.48, 0.47, 0.46), rng.randf())


## Meter pro Texturdurchlauf fuer eine Fassadenstil-Richtung.
static func fassade_kachel(style: StringName) -> float:
	# Das Manifest ist nach Materialsatz benannt (klinker/beton/...), nicht
	# nach Dateiname; wir gehen deshalb ueber die Stilnamen.
	var stil_key: String = "beton"
	match style:
		&"klinker":
			stil_key = "klinker"
		&"altbau":
			stil_key = "altbau"
		&"plattenbau":
			stil_key = "plattenbau"
	var m: float = PbrTextures.tile_meters(stil_key)
	if m <= 0.0:
		return 3.0
	return m


static func facade_material(style: StringName,
		shared_materials: Dictionary) -> StandardMaterial3D:
	var cache_key: String = "facade_%s" % String(style)
	if shared_materials.has(cache_key):
		return shared_materials[cache_key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	# Putz-Textur als Albede-Multiplikator: die eigentliche Fassadenfarbe kommt
	# weiter aus der Vertex-Farbe (jede Parzelle ihre), die Textur liefert nur
	# Flecken und Schmutzfahnen. So bleibt die Farbvarianz erhalten, aber die
	# Wand ist keine flache Flaeche mehr.
	# Fassade: echte Putz-/Klinkerkarte mit Normal. Die Parzellenfarbe kommt
	# weiter aus der Vertex-Farbe (`vertex_color_use_as_albedo`), die Textur
	# liefert Korn, Fugen und Schmutz — vorher war die Wand nur ein Flecken-
	# muster ohne Relief.
	match style:
		&"klinker":
			if not PbrTextures.apply(mat, "bricks066"):
				mat.albedo_texture = ProceduralTextures.plaster(128)
				mat.normal_enabled = true
				mat.normal_texture = ProceduralTextures.plaster_normal(128)
		&"plattenbau":
			if not PbrTextures.apply(mat, "concrete012"):
				mat.albedo_texture = ProceduralTextures.plaster(128)
				mat.normal_enabled = true
				mat.normal_texture = ProceduralTextures.plaster_normal(128)
		_:
			if not PbrTextures.apply(mat, "concrete012"):
				mat.albedo_texture = ProceduralTextures.plaster(128)
				mat.normal_enabled = true
				mat.normal_texture = ProceduralTextures.plaster_normal(128)
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.82
	mat.metallic = 0.02
	# Die metrische Skalierung steckt bereits in den UVs des Meshes
	# (`_build_facade_mesh` liest `tile_meters` aus dem Manifest). Hier darf
	# deshalb NICHTS mehr multipliziert werden — die frueheren 0.5 waren eine
	# zweite, unabhaengige Skalierung, die die erste wieder zunichte machte.
	mat.uv1_scale = Vector3.ONE
	shared_materials[cache_key] = mat
	return mat
