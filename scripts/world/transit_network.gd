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

const TransitNetworkShaftBuilder := preload("res://scripts/world/transit_network_shaft_builder.gd")

## Der Weltanker steht in `tools/build_transit_stops.py` (ANCHOR_X/ANCHOR_Z) und
## MUSS zu `WorldBuilder.player_spawn()` passen — die Projektion passiert beim
## Bau der Datendatei, nicht zur Laufzeit. Hier standen die beiden Werte
## zusaetzlich als tote Kopie; eine Aenderung an der einen Stelle waere still
## wirkungslos geblieben. `test_transit_stops_anker_passt_zum_spawn` prueft
## den Konverter gegen den Spawn.
## Bahnsteig-Tiefe (m). Echte Berliner Bahnsteige liegen 4-20 m tief; die
## `level`-Werte des Datensatzes (-1 bis -5 Geschosse) werden auf diesen
## Bereich abgebildet, damit man mit einem Sprung (0,81 m) nicht rauskommt.
const TUNNEL_DEPTH: float = TransitNetworkVisualBuilder.TUNNEL_DEPTH
const DEPTH_PER_LEVEL: float = 2.0
## Tunnelradius (m). Zwei Gleise + Bahnsteigkante passen in 3,6 m.
const TUNNEL_RADIUS: float = TransitNetworkVisualBuilder.TUNNEL_RADIUS
## Verlaengerung der Bahnsteigachse ueber die Endpunkte hinaus (m).
const PLATFORM_OVERHANG: float = 18.0
## Zugaenge weiter als das von einem Bahnsteig entfernt gelten nicht zu ihm.
##
## `ACCESS_MAX_DISTANCE` ist die ZUORDNUNG (welcher Bahnsteig gehoert zu
## diesem Zugang), `GANG_MAX_LENGTH` ist die BAUBARKEIT. Die beiden duerfen
## nicht derselbe Wert sein — genau das war der Fehler.
##
## Der Wert war 60 m und stammte aus der 1,5-km-Welt, in der alles dicht lag.
## Bei 1:1 ist er zu eng: gemessen liegen von den 208 Zugängen im Startradius
## nur **25** innerhalb von 60 m (12 %), 86 innerhalb von 120 m, Median 270 m.
## Berliner U-Bahn-Zugaenge stehen tatsaechlich mehrere Haeuserbloecke vom
## Bahnsteig entfernt.
##
## Ein 60-m-Gang ist aber auch das Ende der Sinnhaftigkeit: ein Gang ist
## begehbar, hat Waende und Decke und verlaesst den Schacht seitlich. Bei 500 m
## (dem ersten Reparaturversuch) entstand ein **312 m langer, 43 Grad schraeger
## Tunnel** quer durch den Stadtteil — gemessen, und im Begehbarkeitstest kam
## der Koerper 3,8 m weit, weil Wand und Boden auf der ganzen Laenge stehen.
## Deshalb: Zuordnung 500 m (damit ein Zugang ueberhaupt seinen Bahnsteig
## findet), Gangbau nur bis 120 m.
const ACCESS_MAX_DISTANCE: float = 500.0
## Gleis-Mitten bis zu diesem Radius gehoeren zur selben Station (m).
const GROUP_RADIUS: float = 20.0
## Laengste so gebaute Bahnsteigachse. Real sind Berliner Bahnsteige 80-160 m;
## der Datensatz liefert (belegt) nur MITTEN, keine Endpunkte. Die Achse wird
## deshalb angenommen und ist hier als Annahme begrenzt.
const PLATFORM_AXIS_MAX: float = 120.0
## Radius des Schachts (m).
const SHAFT_RADIUS: float = 1.1
## Stufenhoehe der Treppe (m) — `move_and_slide()` schafft 0,3 m sicher.
const STEP_HEIGHT: float = 0.3
## Laenge des Treppenlaufs (m) fuer die volle Tiefe.
const STAIR_RUN: float = TransitNetworkVisualBuilder.STAIR_RUN
## Steigung des Zugangsgrabens (Hoehe / Laenge). 0,34 = 18,8 Grad, sicher unter
## `floor_max_angle` (45 Grad) — die Treppe ist rauf UND runter begehbar.
const RAMP_SLOPE: float = 0.34
## Halbe Breite des Grabens (m); die volle Breite ist 2 x 1,4 = 2,8 m.
const SHAFT_HALF_WIDTH: float = 1.4
const SHAFT_WIDTH: float = TransitNetworkVisualBuilder.SHAFT_WIDTH
## Breite und Hoehe der Verbindungsgaenge Schacht -> Bahnsteig (m).
const GANG_WIDTH: float = TransitNetworkVisualBuilder.GANG_WIDTH
const GANG_HEIGHT: float = TransitNetworkVisualBuilder.GANG_HEIGHT
## Zusaetzliche Breite je Seite am Rampenfuss (Trichter zum Wenden).
const GANG_FUNNEL: float = TransitNetworkVisualBuilder.GANG_FUNNEL
## Der Gang liegt um diesen Betrag hoeher als der Boden: sonst bildet seine
## Unterkante eine 40-cm-Stufe am Rampenende.
## Wie viele Schilder gleichzeitig sichtbar sind. Jedes Label3D ist ein
## eigener Draw Call; 171 Schilder ueber die ganze Stadt waeren 171 Draw Calls
## fuer Text, den man aus der Ferne nicht liest.
const SIGN_POOL: int = 12
## Ab dieser Entfernung verschwindet ein Schild (Meter).
const SIGN_RANGE: float = 28.0

