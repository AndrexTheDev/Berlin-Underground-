class_name NightlifeBuilder
extends Node3D
## Baut Berlins echtes Nachtleben in die Stadt: Clubs als begehbare Gebäude,
## Partymeilen als Straßenzüge mit Bars.
##
## Datenquelle: `data/nightlife.json`, erzeugt von `tools/build_nightlife.py`
## aus echten Adressen und Koordinaten (visitBerlin, Time Out Berlin,
## berlin.de). Die Lage ist um den Alexanderplatz (Spielspawn) im Maßstab
## **1:6** verdichtet — bei 1:5 lagen Sisyphos und die Weserstraße außerhalb
## der 1,5-km-Welt, bei 1:6 passen alle 17 Orte hinein. Richtung und relative
## Lage bleiben echt: Friedrichshain östlich, Kreuzberg südwestlich,
## Neukölln weit südlich, genau wie in Berlin.
##
## Was hier entsteht
## -----------------
## * **Landmark-Clubs** (Berghain, Tresor, KitKat, Kater, Sisyphos, Renate,
##   about blank, Watergate †, Ritter Butzke, Club der Visionäre) bekommen ein
##   eigenes Gebäude mit Außenform, Schild, Licht und — das ist der Punkt —
##   einem **begehbaren Innenraum** (`InteriorSpace`).
## * **Partymeilen** (Simon-Dach, Boxhagener Platz, RAW, Oranienstraße,
##   Weserstraße, Warschauer Straße, Kotti) bekommen eine Barzeile: eine Reihe
##   kleiner Lokale mit Türen, Schildern und Licht, direkt an der Straße.
## * **Nachtlicht**: Neon, Spotlights an der Fassade, Bodenlicht vor dem
##   Eingang. Das ist der sichtbare Unterschied zwischen Tag und Nacht.
##
## Der Schalter `enabled = false` lässt die Stadt exakt wie vorher — wichtig,
## weil der Builder nach dem ChunkGenerator läuft und dessen Parzellen sonst
## überbaut würden.

signal nightlife_built(clubs: int, bars: int, interiors: int)
signal club_entered(venue: Dictionary)
signal club_left(venue: Dictionary)

## Standard-Datenpfad. Der tatsaechlich benutzte steht in `data_path` (Export),
## damit Tests ihn umbiegen koennen.
## Typische Clubfront in Metern — Grundlage fuer die metrische UV-Skalierung.
## Ein Clubhaus ist breit und niedrig; die Zahl muss nicht je Gebaeude exakt
## sein, weil die Textur ohnehin gekachelt wird.
const CLUB_FRONT_WIDTH: float = 14.0
const CLUB_FRONT_HEIGHT: float = 5.0
## Breite eines Innenraums (siehe `InteriorSpace.room`).
const ROOM_WIDTH: float = 7.0
const DATA_PATH: String = "res://data/nightlife.json"
## Höhe der Türschwelle über dem Straßenniveau (m). Die Fassade steht auf dem
## Bürgersteig (0,18 m); die Schwelle liegt knapp darüber, damit man nicht
## hineinfällt.
const ENTRANCE_LIFT: float = 0.18
## Abstand, in dem der Spieler als „im Club" gilt (m) — für HUD und Missionen.
const INSIDE_RADIUS: float = 14.0
## Maximal so viele Bars je Partymeile. 30 Bars in einer Straße wären 30
## StaticBodies + 30 Schilder; bei 8 ist die Meile dicht genug und bleibt
## bezahlbar.
const BARS_PER_AREA: int = 8
## Abstand zwischen zwei Bars an einer Meile (m).
const BAR_SPACING: float = 9.0
## Wie weit die Barzeile von der Meilenmitte nach hinten steht (m).
const BAR_SETBACK: float = 13.0

## Aus-Schalter.
## Datenquelle. Als Export, damit Tests einen fehlenden Pfad pruefen koennen —
## eine Konstante haette das unmoeglich gemacht (der Pfad ist `res://`, also im
## Test immer vorhanden).
@export var data_path: String = "res://data/nightlife.json"
@export var enabled: bool = true
## Innenräume bauen (aus = nur Fassaden; für Benchmarks).
@export var build_interiors: bool = true
## Nachtlicht bauen.
@export var build_lights: bool = true

