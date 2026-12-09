class_name StreetFurniture
extends Node3D
## Berliner Strassenmöbel als MultiMesh-Satz: Ampeln mit Ampelmännchen,
## BSR-Mülleimer, Poller, Fahrradbügel, Graffiti an den Hauswänden.
##
## Alles, was hier entsteht, ist **ein** Knoten pro Chunk mit **je einer**
## MultiMesh-Instanz pro Art — 6 Draw Calls für hunderte Objekte. Ein
## `Node3D` pro Mülleimer wären bei 100 Chunks > 2 000 Nodes und Draw Calls.
##
## Positionen kommen deterministisch aus dem Chunk-Seed; die Verteilung folgt
## der echten Stadtgeometrie aus `WorldBuilder`:
##   * Ampelkreuzungen: alle 150 m, dort wo sich zwei Strassen schneiden
##   * Mülleimer an Laternen (Gehweg)
##   * Poller am Gehwegrand, Fahrradbügel an der Fahrbahnseite
##   * Graffiti nur an Fassaden, die an eine Nebenstrasse grenzen, und in den
##     unteren 2,5 m — so wie in Berlin gesprüht wird
##
## Keine Textur, kein Mesh-Asset: Ampelmännchen sind ein prozedural erzeugtes
## `Image` (siehe `procedural_textures.gd`), die Möbel sind Primitive.

const CATEGORY_NAMES := ["ampeln", "muell", "poller", "buegel", "graffiti"]

## Wie viele Objekte je Art und Chunk. Deckel gegen Ausreisser in der
## Zufallsverteilung — ein Chunk mit 400 Mülleimern waere ein Fehler, kein Zufall.
const MAX_PER_KIND := {
	"ampeln": 4,
	"muell": 14,
	"poller": 24,
	"buegel": 10,
	"graffiti": 18,
}

var seed_value: int = 0
var chunk_coord: Vector2i = Vector2i.ZERO
## Positionen der Ampel-Linsen im Chunk (lokal) und ihre Farbe. Der
## Chunk-Generator meldet sie an den AudioDirector weiter; ohne diese Liste
## wuesste niemand, wo die Ampeln stehen (MultiMesh-Instanzen sind headless
## nicht lesbar).
## Position jedes Graffiti-Strichs (lokal) — fuer Tests und Diagnose. Ohne
## diese Liste waere nicht messbar, ob die Tags wirklich an einer Wand sitzen.
## Positionen in WELTkoordinaten (der Graffiti-Anker wird aus Weltpunkten
## gerechnet, nicht aus Chunk-lokalen).
var graffiti_positions: Array[Vector3] = []
## Positionen der Gehweg-Moebel (Muell, Poller, Buegel) in Weltkoordinaten —
## fuer die Integritaetspruefung: ein Muell ein einer Wand waere ein Fehler.
var sidewalk_prop_positions: Array[Vector3] = []

var ampel_lens_positions: Array[Vector3] = []
var ampel_lens_green: Array[bool] = []
## Statistik nach dem Bau: {art: anzahl}
var counts: Dictionary = {}


## Baut alle Möbel eines Chunks. `origin` ist die Chunk-Mitte in Weltkoordinaten.
func build(coord: Vector2i, origin: Vector3, world: WorldBuilder) -> void:
	chunk_coord = coord
	name = "StreetFurniture_%d_%d" % [coord.x, coord.y]
	position = Vector3.ZERO
	seed_value = hash(Vector2i(coord.x + 733, coord.y + 977))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var ampeln: Array[Transform3D] = []
	var muell: Array[Transform3D] = []
	var poller: Array[Transform3D] = []
	var buegel: Array[Transform3D] = []
	_collect_ampeln(origin, world, rng, ampeln)
	_collect_sidewalk_props(origin, world, rng, muell, poller, buegel)
	sidewalk_prop_positions.clear()
	# Die Instanzen liegen LOKAL (der Node haengt am Chunk-Knoten), die Liste
	# fuehrt Weltkoordinaten — sonst prueft man gegen die falsche Stelle
	# (gemessen: 515 von 617 Moebeln "nirgends").
	for xf: Transform3D in muell + poller + buegel:
		sidewalk_prop_positions.append(xf.origin + origin)

	counts = {
		"ampeln": ampeln.size(),
		"muell": muell.size(),
		"poller": poller.size(),
		"buegel": buegel.size(),
	}
	_add_multi("Ampeln", _ampel_mesh(), ampeln, _ampel_material())
	_add_ampel_lenses(ampeln, rng)
	_add_multi("Muelleimer", _bsr_mesh(), muell, _bsr_material(), 140.0)
	_add_multi("Poller", _poller_mesh(), poller, _poller_material(), 140.0)
	_add_multi("Fahrradbuegel", _buegel_mesh(), buegel, _buegel_material(), 140.0)
	_build_graffiti(origin, world, rng)