## Laenge der offenen Muendung (ohne Waende/Decke) am Schachtende.
const GANG_MOUTH: float = 4.0
## Laengste Verbindung Podest -> Bahnsteigachse (m).
##
## Das ist die BAUGARENZE und bewusst nicht `ACCESS_MAX_DISTANCE`: die beiden
## beantworten verschiedene Fragen. `ACCESS_MAX_DISTANCE` sagt, welcher
## Bahnsteig zu einem Zugang gehoert; `GANG_MAX_LENGTH` sagt, ob sich der
## Anschluss ueberhaupt bauen laesst.
##
## Gemessen bei 1:1 (208 Zugaenge im Startradius): mit 45 m bekommen 25 einen
## Gang, das ist zu wenig — der Median-Abstand zum eigenen Bahnsteig ist
## 270 m, weil Berliner Zugangsstellen tatsaechlich Haeuserbloecke entfernt
## stehen. Mit 500 m (erstem Reparaturversuch) entstand ein 312 m langer,
## 43 Grad schraeger Tunnel quer durch den Stadtteil; im Begehbarkeitstest
## kam der Koerper 3,8 m weit, weil Boden und Waende auf der ganzen Laenge
## stehen. 120 m ist der Kompromiss: ein halber Haeuserblock, **90 von 208**
## Zugaengen haengen damit am Netz.
const GANG_MAX_LENGTH: float = 120.0
## Sichtbare Stufen je Schacht im MultiMesh (30 = tiefster Schacht).
const SHAFT_STEP_SLOTS: int = TransitNetworkVisualBuilder.SHAFT_STEP_SLOTS
## Laengste Grabenwand: Podest (2,4 m) + groesster Lauf + 2 m Rand.
const MAX_SHAFT_RUN: float = TransitNetworkVisualBuilder.MAX_SHAFT_RUN
## Nur diese Arten bekommen einen sichtbaren Schacht.
const SHAFT_KINDS: Array[String] = ["access", "stairs", "escalator", "lift"]
## Wie weit um den Spieler Schaechte gebaut werden (m).
##
## Bei 1,5 km Welt waren es 329 Zugaenge, alle im Blickfeld. Bei 1:1 sind es
## **8 024** im Stadtgebiet: Berlin-Mitte allein hat 167 im Startchunk. Jeder
## Schacht ist ein StaticBody UND eine Aussparung im Boden — zusammen sprengt
## das das Jolt-Limit von 10 240 Bodies und zerlegt den Boden in Splitter
## (gemessen 159 Bodenboxen je Chunk statt 40).
##
## Gebaut wird deshalb nur, was der Spieler zu Fuss erreichen kann; der Rest
## entsteht beim Naeherkommen nach (`ensure_around`). Die Daten bleiben
## vollstaendig — 13 027 Zugaenge statt 329.
const BUILD_RADIUS: float = 900.0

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
## Zaehler fuer Tests/HUD: Zugaenge ohne Verbindungsgang (zu weit entfernt).
var shaft_without_gang: int = 0
## Fertige Verbindungsgaenge Schacht -> Bahnsteig.
var gang_count: int = 0
## Beschilderung je Zugang: {position, text, kind, line}.
var signs: Array[Dictionary] = []
## Gangmuendung je Zugang, PRO SCHACHT indexiert (leer = kein Gang).
## Frueher eine separate Liste — die lief gegen `shaft_positions` auseinander,
## weil nicht jeder Zugang eine M16nde bekommt (gemessen: Ziel 1412 m weg).
var gang_targets: Array[Vector2] = []
## Die Wegpunkte jedes Gangs, parallel zu `gang_targets`: [foot, ziel] fuer
## einen geraden Gang, [foot, knick, ziel] fuer einen geknickten. Der Test
## braucht das, um zu erkennen, ob ein Knick in der gebauten Kachel liegt.
var gang_legs: Array[Array] = []
## Route der zuletzt gebauten Verbindung — `_connect_shaft_to_platform` gibt
## nur den Endpunkt zurueck, der Aufrufer braucht aber alle Wegpunkte.
var _last_route: Array[Vector2] = []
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
var _escalator_xforms: Array[Transform3D] = []
var _lift_xforms: Array[Transform3D] = []
var _wall_xforms: Array[Transform3D] = []
var _cap_xforms: Array[Transform3D] = []
## Verbindungsgaenge: eigene Boxgroesse je Gang, deshalb je ein MultiMesh
## (nie mehr als eine Handvoll Groessen — hier reicht eine Liste).
var _gang_xforms: Array[Transform3D] = []
var _gang_sizes: Array[Vector3] = []
## Container der Beschilderung (wird mit dem Netz verworfen).
var _signs_root: Node3D = null
## Die Labels des Pools, der Reihe nach neu belegt.
var _sign_labels: Array[Label3D] = []
## Bahnsteigdecks und Tunnelroehren je Linie: je EIN MultiMesh, damit die
## Linienfarbe erhalten bleibt (5 Linien = 5 statt 8x2 Draw Calls).
var _deck_xforms: Dictionary = {}
var _tube_xforms: Dictionary = {}
## Zaehler fuer eindeutige Node-Namen. Godot benennt gleichnamige Kinder in
## "@Stair@17" um; `find_children("Stair")` findet dann nur EINEN von dreissig
## (gemessen: 1 Stair-Body statt 30, der Spieler lief ueber die Treppe hinweg).
var _serial: int = 0
## Alle Zugaenge aus den Daten — `build()` baut daraus nur die im Radius,
## `ensure_around()` den Rest beim Naeherkommen.
var _all_stops: Array = []
## Bereits gebaute Schaechte (Positionsschluessel, s. `_build_shafts`).
var _built_keys: Dictionary = {}
## ALLE Zugangspositionen im Bauradius, VOR dem Bau eingesammelt.
##
## Die Gangpruefung braucht sie vollstaendig: `shaft_positions` wird erst
## NACH `_build_shaft_geometry` gefuellt, ein Gang konnte also nur die
## vorher gebauten Schaechte sehen. Gemessen (2026-12-01) lief der Gang von
## Schacht 43 durch Schacht 161 (25,3 m entfernt, dort gebaut), und der
## Koerper blieb an dessen Podeststirnwand nach 23,1 m stehen.
var _all_shafts: Array[Vector2] = []


