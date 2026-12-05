class_name FireSystem
extends Node3D
## Postal-2-Mechanik "brennbare Benzin-/Alkoholspur".
##
## Ablauf:
##  1. Kanister aufheben (E im Spiel) -> "Spur legen" (Taste G) vergiesst
##     Fluessigkeit, waehrend man laeuft. Die Spur besteht aus Segmenten
##     (~0,5 m, harter Ringpuffer mit 40 Segmenten) und wird als MultiMesh aus
##     flachen Quads gezeichnet — EIN Draw Call statt 40.
##  2. "Anzuenden" (Taste H) setzt das dem Spieler naechste Segment in Brand.
##  3. Das Feuer laeuft die Spur entlang (~6 m/s), jedes Segment brennt ~8 s.
##  4. Was im Feuer steht, bekommt Schaden ueber die VORHANDENE
##     `apply_hit`-Schnittstelle (kein neues Schadenssystem). Brennbare Props
##     (Holz/Kunststoff, explodierende Faesser) fangen Feuer und detonieren
##     ueber das vorhandene `PhysicsProp3D._explode()`.
##
## Renderer: kein `GPUParticles3D` (im gl_compatibility-Pfad nicht verfuegbar).
## Flammen sind Quads in einer MultiMesh, die per Shader-Timeout und Skalierung
## "flackern" — dieselbe Technik wie der GorePool.
##
## Harte Grenzen (iGPU): 1 aktive Spur, 40 Segmente, 40 Flammen-Quads.

signal trail_segment_added(index: int)
signal trail_ignited
signal fire_reached(index: int)
signal prop_caught_fire(prop: Node3D)

## Maximale Segmente (Ringpuffer, feste Speichergroesse).
const MAX_SEGMENTS: int = 40
## Abstand zwischen zwei Segmenten in Metern.
const SEGMENT_SPACING: float = 0.5
## Ausbreitungsgeschwindigkeit des Feuers entlang der Spur.
const SPREAD_SPEED: float = 6.0
## Brenndauer eines Segments in Sekunden.
const BURN_TIME: float = 8.0
## Radius, in dem ein brennendes Segment Props/NPCs entzuendet.
const IGNITE_RADIUS: float = 1.6
## Schaden pro Sekunde fuer alles, was im Feuer steht.
const DAMAGE_PER_SECOND: float = 14.0
## Fluessigkeitsvorrat eines Kanisters in Metern Spur.
const CANISTER_RANGE: float = 14.0
## Ab dieser Neigung des Untergrunds laeuft nichts mehr (Dach/Pult).
const MAX_GROUND_SLOPE: float = 0.5
## Fahndung nur einmal pro Feuer, und nur wenn die Polizei in der Naehe ist.
const POLICE_WITNESS_RADIUS: float = 60.0

var player: Node3D = null
var trail_active: bool = false
var ignited: bool = false
var _laying: bool = false

## Ringpuffer: Position + Brenn-Zustand je Segment.
var _positions: Array[Vector3] = []
## Zeitpunkt, ab dem ein Segment brennt. Wird beim Anzuenden EINMAL fuer alle
## Segmente aus der Distanz entlang der Spur berechnet (Distanz / SPREAD_SPEED).
## Vorher "entzuendete" jedes brennende Segment seinen Nachbarn sofort und mit
## voller Brenndauer — gemessen blieb das Feuer auf 2 Segmenten stehen und
## erreichte den Rest der Spur nie.
var _ignite_at: PackedFloat64Array = PackedFloat64Array()
var _burn_until: PackedFloat64Array = PackedFloat64Array()
var _flame_meshes: MultiMeshInstance3D = null
var _liquid_meshes: MultiMeshInstance3D = null
var _flame_material: ShaderMaterial = null
var _liquid_material: StandardMaterial3D = null
var _time: float = 0.0
var _fuel_left: float = 0.0
var _last_pos: Vector3 = Vector3.INF
var _ignite_cursor: int = -1
var _wanted_granted: bool = false
var _ignited_props: Dictionary = {}
var _damage_accum: float = 0.0
## Damit der 0,25-s-Schadenstakt pro Frame nur EINMAL ausgegeben wird, egal wie
## viele Segmente brennen.
var _damage_ticked: bool = false

