class_name TransitNetwork
extends Node3D
## U-Bahn-Netz aus echten Berliner Zugangsdaten (Roadmap 3.1).
##
## Datenquelle: `data/transit_stops.json`, erzeugt von
## `tools/build_transit_stops.py` aus den offenen VBB-Zugangsdaten
## (daten.berlin.de, CC BY 3.0 — Namensnennung siehe
## `ASSETS_LICENSE_MANIFEST.md`). 329 Punkte im 1500x1500-m-Weltfenster,
## Linien U2, U5, U8 und S5.
##
## Was hier NICHT erfunden wird: die Lage der Zugaenge. Jeder Punkt kommt aus
## dem Datensatz. Was abgeleitet wird und deshalb als Annahme markiert ist:
##
##   * Bahnsteigachse — der Datensatz hat je Station nur die Bahnsteig-
##     Endpunkte ("Bahnsteig Gleis 1/2"), keine Geometrie. Die Achse ist die
##     Verbindung der beiden Endpunkte, verlaengert um `PLATFORM_OVERHANG`.
##   * Tunnelroehre — ein Zylinder auf `TUNNEL_DEPTH` unter dem Bahnsteig. Der
##     echte Verlauf (Kurven, Kreuzungen, Betriebsgleise) steckt nicht in den
##     Daten.
##   * Schacht — senkrecht vom Zugang (Strasse) auf Tunnelhoehe.
##
## Warum ueberhaupt Tunnel: ohne sie ist "Berlin Underground" ein Spiel ohne
## Untergrund. Die Geometrie ist prozedural (Zylinder + Kisten, keine
## Fremd-Assets) und laesst sich in `Chunk`-Groesse zuschalten.
##
## Optional: `enabled = false` laesst die Stadt exakt wie vorher.

## Weltanker (muss zum Konverter passen): Alexanderplatz = Spielstart.
const ANCHOR_X: float = 12.0
const ANCHOR_Z: float = 26.0
## Bahnsteig-Tiefe (m). Echte Berliner Bahnsteige liegen 4-20 m tief; die
## `level`-Werte des Datensatzes (-1 bis -5 Geschosse) werden auf diesen
## Bereich abgebildet, damit man mit einem Sprung (0,81 m) nicht rauskommt.
const TUNNEL_DEPTH: float = 9.0
const DEPTH_PER_LEVEL: float = 2.0
## Tunnelradius (m). Zwei Gleise + Bahnsteigkante passen in 3,6 m.
const TUNNEL_RADIUS: float = 3.6
## Verlaengerung der Bahnsteigachse ueber die Endpunkte hinaus (m).
const PLATFORM_OVERHANG: float = 18.0
## Zugaenge weiter als das von einem Bahnsteig entfernt gelten nicht zu ihm.
const ACCESS_MAX_DISTANCE: float = 60.0
## Radius des Schachts (m).
const SHAFT_RADIUS: float = 1.1
## Stufenhoehe der Treppe (m) — `move_and_slide()` schafft 0,3 m sicher.
const STEP_HEIGHT: float = 0.3
## Laenge des Treppenlaufs (m) fuer die volle Tiefe.
const STAIR_RUN: float = 6.0
## Steigung des Zugangsgrabens (Hoehe / Laenge). 0,34 = 18,8 Grad, sicher unter
## `floor_max_angle` (45 Grad) — die Treppe ist rauf UND runter begehbar.
const RAMP_SLOPE: float = 0.34
## Halbe Breite des Grabens (m); die volle Breite ist 2 x 1,4 = 2,8 m.
const SHAFT_HALF_WIDTH: float = 1.4
const SHAFT_WIDTH: float = 2.8
## Sichtbare Stufen je Schacht im MultiMesh (30 = tiefster Schacht).
const SHAFT_STEP_SLOTS: int = 30
## Laengste Grabenwand: Podest (2,4 m) + groesster Lauf + 2 m Rand.
const MAX_SHAFT_RUN: float = 34.0
## Nur diese Arten bekommen einen sichtbaren Schacht.
const SHAFT_KINDS: Array[String] = ["access", "stairs", "escalator", "lift"]