func _ready() -> void:
	set_process(false)
	if enabled:
		build()
		# Schilder nur nachfuehren, wenn es welche gibt.
		set_process(not signs.is_empty())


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
	_all_stops = data.get("stops", [])
	_build_platforms(_all_stops)
	# Nur der Startradius. Bei 1:1 sind es 8 024 Zugaenge im Stadtgebiet —
	# alle auf einmal sprengt das Jolt-Limit (s. BUILD_RADIUS).
	var spawn: Vector3 = WorldBuilder.player_spawn()
	_build_shafts(_all_stops, Vector2(spawn.x, spawn.z))
	_build_signs()
	_build_multimeshes()
	# Aussparungen VOR dem Bau der Chunk-Kollision bekannt machen. Die Chunks
	# streamen nach, lesen die Liste also beim Anlegen.
	ChunkCollision.set_carve_rects(carve_rects)
	network_built.emit(platforms.size(), tunnels, shafts)
	return built_nodes


func _reset() -> void:
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
	_root = null
	platforms.clear()
	shaft_positions.clear()
	carve_rects.clear()
	_built_keys.clear()
	_all_shafts.clear()
	_all_stops.clear()
	ChunkCollision.set_carve_rects(carve_rects)
	signs.clear()
	_sign_labels.clear()
	_signs_root = null
	_step_xforms.clear()
	_escalator_xforms.clear()
	_lift_xforms.clear()
	_gang_xforms.clear()
	_gang_sizes.clear()
	_wall_xforms.clear()
	_cap_xforms.clear()
	_deck_xforms.clear()
	_tube_xforms.clear()
	_tunnels_visual = 0
	_platforms_visual = 0
	tunnels = 0
	shafts = 0
	gang_count = 0
	shaft_without_gang = 0
	gang_targets.clear()
	gang_legs.clear()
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
			# Gleismitten einer Station liegen < 20 m auseinander, verschiedene
			# Stationen derselben Linie hunderte. Der alte Wert
			# `ACCESS_MAX_DISTANCE` (60 m) verschmolz Stationen, die 60 m
			# auseinander liegen, zu EINER Achse (gemessen: "U2 Bahnsteig"
			# mit 1175 m Spanne).
			if (group["center"] as Vector2).distance_to(pos) > GROUP_RADIUS:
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
		# ANNAHME: 120 m Bahnsteig, mittig zur Gleismitte. Frueher wurde die
		# Achse aus dem Abstand der Gleispunkte berechnet — die sind aber
		# Bahnsteig-MITTEN, und bei zwei Stationen 1175 m auseinander entstand
		# eine 1175-m-Achse quer durch Berlin.
		var half_length: float = PLATFORM_AXIS_MAX * 0.5
		for p: Vector2 in points:
			# Bahnsteig muss die eigene Gleismitte abdecken, mindestens aber
			# die Standardlaenge.
			half_length = maxf(half_length, center.distance_to(p) + PLATFORM_OVERHANG)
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
## Baut fehlende Schaechte rund um `center` nach. Wird vom Spiel pro Frame
## aufgerufen; die Liste der bereits gebauten Punkte haelt die Arbeit klein.
func ensure_around(center: Vector3) -> int:
	if _all_stops.is_empty():
		return 0
	return _build_shafts(_all_stops, Vector2(center.x, center.z), true)