# --- Ampeln ---------------------------------------------------------------
## Ampeln stehen an Kreuzungen: dort, wo eine X-Strasse und eine Z-Strasse
## zusammentreffen und beides keine Bruecke ist. `street_lines()` liefert die
## echten Rasterlinien, deshalb sitzt keine Ampel im Nichts.
##
## **Fallstrick, der alle Ampeln gekostet hat:** Das Strassenraster liegt auf
## Vielfachen von `CHUNK_SIZE`, die Chunkmitten aber genau dazwischen. Jede
## Kreuzung liegt damit exakt auf einer Chunkkante — und ein Filter, der die
## Kreuzung selbst auf „im Chunk" prueft, verwirft **jede** Ampel (gemessen:
## `ampeln: 0` in 25 Chunks). Geprueft wird deshalb die **Ecke** (der Standort
## der Ampel, ~6 m neben der Kreuzung), und die kann nur in genau einem Chunk
## liegen. Vier Ecken je Kreuzung, also bis zu vier Ampeln — der Deckel
## `MAX_PER_KIND["ampeln"]` greift.
func _collect_ampeln(origin: Vector3, world: WorldBuilder, rng: RandomNumberGenerator,
		out: Array[Transform3D]) -> void:
	var half: float = WorldBuilder.CHUNK_SIZE * 0.5
	var xs: Array[float] = world.street_lines(origin.x - half, origin.x + half)
	var zs: Array[float] = world.street_lines(origin.z - half, origin.z + half)
	for wx: float in xs:
		for wz: float in zs:
			if out.size() >= MAX_PER_KIND["ampeln"]:
				return
			if world.is_river(wx, wz) or world.is_on_bridge(wx, wz):
				continue
			# Nicht jede Kreuzung bekommt eine Ampel (in Berlin auch so: viele
			# Kreuzungen sind rechts-vor-links). ~70 % bekommen eine.
			if rng.randf() > 0.7:
				continue
			# Alle vier Ecken pruefen: die Ampel steht am Gehwegrand, etwa
			# 6 m vom Kreuzungspunkt, nicht mitten auf der Kreuzung.
			for ecke in 4:
				if out.size() >= MAX_PER_KIND["ampeln"]:
					return
				var sx: float = 6.2 if (ecke & 1) == 0 else -6.2
				var sz: float = 5.4 if (ecke & 2) == 0 else -5.4
				var lx: float = wx - origin.x + sx
				var lz: float = wz - origin.z + sz
				if absf(lx) > half - 1.0 or absf(lz) > half - 1.0:
					continue
				var basis := Basis.IDENTITY.rotated(Vector3.UP,
					atan2(-sz, -sx) + PI * 0.5)
				out.append(Transform3D(basis, Vector3(lx, 0.0, lz)))


