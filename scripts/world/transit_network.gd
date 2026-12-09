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

## Der Weltanker steht in `tools/build_transit_stops.py` (ANCHOR_X/ANCHOR_Z) und
## MUSS zu `WorldBuilder.player_spawn()` passen — die Projektion passiert beim
## Bau der Datendatei, nicht zur Laufzeit. Hier standen die beiden Werte
## zusaetzlich als tote Kopie; eine Aenderung an der einen Stelle waere still
## wirkungslos geblieben. `test_transit_stops_anker_passt_zum_spawn` prueft
## den Konverter gegen den Spawn.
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
const STAIR_RUN: float = 6.0
## Steigung des Zugangsgrabens (Hoehe / Laenge). 0,34 = 18,8 Grad, sicher unter
## `floor_max_angle` (45 Grad) — die Treppe ist rauf UND runter begehbar.
const RAMP_SLOPE: float = 0.34
## Halbe Breite des Grabens (m); die volle Breite ist 2 x 1,4 = 2,8 m.
const SHAFT_HALF_WIDTH: float = 1.4
const SHAFT_WIDTH: float = 2.8
## Breite und Hoehe der Verbindungsgaenge Schacht -> Bahnsteig (m).
const GANG_WIDTH: float = 1.8
const GANG_HEIGHT: float = 2.4
## Zusaetzliche Breite je Seite am Rampenfuss (Trichter zum Wenden).
const GANG_FUNNEL: float = 1.0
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
const SHAFT_STEP_SLOTS: int = 30
## Laengste Grabenwand: Podest (2,4 m) + groesster Lauf + 2 m Rand.
const MAX_SHAFT_RUN: float = 34.0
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
			var step_xf := Transform3D(Basis.IDENTITY,
				Vector3(x + entrance_x + step_len * (float(i) + 0.5),
					-depth * (float(i) + 0.5) / float(maxi(steps, 1)), z))
			if kind == "escalator":
				_escalator_xforms.append(step_xf)
			else:
				_step_xforms.append(step_xf)
		# Grabenwaende links und rechts.
		for side: float in [-1.0, 1.0]:
			_wall_xforms.append(Transform3D(Basis.IDENTITY,
				Vector3(x + (end_x + SHAFT_HALF_WIDTH) * 0.5, -depth * 0.5,
					z + side * (SHAFT_HALF_WIDTH + 0.15))))
		# Markierung auf der Strasse: sonst findet man den Zugang nicht.
		_cap_xforms.append(Transform3D(Basis.IDENTITY,
			Vector3(x + entrance_x - 1.2, 0.05, z)))
		if kind == "lift":
			_lift_xforms.append(Transform3D(Basis.IDENTITY,
				Vector3(x + entrance_x - 1.2, 0.55, z)))
			_built_visuals += 1
		_built_visuals += steps + 3
	if not build_collision:
		return Vector2.INF
	# --- Kollision: EIN StaticBody pro Schacht -------------------------------
	var body := StaticBody3D.new()
	_serial += 1
	# Dreistellig: `find_children` sortiert NACH NAMEN, "ShaftBody_10" kaeme
	# sonst vor "ShaftBody_2" und jeder Index-Check landet am falschen
	# Schacht (gemessen: Gang-Kollision beim falschen Body gesucht).
	body.name = "ShaftBody_%03d" % _serial
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = Vector3(x, 0.0, z)
	# a) Rampe: die Oberkante ist eine Gerade von der Strasse (0) bis auf
	#    Bahnsteigniveau (-depth). `RAMP_SLOPE` 0,34 entspricht 18,8 Grad — weit
	#    unter `floor_max_angle` (45 Grad), also rauf UND runter begehbar.
	var sy: float = 0.0
	var ey: float = -depth
	var theta: float = atan2(ey - sy, run)
	# 1,6 m Uebermass: die 0,4 m dicke Platte endet sonst 0,9 m vor dem Podest
	# (gemessen: Sohle -8,90 bei x+28, Podest beginnt erst bei x+28,5 — der
	# Spieler blieb dort mit dem Kopf unter dem Gangdach haengen).
	var chord: float = sqrt(run * run + depth * depth) + 0.6
	var mid := Vector2(entrance_x + run * 0.5, (sy + ey) * 0.5)
	# Schraege Flaeche um 0,2 m entlang der Flaechennormale nach unten schieben,
	# damit die OBERKANTE der Box auf der Geraden liegt.
	var normal := Vector2(-sin(theta), cos(theta))
	# Die Platte um 1,0 m nach UNTEN verlaengern (nicht nach oben — das
	# verschliesst den Strasseneingang), damit sie ohne Luecke auf dem Podest
	# aufliegt. Vorher endete sie 0,9 m davor.
	var down := Vector2(cos(theta), sin(theta)) * 0.5
	var ramp := CollisionShape3D.new()
	var ramp_box := BoxShape3D.new()
	ramp_box.size = Vector3(chord + 1.0, 0.4, SHAFT_WIDTH)
	ramp.shape = ramp_box
	ramp.position = Vector3(mid.x - normal.x * 0.2 + down.x,
		mid.y - normal.y * 0.2 + down.y, 0.0)
	ramp.rotation.z = theta
	body.add_child(ramp)
	# b) Podest am Fuss des Laufs, Oberkante exakt auf Bahnsteigniveau.
	var landing_shape := CollisionShape3D.new()
	var landing_box := BoxShape3D.new()
	# Deckel des Schachts: 0,4 m dick, Oberkante auf Bahnsteigniveau. Der
	# Verbindungsgang liegt auf DEMSELBEN Niveau und braucht eine Oeffnung —
	# sonst deckt der Deckel ihn zu (gemessen: Koerper blieb bei y = -2,1
	# stehen, weil der Gangboden unter dem Podestboden lag).
	# Podest in GANZER Gangbreite: hier wird gewendet (Rampe kommt aus +X,
	# der Gang geht nach +-Z).
	landing_box.size = Vector3(landing_len + 0.6, 0.4,
		GANG_WIDTH + GANG_FUNNEL * 2.0)
	landing_shape.shape = landing_box
	landing_shape.position = Vector3(entrance_x + run + landing_len * 0.5, -depth - 0.2, 0.0)
	body.add_child(landing_shape)
	# c) Verbindungsgang ZUERST: die Wand auf dieser Seite braucht eine
	#    Oeffnung, und die Richtung ergibt sich aus dem Gangziel.
	var reached := Vector2.INF
	if not target.is_empty():
		reached = _connect_shaft_to_platform(body, x, z, depth, run, entrance_x,
			landing_len, target)
	# c2) Zwei Waenden links und rechts (mit leichtem Ueberlapp nach oben, damit
	#     man nicht ueber die Kante in den Graben faellt).
	# Die Wand auf der Gangseite bekommt eine Oeffnung (sonst laeuft man gegen
	# sie: gemessen blieb der Koerper bei -6,95 stehen, Wandoberkante -6,20).
	for side: float in [-1.0, 1.0]:
		# Der Gang verlaesst das Podest in Richtung seines ERSTEN Schenkels.
		# Geht er nach +-z, muss die Wand auf dieser Seite einen Durchlass haben
		# (sonst laeuft man gegen sie: gemessen blieb der Koerper bei -6,95
		# stehen). Geht er nach +x (durch die Stirnwand, Schlitz s. u.), bleiben
		# BEIDE Seitenwaende zu — sonst faellt der Spieler seitlich in den
		# Graben, wo gar kein Gang ist.
		#
		# Frueher stand hier eine Pruefung gegen das GangENDE. Seit der Gang
		# einen Knick haben darf, entscheidet der erste Schenkel.
		var opened: bool = false
		if reached != Vector2.INF and not _last_route.is_empty():
			var erster: Vector2 = _last_route[1] - _last_route[0] if _last_route.size() >= 2 \
				else Vector2.ZERO
			if absf(erster.x) < absf(erster.y):
				opened = signf(erster.y) == side
		var wall := CollisionShape3D.new()
		var wall_box := BoxShape3D.new()
		if opened:
			# Vor der Muendung: Wand bleibt. Ab der Muendung: kein Wandstueck
			# mehr, damit der Gang nach +-Z offen ist.
			# Schnitt erst HINTER dem Rampenende: sonst fehlt die Wand
			# mitten im Abstieg und man faellt seitlich in den Graben.
			# Wandhoehe = Graben+Tiefe, Oberkante GENAU auf Strassenniveau.
			#
			# Vorher war die Wand `depth + 1.2` hoch und sass bei
			# `-depth * 0.5 + 0.6` — ihre Oberkante lag damit **1,2 m ueber**
			# der Strasse. Der Spieler lief oben auf der 0,3 m breiten
			# Wandkrone ueber den Graben, statt die Rampe hinunterzugehen
			# (gemessen: y = 1,08 ueber die ganze Grabenbreite, "Rampe fuehrt
			# unter die Strasse" 0,00 statt -2,5).
			var cut: float = entrance_x + run + 0.2
			wall_box.size = Vector3(cut, depth, 0.3)
			wall.position = Vector3(cut * 0.5, -depth * 0.5,
				side * (SHAFT_HALF_WIDTH + 0.15))
		else:
			wall_box.size = Vector3(end_x + SHAFT_HALF_WIDTH + 8.0, depth, 0.3)
			wall.position = Vector3((end_x + SHAFT_HALF_WIDTH) * 0.5,
				-depth * 0.5, side * (SHAFT_HALF_WIDTH + 0.15))
		wall.shape = wall_box
		body.add_child(wall)
	# e) Stirnwand am Ende des Podests. Sie bleibt AUCH mit Gang: der Gang geht
	#    seitlich ab, die Wand faengt den Weg nach +X ab. Ohne sie lief der
	#    Spieler ueber das Podestende hinaus und fiel neben dem Gang in die
	#    Tiefe (gemessen: y = -11,2 sechzehn Frames nach dem Rampenfuss).
	# Die Stirnwand bekommt einen SCHLITZ auf Gangniveau, wenn der Gang genau
	# hier abgeht. Sie steht bei `end_x + 0.4` und reicht 6,2 m hoch — ohne
	# Schlitz verschliesst sie die Muendung vollstaendig: gemessen
	# (2026-12-01) blieb der Koerper bei y = -4,10 am Rampenfuss stehen,
	# obwohl Podest und Gang beide auf -5,2 lagen. Der Gang liegt hinter der
	# Wand, nicht daneben.
	#
	# Der Schlitz ist so breit wie der Gang und laesst 0,6 m Wand oben stehen
	# (sonst faellt der Spieler ueber die Kante nach draussen).
	# Der Schlitz ist immer noetig, wenn ein Gang existiert: die Strecke beginnt
	# am Podestende `foot = end_x`, die Stirnwand steht bei `end_x + 0.4` und
	# reicht 6,2 m hoch. Ohne Schlitz verschliesst sie die Muendung komplett —
	# gemessen (2026-12-01) blieb der Koerper bei y = -4,10 am Rampenfuss
	# stehen, obwohl Podest und Gang beide auf -5,2 lagen.
	#
	# Frueher stand hier eine Winkelpruefung gegen `reached` (dem GangENDE).
	# Seit der Gang einen Knick haben darf, sagt das Ende nichts mehr ueber die
	# Muendung aus — der erste Schenkel beginnt immer am Podestende.
	var slit: bool = reached != Vector2.INF
	if slit:
		# Unterer Teil: die Wand unter dem Gangboden bleibt dicht.
		var below := CollisionShape3D.new()
		var below_box := BoxShape3D.new()
		below_box.size = Vector3(0.4, 1.2, GANG_WIDTH + GANG_FUNNEL * 2.0 + 0.6)
		below.shape = below_box
		below.position = Vector3(end_x + 0.4, -depth - 0.6, 0.0)
		body.add_child(below)
		# Oberer Teil: ueber der Durchgangshoehe.
		var above := CollisionShape3D.new()
		var above_box := BoxShape3D.new()
		above_box.size = Vector3(0.4, depth + 1.2 - GANG_HEIGHT - 0.4,
			GANG_WIDTH + GANG_FUNNEL * 2.0 + 0.6)
		above.shape = above_box
		above.position = Vector3(end_x + 0.4,
			-depth * 0.5 + 0.6 + (depth + 1.2 - GANG_HEIGHT - 0.4) * 0.5, 0.0)
		body.add_child(above)
	else:
		var end_wall := CollisionShape3D.new()
		var end_box := BoxShape3D.new()
		end_box.size = Vector3(0.4, depth + 1.2, GANG_WIDTH + GANG_FUNNEL * 2.0 + 0.6)
		end_wall.shape = end_box
		end_wall.position = Vector3(end_x + 0.4, -depth * 0.5 + 0.6, 0.0)
		body.add_child(end_wall)
	_root.add_child(body)
	built_nodes += 1
	return reached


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
	var a: Vector2 = target["a"]
	var b: Vector2 = target["b"]
	# Muendung am HINTEREN Rand des Podests. Lag sie auf der Rampe oder am
	# Rampenfuss, hing das Gangdach (Unterkante -depth + 2,4) ueber dem
	# Abstieg und der Spieler blieb mit dem Kopf haengen (gemessen: y = -7,25
	# auf der Rampe, Kopf bei -6,35, Dachunterkante -6,60).
	var foot := Vector2(x + entrance_x + run + landing_len, z)
	# Der Gang darf nur NACH VORN zeigen. `foot` liegt am hinteren Podestrand;
	# liegt der Bahnsteig westlich davon, laeuft der Gang ueber den Schacht
	# zurueck. Gemessen (2026-12-01): 28 von 95 Gaengen taten das, und der
	# Koerper kam 1,0 m weit — Wand `x -4,0..30,4` lag direkt auf dem Boden.
	#
	# Deshalb: erst pruefen, ob es ueberhaupt einen erreichbaren Punkt gibt,
	# dann die KURZESTE zulaessige Verbindung nehmen. Ein Knick hinter der
	# Stirnwand ist erlaubt (der Gang umrundet dann den eigenen Graben) —
	# ohne ihn blieben von 208 Zugaengen nur 23 mit Anschluss, mit ihm sind
	# es rund doppelt so viele (gemessen im Modell: 23 -> 51).
	var route: Array[Vector2] = _shortest_gang_route(foot, a, b, x, z,
		entrance_x + run + landing_len)
	if route.size() < 2:
		shaft_without_gang += 1
		return Vector2.INF
	var mid_dir: Vector2 = route[1] - route[0]
	# Kein Gang ohne Bahnsteigkante in Reichweite (Aufrufer begrenzt zusaetzlich).
	if mid_dir.length() < 1.0 or mid_dir.length() > GANG_MAX_LENGTH:
		shaft_without_gang += 1
		return Vector2.INF
	# Der Gang wird als Kette von Schenkeln gebaut: gerade = ein Schenkel,
	# mit Knick = zwei. Die Muendung (GANG_MOUTH) gilt nur fuer den ERSTEN
	# Schenkel — an einem Knick steht kein Podest, das Dach darf dort nicht
	# zurueckweichen, sonst klafft eine Luecke nach oben.
	_last_route = route
	for i in route.size() - 1:
		_gang_leg(body, route[i], route[i + 1], x, z, depth,
			GANG_MOUTH if i == 0 else 0.0)
	gang_count += 1
	_built_visuals += 1
	return route[route.size() - 1]


