class_name ChunkGenerator
extends Node3D
## Prozeduraler Chunk-Generator: 150x150 m Berliner Stadtkachel.
##
## Erzeugt pro Chunk:
##   * Bodenplatte (Asphalt / Buergersteig / Platz / Wasser / Park)
##   * Gebaeudebloecke aus WorldBuilder-Parzellen, als EIN MultiMeshInstance3D
##     pro Stil (4 Draw Calls statt 30), damit selbst iGPUs 9 Chunks tragen
##   * Fassaden-DETAIL: Fenster, Sockelband, Attika als je ein MultiMesh
##     (3 Draw Calls fuer die ganze Kachel, nicht je Haus). Fenster nur bis
##     LOD_NEAR sichtbar, Sockel/Attika bis LOD_FAR
##   * Strassenmarkierungen als MultiMesh (gestrichelte Mittellinie)
##   * Strassenlaternen, Baeume, Poller als MultiMesh mit visibility_range
##   * optional OccluderInstance3D fuer geschlossene Bloecke (Mobile-Occlusion)
##
## Alles deterministisch aus (cx, cy) — kein Speichern noetig, kein Netz.
## Die gebackene GLB-Variante (tools/build_chunks.py) nutzt exakt dieselbe
## Parzellenlogik ueber einen Dump aus WorldBuilder, damit Asset und Runtime
## deckungsgleich bleiben.

const MAX_DECO_INSTANCES_PER_CHUNK: int = 96
const LOD_NEAR: float = 140.0
const LOD_FAR: float = 420.0

var coord: Vector2i = Vector2i.ZERO
var building_count: int = 0
## Wie viele Gebaeude in diesem Chunk auf Club-Hoehe gekappt wurden (Diagnose).
var club_capped_buildings: int = 0
var prop_count: int = 0
## Ampel-Linsenpositionen (Weltkoordinaten) mit Farbe — fuer das Ticken beim
## Umschalten. Der Generator kennt die Linsen, der AudioDirector spielt sie.
var ampel_lenses: Array[Vector3] = []
var ampel_lens_green: Array[bool] = []
## Anzahl der Pflasterstreifen (Nebenstrassen) in diesem Chunk.
var side_street_instances: int = 0
## Anzahl der Strassenmoebel je Art (aus `StreetFurniture.counts`).
var furniture_count: Dictionary = {}
## Absolute Laternenpositionen (Weltkoordinaten) dieses Chunks.
##
## Sie werden hier mitgeschrieben, statt sie spaeter aus dem
## `Lamps`-MultiMesh zu lesen: `MultiMesh.get_instance_transform()` liefert im
## Headless-/Dummy-Renderer nur Nullwerte (gemessen: 3 Instanzen, alle
## `(0,0,0)`), weil die Instanzpuffer im RenderingServer liegen. Die
## Lichtsteuerung (`LightZones`) braucht die Positionen aber genau dort.
var lamp_positions: Array[Vector3] = []
var chunk_root: Node3D = null


func generate(chunk_coord: Vector2i) -> void:
	coord = chunk_coord
	name = "Chunk_%d_%d" % [coord.x, coord.y]
	position = WorldBuilder.chunk_to_world(coord.x, coord.y)
	chunk_root = Node3D.new()
	chunk_root.name = "Geometry"
	add_child(chunk_root)
	if not WorldBuilder.is_valid_chunk(coord.x, coord.y):
		prop_count = BrandenburgBuilder.build_brandenburg_chunk(chunk_root, coord, position)
		return
	_build_ground()
	_build_side_streets()
	_build_buildings()
	_build_road_markings()
	_build_decor()
	_build_street_furniture()
	_build_occluders()


# ------------------------------------------------------------------ Boden
func _build_ground() -> void:
	var size: float = WorldBuilder.CHUNK_SIZE
	var origin := Vector2(position.x, position.z)
	var half: float = size * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var strip_w: float = ChunkCollision.GROUND_STRIP
	var strips: int = int(ceil(size / strip_w))
	var bands: int = 4
	var band_len: float = size / float(bands)
	var verts_added: int = 0
	for i in strips:
		var x0: float = -half + float(i) * strip_w
		var x1: float = minf(x0 + strip_w, half)
		for j in bands:
			var z0: float = -half + float(j) * band_len
			var z1: float = minf(z0 + band_len, half)
			var spans: Array = ChunkCollision._river_spans(
				origin.x + x0, origin.x + x1, origin.y, Vector2(z0, z1), origin)
			for span: Vector2 in spans:
				var blocks: Array = ChunkCollision._street_rects(
					origin.x + x0, origin.x + x1, span, origin)
				for block: Array in blocks:
					var lx: Vector2 = (block[0] as Vector2) - Vector2(origin.x, origin.x)
					var lz: Vector2 = block[1] as Vector2
					var a := Vector3(lx.x, 0.0, lz.x)
					var b := Vector3(lx.y, 0.0, lz.x)
					var c := Vector3(lx.y, 0.0, lz.y)
					var d := Vector3(lx.x, 0.0, lz.y)
					for pt: Vector3 in [a, b, c, a, c, d]:
						st.set_uv(Vector2((pt.x + half) / size, (pt.z + half) / size))
						st.add_vertex(pt)
						verts_added += 1
	if verts_added > 0:
		var mi := MeshInstance3D.new()
		mi.name = "Ground"
		mi.mesh = st.commit()
		mi.position = Vector3.ZERO
		mi.material_override = _ground_material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk_root.add_child(mi)

	_build_water(origin, size)
	_build_bridges(origin, size)
	ChunkCollision._add_ground(chunk_root, size, origin)
	ChunkCollision._add_water(chunk_root, origin, size)


func _build_bridges(origin: Vector2, size: float) -> void:
	var corner: Vector2 = origin - Vector2(size, size) * 0.5
	var decks: Array[Rect2] = WorldBuilder.bridge_decks(corner, size)
	if decks.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pillars: Array[Transform3D] = []
	for deck: Rect2 in decks:
		var lx: float = deck.position.x + deck.size.x * 0.5 - origin.x
		var lz: float = deck.position.y + deck.size.y * 0.5 - origin.y
		var w: float = deck.size.x
		var d: float = deck.size.y
		var h: float = 0.55
		var cy: float = WorldBuilder.BRIDGE_Y - h * 0.5
		_add_box_to_surface(st, Vector3(lx, cy, lz), Vector3(w, h, d))
		# Schutzgelaender links & rechts
		_add_box_to_surface(st, Vector3(lx - w * 0.5 + 0.18, WorldBuilder.BRIDGE_Y + 0.45, lz),
			Vector3(0.28, 0.90, d))
		_add_box_to_surface(st, Vector3(lx + w * 0.5 - 0.18, WorldBuilder.BRIDGE_Y + 0.45, lz),
			Vector3(0.28, 0.90, d))
		var py: float = WorldBuilder.BRIDGE_Y - h - 3.6
		for px_off: float in [-w * 0.34, w * 0.34]:
			for pz_off: float in [-d * 0.28, d * 0.28]:
				pillars.append(Transform3D(Basis.IDENTITY, Vector3(lx + px_off, py, lz + pz_off)))
	var mi := MeshInstance3D.new()
	mi.name = "Bridges"
	mi.mesh = st.commit()
	mi.material_override = _attika_material()
	chunk_root.add_child(mi)
	var pillar_mesh: Mesh = _backe_strassenmodell(
		"res://assets/props/berlin_city/city_roads/bridge-pillar.glb", 4.0, "bridge_pillar_glb")
	if pillar_mesh != null:
		_add_multimesh("BridgePillars", pillars, pillar_mesh,
			_vertex_mat(Color.WHITE, 0.80, 0.08), 0.0, LOD_FAR)