func _collect_sidewalk_props(origin: Vector3, world: WorldBuilder,
		rng: RandomNumberGenerator, muell: Array[Transform3D],
		poller: Array[Transform3D], buegel: Array[Transform3D]) -> void:
	var half: float = WorldBuilder.CHUNK_SIZE * 0.5
	var versuche: int = 0
	while versuche < 260:
		versuche += 1
		if muell.size() >= MAX_PER_KIND["muell"] \
				and poller.size() >= MAX_PER_KIND["poller"] \
				and buegel.size() >= MAX_PER_KIND["buegel"]:
			break
		var wx: float = origin.x + rng.randf_range(-half, half)
		var wz: float = origin.z + rng.randf_range(-half, half)
		if not world.is_sidewalk(wx, wz):
			continue
		if world.inside_building(wx, wz):
			continue
		# Der Gehweg ist nur 4 m breit, das Gebaeude steht direkt dahinter.
		# Ein Muell auf der wandnahen Kante steckt in der Fassade (gemessen:
		# 1 von 180 Moebeln). Also in die fahrbahn-nahe Haelfte des Gehwegs
		# ruecken — dort stehen sie in Berlin auch.
		var naechste: Vector2 = StreetGrid.nearest_street_point(wx, wz,
			WorldBuilder.streets())
		var richtung := Vector2(wx - naechste.x, wz - naechste.y)
		var abstand: float = richtung.length()
		if abstand > 0.01:
			richtung = richtung.normalized()
			# 1 m nach innen, aber NIE auf die Fahrbahn: der Gehweg ist nur
			# 4 m breit, und ein Muell auf der Fahrbahn ist ein Hindernis
			# (gemessen: 4 von 22 Moebeln standen auf der Strasse, weil die
			# Verschiebung die Fahrbahnkante ueberschritt).
			var st2: StreetGrid.Street = world._nearest_street(wx, wz)
			var min_abstand: float = (st2.width * 0.5 if st2 != null else 7.0) + 0.8
			var ziel: float = maxf(min_abstand, abstand - 1.0)
			wx = naechste.x + richtung.x * ziel
			wz = naechste.y + richtung.y * ziel
		if world.inside_building(wx, wz):
			continue
		var lx: float = wx - origin.x
		var lz: float = wz - origin.z
		var roll: float = rng.randf()
		if roll < 0.30 and muell.size() < MAX_PER_KIND["muell"]:
			# BSR-Mülleimer: leicht ausserhalb der Gehwegmitte, an die
			# Fahrbahnseite gestellt (dort stehen sie wirklich).
			muell.append(Transform3D(
				Basis.IDENTITY.rotated(Vector3.UP, rng.randf() * TAU),
				Vector3(lx, WorldBuilder.SIDEWALK_Y, lz)))
		elif roll < 0.72 and poller.size() < MAX_PER_KIND["poller"]:
			poller.append(Transform3D(Basis.IDENTITY,
				Vector3(lx, WorldBuilder.SIDEWALK_Y, lz)))
		elif buegel.size() < MAX_PER_KIND["buegel"]:
			buegel.append(Transform3D(
				Basis.IDENTITY.rotated(Vector3.UP, rng.randf_range(-0.35, 0.35)
					+ (0.0 if rng.randf() < 0.5 else PI * 0.5)),
				Vector3(lx, WorldBuilder.SIDEWALK_Y, lz)))


## Linsen der Ampeln: ein flaches Quad je Ampel, leicht vor dem Gehaeuse, mit
## einem Material je Farbe. Zwei MultiMeshes (rot/gruen) statt einem mit
## Vertex-Farben — die Textur ist je Farbe eine andere, und zwei Draw Calls
## fuer einen ganzen Chunk sind zu verschmerzen.
func _add_ampel_lenses(ampeln: Array[Transform3D], rng: RandomNumberGenerator) -> void:
	if ampeln.is_empty():
		return
	# 70 % der Ampeln zeigen gruen (Fussgaenger duerfen), der Rest rot — auf
	# einer belebten Strasse sieht man beides gleichzeitig.
	var rot: Array[Transform3D] = []
	var gruen: Array[Transform3D] = []
	for xf: Transform3D in ampeln:
		# Linse sitzt auf 3,55 m Hoehe an der Fussgaengerseite (-Z), weil die
		# 3D-Linsen (rot/gelb/gruen) nach vorn (+Z) zur Kreuzung zeigen.
		var hinten: Vector3 = -xf.basis.z * 0.14
		var linse := Transform3D(xf.basis, xf.origin + hinten + Vector3(0, 3.55, 0))
		if rng.randf() < 0.7:
			gruen.append(linse)
			ampel_lens_green.append(true)
		else:
			rot.append(linse)
			ampel_lens_green.append(false)
		# `linse.origin` enthaelt die 3,62 m bereits (oben addiert).
		ampel_lens_positions.append(linse.origin)
	_add_lens_multi("AmpelLinsenGruen", gruen, ProceduralTextures.ampelmann(true),
		Color(0.10, 0.95, 0.30))
	_add_lens_multi("AmpelLinsenRot", rot, ProceduralTextures.ampelmann(false),
		Color(0.95, 0.16, 0.12))


func _add_lens_multi(node_name: String, transforms: Array[Transform3D],
		textur: Texture2D, farbe: Color) -> void:
	if transforms.is_empty():
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(0.34, 0.42)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = _lens_material(textur, farbe)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