## Ein gerader Gangabschnitt von `from` nach `to`, im lokalen System des
## Schachts `(x, z)`. `mouth` ist die Muendungslänge an diesem Ende (0 an
## einem Knick).
func _gang_leg(body: StaticBody3D, from: Vector2, to: Vector2, x: float,
		z: float, depth: float, mouth: float) -> void:
	var seg: Vector2 = to - from
	var walk_len: float = seg.length()
	if walk_len < 0.1:
		return
	var angle: float = atan2(seg.y, seg.x)
	var center: Vector2 = from + seg * 0.5
	# WICHTIG: Der Schachtkoerper steht auf (x, 0, z). Die Gangmitte ist eine
	# WELTkoordinate — ohne Abzug lag der Gang 337 m daneben (gemessen: 49 m
	# lange Box bei Weltposition 363, während der Zugang bei 336 liegt).
	# Aufbau im LOKALEN System des Schachts: laengs = Gangrichtung (x),
	# quer = z. Der Boden liegt bündig auf dem Bahnsteigniveau, darueber
	# 2,4 m Luft, dann die Decke.
	var width: float = GANG_WIDTH + GANG_FUNNEL * 2.0
	var basis := Basis(Vector3.UP, -angle)
	var mid := Vector3(center.x - x, 0.0, center.y - z)
	# Boden um GANG_MOUTH laenger als der Gang: er muss bis unter das Podest
	# reichen, sonst faellt der Spieler direkt hinter dem Rampenfuss durch
	# (gemessen: 16 Frames nach dem Fuss auf y = -11,2 abgestuerzt).
	var floor_len: float = walk_len + mouth
	# a) Boden: 0,4 m dick, Oberkante genau auf -depth.
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(floor_len, 0.4, width)
	floor_shape.shape = floor_box
	floor_shape.transform = Transform3D(basis, mid + basis * Vector3(0.0, -depth - 0.2, 0.0))
	body.add_child(floor_shape)
	# b) Zwei Seitenwaende und die Decke — sie beginnen erst GANG_MOUTH Meter
	#    hinter der Muendung. Sonst ragen ihre Endkappen in den Abstieg und
	#    blockieren den Spieler beim Wenden (gemessen: y = -8,00, Kollision
	#    mit einer 2,4 m hohen Seitenwand direkt im Weg).
	#    An einem Knick (`mouth` = 0) laufen sie bis zur Ecke durch.
	var wlen: float = maxf(walk_len - mouth, 0.3)
	var wshift: float = mouth * 0.5
	for side: float in [-1.0, 1.0]:
		var wall_shape := CollisionShape3D.new()
		var wall_box := BoxShape3D.new()
		wall_box.size = Vector3(wlen, GANG_HEIGHT, 0.3)
		wall_shape.shape = wall_box
		wall_shape.transform = Transform3D(basis,
			mid + basis * Vector3(wshift, -depth + GANG_HEIGHT * 0.5,
				side * (width * 0.5 + 0.15)))
		body.add_child(wall_shape)
	var roof_shape := CollisionShape3D.new()
	var roof_box := BoxShape3D.new()
	roof_box.size = Vector3(wlen, 0.3, width)
	roof_shape.shape = roof_box
	roof_shape.transform = Transform3D(basis,
		mid + basis * Vector3(wshift, -depth + GANG_HEIGHT + 0.15, 0.0))
	body.add_child(roof_shape)
	# Sichtbarer Gang (Boden als Einheitsgroesse, gleiche Transform).
	_gang_xforms.append(Transform3D(basis, Vector3(center.x, -depth - 0.2, center.y)))
	_gang_sizes.append(Vector3(floor_len, 0.4, width))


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
	for entry: Dictionary in shaft_positions:
		var pos: Vector2 = entry["position"]
		var kind: String = String(entry["kind"])
		var line: String = String(entry["line"])
		var platform: String = String(entry.get("platform", ""))
		var text: String = ""
		if platform != "":
			text = platform
		elif line != "":
			text = line
		else:
			# Zugang ohne Linienangabe (111 der 329 Punkte): die naechste Linie
			# im Umfeld ist die Angabe, die ein echtes Schild auch traegt.
			var near_line: String = _nearest_line(pos)
			text = near_line if near_line != "" else "U-Bahn"
		# Zugangsart in Klammern: ein Aufzug ist fuer manche Spieler die einzige
		# Moeglichkeit hinunter, das gehoert an das Schild.
		var kind_label: String = _kind_label(kind)
		if kind_label != "":
			text += " [%s]" % kind_label
		signs.append({"position": pos, "text": text, "kind": kind, "line": line})
	# Nur ein fester Pool an Label3D-Knoten: sie werden beim Laufen auf die
	# naechsten Zugaenge verteilt (siehe `_update_signs`). So kostet die
	# Beschilderung SIGN_POOL Draw Calls statt einen je Zugang.
	var pool: int = mini(SIGN_POOL, signs.size())
	for i in pool:
		var label := Label3D.new()
		label.pixel_size = 0.004
		label.font_size = 96
		label.outline_size = 18
		label.modulate = Color(0.98, 0.86, 0.20)
		label.outline_modulate = Color(0.05, 0.05, 0.06)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.visibility_range_end = 28.0
		label.visible = false
		_signs_root.add_child(label)
		_sign_labels.append(label)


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
	var viewer := _viewer_position()
	if viewer == Vector3.INF:
		return
	# Nachbarschaftsgitter waere hier Overkill: 171 Zugaege, einmal pro Frame
	# eine Distanz — das ist billiger als jede Sortierung ueber Knoten.
	var near: Array = []
	for i in signs.size():
		var pos: Vector2 = signs[i]["position"]
		var d: float = Vector2(pos.x - viewer.x, pos.y - viewer.z).length()
		if d < SIGN_RANGE:
			near.append([d, i])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for k in _sign_labels.size():
		var label: Label3D = _sign_labels[k]
		if k >= near.size():
			label.visible = false
			continue
		var entry: Dictionary = signs[int(near[k][1])]
		var pos: Vector2 = entry["position"]
		label.text = String(entry["text"])
		label.position = Vector3(pos.x + SHAFT_HALF_WIDTH + 0.6, 2.4, pos.y)
		label.visible = true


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
	var best: float = ACCESS_MAX_DISTANCE
	var line: String = ""
	for record: Dictionary in platforms:
		if String(record["line"]) == "":
			continue
		# Abstand zur ACHSE, nicht zur Mitte: ein Zugang am Ende eines 120 m
		# langen Bahnsteigs waere zur Mitte 173 m entfernt und faende seine
		# eigene Linie nicht (gemessen: Schild zeigte "U-Bahn" statt "U8").
		var a: Vector2 = record["a"]
		var b: Vector2 = record["b"]
		var d: float = pos.distance_to(Geometry2D.get_closest_point_to_segment(pos, a, b))
		if d < best:
			best = d
			line = String(record["line"])
	return line