signal network_built(platforms: int, tunnels: int, shafts: int)

## Datei mit den Zugangsdaten (leer = Standardpfad).
@export var data_path: String = "res://data/transit_stops.json"
## Aus-Schalter: ohne Daten bleibt die Stadt unveraendert.
@export var enabled: bool = true
## Tunnel als Kollision bauen (sonst nur sichtbar).
@export var build_visuals: bool = true
@export var build_collision: bool = true
## Aussparung in der Strassenkollision: Schacht + Treppenlauf werden der
## Chunk-Kollision gemeldet, damit dort kein Boden liegt. Ohne sie ist die
## Zugangstreppe von oben nicht erreichbar (der Boden deckt den Schacht zu).
@export var carve_ground: bool = true
## Fertige Rechtecke fuer die Bodenaussparung: {min: Vector2, max: Vector2}.
var carve_rects: Array[Rect2] = []

var platforms: Array[Dictionary] = []
## Oberirdische Zugaenge: {position: Vector2, kind: String, line: String}.
var shaft_positions: Array[Dictionary] = []
var tunnels: int = 0
var shafts: int = 0
## Messwerte fuer Tests/HUD.
var built_nodes: int = 0
## Zaehler fuer die sichtbaren Teile, die im MultiMesh landen.
var _built_visuals: int = 0
var _tunnels_visual: int = 0
var _platforms_visual: int = 0

var _root: Node3D = null
## Sichtbare Teile sammeln und ALS MULTIMESH bauen.
##
## Warum: 171 Schaechte x 34 Einzelmeshes (30 Stufen + 2 Waende + Kappe + Marke)
## waren 5 813 MeshInstance3D. Gemessen im Benchmark: 5 722 Draw Calls und
## 758 ms Szenenaufbau statt 128 Draw Calls / 138 ms. Als MultiMesh bleiben
## 3 Draw Calls fuer das ganze Netz, unabhaengig von der Schachtzahl.
var _step_xforms: Array[Transform3D] = []
var _wall_xforms: Array[Transform3D] = []
var _cap_xforms: Array[Transform3D] = []
## Bahnsteigdecks und Tunnelroehren je Linie: je EIN MultiMesh, damit die
## Linienfarbe erhalten bleibt (5 Linien = 5 statt 8x2 Draw Calls).
var _deck_xforms: Dictionary = {}
var _tube_xforms: Dictionary = {}
## Zaehler fuer eindeutige Node-Namen. Godot benennt gleichnamige Kinder in
## "@Stair@17" um; `find_children("Stair")` findet dann nur EINEN von dreissig
## (gemessen: 1 Stair-Body statt 30, der Spieler lief ueber die Treppe hinweg).
var _serial: int = 0


func _ready() -> void:
	set_physics_process(false)
	if enabled:
		build()


## Baut das Netz. Rueckgabe: Anzahl der sichtbaren Knoten (0 = keine Daten).
func build() -> int:
	_reset()
	var data: Dictionary = _load_data()
	if data.is_empty():
		push_warning("TransitNetwork: %s fehlt oder ist leer" % data_path)
		return 0
	_root = Node3D.new()
	_root.name = "TransitNetwork"
	add_child(_root)
	_build_platforms(data.get("stops", []))
	_build_shafts(data.get("stops", []))
	_build_multimeshes()
	# Aussparungen VOR dem Bau der Chunk-Kollision bekannt machen. Die Chunks
	# streamen nach, lesen die Liste also beim Anlegen.
	ChunkCollision.carve_rects = carve_rects
	network_built.emit(platforms.size(), tunnels, shafts)
	return built_nodes


func _reset() -> void:
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
	_root = null
	platforms.clear()
	shaft_positions.clear()
	carve_rects.clear()
	ChunkCollision.carve_rects = carve_rects
	_step_xforms.clear()
	_wall_xforms.clear()
	_cap_xforms.clear()
	_deck_xforms.clear()
	_tube_xforms.clear()
	_tunnels_visual = 0
	_platforms_visual = 0
	tunnels = 0
	shafts = 0
	built_nodes = 0
	_built_visuals = 0
	_tunnels_visual = 0
	_platforms_visual = 0
	_serial = 0