static func _lens_material(textur: Texture2D, farbe: Color) -> StandardMaterial3D:
	var key: String = "linse_%s" % farbe.to_html()
	if _shared.has(key):
		return _shared[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = textur
	mat.albedo_color = farbe
	# Leuchtend: eine Ampel ist eine Lichtquelle, kein bedrucktes Blech. Ohne
	# Emission verschwindet sie im Berliner Dunst.
	mat.emission_enabled = true
	mat.emission_texture = textur
	mat.emission = farbe
	mat.emission_energy_multiplier = 2.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shared[key] = mat
	return mat


# --- Graffiti -------------------------------------------------------------
## Graffiti sitzen in den unteren 2,5 m einer Fassade. Statt eines
## Spline-Meshes (teuer, eigenes Material pro Tag) wird ein MultiMesh aus
## flachen Quadern an die Wand gelegt: 3-6 Striche je Tag, leicht gedreht, in
## 4 Farben. Das ist derselbe Look wie ein gemaltes Tag und kostet einen
## Draw Call fuer den ganzen Chunk.
##
## **Der Fehler dieser Funktion (gefunden per Messung):** sie suchte „einen
## Punkt auf dem Gehweg" und schob ihn 2,4-3,6 m in Richtung Strasse — das
## ist die FALSSCHE Richtung. Gemessen lagen **0 von 450** Strichen in einem
## Gebaeude, der weiteste 383 m von der naechsten Wand entfernt (die 2,4 m
## trafen einfach den Buergersteig, und an einer Chunkkante die Nachbarstrasse).
## Jetzt kommt die Wand aus dem Parzellendatensatz: `facade_point_near()`
## liefert Kantenpunkt und Aussennormale, der Strich liegt 3 cm davor.
func _build_graffiti(origin: Vector3, world: WorldBuilder,
		rng: RandomNumberGenerator) -> void:
	var half: float = WorldBuilder.CHUNK_SIZE * 0.5
	var tags: Array[Transform3D] = []
	var farben: PackedColorArray = PackedColorArray()
	var versuche: int = 0
	while tags.size() < MAX_PER_KIND["graffiti"] and versuche < 400:
		versuche += 1
		var wx: float = origin.x + rng.randf_range(-half, half)
		var wz: float = origin.z + rng.randf_range(-half, half)
		# Nur an Stellen, die man von der Strasse aus sieht: Gehweg, nicht
		# mitten im Block.
		if not world.is_sidewalk(wx, wz) or world.is_street(wx, wz):
			continue
		if world.inside_building(wx, wz):
			continue
		var wand: Dictionary = WorldBuilder.facade_point_near(wx, wz, 9.0)
		if not bool(wand.get("found", false)):
			continue
		# Die Wand liegt maximal 9 m weg; weiter draussen ist es kein Tag an
		# dieser Strasse mehr.
		var normale: Vector3 = wand["normal"]
		if normale.length_squared() < 0.5:
			continue
		# 3 cm vor der Wand, damit die Quader nicht in der Fassade stecken.
		var anker: Vector3 = (wand["point"] as Vector3) + normale * 0.03
		var rechts: Vector3 = normale.cross(Vector3.UP).normalized()
		var basis := Basis(rechts, Vector3.UP, normale)
		# Nie ueber den Deckel hinaus: ein Tag besteht aus 3-6 Strichen, und ohne
		# Begrenzung kam der Chunk gemessen auf 20 statt 18 Striche.
		var anzahl: int = mini(rng.randi_range(3, 6),
			int(MAX_PER_KIND["graffiti"]) - tags.size())
		for i in anzahl:
			# Quer nur ±0,45 m: bei ±0,8 m rutschte gemessen jeder 12. Strich
			# ueber das Fassadenende hinaus (0,53-0,75 m neben der Wand).
			var versatz: Vector3 = rechts * rng.randf_range(-0.45, 0.45) \
				+ Vector3.UP * rng.randf_range(0.55, 2.45)
			var skala := Basis.IDENTITY.scaled(Vector3(
				rng.randf_range(0.10, 0.30),
				rng.randf_range(0.05, 0.16),
				0.02))
			var dreh := Basis.IDENTITY.rotated(normale,
				rng.randf_range(-0.9, 0.9))
			var xf := Transform3D(basis * dreh * skala, anker + versatz)
			tags.append(xf)
			# `anker` rechnet bereits in Weltkoordinaten (wx/wz kommen aus
			# origin + Zufall); ein zweites +origin verschiebt die Liste um eine
			# Chunkbreite (gemessen: Tag bei z = 157 in Chunk 5,5 mit Mitte 75).
			graffiti_positions.append(xf.origin)
			farben.append(_graffiti_color(rng))
	if tags.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := BoxMesh.new()
	quad.size = Vector3.ONE
	mm.mesh = quad
	mm.instance_count = tags.size()
	for i in tags.size():
		mm.set_instance_transform(i, tags[i])
		mm.set_instance_color(i, farben[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Graffiti"
	mmi.multimesh = mm
	mmi.material_override = _graffiti_material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	counts["graffiti"] = tags.size()


## Spraydosen-Farben: kraeftig, aber nicht neon. Berliner Tags sind meist
## schwarz, silber, rot und tuerkis.
func _graffiti_color(rng: RandomNumberGenerator) -> Color:
	var palette: Array[Color] = [
		Color(0.06, 0.06, 0.07),   # schwarz
		Color(0.72, 0.73, 0.70),   # silber
		Color(0.68, 0.12, 0.14),   # rot
		Color(0.10, 0.55, 0.58),   # tuerkis
		Color(0.85, 0.62, 0.10),   # gelb
	]
	return palette[rng.randi_range(0, palette.size() - 1)]


# --- Meshes ---------------------------------------------------------------
## Ampel: Mast und Kopfgehaeuse in einem Mesh. Die **Linsen** sind ein
## zweiter MultiMesh darueber, weil sie die prozedural gezeichneten
## Ampelmännchen als Textur tragen: der rote Mann mit ausgestreckten Armen
## (Sperre) und der gruene im Schritt (frei). Beide sind ein 18x15-Pixelraster
## in `procedural_textures.gd`, keine Bilddatei.
## Ampel: echtes Quaternius-Modell (CC0, `assets/props/street/TrafficLight.glb`,
## 352 Dreiecke mit gruener/gelber/roter Linse als Vertex-Farbe).
##
## Vorher eine prozedurale Stange mit Kopfgehaeuse (132 Dreiecke) — der
## Unterschied ist nicht die Zahl, sondern dass die Linse jetzt ein eigenes
## Bauteil mit eigener Farbe ist statt einer flachen Scheibe.
##
## `_ampel_mesh_prozedural()` bleibt als Rueckfall fuer das Thin-Repo.
func _ampel_mesh() -> Mesh:
	# Das Quaternius-Modell schaut ab Werk entlang +X; -90 Grad um Y dreht
	# die Front auf +Z, sodass die Linsen exakt in Blickrichtung der Kreuzung
	# zeigen (`_collect_ampeln` dreht `basis.z` zur Kreuzungsmitte).
	var modell: Mesh = _bake_glb("res://assets/props/street/TrafficLight.glb",
		AMPEL_HOEHE, "ampel_glb", -PI * 0.5)
	if modell != null:
		return modell
	return _ampel_mesh_prozedural()


## Hoehe der Modellampel in Metern. Die Berliner Ampel steht mit Kopf auf
## ~3.6 m; das Modell ist 0.87 m hoch und wird darauf skaliert.
const AMPEL_HOEHE: float = 3.95


func _ampel_mesh_prozedural() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Vertex-Farbe setzen, damit `_ampel_material()` (mit `albedo_color = WHITE`
	# fuer die bunten Modelllinsen) auch den prozeduralen Rueckfall dunkel
	# einfaerbt.
	_set_st_color(st, Color(0.13, 0.14, 0.15))
	# Mast: 12 statt 8 Segmente. Bei 0.07 m Radius ist das der Unterschied
	# zwischen einem sichtbaren Achteck und einem runden Rohr.
	_append_cylinder(st, 0.07, 3.5, Vector3(0, 1.75, 0), 12)
	# Sockel am Fuss: der Berliner Ampelmast steht auf einem Gussfuss.
	_append_cylinder(st, 0.13, 0.12, Vector3(0, 0.06, 0), 12)
	# Kopfgehaeuse: leicht nach vorn versetzt, wie im Original.
	_append_box(st, Vector3(0.30, 0.78, 0.22), Vector3(0, 3.55, 0))
	# Schutzdach ueber dem Kopf — ohne das wirkt jede Ampel wie ein Kasten
	# auf einer Stange. Berliner Ampeln haben das Blechdach.
	_append_box(st, Vector3(0.34, 0.04, 0.28), Vector3(0, 3.95, 0))
	# Rueckwand-Verstaerkung: gibt dem Kopf Tiefe statt einer flachen Platte.
	_append_box(st, Vector3(0.08, 0.70, 0.06), Vector3(0, 3.55, 0.15))
	st.generate_normals()
	_st_use_active_color = false
	return st.commit()


## BSR-Mülleimer: echtes Modell (Low Poly City Kit `lixeira`, CC0, 284 Dreiecke
## in BSR-Orange mit Sockel und Deckel) mit Fallback auf Quaternius `Trashcan`
## bzw. den prozeduralen Zylinder.
func _bsr_mesh() -> Mesh:
	var modell: Mesh = _bake_glb("res://assets/props/city/lixeira.glb",
		MUENZEIMER_HOEHE, "bsr_glb")
	if modell != null:
		return modell
	modell = _bake_glb("res://assets/props/survival/Trashcan.glb",
		MUENZEIMER_HOEHE, "bsr_glb_alt")
	if modell != null:
		return modell
	return _bsr_mesh_prozedural()


## Höhe des Mülleimers in Metern (Berliner Modell: 1.05 m mit Sockel).
const MUENZEIMER_HOEHE: float = 1.05


func _bsr_mesh_prozedural() -> Mesh:
	# Orange Zylinder mit Deckel — der Berliner BSR-Mülleimer an der Laterne.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_set_st_color(st, Color(0.86, 0.36, 0.06))
	_append_cylinder(st, 0.26, 0.78, Vector3(0, 0.39, 0), 10)
	_append_cylinder(st, 0.28, 0.05, Vector3(0, 0.80, 0), 10)
	_append_cylinder(st, 0.045, 0.55, Vector3(0, 0.27, 0.30), 6)
	st.generate_normals()
	_st_use_active_color = false
	return st.commit()


func _poller_mesh() -> Mesh:
	var modell: Mesh = _bake_glb("res://assets/props/berlin_details/bollard_berlin.glb",
		0.98, "sf_poller_glb")
	if modell != null:
		return modell
	return _poller_mesh_prozedural()


func _poller_mesh_prozedural() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_set_st_color(st, Color(0.20, 0.21, 0.23))
	_append_cylinder(st, 0.075, 0.92, Vector3(0, 0.46, 0), 7)
	_append_cylinder(st, 0.085, 0.06, Vector3(0, 0.93, 0), 7)
	st.generate_normals()
	_st_use_active_color = false
	return st.commit()


## Fahrradbuegel: echtes Modell (`bicicletario.glb`, CC0, 476 Dreiecke mit
## Betonsockel und Buegerln) mit prozeduralem Rueckfall.
func _buegel_mesh() -> Mesh:
	var modell: Mesh = _bake_glb("res://assets/props/city/bicicletario.glb",
		0.95, "buegel_glb")
	if modell != null:
		return modell
	return _buegel_mesh_prozedural()


func _buegel_mesh_prozedural() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_set_st_color(st, Color(0.20, 0.21, 0.23))
	# Zwei Standrohre mit 8 statt 6 Segmenten (runder) und ein Bogen oben
	# statt eines geraden Stegs: der Berliner Fahrradbuegel ist ein U.
	_append_cylinder(st, 0.035, 0.78, Vector3(-0.28, 0.39, 0), 8)
	_append_cylinder(st, 0.035, 0.78, Vector3(0.28, 0.39, 0), 8)
	# Bogen: sieben Segmente eines Halbkreises zwischen den Rohren.
	var seg: int = 7
	for i in seg:
		var a0: float = PI * float(i) / float(seg)
		var a1: float = PI * float(i + 1) / float(seg)
		var r: float = 0.28
		var p0 := Vector3(-cos(a0) * r, 0.78 + sin(a0) * 0.18, 0)
		var p1 := Vector3(-cos(a1) * r, 0.78 + sin(a1) * 0.18, 0)
		# Querschnitt als kleines Quad in Z-Richtung.
		for dz: float in [-0.035, 0.035]:
			_tri(st, p0 + Vector3(0, 0, dz), p1 + Vector3(0, 0, dz), p1 + Vector3(0, -0.04, dz))
			_tri(st, p0 + Vector3(0, 0, dz), p1 + Vector3(0, -0.04, dz), p0 + Vector3(0, -0.04, dz))
	st.generate_normals()
	_st_use_active_color = false
	return st.commit()


static var _st_active_color: Color = Color.WHITE
static var _st_use_active_color: bool = false


func _set_st_color(st: SurfaceTool, c: Color) -> void:
	_st_active_color = c
	_st_use_active_color = true
	st.set_color(c)


## Zylinder ohne `CylinderMesh`-Node direkt in den SurfaceTool schreiben —
## dadurch bleibt alles ein Mesh (ein Draw Call pro Art) statt einer Szene.
func _append_cylinder(st: SurfaceTool, radius: float, hoehe: float, mitte: Vector3,
		segmente: int) -> void:
	var h: float = hoehe * 0.5
	for i in segmente:
		var a0: float = TAU * float(i) / float(segmente)
		var a1: float = TAU * float(i + 1) / float(segmente)
		var p0 := Vector3(cos(a0) * radius, -h, sin(a0) * radius) + mitte
		var p1 := Vector3(cos(a1) * radius, -h, sin(a1) * radius) + mitte
		var p2 := Vector3(cos(a1) * radius, h, sin(a1) * radius) + mitte
		var p3 := Vector3(cos(a0) * radius, h, sin(a0) * radius) + mitte
		# Mantel
		_tri(st, p0, p1, p2)
		_tri(st, p0, p2, p3)
		# Deckel oben
		_tri(st, p3, p2, mitte + Vector3(0, h, 0))
		# Deckel unten
		_tri(st, p0, mitte + Vector3(0, -h, 0), p1)


func _append_box(st: SurfaceTool, size: Vector3, mitte: Vector3) -> void:
	var h: Vector3 = size * 0.5
	var ecken: Array[Vector3] = []
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				ecken.append(mitte + Vector3(sx * h.x, sy * h.y, sz * h.z))
	# Indizes: 0(-,-,-) 1(-,-,+) 2(-,+,-) 3(-,+,+) 4(+,-,-) 5(+,-,+) 6(+,+,-) 7(+,+,+)
	var flaechen: Array = [
		[0, 1, 3, 2],  # -X
		[4, 6, 7, 5],  # +X
		[0, 4, 5, 1],  # -Y
		[2, 3, 7, 6],  # +Y
		[0, 2, 6, 4],  # -Z
		[1, 5, 7, 3],  # +Z
	]
	for f: Array in flaechen:
		_tri(st, ecken[f[0]], ecken[f[1]], ecken[f[2]])
		_tri(st, ecken[f[0]], ecken[f[2]], ecken[f[3]])


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for p: Vector3 in [a, b, c]:
		if _st_use_active_color:
			st.set_color(_st_active_color)
		st.add_vertex(p)


## Backt ein GLB-Modell zu EINEM Mesh mit Vertex-Farben.
##
## Warum backen und nicht instanziieren: die Strassenmoebel sind MultiMesh —
## auf 25 Kacheln sind das 60 Ampeln und 658 Laternen. 718 eigene Nodes waeren
## 718 Draw Calls. Ein MultiMesh braucht aber EIN Mesh mit EINEM Material.
##
## Die Quaternius- und City-Modelle bringen ihre Farbe als Materialfarbe je
## Flaeche mit, nicht als Textur. Beim Backen wird diese Farbe in die
## Vertex-Farbe geschrieben; das Material setzt dann
## `vertex_color_use_as_albedo`. Dadurch bleibt die Farbgebung (gruene Ampel,
## rote Linse, gelbe Laterne, oranger BSR-Eimer) erhalten, obwohl hinterher
## alles ein Material ist.
##
## `ziel_hoehe` skaliert das Modell in Metern; `rot_y` dreht um die Hochachse
## (z. B. -PI/2 fuer Modelle, deren Front auf +X statt +Z liegt).
func _bake_glb(pfad: String, ziel_hoehe: float, cache_key: String,
		rot_y: float = 0.0) -> Mesh:
	return bake_glb(pfad, ziel_hoehe, cache_key, rot_y)


## Backt ein GLB-Modell zu EINEM Mesh mit Vertex-Farben (statisch, damit
## auch `chunk_generator.gd`, `park_builder.gd` und `main.gd` Modelle fuer
## MultiMeshes/Props daraus gewinnen koennen).
##
## `center_xz` / `center_y` schieben den Ursprung in die AABB-Mitte (fuer
## PhysicsProps, deren BoxShape3D um (0,0,0) zentriert liegt); ohne diese
## Flags steht der Fuss auf y=0 (fuer Gehweg- und Parkmoebel).
static func bake_glb(pfad: String, ziel_hoehe: float, cache_key: String,
		rot_y: float = 0.0, center_xz: bool = false, center_y: bool = false) -> Mesh:
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key]
	if not ResourceLoader.exists(pfad):
		return null
	var ps: PackedScene = load(pfad) as PackedScene
	if ps == null:
		return null
	var inst: Node = ps.instantiate()
	if inst == null:
		return null
	var rot_basis := Basis.IDENTITY.rotated(Vector3.UP, rot_y)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo: Vector3 = Vector3(1e9, 1e9, 1e9)
	var hi: Vector3 = Vector3(-1e9, -1e9, -1e9)
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var xf: Transform3D = mi.transform
		var pnode: Node = mi.get_parent()
		while pnode != null and pnode != inst:
			if pnode is Node3D:
				xf = (pnode as Node3D).transform * xf
			pnode = pnode.get_parent()
		for s in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var mat: Material = mi.mesh.surface_get_material(s)
			var c := Color(1, 1, 1)
			if mat is StandardMaterial3D:
				c = (mat as StandardMaterial3D).albedo_color
			var order: PackedInt32Array = idx if idx.size() > 0 else PackedInt32Array(range(verts.size()))
			for k: int in order:
				var p: Vector3 = rot_basis * (xf * verts[k])
				var n: Vector3 = (rot_basis * xf.basis * norms[k]).normalized() \
					if norms.size() > k else Vector3.UP
				st.set_color(c)
				st.set_normal(n)
				st.add_vertex(p)
				lo = Vector3(minf(lo.x, p.x), minf(lo.y, p.y), minf(lo.z, p.z))
				hi = Vector3(maxf(hi.x, p.x), maxf(hi.y, p.y), maxf(hi.z, p.z))
	inst.free()
	var mesh: ArrayMesh = st.commit()
	var h: float = hi.y - lo.y
	if h > 0.0001 and ziel_hoehe > 0.0:
		var f: float = ziel_hoehe / h
		var shift_x: float = -(lo.x + hi.x) * 0.5 if center_xz else 0.0
		var shift_y: float = -(lo.y + hi.y) * 0.5 if center_y else -lo.y
		var shift_z: float = -(lo.z + hi.z) * 0.5 if center_xz else 0.0
		var scaled: Array = mesh.surface_get_arrays(0)
		var v: PackedVector3Array = scaled[Mesh.ARRAY_VERTEX]
		for i in v.size():
			v[i] = Vector3((v[i].x + shift_x) * f, (v[i].y + shift_y) * f,
				(v[i].z + shift_z) * f)
		scaled[Mesh.ARRAY_VERTEX] = v
		var m2 := ArrayMesh.new()
		m2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, scaled)
		mesh = m2
	_mesh_cache[cache_key] = mesh
	return mesh


static var _mesh_cache: Dictionary = {}


func _add_multi(node_name: String, mesh: Mesh, transforms: Array[Transform3D],
		mat: Material, vis_end: float = 0.0) -> void:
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
	if vis_end > 0.0:
		mmi.visibility_range_end = vis_end
	# Strassenmöbel werfen keinen Schatten: auf einer Onboard-GPU ist der
	# Schattendurchlauf bei hunderten kleinen Objekten teurer als der Nutzen.
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


# --- Materialien ----------------------------------------------------------
# Geteilt ueber alle Chunks: sonst legt jeder Chunk eigene Materialien an und
# Godot kann nicht batchen (gemessen im Projekt: 26 Materialien pro NPC waren
# 468 Draw Calls, geteilt sind es 2).
static var _shared: Dictionary = {}


static func _material(key: String, farbe: Color, rauheit: float,
		metall: float, emission: Color = Color(0, 0, 0, 0)) -> StandardMaterial3D:
	if _shared.has(key):
		return _shared[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = farbe
	mat.roughness = rauheit
	mat.metallic = metall
	mat.normal_enabled = true
	mat.normal_texture = ProceduralTextures.panel_normal(64)
	mat.normal_scale = 0.24
	if emission.a > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = 1.6
	_shared[key] = mat
	return mat


## Ampel-Material: die Farbe steckt in der Vertex-Farbe des gebackenen
## Modells (gruene/gelbe/rote Linse, Gehaeuse) und im prozeduralen Rueckfall.
## `albedo_color` wirkt als Multiplikator und muss weiss bleiben, sonst wuerden
## die bunten Linsen dunkel.
static func _ampel_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = _material("ampel", Color.WHITE, 0.72, 0.25)
	mat.vertex_color_use_as_albedo = true
	return mat


static func _bsr_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = _material("bsr", Color.WHITE, 0.55, 0.0)
	mat.vertex_color_use_as_albedo = true
	return mat


static func _poller_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = _material("poller", Color.WHITE, 0.65, 0.55)
	mat.vertex_color_use_as_albedo = true
	return mat


static func _buegel_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = _material("buegel", Color.WHITE, 0.60, 0.35)
	mat.vertex_color_use_as_albedo = true
	return mat


static func _graffiti_material() -> StandardMaterial3D:
	# Vertex-Farben: ein Material fuer alle Tags, jeder Tag seine Farbe.
	var mat := _material("graffiti", Color.WHITE, 0.92, 0.0)
	mat.vertex_color_use_as_albedo = true
	return mat


static func reset_materials() -> void:
	_shared.clear()
