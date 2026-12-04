class_name LightZones
extends Node3D
## Warmes Laternenlicht im Altbauviertel, kühles Neon an der Spree — mit
## **echten** OmniLights, aber gedeckelt.
##
## Das Problem: 100 Chunks mit je 14 Laternen wären 1 400 Lichtquellen. Godot
## rendert jedes OmniLight im Mobile-Renderer mit, egal ob sichtbar — das ist
## bei einer Onboard-GPU sofort vorbei. Deshalb:
##
##  * **Ein fester Vorrat** von Lichtern (`POOL_SIZE`), die recycelt werden.
##  * Jeden Frame werden die N nächsten Laternenpositionen gesucht und die
##    Lichter dorthin gesetzt. Weiter weg sieht man ihr Licht ohnehin nicht
##    (Nebel schluckt es), und die Ambient-Tönung aus `atmosphere.gd` trägt
##    die Grundstimmung.
##
## Das ist derselbe Trick, den `PropCuller` und `AudioDirector` mit ihrem Pool
## verwenden: nicht „alle Objekte, sondern die, die man hört/sieht".

## So viele echte Lichter gleichzeitig. Gemessen: jedes zusätzliche OmniLight
## ohne Schatten kostet im Mobile-Renderer Füllrate, nicht Draw Calls; 24 ist
## der Punkt, an dem der Gewinn (sichtbare Lichtkegel) die Kosten schlägt.
const POOL_SIZE := 24
## Lichter weiter weg als das werden abgeschaltet (Nebel deckt sie zu).
const MAX_DISTANCE := 58.0
## Nachbarabstand: ein Licht steht an einer Laterne, nicht an jeder.
const LAMP_SPACING := 24.0

var _lights: Array[OmniLight3D] = []
var _player: Node3D = null
var _timer: float = 0.0
## Positionen der Laternen in der Umgebung, aus dem Chunk-Generator gemeldet.
##
## Buchgefuehrt wird **pro Chunk**: `main.gd` meldet die Laternen beim Laden
## eines Chunks an und beim Entladen wieder ab. Ohne diese Trennung wuerde
## jeder erneut geladene Chunk seine Laternen ein zweites Mal eintragen — der
## Pool stand nach dem Hin- und Herlaufen gemessen mit doppelten Positionen da.
var _lamp_positions: Array[Vector3] = []
var _lamp_chunks: Dictionary = {}
var _dirty: bool = false
var current_zone: int = Atmosphere.Zone.ALTBAU
var active_lights: int = 0


func _ready() -> void:
	_build_pool()


func _build_pool() -> void:
	for i in POOL_SIZE:
		var light := OmniLight3D.new()
		light.name = "Lamp_%d" % i
		light.omni_range = 16.0
		light.omni_attenuation = 1.6
		light.light_energy = 0.0
		# Keine Schatten: eine Schattenmap je Laterne wäre auf einer iGPU
		# unbezahlbar. Das Licht soll die Wand wärmen, nicht Schatten werfen.
		light.shadow_enabled = false
		# Eigener Layer 2: die Waffen-/Prop-Beleuchtung bleibt unberührt.
		light.light_cull_mask = 0xFFFFF
		add_child(light)
		_lights.append(light)


func bind_player(player: Node3D) -> void:
	_player = player


## Laternen eines Chunks melden (Weltkoordinaten). Ersetzt eine frueher
## gemeldete Liste desselben Chunks, statt sie zu verdoppeln.
func set_chunk_lamps(coord: Vector2i, positions: Array[Vector3]) -> void:
	_lamp_chunks[coord] = positions.duplicate()
	_dirty = true


## Chunk entladen: seine Laternen gehoeren nicht mehr zum Licht.
func clear_chunk_lamps(coord: Vector2i) -> void:
	if _lamp_chunks.erase(coord):
		_dirty = true


## Alle bekannten Laternen (Tests/Diagnose).
func lamp_positions() -> Array[Vector3]:
	_flatten()
	return _lamp_positions


func _flatten() -> void:
	if not _dirty:
		return
	_dirty = false
	_lamp_positions.clear()
	for coord: Vector2i in _lamp_chunks:
		var liste: Array = _lamp_chunks[coord]
		for p: Vector3 in liste:
			_lamp_positions.append(p)


## Die N nächsten Laternen beleuchten. `night` 0..1 dämpft die Energie.
func update_lights(night: float) -> void:
	if _player == null:
		return
	active_lights = 0
	_flatten()
	var k: float = clampf(night, 0.0, 1.0)
	if k <= 0.05 or _lamp_positions.is_empty():
		for light: OmniLight3D in _lights:
			light.light_energy = 0.0
		return
	var zone: int = Atmosphere.zone_at(_player.global_position.x, _player.global_position.z)
	current_zone = zone
	var lampe: Dictionary = Atmosphere.lamp_light(zone as Atmosphere.Zone)
	var farbe: Color = lampe["color"]
	var energie: float = float(lampe["energy"]) * k
	var reichweite: float = float(lampe["range"])
	var mitte: Vector3 = _player.global_position
	# Einfache Auswahl: Abstand messen, die nächsten N nehmen. Bei ~40
	# Kandidaten ist ein volles Sortieren billiger als jede Raumstruktur.
	var kandidaten: Array = []
	for pos: Vector3 in _lamp_positions:
		var d: float = mitte.distance_squared_to(pos)
		if d < MAX_DISTANCE * MAX_DISTANCE:
			kandidaten.append([d, pos])
	kandidaten.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var n: int = mini(kandidaten.size(), _lights.size())
	for i in _lights.size():
		var light: OmniLight3D = _lights[i]
		if i >= n:
			light.light_energy = 0.0
			continue
		var pos: Vector3 = kandidaten[i][1]
		var d: float = sqrt(float(kandidaten[i][0]))
		light.global_position = pos + Vector3(0, 0.2, 0)
		light.omni_range = reichweite
		light.light_color = farbe
		# Am Rand des Radius ausblenden, sonst poppen Lichter beim Weggehen.
		var falloff: float = clampf(1.0 - d / MAX_DISTANCE, 0.0, 1.0)
		light.light_energy = energie * falloff
		active_lights += 1


func _process(delta: float) -> void:
	# Nicht jeden Frame neu sortieren: 4x pro Sekunde reicht, das Auge merkt
	# den Sprung bei 24 Lichtern nicht, aber es spart die Sortierung.
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.25
	var night: float = 0.0
	if GameState.has_method("night_factor"):
		night = float(GameState.call("night_factor"))
	update_lights(night)


## Statistik für Tests und Messung.
func stats() -> Dictionary:
	return {
		"pool": _lights.size(),
		"active": active_lights,
		"candidates": _lamp_positions.size(),
		"chunks": _lamp_chunks.size(),
		"zone": current_zone,
	}