func _load_data() -> Dictionary:
	if not ResourceLoader.exists(data_path):
		return {}
	var file := FileAccess.open(data_path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


## Tiefe eines Punkts aus seinem `level` (Geschosse unter der Erde).
func depth_of(level: int) -> float:
	var steps: int = clampi(-level, 0, 6)
	if steps == 0:
		return 0.0
	return mini(TUNNEL_DEPTH, float(steps) * DEPTH_PER_LEVEL + 3.0)


# --------------------------------------------------------------- Bahnsteige
## Fasst "Bahnsteig Gleis 1/2" zweier Linien zu einer Station zusammen und baut
## daraus eine Achse. Der Datensatz liefert die Endpunkte der Bahnsteige.
func _build_platforms(stops: Array) -> void:
	# Gruppieren nach (Linie, Naehe): die Gleis-Punkte einer Station liegen
	# wenige Meter auseinander, verschiedene Stationen derselben Linie hunderte.
	var groups: Array = []
	for entry in stops:
		if not entry is Dictionary:
			continue
		var stop: Dictionary = entry
		if String(stop.get("kind", "")) != "platform":
			continue
		var pos := Vector2(float(stop.get("x", 0.0)), float(stop.get("z", 0.0)))
		var line: String = String(stop.get("line", ""))
		var placed: bool = false
		for group: Dictionary in groups:
			if String(group["line"]) != line:
				continue
			if (group["center"] as Vector2).distance_to(pos) > ACCESS_MAX_DISTANCE:
				continue
			(group["points"] as Array).append(pos)
			group["center"] = _average(group["points"])
			group["level"] = mini(int(group["level"]), int(stop.get("level", 0)))
			placed = true
			break
		if not placed:
			groups.append({
				"line": line,
				"points": [pos],
				"center": pos,
				"level": int(stop.get("level", 0)),
			})
	for group: Dictionary in groups:
		var level: int = int(group["level"])
		var depth: float = depth_of(level)
		if depth <= 0.0:
			continue
		var points: Array = group["points"]
		var center: Vector2 = group["center"]
		var axis := Vector2.RIGHT
		if points.size() >= 2:
			var first: Vector2 = points[0]
			var farthest: Vector2 = first
			for p: Vector2 in points:
				if p.distance_to(first) > farthest.distance_to(first):
					farthest = p
			if farthest.distance_to(first) > 4.0:
				axis = (farthest - first).normalized()
		var half_length: float = PLATFORM_OVERHANG
		for p: Vector2 in points:
			half_length = maxf(half_length, center.distance_to(p) + PLATFORM_OVERHANG * 0.5)
		var record := {
			"line": String(group["line"]),
			"level": level,
			"depth": depth,
			"center": center,
			"axis": axis,
			"a": center - axis * half_length,
			"b": center + axis * half_length,
			"half_length": half_length,
		}
		platforms.append(record)
		_build_platform_geometry(record)


func _average(points: Array) -> Vector2:
	var sum := Vector2.ZERO
	for p: Vector2 in points:
		sum += p
	return sum / maxf(float(points.size()), 1.0)


func _build_platform_geometry(record: Dictionary) -> void:
	var depth: float = float(record["depth"])
	var a: Vector2 = record["a"]
	var b: Vector2 = record["b"]
	var axis: Vector2 = record["axis"]
	var length: float = a.distance_to(b)
	var mid: Vector2 = (a + b) * 0.5
	var y: float = -depth
	var flat_angle: float = atan2(axis.y, axis.x)
	var line: String = String(record["line"])
	# Tunnelroehre und Bahnsteigdeck sammeln: je Linie ein MultiMesh. Zylinder
	# Achse ist Y, deshalb erst um 90 Grad um Z legen, dann die Achse
	# ausrichten; das Deck ist eine flache Box auf Tunnelhoehe.
	if build_visuals:
		var tube_basis := Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, -flat_angle)
		tunnels += 1
		var tube_list: Array = _tube_xforms.get(line, [])
		tube_list.append(Transform3D(tube_basis.scaled(Vector3(1.0, length, 1.0)),
			Vector3(mid.x, y - TUNNEL_RADIUS, mid.y)))
		_tube_xforms[line] = tube_list
		_tunnels_visual += 1
		var deck_basis := Basis(Vector3.UP, -flat_angle).scaled(
			Vector3(length, 1.0, 1.0))
		var deck_list: Array = _deck_xforms.get(line, [])
		deck_list.append(Transform3D(deck_basis,
			Vector3(mid.x, y - 0.175, mid.y)))
		_deck_xforms[line] = deck_list
		_platforms_visual += 1
	if not build_collision:
		return
	var body := StaticBody3D.new()
	body.name = "TunnelBody_%s" % String(record["line"])
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var shape_box := BoxShape3D.new()
	shape_box.size = Vector3(length, 0.4, TUNNEL_RADIUS * 2.4)
	shape.shape = shape_box
	body.add_child(shape)
	body.position = Vector3(mid.x, y - 0.2, mid.y)  # Boxoberkante = y
	body.rotation.y = -flat_angle
	_root.add_child(body)
	built_nodes += 1