static func _add_box_to_surface(st: SurfaceTool, center: Vector3, sz: Vector3) -> void:
	var hx: float = sz.x * 0.5
	var hy: float = sz.y * 0.5
	var hz: float = sz.z * 0.5
	var p: Array[Vector3] = [
		center + Vector3(-hx, hy, -hz), center + Vector3(hx, hy, -hz),
		center + Vector3(hx, hy, hz), center + Vector3(-hx, hy, hz),
		center + Vector3(-hx, -hy, -hz), center + Vector3(hx, -hy, -hz),
		center + Vector3(hx, -hy, hz), center + Vector3(-hx, -hy, hz),
	]
	var faces: Array[Array] = [
		[p[0], p[1], p[2], p[3], Vector3.UP],
		[p[7], p[6], p[5], p[4], Vector3.DOWN],
		[p[3], p[2], p[6], p[7], Vector3.BACK],
		[p[1], p[0], p[4], p[5], Vector3.FORWARD],
		[p[0], p[3], p[7], p[4], Vector3.LEFT],
		[p[2], p[1], p[5], p[6], Vector3.RIGHT],
	]
	for f: Array in faces:
		st.set_normal(f[4] as Vector3)
		for idx: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(Vector2(float(idx == 1 or idx == 2), float(idx >= 2)))
			st.add_vertex(f[idx] as Vector3)


func _build_water(origin: Vector2, size: float) -> void:
	var half: float = size * 0.5
	var half_river: float = WorldBuilder.river_width() * 0.5 + 1.0
	var step_w: float = ChunkCollision.WATER_STRIP
	var strips: int = int(ceil(size / step_w))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var added: int = 0
	for i in strips:
		var lx0: float = -half + float(i) * step_w
		var lx1: float = minf(lx0 + step_w, half)
		var mid_x: float = origin.x + (lx0 + lx1) * 0.5
		var center: float = WorldBuilder.river_center_z(mid_x) - origin.y
		var lz0: float = maxf(center - half_river, -half)
		var lz1: float = minf(center + half_river, half)
		if lz1 <= lz0:
			continue
		var y: float = WorldBuilder.WATER_Y
		var a := Vector3(lx0, y, lz0)
		var b := Vector3(lx1, y, lz0)
		var c := Vector3(lx1, y, lz1)
		var d := Vector3(lx0, y, lz1)
		for pt: Vector3 in [a, b, c, a, c, d]:
			st.set_uv(Vector2((pt.x + half) / size, (pt.z + half) / size))
			st.add_vertex(pt)
			added += 1
	if added == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	mi.mesh = st.commit()
	mi.material_override = _water_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk_root.add_child(mi)


static func _water_material() -> Material:
	if _shared_materials.has("water"):
		return _shared_materials["water"]
	var sh: Shader = load("res://shaders/hl2_water.gdshader") as Shader
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter(&"night_amount", 0.0)
		_shared_materials["water"] = sm
		return sm
	var fallback := StandardMaterial3D.new()
	fallback.albedo_color = Color(0.06, 0.14, 0.18)
	fallback.roughness = 0.12
	fallback.metallic = 0.35
	_shared_materials["water"] = fallback
	return fallback


## Materialien werden ueber alle Chunks geteilt: 100 Chunks x eigenes Material
## = 100 Materialien und entsprechend viele Draw Calls, die Godot nicht batchen
## kann. Vorher legte JEDER Chunk sein eigenes Boden- und Fassadenmaterial an.
static var _shared_materials: Dictionary = {}
## Geteilte Meshes (Fassade je Stil, Einheitswuerfel). Statisch, weil sie
## ueber alle Kacheln hinweg identisch sind.
static var _shared_meshes: Dictionary = {}


## Nässe-Grad des geteilten Bodenmaterials setzen (`Atmosphere` ruft das aus
## `main.gd` zweimal pro Sekunde). Weil das Material **geteilt** ist, genügt ein
## einziger Aufruf für alle geladenen Chunks — es entstehen keine neuen
## Materialien und damit keine zusätzlichen Draw Calls.
##
## Aufruf ohne gebauten Chunk (Tests) ist ein No-op.
static func apply_wetness(night: float) -> void:
	var k: float = clampf(night, 0.0, 1.0)
	if _shared_materials.has("ground"):
		var mat: StandardMaterial3D = _shared_materials["ground"]
		Atmosphere.wet_asphalt_material(mat, k)
	if _shared_materials.has("side_street"):
		var s_mat: StandardMaterial3D = _shared_materials["side_street"]
		s_mat.roughness = lerpf(0.88, 0.48, k)
		s_mat.metallic_specular = lerpf(0.30, 0.62, k)
	if _shared_materials.has("road_markings"):
		var r_mat: StandardMaterial3D = _shared_materials["road_markings"]
		r_mat.roughness = lerpf(0.82, 0.45, k)
	if _shared_materials.has("window"):
		var w_mat: Material = _shared_materials["window"]
		if w_mat is ShaderMaterial:
			(w_mat as ShaderMaterial).set_shader_parameter(&"night_amount", k)
	if _shared_materials.has("water"):
		var wa_mat: Material = _shared_materials["water"]
		if wa_mat is ShaderMaterial:
			(wa_mat as ShaderMaterial).set_shader_parameter(&"night_amount", k)


## Nur für Tests/Diagnose: das geteilte Bodenmaterial, falls schon gebaut.
static func shared_ground_material() -> StandardMaterial3D:
	return _shared_materials.get("ground", null)