func _build_shafts(stops: Array, center: Vector2 = Vector2.INF,
		only_new: bool = false) -> int:
	var built: int = 0
	# Erst ALLE Zugaenge im Radius sammeln, dann bauen. Die Gangpruefung
	# braucht die vollstaendige Liste, sonst sieht sie nur die schon
	# gebauten Schaechte (s. `_all_shafts`).
	if not only_new:
		_all_shafts.clear()
		for entry in stops:
			if not entry is Dictionary:
				continue
			var stop: Dictionary = entry
			if not SHAFT_KINDS.has(String(stop.get("kind", ""))):
				continue
			if int(stop.get("level", 0)) < 0:
				continue
			var px: float = float(stop.get("x", 0.0))
			var pz: float = float(stop.get("z", 0.0))
			if center != Vector2.INF and Vector2(px, pz).distance_to(center) > BUILD_RADIUS:
				continue
			_all_shafts.append(Vector2(px, pz))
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
		# Nur im Bauradius um den Spieler — sonst 8 024 Schaechte auf einmal.
		if center != Vector2.INF and Vector2(x, z).distance_to(center) > BUILD_RADIUS:
			continue
		# Schon gebaut? Der Schluessel ist die Position, nicht die ID: der
		# Datensatz enthaelt denselben Zugang teils mehrfach (79 Duplikate).
		var key := Vector2i(roundi(x), roundi(z))
		if only_new and _built_keys.has(key):
			continue
		_built_keys[key] = true
		# Tiefe des naechsten Bahnsteigs dieser Linie (sonst Standardtiefe).
		var depth: float = TUNNEL_DEPTH
		var line: String = String(stop.get("line", ""))
		# Der Bahnsteig, zu dem dieser Zugang gehoert: seine Achse braucht der
		# Verbindungsgang. Ohne Achse bleibt `target` leer und der Zugang endet
		# wie bisher auf einem Podest ohne Anschluss.
		#
		# Gewaehlt wird der NAECHSTE ERREICHBARE Bahnsteig, nicht der naechste.
		# Der Unterschied ist gross: die Achse ist 120 m lang und liegt mittig
		# zur Gleismitte, der naechste Punkt darauf also oft seitlich hinter dem
		# Zugang — dort ist kein Gang baubar, waehrend ein 30 m weiterer
		# Bahnsteig derselben Linie eine gerade Verbindung erlaubt. Gemessen im
		# Modell (2026-12-01): 23 -> 30 Gaenge allein durch diese Wahl.
		var target: Dictionary = {}
		var candidates: Array[Dictionary] = []
		# Zugaenge ohne Linienangabe (`kind` access/stairs) gibt es haeufig —
		# 111 der 329 Punkte. Sie wurden vorher GAR nicht verbunden, weil die
		# Schleife sie mit `line != ""` ausschloss (gemessen: 0 Gaenge bei 171
		# Schaechten). Ohne Linie zaehlt nur die Naehe.
		for record: Dictionary in platforms:
			if line != "" and String(record["line"]) != line:
				continue
			var target_center: Vector2 = record["center"]
			if target_center.distance_to(Vector2(x, z)) < ACCESS_MAX_DISTANCE:
				candidates.append(record)
		candidates.sort_custom(func(p1: Dictionary, p2: Dictionary) -> bool:
			return (p1["center"] as Vector2).distance_to(Vector2(x, z)) \
				< (p2["center"] as Vector2).distance_to(Vector2(x, z)))
		# Die Tiefe kommt vom gewaehlten Bahnsteig: ein 5 m tiefer Zugang
		# braucht eine 14,7-m-Rampe, ein 9 m tiefer eine 26,5-m. Mit der festen
		# Standardtiefe 9,0 sass die Rampe bei flachen Stationen zu lang und der
		# Rampenfuss zu weit vom Bahnsteig weg (gemessen im Modell: Variante
		# "echte Tiefe" aendert die Zahl der baubaren Gaenge nicht, macht die
		# Gaenge aber kuerzer und die Geometrie ehrlich).
		# Der Reihe nach probieren, bis einer baubar ist. Gebaut wird nur EINMAL:
		# `_build_shaft_geometry` legt den Koerper an, eine Fehlprobe darf das
		# nicht. Deshalb wird die Route vorher geprueft und der Koerper erst mit
		# dem Bahnsteig gebaut, der tatsaechlich passt.
		var reached: Vector2 = Vector2.INF
		_last_route = []
		# GENAU EINMAL bauen. `_build_shaft_geometry` legt den Koerper an, bevor
		# der Gang geprueft wird — ein zweiter Aufruf im Fallback haengt einen
		# zweiten Koerper an denselben Zugang. Gemessen (2026-12-01): 519 statt
		# 510 Bodies und 219 statt 208 Aussparungen, weil 11 Zugaenge doppelt
		# gebaut wurden, deren Bahnsteig im Vorfilter passte, im Bau aber nicht.
		var gebaut: bool = false
		for cand: Dictionary in candidates:
			var cand_depth: float = float(cand["depth"])
			var cand_run: float = maxf(cand_depth / RAMP_SLOPE, 4.0)
			var cand_foot := Vector2(x + SHAFT_HALF_WIDTH + 0.6 + cand_run + 2.4, z)
			if _shortest_gang_route(cand_foot, cand["a"], cand["b"], x, z,
					SHAFT_HALF_WIDTH + 0.6 + cand_run + 2.4).size() < 2:
				continue
			target = cand
			depth = cand_depth
			reached = _build_shaft_geometry(x, z, depth, kind, line, target)
			gebaut = true
			break
		if not gebaut:
			# Kein Bahnsteig in Reichweite ODER keiner davon erreichbar: der
			# Zugang wird trotzdem gebaut, sonst fehlt der Abstieg ganz. Er en-
			# det dann auf einem Podest ohne Gang.
			reached = _build_shaft_geometry(x, z, depth, kind, line, {})
		gang_targets.append(reached)
		gang_legs.append(_last_route.duplicate())
		shafts += 1
		built += 1
		shaft_positions.append({
			"position": Vector2(x, z), "kind": kind, "line": line, "depth": depth,
			"platform": _platform_label(target),
		})
	return built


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
		line: String, target: Dictionary = {}) -> Vector2:
	return TransitNetworkShaftBuilder.build_shaft_geometry(
		self, x, z, depth, kind, line, target)