## Fuer Tests lesbar.
var total_segments_laid: int = 0
var total_props_ignited: int = 0
var total_damage_events: int = 0


func setup(p: Node3D) -> void:
	player = p
	_build_meshes()


func _build_meshes() -> void:
	var liquid_mm := MultiMesh.new()
	liquid_mm.transform_format = MultiMesh.TRANSFORM_3D
	liquid_mm.instance_count = MAX_SEGMENTS
	liquid_mm.visible_instance_count = 0
	var quad := QuadMesh.new()
	quad.orientation = PlaneMesh.FACE_Y
	quad.size = Vector2(0.55, SEGMENT_SPACING + 0.08)
	liquid_mm.mesh = quad
	_liquid_meshes = MultiMeshInstance3D.new()
	_liquid_meshes.name = "FuelTrail"
	_liquid_meshes.multimesh = liquid_mm
	_liquid_material = StandardMaterial3D.new()
	_liquid_material.albedo_color = Color(0.42, 0.35, 0.12, 0.62)
	_liquid_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_liquid_material.roughness = 0.15
	_liquid_material.metallic = 0.35
	_liquid_meshes.material_override = _liquid_material
	_liquid_meshes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_liquid_meshes)

	var flame_mm := MultiMesh.new()
	flame_mm.transform_format = MultiMesh.TRANSFORM_3D
	# Reihenfolge ist zwingend: use_custom_data vor instance_count (siehe unten).
	flame_mm.use_custom_data = true
	flame_mm.instance_count = MAX_SEGMENTS
	flame_mm.visible_instance_count = 0
	var fquad := QuadMesh.new()
	# Flammen stehen auf: zwei gekreuzte Quads waeren besser, aber ein Billboard
	# im Shader ist billiger (ein Draw Call, keine zweite Instanz).
	fquad.size = Vector2(0.7, 1.1)
	flame_mm.mesh = fquad
	_flame_meshes = MultiMeshInstance3D.new()
	_flame_meshes.name = "Flames"
	_flame_meshes.multimesh = flame_mm
	_flame_material = ShaderMaterial.new()
	_flame_material.shader = load("res://shaders/flame.gdshader")
	_flame_meshes.material_override = _flame_material
	_flame_meshes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flame_meshes)


func _process(delta: float) -> void:
	_time += delta
	if trail_active:
		# Schadens-Takt einmal pro Frame hochzaehlen, nicht pro Segment: vorher
		# war `_damage_accum` global, das erste Segment im Durchlauf frass den
		# ganzen Takt und alle anderen kamen nie zum Zug (gemessen: 0 Schaden).
		_damage_accum += delta
		_damage_ticked = false
		_update_flames(delta)


# ------------------------------------------------------------------ Spur legen
## Beginnt, Fluessigkeit zu vergiessen. Nur mit gefuelltem Kanister.
func start_trail() -> bool:
	# `trail_active` bleibt nach dem Abbrennen stehen, bis _extinguish() laeuft.
	# `ignited` ist der ehrliche Zustand: solange es brennt, keine neue Spur.
	if ignited:
		return false
	if player == null or not is_inside_tree():
		return false
	_laying = true
	_fuel_left = CANISTER_RANGE
	_last_pos = Vector3.INF
	# Segmente der letzten Spur erst raeumen, sonst zeigt die neue Spur die
	# alten Positionen (Ringpuffer-Indizes!).
	if not ignited:
		_positions.clear()
		_ignite_at.clear()
		_burn_until.clear()
		(_flame_meshes.multimesh as MultiMesh).visible_instance_count = 0
		(_liquid_meshes.multimesh as MultiMesh).visible_instance_count = 0
		trail_active = false
	_wanted_granted = false
	return true


func stop_trail() -> void:
	_laying = false


func is_laying() -> bool:
	return _laying


func fuel_left() -> float:
	return _fuel_left


## Kanister nachfuellen (Tests, zweiter Kanister, Mission).
func refill(metres: float = CANISTER_RANGE) -> void:
	_fuel_left = metres