# ------------------------------------------------------------------ Schaechte
## Senkrechter Schacht von jedem oberirdischen Zugang auf Tunnelhoehe: das ist
## der Anschluss zwischen Strasse (y = 0) und Netz (y = -Tiefe).
func _build_shafts(stops: Array) -> void:
	for entry in stops:
		if not entry is Dictionary:
			continue
		var stop: Dictionary = entry
		var kind: String = String(stop.get("kind", ""))
		if not SHAFT_KINDS.has(kind):
			continue
		if int(stop.get("level", 0)) < 0:
			continue  # schon unter der Erde
		var x: float = float(stop.get("x", 0.0))
		var z: float = float(stop.get("z", 0.0))
		# Tiefe des naechsten Bahnsteigs dieser Linie (sonst Standardtiefe).
		var depth: float = TUNNEL_DEPTH
		var line: String = String(stop.get("line", ""))
		var best: float = ACCESS_MAX_DISTANCE
		for record: Dictionary in platforms:
			if line != "" and String(record["line"]) != line:
				continue
			var center: Vector2 = record["center"]
			var d: float = center.distance_to(Vector2(x, z))
			if d < best:
				best = d
				depth = float(record["depth"])
		_build_shaft_geometry(x, z, depth, kind, line)
		shafts += 1
		shaft_positions.append({
			"position": Vector2(x, z), "kind": kind, "line": line, "depth": depth,
		})