func _ground_material() -> StandardMaterial3D:
	if _shared_materials.has("ground"):
		return _shared_materials["ground"]
	var mat := StandardMaterial3D.new()
	# Prozedurierte Asphalt-Textur (256 px, ~0,3 ms): auf einer Onboard-GPU
	# billiger als eine geladene 2K-Karte (16 MB) und passt farblich zu nassem
	# Berliner Wetter statt zu hellem Wuestenasphalt.
	# ECHTE PBR-Karte statt prozeduralem Grau: `PbrTextures.apply` setzt Albedo,
	# Normal und Rauheit aus `assets/textures/asphalt021_*` (CC0, ambientCG).
	# Vorher hatte der Asphalt nur ein Albedo — ohne Normal bricht das Licht
	# nicht an Korn und Flicken, und die Fahrbahn sah aus wie graue Pappe.
	# Fehlt die Datei (Thin-Repo), bleibt es beim prozeduralen Muster.
	if not PbrTextures.apply(mat, "asphalt021"):
		mat.albedo_texture = ProceduralTextures.asphalt(256, false)
		mat.normal_enabled = true
		mat.normal_texture = ProceduralTextures.asphalt_normal(256, false)
		mat.normal_scale = 0.65
	mat.albedo_color = Color(0.62, 0.63, 0.66)
	mat.roughness = 0.94
	mat.metallic = 0.0
	mat.metallic_specular = 0.35
	mat.uv1_scale = Vector3(24, 24, 1)
	_shared_materials["ground"] = mat
	return mat


## Kopfsteinpflaster der Innenblock-Nebenstrassen als eigene, geteilte
## Materialinstanz. Sie liegt 2 cm ueber dem Asphalt: ohne diese Winzigkeit
## flackern die beiden deckungsgleichen Flaechen (Z-Fighting), weil der
## Chunkboden eine durchgehende Platte ist.
## Muss `WorldBuilder.SIDE_STREET_LIFT` entsprechen: der Boden und die
## Fussposition kommen aus derselben Hoehe, sonst schweben Fuesse 2 cm.
##
## Als `var`, nicht `const`: ein Zugriff auf ein Autoload-Feld ist in GDScript
## kein konstanter Ausdruck ("Assigned value for constant isn't a constant
## expression"). Ein Test haelt beide Werte zusammen.
var side_street_lift: float = WorldBuilder.SIDE_STREET_LIFT


func _side_street_material() -> StandardMaterial3D:
	if _shared_materials.has("side_street"):
		return _shared_materials["side_street"]
	var mat := StandardMaterial3D.new()
	# Kopfsteinpflaster: `bricks066` ist eine unregelmaessige Ziegel-/Pflaster-
	# karte und kommt dem Berliner Kleinpflaster naeher als das alte prozedurale
	# Rautenmuster — vor allem bringt sie ein Normal mit.
	if not PbrTextures.apply(mat, "bricks066"):
		mat.albedo_texture = ProceduralTextures.cobblestone(256)
		mat.normal_enabled = true
		mat.normal_texture = ProceduralTextures.cobblestone_normal(256)
		mat.normal_scale = 0.75
	# Berliner Pflaster ist grau-braun, nicht sandgelb; die Textur bringt nur
	# Korn und Fugen, die Farbe kommt hier.
	mat.albedo_color = Color(0.52, 0.50, 0.47)
	mat.roughness = 0.88
	mat.metallic = 0.0
	mat.metallic_specular = 0.30
	# UV: das PlaneMesh-Quad hat UV 0..1 und wird per Transform auf
	# Strassenbreite x CHUNK_SIZE gestreckt. `uv1_scale` muss also die
	# WIEDERHOLUNGEN PRO QUAD sein, getrennt fuer Quer- und Laengsrichtung.
	#
	# Vorher stand hier (6, 6). Auf einer 250 m langen Nebenstrasse waren das
	# 41.7 m je Pflasterkachel — beim gemessenen `tile_meters` von 2.4 m also
	# das 17-fache. Das Kleinpflaster war ein einziger verwaschener Fleck.
	# Jetzt: Querrichtung ueber die typische Strassenbreite, Laengsrichtung
	# ueber die ganze Kachel.
	var kachel: float = PbrTextures.tile_meters("klinker")
	if kachel <= 0.0:
		kachel = 2.4
	mat.uv1_scale = Vector3(
		maxf(1.0, WorldBuilder.SIDE_STREET_WIDTH / kachel),
		maxf(1.0, WorldBuilder.CHUNK_SIZE / kachel), 1.0)
	_shared_materials["side_street"] = mat
	return mat