## Deutsche Bezeichnung der Zugangsart aus dem Datensatz.
func _kind_label(kind: String) -> String:
	match kind:
		"lift":
			return "Aufzug"
		"escalator":
			return "Rolltreppe"
		"stairs":
			return "Treppe"
		"access":
			return ""
		_:
			return ""


## Baut die gesammelten Treppen/Waende/Kappen als je EIN MultiMesh.
## 3 Draw Calls fuer 171 Zugaege statt 5 813 MeshInstance3D.
func _build_multimeshes() -> void:

	# Eine gemeinsame Stufenbreite fuer alle Schaechte: die Tiefen sind
	# 5 bzw. 9 m, die Stufenzahl 17 bzw. 30. Mit fester Breite ueberlappt die
	# Sicht leicht — das schadet nicht, spart aber eine zweite MultiMesh.
	var step_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/ubahn_stair_step.glb",
		"", Vector3(STAIR_RUN / float(SHAFT_STEP_SLOTS) + 0.03, 0.24, SHAFT_WIDTH),
		false, false, true)
	_add_multimesh("StairSteps", _step_xforms, step_mesh,
		Color(0.34, 0.34, 0.36))
	if not _escalator_xforms.is_empty():
		var esc_mat: Material = _escalator_mat()
		_add_multimesh_mat("EscalatorSteps", _escalator_xforms, step_mesh, esc_mat)
	if not _lift_xforms.is_empty():
		_add_multimesh_mat("LiftBeacons", _lift_xforms,
			SharedMaterials.load_glb_array_mesh(
				"res://assets/models/generated/roads/ubahn_access_cap.glb",
				"", Vector3(0.95, 0.85, 0.95), false, false, true),
			_lift_mat())
	# Gaenge: EIN MultiMesh. Die Laenge steckt in der Skalierung der Transform.
	var gang_xforms: Array[Transform3D] = []
	for i in _gang_xforms.size():
		var xf: Transform3D = _gang_xforms[i]
		var gsz: Vector3 = _gang_sizes[i]
		gang_xforms.append(Transform3D(xf.basis.scaled(Vector3(gsz.x, 1.0, 1.0)),
			xf.origin))
	if not gang_xforms.is_empty():
		_add_multimesh("Gang", gang_xforms,
			SharedMaterials.load_glb_array_mesh(
				"res://assets/models/generated/roads/ubahn_corridor_floor.glb",
				"", Vector3(1.0, _gang_sizes[0].y, _gang_sizes[0].z),
				false, false, true),
			Color(0.22, 0.22, 0.24))
	_add_multimesh("ShaftWalls", _wall_xforms,
		SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/roads/ubahn_shaft_wall.glb",
			"", Vector3(MAX_SHAFT_RUN, TUNNEL_DEPTH + 0.6, 0.3),
			false, false, true),
		Color(0.26, 0.26, 0.28))
	_add_multimesh("AccessMarks", _cap_xforms,
		SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/roads/ubahn_access_cap.glb",
			"", Vector3(2.0, 0.10, 2.2),
			false, false, true),
		Color(0.95, 0.78, 0.10))
	# Tunnel und Decks: je Linie ein MultiMesh mit der Linienfarbe.
	var tube_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/ubahn_tunnel_tube.glb",
		"", Vector3(TUNNEL_RADIUS, 1.0, TUNNEL_RADIUS),
		false, false, true)
	var deck_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/ubahn_platform_deck.glb",
		"", Vector3(1.0, 0.35, TUNNEL_RADIUS * 1.4),
		false, false, true)
	for line: String in _tube_xforms:
		_add_multimesh("Tunnel_%s" % line, _tube_xforms[line], tube_mesh,
			_line_color(line))
	for line: String in _deck_xforms:
		_add_multimesh("Platform_%s" % line, _deck_xforms[line], deck_mesh,
			Color(0.62, 0.62, 0.60))
	built_nodes += _built_visuals + _tunnels_visual + _platforms_visual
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