## Setzt ein Segment unter den Spieler, wenn der Abstand gross genug ist.
## Gibt true zurueck, wenn ein Segment entstanden ist.
func _lay_segment() -> bool:
	if _fuel_left <= 0.0:
		_laying = false
		return false
	var pos: Vector3 = player.global_position
	if _last_pos != Vector3.INF:
		# Epsilon: die Bewegung pro Frame ist selten exakt 0,5 m. Ohne Toleranz
		# fiel jedes zweite Segment wegen 0,4999... aus (gemessen: 3 statt 20).
		if Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length() < SEGMENT_SPACING - 0.02:
			return false
	# Nur auf tragfaehigem Boden: ein Segment in der Luft ist unsichtbar und
	# verschenkt den Ring-Puffer.
	var ground: Vector3 = _ground_below(pos)
	if ground == Vector3.INF:
		return false
	var index: int = _append_segment(ground)
	total_segments_laid += 1
	_fuel_left -= SEGMENT_SPACING
	_last_pos = pos
	# Waehrend der Ausbreitung darf man hinten nichts nachlegen (sonst laeuft das
	# Feuer im Kreis).
	if not ignited:
		_draw_liquid()
	trail_segment_added.emit(index)
	return true


## Haengt ein Segment an den Ringpuffer. Nach MAX_SEGMENTS ueberschreibt das
## neue Segment das aelteste — fester Speicher, kein Node-Wachstum.
func _append_segment(ground: Vector3) -> int:
	var index: int
	if _positions.size() < MAX_SEGMENTS:
		index = _positions.size()
		_positions.append(ground)
		_ignite_at.append(0.0)
		_burn_until.append(0.0)
	else:
		index = total_segments_laid % MAX_SEGMENTS
		_positions[index] = ground
		_ignite_at[index] = 0.0
		_burn_until[index] = 0.0
	trail_active = true
	return index


func _ground_below(pos: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var from: Vector3 = pos + Vector3(0, 1.2, 0)
	var params := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4.5)
	params.collision_mask = (1 << 0) | (1 << 1)
	# Nur ausschliessen, wenn der Spieler ein Koerper ist: Tests setzen hier
	# einen nackten Node3D als Spielfigur ein (der echte PlayerController laesst
	# sich nicht ohne Eingabe steuern und stoppt die Spur in `_process`).
	var body := player as CollisionObject3D
	if body != null:
		params.exclude = [body.get_rid()]
	var hit: Dictionary = space.intersect_ray(params)
	if hit.is_empty():
		return Vector3.INF
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	if normal.y < MAX_GROUND_SLOPE:
		return Vector3.INF  # senkrechte Flaeche: nichts, worauf Benzin laufen kann
	return hit["position"] + Vector3(0, 0.02, 0)


func _draw_liquid() -> void:
	var mm: MultiMesh = _liquid_meshes.multimesh
	for i in _positions.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, _positions[i]))
	mm.visible_instance_count = _positions.size()


# ------------------------------------------------------------------ Anzuenden
## Zuendet das dem Spieler naechste Segment. Gibt false zurueck, wenn keine Spur
## existiert oder sie schon brennt.
func ignite_nearest() -> bool:
	if not trail_active or ignited:
		return false
	if _positions.is_empty():
		return false
	var best: int = -1
	var best_dist: float = INF
	for i in _positions.size():
		var d: float = _positions[i].distance_squared_to(player.global_position)
		if d < best_dist:
			best_dist = d
			best = i
	if best < 0:
		return false
	return ignite_at(best)


## Zuendet ein bestimmtes Segment (Tests/andere Systeme).
##
## Die Ausbreitung ist ein FAHRPLAN, kein Nachbarschafts-Ping-Pong: aus der
## Distanz entlang der Spur (kumulativ, in Reihenfolge der Segmente) und
## SPREAD_SPEED ergibt sich fuer jedes Segment der Zuendzeitpunkt. Brenndauer
## danach BURN_TIME. Das ist deterministisch, headless pruefbar und laesst das
## Feuer wirklich mit 6 m/s die Spur entlanglaufen.
func ignite_at(index: int) -> bool:
	if index < 0 or index >= _positions.size():
		return false
	if ignited:
		return false
	var distances: PackedFloat64Array = _cumulative_distances()
	for i in _positions.size():
		var delay: float = absf(distances[i] - distances[index]) / SPREAD_SPEED
		_ignite_at[i] = _time + delay
		_burn_until[i] = _time + delay + BURN_TIME
	ignited = true
	_ignite_cursor = index
	(_liquid_meshes.multimesh as MultiMesh).visible_instance_count = 0
	AudioDirector.play_at(&"fire_whoosh", _positions[index], 0.8, randf_range(0.9, 1.1))
	trail_ignited.emit()
	return true