## Die beiden Nebenstrassen eines Chunks: zwei gekreuzte Streifen, die genau
## auf den Achsen aus `WorldBuilder.is_inner_street()` liegen. EIN MultiMesh
## (2 Instanzen) statt zwei MeshInstance3D — und weil das Material geteilt ist,
## kostet der ganze Chunk einen zusaetzlichen Draw Call.
##
## Die Streifen laufen ueber die volle Chunkbreite: an der Chunkkante treffen
## sie auf die Hauptstrasse, und dort endet die Nebenstrasse im Asphalt. Optik
## wie in Berlin: die Pflastergasse muendet in die Hauptstrasse.
func _build_side_streets() -> void:
	var size: float = WorldBuilder.CHUNK_SIZE
	var half: float = size * 0.5
	var breite: float = WorldBuilder.SIDE_STREET_WIDTH
	var streifen: Array[Transform3D] = []
	# Quer (entlang X) und laengs (entlang Z) je ein Streifen durch die Mitte.
	streifen.append(Transform3D(Basis.IDENTITY.scaled(Vector3(size, 1.0, breite)),
		Vector3(0.0, side_street_lift, 0.0)))
	streifen.append(Transform3D(Basis.IDENTITY.scaled(Vector3(breite, 1.0, size)),
		Vector3(0.0, side_street_lift, 0.0)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	quad.orientation = PlaneMesh.FACE_Y
	mm.mesh = quad
	mm.instance_count = streifen.size()
	for i in streifen.size():
		mm.set_instance_transform(i, streifen[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SideStreets"
	mmi.multimesh = mm
	mmi.material_override = _side_street_material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk_root.add_child(mmi)
	# Die Flaeche ist nur Optik: die Kollision liefert die Bodenplatte aus
	# `_build_ground()`, die ohnehin den ganzen Chunk abdeckt. Zusaetzliche
	# Bodies waeren 100 Chunks x 2 StaticBody3D ohne Nutzen.
	side_street_instances = streifen.size()


## Hoehe, bis zu der ein prozedurales Haus im Club-Grundriss stehen darf. Muss
## unter `InteriorSpace.FLOOR_HEIGHT` + Clubwand bleiben, damit die Decke des
## Innenraums frei liegt. 8 m = zwei Etagen Fassade um den Club herum.
const CLUB_ROOF_CLEARANCE: float = 8.0


# --------------------------------------------------------------- Gebaeude
## Fassaden-Mesh statt nackter Quader.
##
## Fund (2026-12-02): jedes Gebaeude war ein `BoxMesh` mit 12 Dreiecken und
## einer Putztextur — keine Fenster, kein Sockel, kein Dachabschluss. Der
## Kommentar oben in dieser Datei versprach "Fassaden-Detail nur fuer Gebaeude
## nahe der Chunkmitte"; eine solche Funktion gab es nicht, nur Farbe und
## Material. Bei 17 m Hoehe und 40 m Breite heisst das: eine Flaeche von
## 680 qm Putz ohne ein einziges Fenster.
##
## Gebaut wird deshalb EIN Mesh je Stil (das verlangt ein MultiMesh) mit:
##   * Korpus (5 Seiten, Boden weggelassen — sieht niemand)
##   * Fenster als leicht EINGELASSENE dunkle Rechtecke auf allen vier Waenden
##     (0.06 m tief, also ein Schattenfuge statt aufgeklebter Flaeche)
##   * Sockelband im Erdgeschoss (0.9 m, dunkler — der Berliner Steinsockel)
##   * Dachabschluss: umlaufende Attika, 0.45 m hoch
##
## Rund 180 Dreiecke statt 12. Das ist der Preis dafuer, dass die Wand ein
## Gebaeude ist und keine Kiste; bei einem Draw Call je Stil bleibt es dabei.
const FENSTER_BREITE: float = 1.15
const FENSTER_HOEHE: float = 1.55
const FENSTER_ABSTAND_X: float = 2.9
const GESCHOSS_HOEHE: float = 3.2
const SOCKEL_HOEHE: float = 0.9
const ATTIKA_HOEHE: float = 0.45
const FENSTER_TIEFE: float = 0.06


## Von aussen zu sehender Farbton je Stil.
static func fassade_farben(style: StringName) -> Color:
	match style:
		&"altbau":
			return Color(0.82, 0.76, 0.66)
		&"klinker":
			return Color(0.42, 0.19, 0.14)
		&"plattenbau":
			return Color(0.66, 0.64, 0.60)
		_:
			return Color(0.62, 0.61, 0.59)


static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		uv_scale: Vector2) -> void:
	# Normalen aus der Wickelreihenfolge, damit sie zur Ausrichtung passen.
	var n: Vector3 = (b - a).cross(c - a).normalized()
	st.set_normal(n)
	for v: Array in [[a, Vector2(0, 0)], [b, Vector2(1, 0)],
			[c, Vector2(1, 1)], [a, Vector2(0, 0)], [c, Vector2(1, 1)], [d, Vector2(0, 1)]]:
		var p: Vector3 = v[0]
		var uv: Vector2 = v[1]
		st.set_uv(uv * uv_scale)
		st.add_vertex(p)


## Anteil des Umfangs, den eine Wand einnimmt — fuer gleichmaessige Fenster
## ueber alle vier Seiten bei rechteckigem Grundriss.
static func _fenster_je_wand(breite: float) -> int:
	return maxi(1, int((breite - FENSTER_BREITE) / FENSTER_ABSTAND_X))


## Baut das normierte Fassaden-Mesh (1 x 1 x 1, Ursprung im Zentrum).
##
## `tiefe`/`breite` sind die ECHTEN Masse in Metern — daraus wird die Zahl der
## Fenster berechnet. Das Mesh selbst bleibt normiert, damit ein
## Instanz-Transform es auf jede Gebaeudegroesse skalieren kann.
static func _build_facade_mesh(tiefe: float, breite: float, hoehe: float,
		style: StringName) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = 0.5
	# UV-Faktor: das Mesh ist 1 Einheit gross, die Wand aber `hoehe` Meter.
	# Damit die Textur metrisch bleibt, muss die UV-Aufloesung AN DER WAND
	# haengen, nicht am normierten Wuerfel. `kachel` = Meter pro
	# Texturdurchlauf, aus `manifest.json` (`tile_meters`) — vorher stand hier
	# eine feste 3.0, die zum Klinker (2.4 m) und zum Altbau-Putz (12.0 m)
	# gleichzeitig nicht passte.
	var kachel: float = _fassade_kachel(style)
	var kx: float = breite / kachel
	var kz: float = tiefe / kachel
	var ky: float = hoehe / kachel
	# Korpus: vier Waende + Decke. Boden weggelassen.
	_add_quad(st, Vector3(-hw,-hw,-hw), Vector3(hw,-hw,-hw), Vector3(hw,hw,-hw), Vector3(-hw,hw,-hw), Vector2(kx, ky))
	_add_quad(st, Vector3(hw,-hw,hw), Vector3(-hw,-hw,hw), Vector3(-hw,hw,hw), Vector3(hw,hw,hw), Vector2(kx, ky))
	_add_quad(st, Vector3(hw,-hw,-hw), Vector3(hw,-hw,hw), Vector3(hw,hw,hw), Vector3(hw,hw,-hw), Vector2(kz, ky))
	_add_quad(st, Vector3(-hw,-hw,hw), Vector3(-hw,-hw,-hw), Vector3(-hw,hw,-hw), Vector3(-hw,hw,hw), Vector2(kz, ky))
	_add_quad(st, Vector3(-hw,hw,-hw), Vector3(hw,hw,-hw), Vector3(hw,hw,hw), Vector3(-hw,hw,hw), Vector2(kx, kz))
	return st.commit()


func _build_buildings() -> void:
	var parcels: Array = WorldBuilder.get_parcels(coord.x, coord.y)
	building_count = parcels.size()
	if parcels.is_empty():
		return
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
	club_capped_buildings = capped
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
		mm.mesh = _facade_mesh_for(list, style)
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
			mm.set_instance_color(i, _facade_color(style, rng))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Buildings_%s" % String(style)
		mmi.multimesh = mm
		mmi.material_override = _facade_material(style)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		chunk_root.add_child(mmi)

	_build_facade_details(parcels)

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


## Das Fassaden-Mesh fuer einen Stil, gebaut aus den mittleren Massen seiner
## Parzellen. Ein Mesh je Stil reicht: die Fensterdichte haengt an der Zahl der
## Fenster, nicht an der exakten Gebaeudegroesse.
func _facade_mesh_for(list: Array, style: StringName) -> Mesh:
	var cache_key: String = "facade_mesh_%s" % String(style)
	if _shared_meshes.has(cache_key):
		return _shared_meshes[cache_key]
	var bs: float = 0.0
	var ts: float = 0.0
	var hs: float = 0.0
	for p: Dictionary in list:
		bs += float(p["size"].x)
		ts += float(p["size"].y)
		hs += float(p["height"])
	var n: float = maxf(1.0, float(list.size()))
	var mesh: ArrayMesh = _build_facade_mesh(ts / n, bs / n, hs / n, style)
	_shared_meshes[cache_key] = mesh
	return mesh


## Fenster, Sockel und Dachabschluss als je EIN MultiMesh pro Kachel.
##
## Bewusst getrennt vom Korpus: das Fenster ist dunkles Glas, der Sockel ein
## dunklerer Stein, die Attika ein hellerer Abschluss. Ein Material je Element
## heisst drei zusaetzliche Draw Calls fuer die GANZE Kachel — nicht je Haus.
##
## Die Fenster liegen 0.02 m VOR der Wand statt eingelassen: bei einem
## MultiMesh mit skalierenden Instanz-Transforms wandert eine Vertiefung sonst
## mit der Hausgroesse mit und wird bei kleinen Haeusern unsichtbar.
func _build_facade_details(parcels: Array) -> void:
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
	_add_multimesh("Fenster", fenster, _unit_quad(), _window_material(), 0.0, LOD_NEAR)
	_add_multimesh("Sockel", sockel, _unit_box(), _sockel_material(), 0.0, LOD_FAR)
	_add_multimesh("Attika", attika, _unit_box(), _attika_material(), 0.0, LOD_FAR)
	var ac_m: Mesh = _backe_strassenmodell("res://assets/props/berlin_city/quaternius_detail/AC.glb", 0.95, "roof_ac_glb")
	if ac_m != null:
		_add_multimesh("RoofAC", roof_ac, ac_m, _vertex_mat(Color.WHITE, 0.65, 0.35), 0.0, LOD_NEAR)
	var ant_m: Mesh = _backe_strassenmodell("res://assets/props/berlin_city/quaternius_detail/Antenna_1.glb", 2.4, "roof_ant_glb")
	if ant_m != null:
		_add_multimesh("RoofAntennas", roof_ant, ant_m, _vertex_mat(Color.WHITE, 0.50, 0.65), 0.0, LOD_FAR)
	var chim_m: Mesh = _backe_strassenmodell("res://assets/props/berlin_city/city_industrial/chimney-small.glb", 1.85, "roof_chim_glb")
	if chim_m != null:
		_add_multimesh("RoofChimneys", roof_chim, chim_m, _vertex_mat(Color.WHITE, 0.85, 0.08), 0.0, LOD_FAR)


static func _window_material() -> Material:
	if _shared_materials.has("window"):
		return _shared_materials["window"]
	var sh: Shader = load("res://shaders/hl2_window.gdshader") as Shader
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter(&"night_amount", 0.0)
		_shared_materials["window"] = sm
		return sm
	var glas := StandardMaterial3D.new()
	glas.albedo_color = Color(0.10, 0.12, 0.15)
	glas.roughness = 0.18
	glas.metallic = 0.35
	_shared_materials["window"] = glas
	return glas


static func _sockel_material() -> StandardMaterial3D:
	if _shared_materials.has("sockel"):
		return _shared_materials["sockel"]
	var mat := StandardMaterial3D.new()
	if not PbrTextures.apply(mat, "concrete012"):
		mat.albedo_texture = ProceduralTextures.plaster(128)
		mat.normal_enabled = true
		mat.normal_texture = ProceduralTextures.plaster_normal(128)
		mat.normal_scale = 0.55
	mat.albedo_color = Color(0.32, 0.31, 0.29)
	mat.roughness = 0.90
	mat.uv1_scale = Vector3(3.0, 1.0, 3.0)
	_shared_materials["sockel"] = mat
	return mat


static func _attika_material() -> StandardMaterial3D:
	if _shared_materials.has("attika"):
		return _shared_materials["attika"]
	var mat := StandardMaterial3D.new()
	if not PbrTextures.apply(mat, "concrete012"):
		mat.albedo_texture = ProceduralTextures.plaster(128)
		mat.normal_enabled = true
		mat.normal_texture = ProceduralTextures.plaster_normal(128)
		mat.normal_scale = 0.50
	mat.albedo_color = Color(0.56, 0.54, 0.51)
	mat.roughness = 0.85
	mat.uv1_scale = Vector3(4.0, 1.0, 4.0)
	_shared_materials["attika"] = mat
	return mat


## Flaches Quad fuer Fenster: 2 Dreiecke statt 12 einer Box.
##
## Gemessen: 472 Fenster je Kachel x 12 Dreiecke = 5.664 nur fuer Fenster, auf
## 64 Kacheln 362.000. Als Quad sind es 60.000 — und ein Fenster braucht keine
## Tiefe, weil es flach auf der Wand liegt.
##
## Das Quad ist in der XY-Ebene definiert und zeigt nach +Z; die
## Instanz-Transforms drehen es auf die jeweilige Wand.
static func _unit_quad() -> Mesh:
	if _shared_meshes.has("unit_quad"):
		return _shared_meshes["unit_quad"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = 0.5
	st.set_normal(Vector3.BACK)
	for v: Array in [[Vector3(-hw,-hw,0), Vector2(0,0)], [Vector3(hw,-hw,0), Vector2(1,0)],
			[Vector3(hw,hw,0), Vector2(1,1)], [Vector3(-hw,-hw,0), Vector2(0,0)],
			[Vector3(hw,hw,0), Vector2(1,1)], [Vector3(-hw,hw,0), Vector2(0,1)]]:
		st.set_uv(v[1])
		st.add_vertex(v[0])
	var mesh: ArrayMesh = st.commit()
	# Beidseitig sichtbar: je nach Wandseite zeigt die Wickelrichtung nach
	# innen. `cull_disabled` waere eine Material-Einstellung, aber zwei Flaechen
	# im Mesh sind billiger als ein eigenes Material.
	_shared_meshes["unit_quad"] = mesh
	return mesh


## Einheitswuerfel — geteilt von Sockel und Attika.
static func _unit_box() -> Mesh:
	if _shared_meshes.has("unit_box"):
		return _shared_meshes["unit_box"]
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_shared_meshes["unit_box"] = box
	return box


func _facade_color(style: StringName, rng: RandomNumberGenerator) -> Color:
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
##
## Die Zuordnung Stil -> Materialsatz steht in `_facade_material`; hier wird
## nur der passende Kachelmassstab aus dem Manifest geholt. Fehlt ein Wert,
## faellt die Funktion auf die alte feste 3.0 zurueck, damit ohne Manifest
## wenigstens nichts kaputtgeht.
static func _fassade_kachel(style: StringName) -> float:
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


func _facade_material(style: StringName) -> StandardMaterial3D:
	var cache_key: String = "facade_%s" % String(style)
	if _shared_materials.has(cache_key):
		return _shared_materials[cache_key]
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
	# zweite, unabhaengige Skalierung, die die erste wieder zunichtemachte.
	mat.uv1_scale = Vector3.ONE
	_shared_materials[cache_key] = mat
	return mat


## Berliner Strassenmoebel (Ampeln mit Ampelmännchen, BSR-Mülleimer, Poller,
## Fahrradbügel, Graffiti) als MultiMesh — 7 Draw Calls fuer den ganzen Chunk.
## Die Positionen kommen aus derselben `WorldBuilder`-Geometrie wie Boden und
## Gebaeude, deshalb steht keine Ampel im Fluss.
func _build_street_furniture() -> void:
	var furniture := StreetFurniture.new()
	chunk_root.add_child(furniture)
	furniture.build(coord, position, WorldBuilder)
	furniture_count = furniture.counts.duplicate()
	ampel_lenses.clear()
	ampel_lens_green.clear()
	for xf: Vector3 in furniture.ampel_lens_positions:
		ampel_lenses.append(position + xf)
	ampel_lens_green.assign(furniture.ampel_lens_green)


# ------------------------------------------------------ Strassenmarkierung
func _build_road_markings() -> void:
	var marks: Array[Transform3D] = []
	var step: float = 9.0
	var dash_len: float = 3.2
	var half: float = WorldBuilder.CHUNK_SIZE * 0.5
	var z: float = -half + step
	while z < half:
		marks.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.22, 0.02, dash_len)), Vector3(0, 0.021, z)))
		z += step
	var x: float = -half + step
	while x < half:
		marks.append(Transform3D(Basis.IDENTITY.scaled(Vector3(dash_len, 0.02, 0.22)), Vector3(x, 0.021, 0)))
		x += step
	if marks.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mm.mesh = box
	mm.instance_count = marks.size()
	for i in marks.size():
		mm.set_instance_transform(i, marks[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "RoadMarkings"
	mmi.multimesh = mm
	mmi.material_override = _road_marking_material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = LOD_FAR
	chunk_root.add_child(mmi)


static func _road_marking_material() -> StandardMaterial3D:
	if _shared_materials.has("road_markings"):
		return _shared_materials["road_markings"]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.82, 0.80, 0.72)
	mat.roughness = 0.82
	mat.metallic_specular = 0.45
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_shared_materials["road_markings"] = mat
	return mat


# ------------------------------------------------------------------ Deko
func _build_decor() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(coord.x + 101, coord.y + 211))
	var lamps_single: Array[Transform3D] = []
	var lamps_double: Array[Transform3D] = []
	var all_lamp_xfs: Array[Transform3D] = []
	var trees: Array[Transform3D] = []
	var bollards: Array[Transform3D] = []
	var signs_nopark: Array[Transform3D] = []
	var signs_triangle: Array[Transform3D] = []
	var signs_stop: Array[Transform3D] = []
	var half: float = WorldBuilder.CHUNK_SIZE * 0.5
	var attempts: int = 0
	while (all_lamp_xfs.size() + trees.size() + bollards.size()) < MAX_DECO_INSTANCES_PER_CHUNK and attempts < 400:
		attempts += 1
		var lx: float = rng.randf_range(-half, half)
		var lz: float = rng.randf_range(-half, half)
		var wx: float = position.x + lx
		var wz: float = position.z + lz
		if WorldBuilder.is_river(wx, wz):
			continue
		if WorldBuilder.is_sidewalk(wx, wz):
			var st_near: StreetGrid.Street = WorldBuilder._nearest_street(wx, wz)
			var near_pt: Vector2 = StreetGrid.nearest_street_point(wx, wz, WorldBuilder.streets())
			var to_street := Vector2(near_pt.x - wx, near_pt.y - wz)
			var face_angle: float = atan2(to_street.x, to_street.y) if to_street.length_squared() > 0.01 else 0.0
			if rng.randf() < 0.55:
				var lamp_xf := Transform3D(Basis.IDENTITY.rotated(Vector3.UP, face_angle),
					Vector3(lx, WorldBuilder.SIDEWALK_Y, lz))
				if st_near != null and st_near.width >= 16.0:
					lamps_double.append(lamp_xf)
				else:
					lamps_single.append(lamp_xf)
				all_lamp_xfs.append(lamp_xf)
			else:
				var sign_total: int = signs_nopark.size() + signs_triangle.size() + signs_stop.size()
				if sign_total < 4 and rng.randf() < 0.14 and not WorldBuilder.inside_building(wx, wz):
					var sxf := Transform3D(Basis.IDENTITY.rotated(Vector3.UP, face_angle),
						Vector3(lx, WorldBuilder.SIDEWALK_Y, lz))
					var sr: float = rng.randf()
					if sr < 0.42:
						signs_nopark.append(sxf)
					elif sr < 0.78:
						signs_triangle.append(sxf)
					else:
						signs_stop.append(sxf)
				else:
					var b_y: float = WorldBuilder.SIDEWALK_Y if _has_bollard_glb() else 0.5
					bollards.append(Transform3D(Basis.IDENTITY, Vector3(lx, b_y, lz)))
		elif WorldBuilder.can_build_at(wx, wz) and rng.randf() < 0.18:
			# y = 0, nicht 2.4: der Zylinder-Mittelpunkt lag bei 2.4, das
			# geladene Modell hat seine Basis bereits auf 0.
			trees.append(Transform3D(Basis.IDENTITY.rotated(Vector3.UP, rng.randf() * TAU), Vector3(lx, 0.0, lz)))
	prop_count = all_lamp_xfs.size() + trees.size() + bollards.size() \
		+ signs_nopark.size() + signs_triangle.size() + signs_stop.size()
	lamp_positions.clear()
	for xf: Transform3D in all_lamp_xfs:
		# Lichtquelle sitzt am Laternenkopf (~4.4 m ueber Fuss), nicht am Boden.
		lamp_positions.append(position + xf.origin + Vector3(0, 4.4, 0))
	_add_multimesh("Lamps", lamps_single, _lamp_mesh(),
		_vertex_mat(Color.WHITE, 0.6, 0.35), 0.0, LOD_NEAR)
	_add_multimesh("LampsDouble", lamps_double, _lamp_double_mesh(),
		_vertex_mat(Color.WHITE, 0.6, 0.35), 0.0, LOD_NEAR)
	_add_multimesh("LampsFar", all_lamp_xfs, _lamp_mesh_far(),
		_simple_mat(Color(0.12, 0.12, 0.13), 0.6, 0.35), LOD_NEAR, LOD_FAR)
	_add_multimesh("SignsNoParking", signs_nopark, _sign_mesh("res://assets/props/street/Sign_NoParking.glb", "sign_nopark"),
		_vertex_mat(Color.WHITE, 0.55, 0.35), 0.0, LOD_NEAR)
	_add_multimesh("SignsTriangle", signs_triangle, _sign_mesh("res://assets/props/street/Sign_Triangle.glb", "sign_triangle"),
		_vertex_mat(Color.WHITE, 0.55, 0.35), 0.0, LOD_NEAR)
	_add_multimesh("SignsStop", signs_stop, _sign_mesh("res://assets/props/street/Sign_Stop.glb", "sign_stop"),
		_vertex_mat(Color.WHITE, 0.55, 0.35), 0.0, LOD_NEAR)
	var cc0_tree: Mesh = BrandenburgBuilder.veg_mesh("street_tree", "CommonTree_1.glb", TREE_HEIGHT * 1.35)
	_add_multimesh("Trees", trees, cc0_tree if cc0_tree != null else _tree_mesh(),
		_vertex_mat(Color.WHITE, 0.88, 0.0) if cc0_tree != null else _simple_mat(Color(0.16, 0.28, 0.12), 0.9, 0.0), 0.0, LOD_NEAR)
	_add_multimesh("TreesFar", trees, _tree_mesh_far(), _simple_mat(Color(0.16, 0.28, 0.12), 0.9, 0.0), LOD_NEAR, LOD_FAR)
	var b_glb: Mesh = _bollard_glb_mesh()
	_add_multimesh("Bollards", bollards, b_glb if b_glb != null else _bollard_mesh(),
		_vertex_mat(Color.WHITE, 0.55, 0.45) if b_glb != null else _simple_mat(Color(0.20, 0.20, 0.22), 0.7, 0.5),
		0.0, LOD_NEAR)