## Belegt ein fremder Zugang diesen Punkt? (Rampe + Podest + Stirnwand)
##
## Der Zugang belegt einen durchgehenden Streifen von seiner Rueckwand bis zur
## Stirnwand:

##   x: op.x - SHAFT_HALF_WIDTH .. op.x + end_x + 0,6
##   z: op.y +- SHAFT_HALF_WIDTH
##
## Die Rampe liegt zwar schraeg, aber ihre Seitenwaende stehen senkrecht und
## reichen bis Strassenniveau. Gemessen (2026-12-01) kreuzte der Gang von
## Schacht 162 die Rampe von Schacht 44, und der Koerper blieb bei y = -1,84
## auf der Rampe stehen, obwohl die Rampe selbst in Ordnung war.
##
## `self_pos` ist der eigene Zugang — er zaehlt nicht als Hindernis.
func _point_blocked(p: Vector2, self_pos: Vector2) -> bool:
	var gang_half: float = (GANG_WIDTH + GANG_FUNNEL * 2.0) * 0.5
	for op: Vector2 in _all_shafts:
		if op.distance_to(self_pos) < 0.5:
			continue
		# Der fremde Zugang wird mit der Standardtiefe gerechnet; die eigene
		# Laenge steht nicht in `_all_shafts` (bewusst: die haengt vom
		# gewaehlten Bahnsteig ab, den es beim Einsammeln noch nicht gibt).
		var other_end: float = SHAFT_HALF_WIDTH + 0.6 \
			+ maxf(TUNNEL_DEPTH / RAMP_SLOPE, 4.0) + 2.4
		if p.x > op.x - SHAFT_HALF_WIDTH - gang_half \
				and p.x < op.x + other_end + 0.6 + gang_half \
				and p.y > op.y - SHAFT_HALF_WIDTH - gang_half \
				and p.y < op.y + SHAFT_HALF_WIDTH + gang_half:
			return true
	return false