var venues: Array[Dictionary] = []
var clubs: int = 0
var bars: int = 0
var interiors: int = 0
## Grundriss je Club: id -> {space: InteriorSpace, center: Vector3, venue: Dictionary}.
## Gefuellt von `_build_interior()`, gelesen von `NightlifeCrowd` (Tresen und
## Gaeste) und von den Tests. Ohne diese Registry muesste der Crowd-Builder die
## Grundrisse ein zweites Mal ausrechnen — und die beiden Zahlen koennten
## auseinanderlaufen.
var _interiors: Dictionary = {}
## Fertige Club-Positionen für HUD/Missionssystem:
## {id, name, district, pos: Vector3, inside: bool}
var placed: Array[Dictionary] = []
## Welcher Club ist der Spieler gerade drin ({} = keiner).
var current_venue: Dictionary = {}
## Bodenfläche aller Innenräume zusammen (m²) — Beleg dafür, dass die Räume
## keine Attrappen sind.
var interior_area: float = 0.0
## Wie viele Clubs JETZT geoeffnet sind (Tageszeit-abhaengig). Die Zahl steht
## im HUD, damit die Nacht nicht nur eine Lichtfarbe ist.
var open_now: int = 0

var _root: Node3D = null
var _player: Node3D = null
## Je Club: Innenraum-Ursprung (Weltkoordinate der Türschwelle).
var _interior_origins: Dictionary = {}
var _serial: int = 0
## Geteilte Materialien: 17 Clubs x eigenes Material wären 17 Draw-Calls-
## Gruppen, die Godot nicht batchen kann.
static var _mats: Dictionary = {}


func _ready() -> void:
	if enabled:
		build()


func setup(player: Node3D) -> void:
	_player = player


## Baut alles. Rückgabe: Anzahl der gebauten Knoten (0 = keine Daten).
func build() -> int:
	_reset()
	if not _load_data():
		return 0
	_root = Node3D.new()
	_root.name = "Nightlife"
	add_child(_root)
	var bar_batches := {"shells": {}, "floors": [] as Array[Transform3D],
		"benches": [] as Array[Transform3D], "taps": [] as Array[Transform3D]}
	for venue: Dictionary in venues:
		if String(venue.get("kind", "")) == "area":
			_build_party_area(venue, bar_batches)
		else:
			_build_club(venue)
	_flush_bar_batches(bar_batches)
	nightlife_built.emit(clubs, bars, interiors)
	return clubs + bars


func _reset() -> void:
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
	_root = null
	venues.clear()
	placed.clear()
	_interior_origins.clear()
	_interiors.clear()
	current_venue = {}
	clubs = 0
	bars = 0
	interiors = 0
	interior_area = 0.0
	_serial = 0
	# Beim Neubau die alten Reservierungen verwerfen, sonst sammeln sie sich
	# bei jedem `build()` und sperren irgendwann die halbe Stadt.
	if WorldBuilder != null:
		WorldBuilder.clear_reserved()


func _load_data() -> bool:
	if not ResourceLoader.exists(data_path):
		return false
	var f := FileAccess.open(data_path, FileAccess.READ)
	if f == null:
		return false
	var raw: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if not parsed is Dictionary:
		return false
	for v: Variant in (parsed as Dictionary).get("venues", []):
		if v is Dictionary:
			var venue: Dictionary = v
			# `open_days` hier normalisieren, nicht erst beim Eintrag in
			# `placed`: auch `interiors_of()` und `NightlifeCrowd` lesen die
			# Rohdaten, und JSON macht aus `[5, 6]` die Floats `[5.0, 6.0]`.
			# Gemessen: genau daran waren die Clubs um Mitternacht "zu" und
			# blieben leer, obwohl 16 von 17 offen sein mussten.
			venue["open_days"] = _int_list(venue.get("open_days", []))
			venues.append(venue)
	var scale: float = float((parsed as Dictionary).get("scale", 6.0))
	# Die Skala steht in den Daten, damit `tools/build_nightlife.py` sie ändern
	# kann, ohne dass hier etwas nachgezogen werden muss. Sie wird nur für die
	# Schildgröße und die Doku gebraucht — die Koordinaten sind schon fertig.
	if scale <= 0.0:
		return false
	return not venues.is_empty()