func _add_multimesh(node_name: String, transforms: Array[Transform3D], mesh: Mesh, mat: Material, range_begin: float, range_end: float) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_begin = range_begin
	mmi.visibility_range_end = range_end
	chunk_root.add_child(mmi)


## Strassenlaterne: echtes Modell (Quaternius `Streetlight_Single`, CC0).
##
## Vorher ein blanker Zylinder mit 6 Segmenten — eine Stange, keine Laterne:
## kein Mastfuss, kein Arm, kein Leuchtkopf. Bei 658 Laternen auf 25 Kacheln
## ist das eines der haeufigsten Objekte der Stadt.
##
## Der Rueckfall bleibt der Zylinder (Thin-Repo).
func _lamp_mesh() -> Mesh:
	var modell: Mesh = _backe_strassenmodell(
		"res://assets/props/street/Streetlight_Single.glb", LAMP_HOEHE, "lamp_glb")
	if modell != null:
		return modell
	if _shared_meshes.has("lamp_fallback"):
		return _shared_meshes["lamp_fallback"]
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.08
	cyl.bottom_radius = 0.12
	cyl.height = LAMP_HOEHE
	cyl.radial_segments = 6
	cyl.rings = 1
	var arr: Array = cyl.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var c := PackedColorArray()
	c.resize(v.size())
	c.fill(Color(0.12, 0.12, 0.13))
	for i in v.size():
		v[i] = v[i] + Vector3(0, LAMP_HOEHE * 0.5, 0)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_shared_meshes["lamp_fallback"] = mesh
	return mesh