## Kuerzeste zulaessige Verbindung vom Rampenfuss (`foot`) zur Bahnsteigachse
## `a..b`. Rueckgabe: [foot, ...knick..., ziel] oder [] wenn keine existiert.
##
## Erlaubt sind zwei Formen:
##  * gerade (bisher): foot -> naechster Punkt auf der Achse, nach +x
##  * mit EINEM Knick: foot -> Knick -> Achse. Der Knick liegt hinter der
##    eigenen Stirnwand (`end_x + versatz`) und wird im Ring um 24 Winkel x
##    3 Abstaende gesucht. Damit laesst sich der eigene Graben umrunden, wenn
##    der Bahnsteig seitlich oder hinter dem Zugang liegt.
##
## Gesucht wird die kuerzeste Variante, die `GANG_MAX_LENGTH` nicht
## ueberschreitet und keinen fremden Zugang schneidet.
func _shortest_gang_route(foot: Vector2, a: Vector2, b: Vector2, x: float,
		z: float, end_x: float) -> Array[Vector2]:
	var self_pos := Vector2(x, z)
	var best: Array[Vector2] = []
	var best_len: float = INF
	# --- gerade -------------------------------------------------------------
	var straight: Vector2 = Geometry2D.get_closest_point_to_segment(foot, a, b)
	if straight.x >= foot.x - 0.01:
		var len_s: float = foot.distance_to(straight)
		if len_s >= 1.0 and len_s <= GANG_MAX_LENGTH \
				and _route_free(foot, straight, self_pos):
			best = [foot, straight]
			best_len = len_s
	# --- mit einem Knick ----------------------------------------------------
	# Der Knick muss hinter der Stirnwand liegen, sonst schneidet der zweite
	# Schenkel den eigenen Graben.
	for i in 24:
		var ang: float = TAU * float(i) / 24.0
		var dir := Vector2(cos(ang), sin(ang))
		for extra: float in [1.5, 5.0, 10.0]:
			var knee: Vector2 = Vector2(x + end_x + extra, z) + dir * extra
			var len_1: float = foot.distance_to(knee)
			if len_1 < 0.5 or len_1 >= best_len:
				continue
			var hit: Vector2 = Geometry2D.get_closest_point_to_segment(knee, a, b)
			var total: float = len_1 + knee.distance_to(hit)
			if total >= best_len or total > GANG_MAX_LENGTH:
				continue
			if not _route_free(foot, knee, self_pos):
				continue
			if not _route_free(knee, hit, self_pos):
				continue
			best = [foot, knee, hit]
			best_len = total
	return best