func _add_multimesh(label: String, xforms: Array, mesh: Mesh,
		color: Color) -> void:
	_add_multimesh_mat(label, xforms, mesh, _mat(color))


func _add_multimesh_mat(label: String, xforms: Array, mesh: Mesh,
		mat: Material) -> void:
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
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(mmi)


static func _escalator_mat() -> Material:
	if _mats.has("__escalator"):
		return _mats["__escalator"] as Material
	var mat: Material = _mat(Color(0.32, 0.34, 0.37))
	if ResourceLoader.exists("res://shaders/escalator_scroll.gdshader"):
		var sh: Shader = load("res://shaders/escalator_scroll.gdshader") as Shader
		if sh != null:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			mat = sm
	_mats["__escalator"] = mat
	return mat


static func _lift_mat() -> Material:
	if _mats.has("__lift"):
		return _mats["__lift"] as Material
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.72, 0.92, 0.65)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.24, 0.78, 0.96)
	mat.emission_energy_multiplier = 1.4
	_mats["__lift"] = mat
	return mat


static func _line_color(line: String) -> Color:
	const LINE_COLORS: Dictionary = {
		"U1": Color(0.51, 0.72, 0.35),
		"U2": Color(0.85, 0.20, 0.20),
		"U5": Color(0.56, 0.36, 0.20),
		"U8": Color(0.15, 0.40, 0.75),
		"S5": Color(0.35, 0.45, 0.60),
	}
	return LINE_COLORS.get(line, Color(0.45, 0.45, 0.47)) as Color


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