## Zugang als offener Treppengraben: von der Strasse geht ein Lauf schraeg
## hinunter auf Bahnsteigniveau, dann ein Podest.
##
## Fruehere Fassungen waren nicht begehbar: erst eine Roehre ohne Kollision,
## dann 30 einzelne Stufen-Bodies (33 Bodies pro Schacht, 5643 insgesamt — Jolt
## lief ins 10 240er-Limit, danach hatte der Spieler in der Naehe GAR keine
## Kollision mehr), zuletzt eine senkrechte Roehre, in die man nur faellt.
## Jetzt: EIN StaticBody pro Schacht mit Rampe, Podest, zwei Waenden und
## Stirnwand — und die Strassenkollision wird ueber `carve_rects` ausgespart,
## sonst deckt die Bodenplatte den Graben zu.
func _build_shaft_geometry(x: float, z: float, depth: float, kind: String,
		line: String) -> void:
	var run: float = maxf(depth / RAMP_SLOPE, 4.0)
	var steps: int = int(ceil(depth / STEP_HEIGHT))
	var entrance_x: float = SHAFT_HALF_WIDTH + 0.6
	var landing_len: float = 2.4
	var end_x: float = entrance_x + run + landing_len
	# --- Aussparung in der Strassenkollision ---------------------------------
	# Sie beginnt EXAKT an der Oberkante der Rampe: sonst liegt zwischen
	# Buergersteig und Rampenanfang ein Loch ohne Boden.
	if carve_ground:
		carve_rects.append(Rect2(
			Vector2(x + entrance_x, z - SHAFT_HALF_WIDTH),
			Vector2(end_x - entrance_x + 0.4, SHAFT_HALF_WIDTH * 2.0)))
	# --- Sichtbare Geometrie -------------------------------------------------
	if build_visuals:
		var step_len: float = run / float(maxi(steps, 1))
		for i in steps:
			_step_xforms.append(Transform3D(Basis.IDENTITY,
				Vector3(x + entrance_x + step_len * (float(i) + 0.5),
					-depth * (float(i) + 0.5) / float(maxi(steps, 1)), z)))
		# Grabenwaende links und rechts.
		for side: float in [-1.0, 1.0]:
			_wall_xforms.append(Transform3D(Basis.IDENTITY,
				Vector3(x + (end_x + SHAFT_HALF_WIDTH) * 0.5, -depth * 0.5,
					z + side * (SHAFT_HALF_WIDTH + 0.15))))
		# Markierung auf der Strasse: sonst findet man den Zugang nicht.
		_cap_xforms.append(Transform3D(Basis.IDENTITY,
			Vector3(x + entrance_x - 1.2, 0.05, z)))
		_built_visuals += steps + 3
	if not build_collision:
		return
	# --- Kollision: EIN StaticBody pro Schacht -------------------------------
	var body := StaticBody3D.new()
	_serial += 1
	body.name = "ShaftBody_%d" % _serial
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = Vector3(x, 0.0, z)
	# a) Rampe: die Oberkante ist eine Gerade von der Strasse (0) bis auf
	#    Bahnsteigniveau (-depth). `RAMP_SLOPE` 0,34 entspricht 18,8 Grad — weit
	#    unter `floor_max_angle` (45 Grad), also rauf UND runter begehbar.
	var sy: float = 0.0
	var ey: float = -depth
	var theta: float = atan2(ey - sy, run)
	var chord: float = sqrt(run * run + depth * depth) + 0.6
	var mid := Vector2(entrance_x + run * 0.5, (sy + ey) * 0.5)
	# Schraege Flaeche um 0,2 m entlang der Flaechennormale nach unten schieben,
	# damit die OBERKANTE der Box auf der Geraden liegt.
	var normal := Vector2(-sin(theta), cos(theta))
	var ramp := CollisionShape3D.new()
	var ramp_box := BoxShape3D.new()
	ramp_box.size = Vector3(chord, 0.4, SHAFT_WIDTH)
	ramp.shape = ramp_box
	ramp.position = Vector3(mid.x - normal.x * 0.2, mid.y - normal.y * 0.2, 0.0)
	ramp.rotation.z = theta
	body.add_child(ramp)
	# b) Podest am Fuss des Laufs, Oberkante exakt auf Bahnsteigniveau.
	var landing_shape := CollisionShape3D.new()
	var landing_box := BoxShape3D.new()
	landing_box.size = Vector3(landing_len + 0.6, 0.4, SHAFT_WIDTH)
	landing_shape.shape = landing_box
	landing_shape.position = Vector3(entrance_x + run + landing_len * 0.5, -depth - 0.2, 0.0)
	body.add_child(landing_shape)
	# c) Zwei Waenden links und rechts (mit leichtem Ueberlapp nach oben, damit
	#    man nicht ueber die Kante in den Graben faellt).
	for side: float in [-1.0, 1.0]:
		var wall := CollisionShape3D.new()
		var wall_box := BoxShape3D.new()
		wall_box.size = Vector3(end_x + SHAFT_HALF_WIDTH, depth + 1.2, 0.3)
		wall.shape = wall_box
		wall.position = Vector3((end_x + SHAFT_HALF_WIDTH) * 0.5, -depth * 0.5 + 0.6,
			side * (SHAFT_HALF_WIDTH + 0.15))
		body.add_child(wall)
	# d) Stirnwand am Ende des Podests.
	var end_wall := CollisionShape3D.new()
	var end_box := BoxShape3D.new()
	end_box.size = Vector3(0.4, depth + 1.2, SHAFT_WIDTH + 0.6)
	end_wall.shape = end_box
	end_wall.position = Vector3(end_x + 0.4, -depth * 0.5 + 0.6, 0.0)
	body.add_child(end_wall)
	_root.add_child(body)
	built_nodes += 1