## Ist die Strecke `from` -> `to` frei von fremden Zugaengen?
func _route_free(from: Vector2, to: Vector2, self_pos: Vector2) -> bool:
	var n: int = maxi(1, int(ceil(from.distance_to(to)))) + 1
	for k in n + 1:
		if _point_blocked(from.lerp(to, float(k) / float(n)), self_pos):
			return false
	return true


## Verbindungsgang vom Schachtpodest zur Bahnsteigachse.
##
## Der Gang besteht aus DREI Teilen: Boden (voll begehbar, Laufsohle auf
## Bahnsteigniveau), zwei Seitenwaende und eine Decke. Eine volle Box waere
## solide und damit unpassierbar — genau das war der Grund, warum der
## Begehbarkeitstest bei y = -6,95 haengen blieb.
func _connect_shaft_to_platform(body: StaticBody3D, x: float, z: float,
		depth: float, run: float, entrance_x: float, landing_len: float,
		target: Dictionary) -> Vector2:
	return TransitNetworkShaftBuilder.connect_shaft_to_platform(
		self, body, x, z, depth, run, entrance_x, landing_len, target)


## Ein gerader Gangabschnitt von `from` nach `to`, im lokalen System des
## Schachts `(x, z)`. `mouth` ist die Muendungslänge an diesem Ende (0 an
## einem Knick).
func _gang_leg(body: StaticBody3D, from: Vector2, to: Vector2, x: float,
		z: float, depth: float, mouth: float) -> void:
	TransitNetworkShaftBuilder.gang_leg(
		self, body, from, to, x, z, depth, mouth)


## Wie ein Bahnsteig auf dem Schild heisst: Linie und Richtung.
##
## Der Datensatz kennt keine Stationsnamen (nur Linie und Lage), deshalb steht
## auf dem Schild die Linie und die Himmelsrichtung — das ist die Angabe, die
## man an einer echten U-Bahn-Treppe auch braucht, um die richtige Seite zu
## nehmen.
func _platform_label(target: Dictionary) -> String:
	if target.is_empty():
		return ""
	var line: String = String(target.get("line", ""))
	var center: Vector2 = target.get("center", Vector2.ZERO)
	var axis: Vector2 = target.get("axis", Vector2.ZERO)
	# Richtung der Bahnsteigachse als Himmelsrichtung, in die man faehrt.
	var dir := "Mitte"
	if axis.length() > 0.1:
		var deg: float = rad_to_deg(atan2(axis.y, axis.x))
		if deg > 135.0 or deg < -135.0:
			dir = "West"
		elif deg > 45.0:
			dir = "Sued"
		elif deg < -45.0:
			dir = "Nord"
		else:
			dir = "Ost"
	var suffix := ""
	if center != Vector2.ZERO:
		suffix = " (%d|%d)" % [int(center.x), int(center.y)]
	return ("%s > %s%s" % [line, dir, suffix]).strip_edges()


## Schild ueber jedem Zugang: Linie, Richtung und Zugangsart.
##
## Ohne Beschilderung findet man den Graben von der Strasse nicht — er ist nur
## eine 3,1 m breite Aussparung im Buergersteig. Die Schilder haengen an EINEM
## Container, damit sie zusammen mit dem Netz verworfen werden, und werden nur
## gebaut, wenn Bilder gewuenscht sind.
func _build_signs() -> void:
	if not build_visuals or shaft_positions.is_empty():
		return
	_signs_root = Node3D.new()
	_signs_root.name = "Signs"
	_root.add_child(_signs_root)
	_sign_labels = TransitNetworkSignBuilder.build_signs(
		_signs_root, shaft_positions, platforms, signs, SIGN_POOL,
		SIGN_RANGE, ACCESS_MAX_DISTANCE)


## Verteilt den Schilder-Pool auf die naechsten Zugaenge.
##
## Laeuft nur, wenn es Schilder gibt und ein Spieler in der Szene ist. Ohne
## Spieler (Bench, Tests) bleibt der Pool aus — dann kostet die Beschilderung
## nichts.
func _process(_delta: float) -> void:
	if _sign_labels.is_empty():
		set_process(false)
		return
	_update_signs()