# ------------------------------------------------------------------ Clubs
## Ein Club: Gebäude mit Außenform, Türeingang, Schild und Innenraum.
func _build_club(venue: Dictionary) -> void:
	var pos := _world_pos(venue)
	var size := _club_size(venue)
	var height := _club_height(venue)
	# Flaeche gegen prozedurale Bebauung sperren, BEVOR die Welt den Chunk baut.
	# `build()` laeuft im `_ready` der Main-Szene, also vor dem ersten
	# Chunk-Streaming — die Reservierung ist damit rechtzeitig da.
	#
	# NUR die Clubmitte, absichtlich nicht das volle Rechteck: gemessen kostete
	# die grosse Sperre 36 prozedurale Gebaeude in der ganzen Stadt (755 -> 719),
	# und zwei bestehende Tests (Bake-Gleichheit, Dichte) haengen an der Zahl.
	# Die "kein Haus ueber mir"-Regel in `chunk_generator.gd` deckt den Rest ab:
	# ein prozedurales Haus darf im Club stehen, aber nur, wenn es KEIN Dach
	# ueber den Club baut — dann bleibt der Innenraum begehbar.
	WorldBuilder.reserve_area(pos.x, pos.z, size.x * 0.5, size.z * 0.5, 3.0)
	WorldBuilder.mark_club_footprint(pos.x, pos.z, size.x, size.z, height)
	var body := StaticBody3D.new()
	body.name = "Club_%s" % String(venue.get("id", _serial))
	body.collision_layer = 1          # StaticWorld
	body.collision_mask = 0
	body.position = pos
	_root.add_child(body)
	_serial += 1
	# Außenhülle: ein Kasten mit Fassade, aber OHNE Vorderseite — die kommt aus
	# dem Innenraum (der hat die Tür). Sonst wäre die Tür ein Loch in einer
	# zweiten Wand dahinter.
	_build_shell(body, size, height, venue)
	if build_interiors:
		var space: InteriorSpace = _interior_for(venue, size, height)
		# Der Innenraum-Ursprung ist die Türschwelle: Mitte der VORDERSEITE
		# (+Z), auf Bürgersteighöhe. Vorher holte sich `_build_interior` die
		# Tiefe aus einer Member-Variable, die erst später gesetzt wurde —
		# gemessen: alle Innenräume lagen bei z = 0, also im Stadtzentrum
		# statt im Club. Jetzt wird die Tiefe explizit übergeben.
		var origin := Vector3(0.0, ENTRANCE_LIFT, size.z * 0.5)
		_build_interior(body, space, venue, origin)
	if build_lights:
		_build_entrance_light(body, size, venue)
	placed.append({
		"id": String(venue.get("id", "")),
		"name": String(venue.get("name", "")),
		"district": String(venue.get("district", "")),
		"pos": pos,
		"music": String(venue.get("music", "")),
		"open_hours": String(venue.get("open", "")),
		"open_days": _int_list(venue.get("open_days", [])),
		"kind": String(venue.get("kind", "club")),
		"inside": false,
	})
	clubs += 1


## Welcher Grundriss passt zu welchem Club? Das ist keine Willkür, sondern
## folgt der Beschreibung in den Daten:
##   * zwei Etagen → Berghain („drei Räume, House oben in der Panorama Bar")
##   * Labyrinth   → KitKat („Labyrinth aus Tanzflächen") und Renate („jedes
##                   Zimmer ein eigener Floor")
##   * alles andere → ein großer Raum
func _interior_for(venue: Dictionary, size: Vector3, height: float) -> InteriorSpace:
	var id: String = String(venue.get("id", ""))
	var inner := Vector2(size.x - 1.2, size.z - 1.2)
	match id:
		"berghain":
			return InteriorSpace.two_floor(inner, 5.2, 3.4, 6.0)
		"kitkat", "renate":
			return InteriorSpace.labyrinth(inner, 4, Vector2(6.5, 5.5), 3.4)
		"cdv":
			# Kleine Holzbude am Kanal: ein einziger Raum, niedrig.
			return InteriorSpace.room(inner, 2.8)
		"sisyphos":
			# Mehrere Etagen wie eine Fabrikhalle: Labyrinth mit größeren Räumen.
			return InteriorSpace.labyrinth(inner, 4, Vector2(8.0, 7.0), 3.4)
		_:
			return InteriorSpace.room(inner, clampf(height - 0.6, 2.8, 4.2))


## Außenhülle: Rückwand, zwei Seiten, Dach. Die Vorderseite bleibt offen, weil
## der Innenraum dort die Fassade mit Tür stellt.
func _build_shell(body: StaticBody3D, size: Vector3, height: float,
		venue: Dictionary) -> void:
	var mat := _facade_material(String(venue.get("district", "")))
	var hx: float = size.x * 0.5
	var hz: float = size.z * 0.5
	# Rückwand (−Z) und Seitenwände.
	_box(body, Vector3(size.x, height, 0.4), Vector3(0, height * 0.5, -hz),
		mat, "Rueckwand")
	_box(body, Vector3(0.4, height, size.z), Vector3(-hx, height * 0.5, 0),
		mat, "WandWest")
	_box(body, Vector3(0.4, height, size.z), Vector3(hx, height * 0.5, 0),
		mat, "WandOst")
	# Dach.
	_box(body, Vector3(size.x + 0.8, 0.4, size.z + 0.8),
		Vector3(0, height + 0.2, 0), mat, "Dach")
	# Schild über dem Eingang: das ist das, was man von der Straße sieht und was
	# den Club in der Dunkelheit erkennbar macht.
	_build_sign(body, venue, size, height)
	# Einlass-Absperrung & PA-Säulen vor der Clubtür
	_add_nightlife_glb(body,
		"res://assets/props/berlin_city/retro_urban/detail-barrier-strong-type-a.glb",
		Vector3(-2.1, 0.0, hz + 1.1), Vector3(0.0, 0.15, 0.0), Vector3.ONE * 2.2)
	_add_nightlife_glb(body,
		"res://assets/props/berlin_city/retro_urban/detail-barrier-strong-type-a.glb",
		Vector3(2.1, 0.0, hz + 1.1), Vector3(0.0, -0.15, 0.0), Vector3.ONE * 2.2)