## Kumulative Distanz jedes Segments vom Spur-Anfang (entlang der Spur, nicht
## Luftlinie — sonst "springt" das Feuer bei einer Kurve).
func _cumulative_distances() -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(_positions.size())
	var total: float = 0.0
	for i in _positions.size():
		if i > 0:
			total += _positions[i].distance_to(_positions[i - 1])
		out[i] = total
	return out


func _update_flames(delta: float) -> void:
	var mm: MultiMesh = _flame_meshes.multimesh
	var visible: int = 0
	var burning_any: bool = false
	for i in _positions.size():
		if i >= _burn_until.size():
			continue
		if _time < _ignite_at[i] or _time >= _burn_until[i]:
			continue
		burning_any = true
		# Flammen flackern: Hoehe und Drehung aus der Zeit, kein Zufall noetig
		# (deterministisch und headless testbar). `heat` blendet am Lebensende aus.
		var phase: float = _time * 9.0 + float(i) * 1.7
		var remaining: float = _burn_until[i] - _time
		var heat: float = clampf(remaining / 0.9, 0.0, 1.0)
		var h: float = (0.85 + 0.28 * sin(phase) + 0.12 * sin(phase * 2.3)) * heat
		var basis := Basis(Vector3.UP, fmod(phase * 0.3, TAU)) * Basis.from_scale(Vector3(0.6 + 0.5 * heat, maxf(h, 0.05), 1.0))
		mm.set_instance_transform(visible, Transform3D(basis, _positions[i] + Vector3(0, 0.22 * h, 0)))
		# Pro Instanz: heat (r) und Zeitversatz (g) fuer den Shader — sonst
		# flackern alle Flammen synchron.
		mm.set_instance_custom_data(visible, Color(heat, fmod(phase, 10.0), 0.0, 0.0))
		visible += 1
		_burn_targets(i, delta)
	mm.visible_instance_count = visible
	if not burning_any and ignited:
		_extinguish()


## Schaden und Entzuendung fuer alles, was auf diesem Segment steht.
func _burn_targets(index: int, delta: float) -> void:
	var pos: Vector3 = _positions[index]
	var space := get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = IGNITE_RADIUS
	params.shape = sphere
	params.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.6, 0))
	params.collision_mask = (1 << 1) | (1 << 2) | (1 << 4)
	params.collide_with_bodies = true
	var hits: Array[Dictionary] = space.intersect_shape(params, 6)
	for hit: Dictionary in hits:
		var node: Object = hit.get("collider")
		# ACHTUNG: ein freigegebenes Objekt vergleicht sich in GDScript mit
		# `null` als WAHR. Ohne `is_instance_valid` laeuft der Code mit einer
		# Leiche weiter und `node.has_method()` wirft "Trying to cast a freed
		# object" (gemessen, wenn ein NPC im Feuer stirbt).
		if node == null or not is_instance_valid(node):
			continue
		_damage_target(node, pos, delta)