## Baut die gesammelten Treppen/Waende/Kappen als je EIN MultiMesh.
## 3 Draw Calls fuer 171 Zugaege statt 5 813 MeshInstance3D.
func _build_multimeshes() -> void:

	# Eine gemeinsame Stufenbreite fuer alle Schaechte: die Tiefen sind
	# 5 bzw. 9 m, die Stufenzahl 17 bzw. 30. Mit fester Breite ueberlappt die
	# Sicht leicht — das schadet nicht, spart aber eine zweite MultiMesh.
	_add_multimesh("StairSteps", _step_xforms,
		_box_mesh(Vector3(STAIR_RUN / float(SHAFT_STEP_SLOTS) + 0.03, 0.24,
			SHAFT_WIDTH)), Color(0.34, 0.34, 0.36))
	_add_multimesh("ShaftWalls", _wall_xforms,
		_box_mesh(Vector3(MAX_SHAFT_RUN, TUNNEL_DEPTH + 0.6, 0.3)), Color(0.26, 0.26, 0.28))
	_add_multimesh("AccessMarks", _cap_xforms,
		_box_mesh(Vector3(2.0, 0.10, 2.2)), Color(0.95, 0.78, 0.10))
	# Tunnel und Decks: je Linie ein MultiMesh mit der Linienfarbe.
	var tube_mesh := CylinderMesh.new()
	tube_mesh.top_radius = TUNNEL_RADIUS
	tube_mesh.bottom_radius = TUNNEL_RADIUS
	tube_mesh.height = 1.0
	tube_mesh.radial_segments = 12
	tube_mesh.rings = 1
	var deck_mesh := BoxMesh.new()
	deck_mesh.size = Vector3(1.0, 0.35, TUNNEL_RADIUS * 1.4)
	for line: String in _tube_xforms:
		_add_multimesh("Tunnel_%s" % line, _tube_xforms[line], tube_mesh,
			_line_color(line))
	for line: String in _deck_xforms:
		_add_multimesh("Platform_%s" % line, _deck_xforms[line], deck_mesh,
			Color(0.62, 0.62, 0.60))
	built_nodes += _built_visuals + _tunnels_visual + _platforms_visual
	_step_xforms.clear()
	_wall_xforms.clear()
	_cap_xforms.clear()
	_deck_xforms.clear()
	_tube_xforms.clear()
	_tunnels_visual = 0
	_platforms_visual = 0


static func _box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _add_multimesh(label: String, xforms: Array, mesh: Mesh,
		color: Color) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i] as Transform3D)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = label
	mmi.multimesh = mm
	mmi.material_override = _mat(color)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(mmi)


static func _line_color(line: String) -> Color:
	match line:
		"U1":
			return Color(0.51, 0.72, 0.35)
		"U2":
			return Color(0.85, 0.20, 0.20)
		"U5":
			return Color(0.56, 0.36, 0.20)
		"U8":
			return Color(0.15, 0.40, 0.75)
		"S5":
			return Color(0.35, 0.45, 0.60)
		_:
			return Color(0.45, 0.45, 0.47)


static var _mats: Dictionary = {}


static func _mat(color: Color) -> StandardMaterial3D:
	if _mats.has(color):
		return _mats[color] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	_mats[color] = mat
	return mat


# ------------------------------------------------------------------- Abfragen
## Naechster oberirdischer Zugang zu einer Weltposition, oder {}.
## `position` ist die Weltkoordinate des Schachts (auf Strassenhoehe).
func nearest_access(pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = INF
	var here := Vector2(pos.x, pos.z)
	for entry: Dictionary in shaft_positions:
		var d: float = (entry["position"] as Vector2).distance_to(here)
		if d < best_d:
			best_d = d
			best = entry
	return best


## Naechster Bahnsteig (fuer Anzeigen und Tests).
func nearest_platform(pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = INF
	var here := Vector2(pos.x, pos.z)
	for record: Dictionary in platforms:
		var d: float = (record["center"] as Vector2).distance_to(here)
		if d < best_d:
			best_d = d
			best = record
	return best