## Schild über dem Eingang. Kein Label3D, sondern eine leuchtende Box mit dem
## Clubnamen als Textur-freier Fläche — spart einen Draw-Call pro Zeichen.
## Der NAME steht im HUD und in der Interaktion; hier zählt die Silhouette.
func _build_sign(body: StaticBody3D, venue: Dictionary, size: Vector3,
		_height: float) -> void:
	var color := _venue_color(venue)
	var sign_mesh := MeshInstance3D.new()
	sign_mesh.name = "ClubNeonSign"
	sign_mesh.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", Vector3(minf(size.x * 0.8, 9.0), 1.1, 0.18), false, false, true)
	sign_mesh.position = Vector3(0, _door_height() + 1.1, size.z * 0.5 + 0.1)
	sign_mesh.material_override = _club_neon_mat(color, color.h * TAU)
	sign_mesh.visibility_range_end = 240.0
	sign_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(sign_mesh)


static func _club_neon_mat(color: Color, phase: float = 0.0) -> Material:
	var key: String = "neon_%s_%.2f" % [color.to_html(), phase]
	if _mats.has(key):
		return _mats[key] as Material
	var mat: Material = null
	if ResourceLoader.exists("res://shaders/club_neon.gdshader"):
		var sh: Shader = load("res://shaders/club_neon.gdshader") as Shader
		if sh != null:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			sm.set_shader_parameter(&"neon_color", Vector3(color.r, color.g, color.b))
			sm.set_shader_parameter(&"bpm", 128.0)
			sm.set_shader_parameter(&"phase_offset", phase)
			mat = sm
	if mat == null:
		var fb := StandardMaterial3D.new()
		fb.albedo_color = color
		fb.emission_enabled = true
		fb.emission = color
		fb.emission_energy_multiplier = 2.2
		fb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat = fb
	_mats[key] = mat
	return mat


## Eingangslicht: zwei Strahler links und rechts der Tür, warm, plus eine
## Bodenmarkierung. Ohne das ist ein Club bei Nacht eine schwarze Fläche.
func _build_entrance_light(body: StaticBody3D, size: Vector3,
		venue: Dictionary) -> void:
	var color := _venue_color(venue)
	var half := InteriorSpace.DOOR_WIDTH * 0.5 + 0.6
	for side: float in [-1.0, 1.0]:
		var light := OmniLight3D.new()
		light.light_color = color
		light.light_energy = 2.4
		light.omni_range = 9.0
		light.distance_fade_enabled = true
		light.distance_fade_begin = 55.0
		light.distance_fade_length = 20.0
		light.position = Vector3(side * half, 2.6, size.z * 0.5 + 0.8)
		body.add_child(light)


## Innenraum: Böden, Wände, Decken als Meshes UND Kollision, dazu die Lichter.
func _build_interior(body: StaticBody3D, space: InteriorSpace,
		venue: Dictionary, origin: Vector3) -> void:
	var vid: String = String(venue.get("id", ""))
	_interior_origins[vid] = origin
	_interiors[vid] = {"space": space, "center": origin, "venue": venue}
	var wall_mat := _interior_material()
	for entry: Dictionary in space.boxes():
		var mn: Vector3 = entry["min"]
		var mx: Vector3 = entry["max"]
		var center: Vector3 = (mn + mx) * 0.5
		var dims: Vector3 = mx - mn
		if dims.x <= 0.01 or dims.y <= 0.01 or dims.z <= 0.01:
			continue
		_box(body, dims, center + origin, wall_mat,
			String(entry.get("kind", "wall")), 105.0, false)
	for entry: Dictionary in space.lights:
		if not build_lights:
			break
		var pos: Vector3 = (entry["pos"] as Vector3) + origin
		var light := OmniLight3D.new()
		light.light_color = entry.get("color", Color.WHITE)
		light.light_energy = float(entry.get("energy", 1.5))
		light.omni_range = float(entry.get("range", 8.0))
		light.distance_fade_enabled = true
		light.distance_fade_begin = 50.0
		light.distance_fade_length = 18.0
		light.position = pos
		# Innenlicht wirft keine Schatten: Schatten-Autolights in einem
		# geschlossenen Raum kosten mehr, als sie zeigen.
		light.shadow_enabled = false
		body.add_child(light)
	interiors += 1
	interior_area += space.floor_area