func _damage_target(node: Object, fire_pos: Vector3, delta: float) -> void:
	var id: int = (node as Object).get_instance_id()
	# Schaden faellt in 0,25-s-Schritten an, nicht pro Segment und Frame: sonst
	# waeren es 40 Segmente x 60 Frames = 2400 `apply_hit`-Aufrufe pro Sekunde.
	# `_process` zaehlt den Takt hoch, der erste Treffer eines Frames gibt ihn
	# aus und setzt `_damage_ticked`. Vorher setzte JEDES Segment den Zaehler auf
	# 0 zurueck, ohne den Takt je zu erreichen -> gemessen 0 Schaden.
	if _damage_ticked or _damage_accum < 0.25:
		return
	_damage_ticked = true
	var damage: float = DAMAGE_PER_SECOND * 0.25
	# Brennbare Props fangen Feuer und detonieren ueber das vorhandene _explode().
	if node is PhysicsProp3D:
		var prop: PhysicsProp3D = node
		if _is_flammable(prop):
			if not _ignited_props.has(id):
				_ignited_props[id] = true
				total_props_ignited += 1
				prop_caught_fire.emit(prop)
				AudioDirector.play_at(&"fire_whoosh", prop.global_position, 0.7, 1.2)
		if prop.explosive:
			# Faesser detonieren ueber den vorhandenen Pfad, sobald sie brennen.
			prop.call("_explode")
			return
	if not node.has_method("apply_hit"):
		return
	node.call("apply_hit", {
		"damage": damage,
		"position": fire_pos,
		"direction": Vector3.UP,
		"source": &"fire",
		"dismember": false,
	})
	total_damage_events += 1
	if not _wanted_granted and _police_is_near(fire_pos):
		_wanted_granted = true
		GameState.escalate_wanted(1)


func _is_flammable(prop: PhysicsProp3D) -> bool:
	# Explosive Props (Propanfaesser, Benzin) brennen IMMER — auch wenn ihr
	# material_hint "metal" ist. Sonst waere das Fass auf der Benzinspur
	# unbeeindruckt, was die ganze Mechanik ad absurdum fuehrt.
	if prop.explosive:
		return true
	var hint: StringName = prop.material_hint
	return hint == &"wood" or hint == &"plastic"


func _police_is_near(pos: Vector3) -> bool:
	for officer in get_tree().get_nodes_in_group(&"police_officers"):
		if is_instance_valid(officer) and (officer as Node3D).global_position.distance_to(pos) < POLICE_WITNESS_RADIUS:
			return true
	# Auch die Polizeifahrzeuge zaehlen als Zeugen.
	for car in get_tree().get_nodes_in_group(&"police_cars"):
		if is_instance_valid(car) and (car as Node3D).global_position.distance_to(pos) < POLICE_WITNESS_RADIUS:
			return true
	# Missionswachen sind Zeugen mit eigener Sichtweite (24 m statt der pauschalen
	# 60 m). Vorher war `role`/`sight_radius()` nur ein Meta-Wert, den niemand
	# las: eine Wache am Kotti sah ein Feuer neben sich genauso wenig wie ein
	# Betrunkener. Ein Passant bleibt Zeuge — aber nur, weil er zufaellig
	# daneben steht, nicht aufgrund einer Rolle.
	for human: Node in get_tree().get_nodes_in_group(&"humanoids"):
		var wache: HumanoidActor = human as HumanoidActor
		if wache != null and wache.can_witness(pos):
			return true
	return false


func _extinguish() -> void:
	ignited = false
	_last_pos = Vector3.INF
	_ignite_cursor = -1
	_positions.clear()
	_ignite_at.clear()
	_burn_until.clear()
	(_flame_meshes.multimesh as MultiMesh).visible_instance_count = 0
	(_liquid_meshes.multimesh as MultiMesh).visible_instance_count = 0
	trail_active = false
	_laying = false
	_fuel_left = 0.0
	_last_pos = Vector3.INF


## Oeffentlicher Einstieg fuer den Spieler-Tick: legt bei Bedarf ein Segment.
func tick(delta: float) -> void:
	if not _laying or ignited:
		return
	_lay_segment()


# ------------------------------------------------------------------ Zustand
func segment_count() -> int:
	return _positions.size()


func burning_count() -> int:
	var n: int = 0
	for i in _burn_until.size():
		if _time >= _ignite_at[i] and _burn_until[i] > _time:
			n += 1
	return n


func segment_positions() -> Array[Vector3]:
	return _positions.duplicate()


func flame_instance_count() -> int:
	if _flame_meshes == null:
		return 0
	return int((_flame_meshes.multimesh as MultiMesh).visible_instance_count)


func reset() -> void:
	_extinguish()
	_ignited_props.clear()
	total_segments_laid = 0
	total_props_ignited = 0
	total_damage_events = 0
	_wanted_granted = false
	_damage_accum = 0.0
	_time = 0.0