## Setzt die sichtbaren Schilder auf den SIGN_POOL naechsten Zugaengen.
func _update_signs() -> void:
	TransitNetworkSignBuilder.update_signs(_sign_labels, signs,
		_viewer_position(), SIGN_RANGE, SHAFT_HALF_WIDTH)


## Position des Spielers (oder einer Kamera). `Vector3.INF`, wenn keiner da ist.
func _viewer_position() -> Vector3:
	var tree := get_tree()
	if tree == null:
		return Vector3.INF
	var players := tree.get_nodes_in_group("player")
	if not players.is_empty():
		var p: Node3D = players[0] as Node3D
		# `is_inside_tree()` mitpruefen: waehrend eines Szenenabbaus steht der
		# Spieler kurz ausserhalb des Baums, `global_position` warnt dann
		# ("Condition !is_inside_tree()") und liefert (0,0,0) — das Schild
		# wuerde auf den Alexanderplatz statt an den eigenen Schacht zeigen.
		if p != null and is_instance_valid(p) and p.is_inside_tree():
			return p.global_position
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam != null:
		return cam.global_position
	return Vector3.INF


## Linie des naechsten Bahnsteigs zu einer Position ("" wenn keiner nah ist).
func _nearest_line(pos: Vector2) -> String:
	return TransitNetworkSignBuilder.nearest_line(pos, platforms, ACCESS_MAX_DISTANCE)


## Deutsche Bezeichnung der Zugangsart aus dem Datensatz.
func _kind_label(kind: String) -> String:
	return TransitNetworkSignBuilder.kind_label(kind)


## Delegiert den gebuendelten Szenenaufbau; Zaehler und Material-Fassaden
## bleiben kompatibel.
func _build_multimeshes() -> void:
	built_nodes += TransitNetworkVisualBuilder.build(_root, {
		"step_xforms": _step_xforms,
		"escalator_xforms": _escalator_xforms,
		"lift_xforms": _lift_xforms,
		"wall_xforms": _wall_xforms,
		"cap_xforms": _cap_xforms,
		"gang_xforms": _gang_xforms,
		"gang_sizes": _gang_sizes,
		"deck_xforms": _deck_xforms,
		"tube_xforms": _tube_xforms,
		"built_visuals": _built_visuals,
		"tunnels_visual": _tunnels_visual,
		"platforms_visual": _platforms_visual,
	})
	_tunnels_visual = 0
	_platforms_visual = 0


## Kompatible Fassaden fuer bestehende Transit-Visualisierung und Tests.
static func _escalator_mat() -> Material:
	return TransitNetworkVisualBuilder._escalator_mat()


static func _lift_mat() -> Material:
	return TransitNetworkVisualBuilder._lift_mat()


static func _line_color(line: String) -> Color:
	return TransitNetworkVisualBuilder._line_color(line)


static func _mat(color: Color) -> StandardMaterial3D:
	return TransitNetworkVisualBuilder._mat(color)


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


## Alle Haltestellen einer Linie, sortiert nach Lage. Leere Liste = Linie
## unbekannt. Grundlage fuer `TransitRide.setup()`: der Zug haelt dort, wo ein
## Bahnsteig gebaut ist, und die Reihenfolge kommt aus der Achse — nicht aus
## erfundenen Fahrplandaten.
func stations_of_line(line: String) -> Array:
	var out: Array = []
	for record: Dictionary in platforms:
		if String(record.get("line", "")) == line:
			out.append(record)
	if out.size() < 2:
		return out
	var axis: Vector2 = (out[0] as Dictionary).get("axis", Vector2.RIGHT)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.get("center", Vector2.ZERO) as Vector2).dot(axis) \
			< (b.get("center", Vector2.ZERO) as Vector2).dot(axis))
	return out


## Liniennamen in stabiler Reihenfolge (alphabetisch, damit HUD und Tests
## dieselbe Reihenfolge sehen).
func line_names() -> Array:
	var names: Array = []
	for record: Dictionary in platforms:
		var line: String = String(record.get("line", ""))
		if not line.is_empty() and not names.has(line):
			names.append(line)
	names.sort()
	return names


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