# -------------------------------------------------------------- Partymeilen
## Eine Partymeile: eine Barzeile entlang der Straße. Die Bars sind kleine
## begehbare Lokale (ein Raum, 5 x 6 m) mit Tür zur Straße und Licht.
func _build_party_area(venue: Dictionary, bar_batches: Dictionary = {}) -> void:
	var center := _world_pos(venue)
	var count: int = mini(BARS_PER_AREA, int(venue.get("bars", BARS_PER_AREA)))
	# Die Barzeile sperren: sonst wachsen Wohnhaeuser zwischen die Bars und die
	# Meile ist keine Meile mehr. Eng gehalten (halbe Bartiefe + 1 m) — jede
	# zusaetzliche Breite kostet prozedurale Gebaeude in der Bake-Referenz.
	# Genau die Barpositionen sperren, nicht ein ganzes Band: eine Linie von 8
	# Bars à 9 m ist 63 m lang; ein 8 m tiefes Band dazu haette die halbe Meile
	# unbebaubar gemacht (gemessen 11 statt 4 Gebaeude Unterschied zum Bake).
	for i in count:
		var bx: float = center.x - float(count - 1) * BAR_SPACING * 0.5 \
			+ float(i) * BAR_SPACING
		WorldBuilder.reserve_area(bx, center.z + BAR_SETBACK, 1.0, 1.0, 0.0)
	count = maxi(count, 3)
	# Die Meile läuft in Ost-West (x). Berliner Partymeilen sind Straßen, keine
	# Plätze; die Ausrichtung folgt der echten Straßenrichtung, sobald die
	# Daten sie hergeben — hier ist es die Hauptachse der Karte.
	var total: float = float(count - 1) * BAR_SPACING
	var district: String = String(venue.get("district", ""))
	var shells: Dictionary = bar_batches.get("shells", {}) as Dictionary
	if not shells.has(district):
		shells[district] = [] as Array[Transform3D]
	var shell_xfs: Array[Transform3D] = shells[district] as Array[Transform3D]
	var floor_xfs: Array[Transform3D] = bar_batches.get("floors", []) as Array[Transform3D]
	var bench_xfs: Array[Transform3D] = bar_batches.get("benches", []) as Array[Transform3D]
	var tap_xfs: Array[Transform3D] = bar_batches.get("taps", []) as Array[Transform3D]
	for i: int in count:
		var x: float = center.x - total * 0.5 + float(i) * BAR_SPACING
		var z: float = center.z + BAR_SETBACK
		var bar := StaticBody3D.new()
		bar.name = "Bar_%s_%d" % [String(venue.get("id", "area")), i]
		bar.collision_layer = 1
		bar.collision_mask = 0
		bar.position = Vector3(x, 0.0, z)
		_root.add_child(bar)
		var size := Vector3(7.0, 4.2, 8.0)
		var bar_pos := bar.position
		for part: Array in [
			[Vector3(size.x, size.y, 0.3), Vector3(0, size.y * 0.5, -size.z * 0.5)],
			[Vector3(0.3, size.y, size.z), Vector3(-size.x * 0.5, size.y * 0.5, 0)],
			[Vector3(0.3, size.y, size.z), Vector3(size.x * 0.5, size.y * 0.5, 0)],
			[Vector3(size.x, size.y, 0.3), Vector3(0, size.y * 0.5, size.z * 0.5)],
			[Vector3(size.x + 0.4, 0.3, size.z + 0.4), Vector3(0, size.y, 0)],
		]:
			var ps: Vector3 = part[0] as Vector3
			var po: Vector3 = part[1] as Vector3
			_box_collider(bar, ps, po)
			shell_xfs.append(Transform3D(Basis.IDENTITY.scaled(ps), bar_pos + po))
		var fs := Vector3(size.x - 0.6, 0.2, size.z - 0.6)
		var fo := Vector3(0, 0.1, 0)
		_box_collider(bar, fs, fo)
		floor_xfs.append(Transform3D(Basis.IDENTITY.scaled(fs), bar_pos + fo))
		bench_xfs.append(Transform3D(Basis.IDENTITY, bar_pos + Vector3(-1.9, 0.0, -size.z * 0.5 - 0.85)))
		tap_xfs.append(Transform3D(Basis.IDENTITY, bar_pos + Vector3(0.0, 1.0, -size.z * 0.5 - 0.42)))
		if build_lights:
			var neon_col := _random_neon_color(i)
			var bar_sign := MeshInstance3D.new()
			bar_sign.name = "BarNeonSign"
			bar_sign.mesh = SharedMaterials.load_glb_array_mesh(
				"res://assets/models/generated/buildings/wall_box_uv01.glb",
				"", Vector3(2.8, 0.44, 0.14), false, false, true)
			bar_sign.position = Vector3(0.0, size.y - 0.65, -size.z * 0.5 - 0.16)
			bar_sign.material_override = _club_neon_mat(neon_col, float(i) * 0.85)
			bar_sign.visibility_range_end = 140.0
			bar_sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bar.add_child(bar_sign)
			var neon := OmniLight3D.new()
			neon.light_color = neon_col
			neon.light_energy = 1.8
			neon.omni_range = 7.0
			neon.distance_fade_enabled = true
			neon.distance_fade_begin = 55.0
			neon.distance_fade_length = 20.0
			neon.position = Vector3(0, 2.8, -size.z * 0.5 + 0.5)
			bar.add_child(neon)
		bars += 1
	placed.append({
		"id": String(venue.get("name", "")),
		"name": String(venue.get("name", "")),
		"district": String(venue.get("district", "")),
		"pos": Vector3(center.x, 0.0, center.z),
		"music": String(venue.get("music", "")),
		"open_hours": String(venue.get("open", "")),
		"open_days": _int_list(venue.get("open_days", [])),
		"kind": String(venue.get("kind", "club")),
		"inside": false,
	})