## Hoehe der Laterne in Metern (Modell ist 1.09 m).
const LAMP_HOEHE: float = 4.8


func _lamp_double_mesh() -> Mesh:
	var modell: Mesh = _backe_strassenmodell(
		"res://assets/props/street/Streetlight_Double.glb", LAMP_HOEHE * 1.08, "lamp_double_glb")
	if modell != null:
		return modell
	return _lamp_mesh()


func _sign_mesh(pfad: String, cache_key: String) -> Mesh:
	var modell: Mesh = _backe_strassenmodell(pfad, 2.35, cache_key)
	if modell != null:
		return modell
	return _bollard_mesh()


## Laterne fuer die Ferne: nur der Mast. Bei 140 m Entfernung ist eine 4.8-m-
## Laterne rund 40 Pixel hoch — der Arm mit Leuchtkopf verschwindet ohnehin in
## der Kantenglaettung.
func _lamp_mesh_far() -> Mesh:
	if _shared_meshes.has("lamp_far"):
		return _shared_meshes["lamp_far"]
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.06
	cyl.bottom_radius = 0.10
	cyl.height = LAMP_HOEHE * 0.92
	cyl.radial_segments = 6
	cyl.rings = 1
	# CylinderMesh steht zentriert; der Fuss muss auf y=0 liegen.
	var arr: Array = cyl.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in v.size():
		v[i] = v[i] + Vector3(0, LAMP_HOEHE * 0.46, 0)
	arr[Mesh.ARRAY_VERTEX] = v
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_shared_meshes["lamp_far"] = mesh
	return mesh