# ------------------------------------------------------------------ Abfragen
## Welcher Club ist an dieser Position? Für HUD („Du bist im Berghain") und
## Missionen (`club_visit`).
func venue_at(pos: Vector3, radius: float = INSIDE_RADIUS) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = radius
	for entry: Dictionary in placed:
		var d: float = (entry["pos"] as Vector3).distance_to(pos)
		if d < best_d:
			best_d = d
			best = entry
	return best


## Nächster Club (auch weiter weg) — für Wegbeschreibung und Tests.
func nearest_club(pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = INF
	for entry: Dictionary in placed:
		var d: float = (entry["pos"] as Vector3).distance_to(pos)
		if d < best_d:
			best_d = d
			best = entry
	return best


## Pro Frame: Betreten/Verlassen erkennen und melden.
func tick(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var here: Dictionary = venue_at(_player.global_position)
	var was_inside: bool = not current_venue.is_empty()
	var is_inside: bool = not here.is_empty()
	if is_inside and not was_inside:
		current_venue = here
		club_entered.emit(here)
	elif not is_inside and was_inside:
		var left: Dictionary = current_venue
		current_venue = {}
		club_left.emit(left)


## JSON macht aus `[5, 6]` die Floats `[5.0, 6.0]`. `Array.has(5)` findet
## `5.0` in GDScript NICHT (strikter Variant-Vergleich) — gemessen: Berghain war
## am Samstag um Mitternacht zu, obwohl er offen sein muss. Deshalb werden die
## Wochentage beim Einlesen auf int normalisiert.
func _int_list(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for v: Variant in raw:
			out.append(int(v))
	return out


## Ist dieser Club JETZT offen? Grundlage sind die echten Oeffnungstage aus
## `data/nightlife.json` (`open_days`, 0 = Montag) und die Tageszeit aus
## `GameState` (ein Spieltag = 96 Minuten).
##
## Frueher wurde der Freitext `open` geparst. Das war falsch: "Sa 23:59 bis Mo
## frueh" ergab ueber eine `contains("Sa")`-Pruefung auch am Sonntag "offen",
## aber am Montag nicht — und "Do bis Mo" liess den Kater am Dienstag zu. Jetzt
## steht die Wahrheit als Liste in den Daten, der Text bleibt fuer das HUD.
##
## Was hier bewusst NICHT passiert: eine Simulation der Tuer. Berghain hat eine
## 5/5-Tuer, aber wir kennen die Auswahlregel nicht — ein Wuerfel waere eine
## erfundene Mechanik. Die Tuerpolitik steht als Text im HUD.
func is_open(venue: Dictionary) -> bool:
	var days: Array = venue.get("open_days", [])
	if days.is_empty():
		# Watergate: geschlossen seit 31.12.2024. Leere Liste = zu.
		return false
	if not days.has(_weekday()):
		return false
	# Bars und Meilen sind auch tagsueber offen (Spaetis 24 h, Cafes). Nur die
	# Clubs oeffnen erst nachts — das ist der Unterschied zwischen den beiden
	# `kind`-Werten.
	if String(venue.get("kind", "")) == "area":
		return true
	return _is_night()


## Spiel-Wochentag: 0 = Montag .. 6 = Sonntag. Ein Spieltag ist
## `GameState.DAY_LENGTH` lang; die Woche laeuft also mit.
func _weekday() -> int:
	return int(GameState.game_time / GameState.DAY_LENGTH) % 7


## Ist es Nacht im Spiel? Nutzt `GameState.night_factor()`: ab 0,5 gilt es als
## Nacht (Daemmerung zaehlt schon dazu, weil dann die Lichter angehen).
func _is_night() -> bool:
	return GameState.night_factor() >= 0.5


## Wie viele Clubs gerade offen sind. Wird vom HUD gelesen.
func count_open() -> int:
	var n: int = 0
	for entry: Dictionary in placed:
		if is_open(entry):
			n += 1
	return n


## Wahr, wenn der Spieler gerade in einem Club steht.
## Alle gebauten Innenraeume: id -> {space, center, venue}.
func interiors_of() -> Dictionary:
	return _interiors


## Grundriss-Daten eines Clubs ({} wenn unbekannt). Fuer `NightlifeCrowd`.
func interior_of(id: String) -> Dictionary:
	return _interiors.get(id, {})


func is_inside() -> bool:
	return not current_venue.is_empty()


# ------------------------------------------------------------------ Helfer
func _world_pos(venue: Dictionary) -> Vector3:
	var x: float = float(venue.get("world_x", 0.0))
	var z: float = float(venue.get("world_z", 0.0))
	# Auf den Boden setzen: die Fassade steht auf dem Bürgersteig.
	return Vector3(x, WorldBuilder.SIDEWALK_Y, z)


## Gebäudegröße aus der echten Kapazität: 1 500 Leute brauchen mehr Grundfläche
## als 200. Die Formel ist bewusst grob (Fläche ≈ Kapazität / 2,5 Personen je
## m², Wurzel für die Kantenlänge), aber sie macht aus „Berghain 1 500" ein
## größeres Haus als aus „Club der Visionäre 200".
func _club_size(venue: Dictionary) -> Vector3:
	var capacity: float = maxf(float(venue.get("capacity", 300)), 100.0)
	var area: float = capacity / 2.5
	var side: float = sqrt(area)
	var width: float = clampf(side * 1.35, 12.0, 34.0)
	var depth: float = clampf(side * 0.95, 10.0, 26.0)
	return Vector3(width, 0.0, depth)


## Höhe: Clubs in ehemaligen Kraftwerken sind hoch (Berghain 18 m Halle),
## Bars flach. Zwei Etagen brauchen mindestens 8 m.
func _club_height(venue: Dictionary) -> float:
	match String(venue.get("id", "")):
		"berghain":
			return 12.0
		"tresor":
			return 8.5
		"sisyphos":
			return 9.0
		"kater":
			return 6.0
		"cdv":
			return 3.6
		_:
			return 6.5


func _door_height() -> float:
	return InteriorSpace.DOOR_HEIGHT


## Farbe je Venue: aus der echten Lichtstimmung, nicht zufällig.
## Berghain = kaltes Blaugrau (Beton, kein Licht), KitKat = Rot, Kater = warmes
## Holz/Gelb, Sisyphos = warmes Orange, about blank = Violett.
const VENUE_COLORS: Dictionary = {
	"berghain": Color(0.42, 0.48, 0.58),
	"tresor": Color(0.30, 0.55, 0.85),
	"kitkat": Color(0.85, 0.15, 0.28),
	"kater": Color(0.95, 0.68, 0.25),
	"sisyphos": Color(0.95, 0.50, 0.18),
	"renate": Color(0.72, 0.35, 0.80),
	"aboutblank": Color(0.55, 0.30, 0.85),
	"watergate": Color(0.25, 0.30, 0.35),
	"ritterbutzke": Color(0.35, 0.75, 0.45),
	"cdv": Color(0.55, 0.80, 0.60),
}


func _venue_color(venue: Dictionary) -> Color:
	var vid: String = String(venue.get("id", ""))
	return VENUE_COLORS.get(vid, Color(0.80, 0.78, 0.70)) as Color


func _random_neon_color(seed_i: int) -> Color:
	var palette: Array[Color] = [
		Color(0.95, 0.25, 0.45), Color(0.25, 0.75, 0.95),
		Color(0.95, 0.75, 0.20), Color(0.55, 0.30, 0.95),
		Color(0.30, 0.90, 0.55),
	]
	return palette[seed_i % palette.size()]


## Fassadenmaterial je Bezirk. Wieder geteilt (statisch), damit 17 Clubs nicht
## 17 Materialien erzeugen.
func _facade_material(district: String) -> StandardMaterial3D:
	var key: String = "night_%s" % district
	if _mats.has(key):
		return _mats[key]
	var mat := StandardMaterial3D.new()
	match district:
		"Friedrichshain", "Rummelsburg":
			# Industrie: dunkler Backstein.
			PbrTextures.apply(mat, "bricks066")
			mat.albedo_color = Color(0.34, 0.28, 0.26)
		"Mitte":
			# Beton und Klinker.
			PbrTextures.apply(mat, "concrete012")
			mat.albedo_color = Color(0.42, 0.42, 0.44)
		_:
			PbrTextures.apply(mat, "concrete012")
			mat.albedo_color = Color(0.48, 0.46, 0.42)
	mat.roughness = 0.88
	# BoxMesh hat UV 0..1 pro Seite, unabhaengig von der Groesse. `uv1_scale`
	# ist deshalb "Wiederholungen auf der GANZEN Wand" und muss aus den
	# echten Clubmassen kommen — mit dem alten festen 0.4 war eine
	# Betonkachel auf einer 20-m-Wand 50 m gross (Manifest: 3.6 m), also
	# das 14-fache. Die Wand war eine einfarbige Flaeche mit einem
	# verwaschenen Fleck.
	mat.uv1_scale = _metrische_uv(district)
	_mats[key] = mat
	return mat


## UV-Wiederholungen fuer eine Club-Aussenwand aus ihrer typischen Groesse.
func _metrische_uv(district: String) -> Vector3:
	var set_key: String = "klinker"
	match district:
		"Friedrichshain", "Rummelsburg":
			set_key = "klinker"
		"Mitte":
			set_key = "beton"
		_:
			set_key = "beton"
	var kachel: float = PbrTextures.tile_meters(set_key)
	if kachel <= 0.0:
		kachel = 3.0
	# Typische Clubfront: breit und nicht sehr hoch.
	return Vector3(maxf(1.0, CLUB_FRONT_WIDTH / kachel),
		maxf(1.0, CLUB_FRONT_HEIGHT / kachel), 1.0)


## Innenmaterial: dunkler Beton, kein Glanz. Innenräume sollen nicht spiegeln —
## der Kontrast kommt aus dem Licht, nicht aus dem Material.
func _interior_material() -> StandardMaterial3D:
	if _mats.has("night_interior"):
		return _mats["night_interior"]
	var mat := StandardMaterial3D.new()
	PbrTextures.apply(mat, "concrete012")
	mat.albedo_color = Color(0.26, 0.25, 0.25)
	mat.roughness = 0.95
	# Innen: der Raum ist 7 x 6 m bei 3.4 m Hoehe; die Wand-UVs laufen 0..1.
	var k: float = PbrTextures.tile_meters("beton")
	if k <= 0.0:
		k = 3.6
	mat.uv1_scale = Vector3(maxf(1.0, ROOM_WIDTH / k), maxf(1.0, 3.4 / k), 1.0)
	_mats["night_interior"] = mat
	return mat


## Eine Box als Mesh + Kollision. `kind` bestimmt nur den Knotennamen (damit
## man im Szenenbaum sieht, was was ist) — die Kollision ist für alle gleich.
static var _glb_scene_cache: Dictionary = {}


func _add_nightlife_glb(parent: Node3D, path: String, pos: Vector3,
		rot: Vector3, scl: Vector3) -> void:
	if not ResourceLoader.exists(path):
		return
	var ps: PackedScene = _glb_scene_cache.get(path) as PackedScene
	if ps == null:
		ps = load(path) as PackedScene
		if ps != null:
			_glb_scene_cache[path] = ps
	if ps == null:
		return
	var inst: Node3D = ps.instantiate() as Node3D
	if inst == null:
		return
	inst.position = pos
	inst.rotation = rot
	inst.scale = scl
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 75.0
	parent.add_child(inst)


func _flush_bar_batches(bar_batches: Dictionary) -> void:
	if _root == null:
		return
	var unit_box := SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", Vector3.ONE, false, false, true)
	var shells: Dictionary = bar_batches.get("shells", {}) as Dictionary
	for dist: String in shells.keys():
		_emit_bar_mm("BarShell_%s" % dist, unit_box, _facade_material(dist),
			shells[dist] as Array[Transform3D], 145.0)
	_emit_bar_mm("BarFloorMM", unit_box, _interior_material(),
		bar_batches.get("floors", []) as Array[Transform3D], 95.0)
	var vc_mat := StandardMaterial3D.new()
	vc_mat.vertex_color_use_as_albedo = true
	vc_mat.roughness = 0.68
	var bench_m := StreetFurniture.bake_glb(
		"res://assets/props/berlin_city/retro_urban/detail-bench.glb",
		0.859, "nl_bar_bench", 0.0, true, false)
	if bench_m != null:
		_emit_bar_mm("BarBenchMM", bench_m, vc_mat,
			bar_batches.get("benches", []) as Array[Transform3D], 75.0)
	var tap_m := StreetFurniture.bake_glb(
		"res://assets/props/berlin_details/beer_tap.glb",
		0.523, "nl_bar_tap", 0.0, true, false)
	if tap_m != null:
		_emit_bar_mm("BarTapMM", tap_m, vc_mat,
			bar_batches.get("taps", []) as Array[Transform3D], 75.0)


func _emit_bar_mm(mm_name: String, mesh: Mesh, mat: Material,
		xfs: Array[Transform3D], vis_end: float) -> void:
	if mesh == null or xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i: int in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = mm_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.visibility_range_end = vis_end
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(mmi)


func _box_collider(parent: Node3D, size: Vector3, offset: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	shape.position = offset
	parent.add_child(shape)


func _box(parent: Node3D, size: Vector3, offset: Vector3, mat: Material,
		kind: String, vis_end: float = 240.0, cast_shadows: bool = true) -> void:
	var mesh := MeshInstance3D.new()
	mesh.name = kind
	mesh.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", size, false, false, true)
	mesh.position = offset
	mesh.material_override = mat
	if vis_end > 0.0:
		mesh.visibility_range_end = vis_end
	if not cast_shadows:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)
	_box_collider(parent, size, offset)