## Baum-Ersatz fuer die Ferne: zwei Kegel statt 380 Dreiecke.
##
## Bei LOD_NEAR (140 m) ist ein 4-m-Baum rund 40 Pixel hoch — die Silhouette
## zaehlt, nicht das Blattwerk. 16 Dreiecke statt 380.
func _tree_mesh_far() -> Mesh:
	if _shared_meshes.has("tree_far"):
		return _shared_meshes["tree_far"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h: float = TREE_HEIGHT
	var r: float = 2.2
	var seg: int = 6
	# Kronenkegel
	for i in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		var p0 := Vector3(cos(a0) * r, h * 0.35, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, h * 0.35, sin(a1) * r)
		_tri(st, p0, p1, Vector3(0, h, 0))
		_tri(st, Vector3(0, h * 0.35, 0), p1, p0)
	# Stamm
	for i in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		var b0 := Vector3(cos(a0) * 0.25, 0.0, sin(a0) * 0.25)
		var b1 := Vector3(cos(a1) * 0.25, 0.0, sin(a1) * 0.25)
		var t0 := Vector3(cos(a0) * 0.20, h * 0.40, sin(a0) * 0.20)
		var t1 := Vector3(cos(a1) * 0.20, h * 0.40, sin(a1) * 0.20)
		_tri(st, b0, b1, t1)
		_tri(st, b0, t1, t0)
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	_shared_meshes["tree_far"] = mesh
	return mesh


## Ein Dreieck ohne Normalen (werden am Ende erzeugt).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for v: Vector3 in [a, b, c]:
		st.add_vertex(v)


## Backt ein GLB zu einem MultiMesh-faehigen Mesh mit Vertex-Farben.
##
## Gleiche Technik wie in `street_furniture.gd`: ein MultiMesh braucht EIN
## Mesh mit EINEM Material, die Quaternius-Modelle bringen ihre Farbe aber als
## Materialfarbe je Flaeche mit. Beim Backen wandert sie in die Vertex-Farbe,
## das Material setzt `vertex_color_use_as_albedo`.
##
## `ziel_hoehe` skaliert in Metern und setzt den Fuss auf y=0.
func _backe_strassenmodell(pfad: String, ziel_hoehe: float, cache_key: String) -> Mesh:
	if _shared_meshes.has(cache_key):
		return _shared_meshes[cache_key]
	if not ResourceLoader.exists(pfad):
		return null
	var ps: PackedScene = load(pfad) as PackedScene
	if ps == null:
		return null
	var inst: Node = ps.instantiate()
	if inst == null:
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo_y: float = 1e9
	var hi_y: float = -1e9
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var xf: Transform3D = mi.transform
		var pnode: Node = mi.get_parent()
		while pnode != null and pnode != inst:
			if pnode is Node3D:
				xf = (pnode as Node3D).transform * xf
			pnode = pnode.get_parent()
		for surf in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(surf)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var mat: Material = mi.mesh.surface_get_material(surf)
			var c := Color(1, 1, 1)
			if mat is StandardMaterial3D:
				c = (mat as StandardMaterial3D).albedo_color
			var order: PackedInt32Array = idx if idx.size() > 0 \
				else PackedInt32Array(range(verts.size()))
			for k: int in order:
				var p: Vector3 = xf * verts[k]
				var n: Vector3 = (xf.basis * norms[k]).normalized() \
					if norms.size() > k else Vector3.UP
				st.set_color(c)
				st.set_normal(n)
				st.add_vertex(p)
				lo_y = minf(lo_y, p.y)
				hi_y = maxf(hi_y, p.y)
	inst.free()
	var mesh: ArrayMesh = st.commit()
	var h: float = hi_y - lo_y
	if h > 0.0001 and ziel_hoehe > 0.0:
		var f: float = ziel_hoehe / h
		var scaled: Array = mesh.surface_get_arrays(0)
		var v: PackedVector3Array = scaled[Mesh.ARRAY_VERTEX]
		for i in v.size():
			v[i] = Vector3(v[i].x * f, (v[i].y - lo_y) * f, v[i].z * f)
		scaled[Mesh.ARRAY_VERTEX] = v
		var m2 := ArrayMesh.new()
		m2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, scaled)
		mesh = m2
	_shared_meshes[cache_key] = mesh
	return mesh


## Baum: echtes Mesh aus `assets/props/` (Kenney, CC0) statt eines Zylinders.
##
## Das Kenney-Modell ist 1,00 x 0,64 x 1,00 m bei y = 0 — normiert, also mit
## einer Skalierung auf die gewuenschte Groesse zu bringen. Ein Baum bleibt in
## jedem Maßstab ein Baum, anders als ein Gebaeude: dessen Fassade ist bei
## 43 m Breite und 17 m Hoehe eine ganz andere Form.
##
## 380 Dreiecke statt 6 eines Zylinders. Das ist 63x mehr Geometrie, aber in
## einem MultiMesh mit 18 % Belegung je Kachel bleibt es bei einem Draw Call.
## Gemessen: 3 der 266 Kacheln tragen Baeume, also wenige hundert Instanzen
## weltweit — kein Grund zur Sorge.
##
## Fehlt die Datei (alter Checkout), faellt es auf den Zylinder zurueck.
## `grass-trees-tall` statt `grass-trees`: beide sind BAUMGRUPPEN, keine
## Einzelbaeume (Probe: 1,57 bzw. 1,41 Breite je Hoehe). Das hohe Modell hat
## die natuerlichere Silhouette fuer eine Allee.
const TREE_MODEL: String = "res://assets/props/grass-trees-tall.glb"
## 4,0 m: die Gruppe ist dabei ~6,6 m breit. Bei 6 m Hoehe waere sie 9,4 m
## breit und damit breiter als der Buergersteig, auf dem sie steht.
const TREE_HEIGHT: float = 4.0


func _tree_mesh() -> Mesh:
	var mesh: Mesh = _load_prop_mesh(TREE_MODEL, TREE_HEIGHT)
	if mesh != null:
		return mesh
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.55
	cyl.bottom_radius = 0.75
	cyl.height = 2.4
	cyl.radial_segments = 6
	cyl.rings = 1
	return cyl


## Laedt das erste Mesh eines GLB, auf `ziel_hoehe` skaliert und mit der Basis
## auf y = 0. Gibt null zurueck, wenn die Datei fehlt oder kein Mesh enthaelt.
##
## Die Skalierung sitzt IM Mesh (Bake ueber `SurfaceTool`), nicht im Transform:
## die Aufrufer setzen ihre Instanz-Transforms selbst (Position, Rotation) und
## wuerden eine Skalierung ueberschreiben.
static func _load_prop_mesh(pfad: String, ziel_hoehe: float) -> Mesh:
	if not ResourceLoader.exists(pfad):
		return null
	var ps: PackedScene = load(pfad) as PackedScene
	if ps == null:
		return null
	var inst: Node = ps.instantiate()
	if inst == null:
		return null
	var quelle: Mesh = null
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		quelle = mi.mesh
		break
	inst.free()
	if quelle == null:
		return null
	var aabb: AABB = quelle.get_aabb()
	if aabb.size.y <= 0.0001:
		return null
	var faktor: float = ziel_hoehe / aabb.size.y
	# Die Skalierung wird in die VERTEXDATEN geschrieben, nicht in ein
	# Transform: die Aufrufer setzen ihre Instanz-Transforms selbst (Position,
	# Rotation um die Hochachse) und wuerden eine Skalierung ueberschreiben.
	#
	# SurfaceTool hat in Godot 4 KEINE Transform-Methode (`transform` und
	# `set_transform` gibt es beide nicht — geprueft gegen get_method_list()).
	# Deshalb die Arrays direkt umrechnen.
	var arr: Array = quelle.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var shift := Vector3(-aabb.get_center().x, -aabb.position.y, -aabb.get_center().z)
	for i in verts.size():
		verts[i] = (verts[i] + shift) * faktor
	# Normalen skalieren NICHT mit (sie sind Richtungen); bei gleichmaessiger
	# Skalierung bleibt die Richtung erhalten.
	arr[Mesh.ARRAY_VERTEX] = verts
	if normals.size() == verts.size():
		arr[Mesh.ARRAY_NORMAL] = normals
	var st := SurfaceTool.new()
	st.create_from_arrays(arr, Mesh.PRIMITIVE_TRIANGLES)
	var mat: Material = quelle.surface_get_material(0)
	if mat != null:
		st.set_material(mat)
	return st.commit()


func _has_bollard_glb() -> bool:
	return _bollard_glb_mesh() != null


func _bollard_glb_mesh() -> Mesh:
	return _backe_strassenmodell(
		"res://assets/props/berlin_details/bollard_berlin.glb", 1.0, "bollard_glb")


func _bollard_mesh() -> Mesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.09
	cyl.bottom_radius = 0.09
	cyl.height = 1.0
	cyl.radial_segments = 5
	cyl.rings = 1
	return cyl


func _simple_mat(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


## Wie `_simple_mat`, aber die Vertex-Farbe des Meshes faerbt mit. Fuer
## gebackene GLB-Modelle, deren Flaechenfarben beim Backen in die Vertex-Farbe
## geschrieben wurden (Laterne, Ampel). `albedo_color` wirkt dabei als
## Multiplikator — ist das Mesh eingefaerbt, bleibt Weiss richtig.
func _vertex_mat(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = _simple_mat(color, roughness, metallic)
	mat.vertex_color_use_as_albedo = true
	return mat


# --------------------------------------------------------------- Occluder
func _build_occluders() -> void:
	# Occlusion wird fuer iGPUs sehr sparsam gebacken: wenige, grosse Boxen
	# (geschlossene Bloecke) statt jedes Gebaeude einzeln.
	var parcels: Array = WorldBuilder.get_parcels(coord.x, coord.y)
	if parcels.size() < 4:
		return
	var occ := OccluderInstance3D.new()
	occ.name = "ChunkOccluder"
	var shape := BoxOccluder3D.new()
	shape.size = Vector3(WorldBuilder.CHUNK_SIZE * 0.72, 16.0, WorldBuilder.CHUNK_SIZE * 0.72)
	occ.occluder = shape
	occ.position = Vector3(0, 8, 0)
	# Mobile-Renderer: keine Backface-Occluder, nur solide Bloecke -> billig.
	chunk_root.add_child(occ)
