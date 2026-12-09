class_name FireSystem
extends Node3D
## Postal-2-Mechanik "brennbare Benzin-/Alkoholspur".
##
## Unterstuetzt Benzin (`FuelType.GASOLINE`) und Alkohol (`FuelType.ALCOHOL`).
## Beides zeichnet mit exakt 2 MultiMeshInstance3D-Knoten (`FuelTrail` und `Flames`)
## und 0 Partikeln — kompatibel mit mobile und gl_compatibility.

signal trail_segment_added(index: int)
signal trail_ignited
signal trail_extinguished(count: int)
signal fuel_type_changed(kind: int)
signal fire_reached(pos: Vector3)
signal prop_caught_fire(prop: Node3D)

enum FuelType { GASOLINE = 0, ALCOHOL = 1 }

const MAX_SEGMENTS: int = 40
const SEGMENT_SPACING: float = 0.5
const SPREAD_SPEED: float = 6.0
const ALCOHOL_SPREAD_SPEED: float = 8.5
const BURN_TIME: float = 8.0
const ALCOHOL_BURN_TIME: float = 5.5
const IGNITE_RADIUS: float = 1.6
const DAMAGE_PER_SECOND: float = 14.0
const ALCOHOL_DPS: float = 11.5
const CANISTER_RANGE: float = 14.0
const ALCOHOL_RANGE: float = 9.5
const MAX_GROUND_SLOPE: float = 0.5
const POLICE_WITNESS_RADIUS: float = 60.0

var player: Node3D = null
var trail_active: bool = false
var ignited: bool = false
var fuel_type: FuelType = FuelType.GASOLINE
var _laying: bool = false

var _positions: Array[Vector3] = []
var _segment_kinds: PackedByteArray = PackedByteArray()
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
var _damage_ticked: bool = false

var total_segments_laid: int = 0
var total_props_ignited: int = 0
var total_damage_events: int = 0
var total_extinguished: int = 0


func setup(p: Node3D) -> void:
	player = p
	add_to_group(&"fire_system")
	_build_meshes()


func set_fuel_type(kind: int) -> void:
	var clamped: FuelType = FuelType.ALCOHOL if kind == int(FuelType.ALCOHOL) else FuelType.GASOLINE
	if clamped == fuel_type:
		return
	fuel_type = clamped
	fuel_type_changed.emit(int(fuel_type))


func toggle_fuel_type() -> int:
	set_fuel_type(FuelType.ALCOHOL if fuel_type == FuelType.GASOLINE else FuelType.GASOLINE)
	return int(fuel_type)


func fuel_type_name() -> String:
	return "Alkohol" if fuel_type == FuelType.ALCOHOL else "Benzin"


func _build_meshes() -> void:
	var liquid_mm := MultiMesh.new()
	liquid_mm.transform_format = MultiMesh.TRANSFORM_3D
	liquid_mm.use_colors = true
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
	_liquid_material.albedo_color = Color.WHITE
	_liquid_material.vertex_color_use_as_albedo = true
	_liquid_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_liquid_material.roughness = 0.15
	_liquid_material.metallic = 0.35
	_liquid_meshes.material_override = _liquid_material
	_liquid_meshes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_liquid_meshes)

	var flame_mm := MultiMesh.new()
	flame_mm.transform_format = MultiMesh.TRANSFORM_3D
	flame_mm.use_custom_data = true
	flame_mm.instance_count = MAX_SEGMENTS
	flame_mm.visible_instance_count = 0
	var fquad := QuadMesh.new()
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
		_damage_accum += delta
		_damage_ticked = false
		if ignited and is_inside_tree():
			var wn: Node = get_tree().get_first_node_in_group(&"weather_system")
			if wn != null and String(wn.get("kind")) in ["rain", "storm"]:
				var damp: float = delta * (2.6 if String(wn.get("kind")) == "storm" else 1.2)
				for i in _burn_until.size():
					if _burn_until[i] > _time:
						_burn_until[i] -= damp
		_update_flames(delta)


func start_trail(kind_override: int = -1) -> bool:
	if ignited:
		return false
	if player == null or not is_inside_tree():
		return false
	if kind_override >= 0:
		set_fuel_type(kind_override)
	_laying = true
	_fuel_left = ALCOHOL_RANGE if fuel_type == FuelType.ALCOHOL else CANISTER_RANGE
	_last_pos = Vector3.INF
	if not ignited:
		_positions.clear()
		_segment_kinds.clear()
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


func refill(metres: float = CANISTER_RANGE) -> void:
	_fuel_left = metres


func _lay_segment() -> bool:
	if _fuel_left <= 0.0:
		_laying = false
		return false
	var pos: Vector3 = player.global_position
	if _last_pos != Vector3.INF:
		if Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length() < SEGMENT_SPACING - 0.02:
			return false
	var ground: Vector3 = _ground_below(pos)
	if ground == Vector3.INF:
		return false
	var index: int = _append_segment(ground)
	total_segments_laid += 1
	_fuel_left -= SEGMENT_SPACING
	_last_pos = pos
	if total_segments_laid % 4 == 1:
		AudioDirector.play_at(&"fuel_pour", pos, 0.38, randf_range(0.90, 1.12))
	if not ignited:
		_draw_liquid()
	trail_segment_added.emit(index)
	return true


func _append_segment(ground: Vector3) -> int:
	var index: int
	var kind_byte: int = int(fuel_type)
	if _positions.size() < MAX_SEGMENTS:
		index = _positions.size()
		_positions.append(ground)
		_segment_kinds.append(kind_byte)
		_ignite_at.append(0.0)
		_burn_until.append(0.0)
	else:
		index = total_segments_laid % MAX_SEGMENTS
		_positions[index] = ground
		_segment_kinds[index] = kind_byte
		_ignite_at[index] = 0.0
		_burn_until[index] = 0.0
	trail_active = true
	return index


func _ground_below(pos: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var from: Vector3 = pos + Vector3(0, 1.2, 0)
	var params := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4.5)
	params.collision_mask = (1 << 0) | (1 << 1)
	var body := player as CollisionObject3D
	if body != null:
		params.exclude = [body.get_rid()]
	var hit: Dictionary = space.intersect_ray(params)
	if hit.is_empty():
		return Vector3.INF
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	if normal.y < MAX_GROUND_SLOPE:
		return Vector3.INF
	return hit["position"] + Vector3(0, 0.02, 0)


func _draw_liquid() -> void:
	var mm: MultiMesh = _liquid_meshes.multimesh
	for i in _positions.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, _positions[i]))
		var is_alc: bool = i < _segment_kinds.size() and int(_segment_kinds[i]) == int(FuelType.ALCOHOL)
		var col: Color = Color(0.68, 0.86, 0.96, 0.52) if is_alc else Color(0.42, 0.35, 0.12, 0.62)
		mm.set_instance_color(i, col)
	mm.visible_instance_count = _positions.size()


func ignite_nearest() -> bool:
	if not trail_active or ignited or _positions.is_empty() or player == null:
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


## Zuendet nahes Segment durch Funken (z. B. Schuss/Granate auf eine Spur).
func ignite_near_world(world_pos: Vector3, radius: float = 1.8) -> bool:
	if not trail_active or ignited or _positions.is_empty():
		return false
	var best: int = -1
	var best_d2: float = radius * radius
	for i in _positions.size():
		var d2: float = _positions[i].distance_squared_to(world_pos)
		if d2 <= best_d2:
			best_d2 = d2
			best = i
	if best < 0:
		return false
	return ignite_at(best)


func ignite_at(index: int) -> bool:
	if index < 0 or index >= _positions.size() or ignited:
		return false
	var distances: PackedFloat64Array = _cumulative_distances()
	for i in _positions.size():
		var is_alc: bool = i < _segment_kinds.size() and int(_segment_kinds[i]) == int(FuelType.ALCOHOL)
		var spd: float = ALCOHOL_SPREAD_SPEED if is_alc else SPREAD_SPEED
		var burn_dur: float = ALCOHOL_BURN_TIME if is_alc else BURN_TIME
		var delay: float = absf(distances[i] - distances[index]) / spd
		_ignite_at[i] = _time + delay
		_burn_until[i] = _time + delay + burn_dur
	ignited = true
	_ignite_cursor = index
	(_liquid_meshes.multimesh as MultiMesh).visible_instance_count = 0
	AudioDirector.play_at(&"fire_whoosh", _positions[index], 0.8, randf_range(0.9, 1.1))
	fire_reached.emit(_positions[index])
	trail_ignited.emit()
	return true


## Loescht brennende Segmente in der Naehe (z. B. durch Urinstrahl / Wasser).
func extinguish_near(world_pos: Vector3, radius: float = 2.0) -> int:
	if not trail_active or _positions.is_empty():
		return 0
	var r2: float = radius * radius
	var cleared: int = 0
	for i in _positions.size():
		if _positions[i].distance_squared_to(world_pos) <= r2:
			if i < _burn_until.size() and _burn_until[i] > _time:
				_burn_until[i] = 0.0
				_ignite_at[i] = 0.0
				cleared += 1
	if cleared > 0:
		total_extinguished += cleared
		AudioDirector.play_at(&"fire_extinguish", world_pos, 0.7, randf_range(0.92, 1.08))
		trail_extinguished.emit(cleared)
		if burning_count() == 0 and ignited:
			_extinguish()
	return cleared


func is_burning_near(world_pos: Vector3, radius: float = 2.5) -> bool:
	if not ignited:
		return false
	var r2: float = radius * radius
	for i in _positions.size():
		if i < _burn_until.size() and _time >= _ignite_at[i] and _burn_until[i] > _time:
			if _positions[i].distance_squared_to(world_pos) <= r2:
				return true
	return false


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
		var phase: float = _time * 9.0 + float(i) * 1.7
		var remaining: float = _burn_until[i] - _time
		var heat: float = clampf(remaining / 0.9, 0.0, 1.0)
		var h: float = (0.85 + 0.28 * sin(phase) + 0.12 * sin(phase * 2.3)) * heat
		var basis := Basis(Vector3.UP, fmod(phase * 0.3, TAU)) * Basis.from_scale(Vector3(0.6 + 0.5 * heat, maxf(h, 0.05), 1.0))
		mm.set_instance_transform(visible, Transform3D(basis, _positions[i] + Vector3(0, 0.22 * h, 0)))
		var is_alc: float = 1.0 if (i < _segment_kinds.size() and int(_segment_kinds[i]) == int(FuelType.ALCOHOL)) else 0.0
		mm.set_instance_custom_data(visible, Color(heat, fmod(phase, 10.0), is_alc, 0.0))
		visible += 1
		_burn_targets(i, delta)
	mm.visible_instance_count = visible
	if not burning_any and ignited:
		_extinguish()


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
		if node == null or not is_instance_valid(node):
			continue
		_damage_target(node, pos, delta, index)


func _damage_target(node: Object, fire_pos: Vector3, _delta: float, index: int = 0) -> void:
	var id: int = node.get_instance_id()
	if _damage_ticked or _damage_accum < 0.25:
		return
	_damage_ticked = true
	var is_alc: bool = index < _segment_kinds.size() and int(_segment_kinds[index]) == int(FuelType.ALCOHOL)
	var dps: float = ALCOHOL_DPS if is_alc else DAMAGE_PER_SECOND
	var damage: float = dps * 0.25
	if node is PhysicsProp3D:
		var prop: PhysicsProp3D = node
		if _is_flammable(prop):
			if not _ignited_props.has(id):
				_ignited_props[id] = true
				total_props_ignited += 1
				prop_caught_fire.emit(prop)
				AudioDirector.play_at(&"fire_whoosh", prop.global_position, 0.7, 1.2)
		if prop.explosive:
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
	if prop.explosive:
		return true
	var hint: StringName = prop.material_hint
	return hint == &"wood" or hint == &"plastic"


func _police_is_near(pos: Vector3) -> bool:
	for officer in get_tree().get_nodes_in_group(&"police_officers"):
		if is_instance_valid(officer) and (officer as Node3D).global_position.distance_to(pos) < POLICE_WITNESS_RADIUS:
			return true
	for car in get_tree().get_nodes_in_group(&"police_cars"):
		if is_instance_valid(car) and (car as Node3D).global_position.distance_to(pos) < POLICE_WITNESS_RADIUS:
			return true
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
	_segment_kinds.clear()
	_ignite_at.clear()
	_burn_until.clear()
	(_flame_meshes.multimesh as MultiMesh).visible_instance_count = 0
	(_liquid_meshes.multimesh as MultiMesh).visible_instance_count = 0
	trail_active = false
	_laying = false
	_fuel_left = 0.0


func tick(_delta: float) -> void:
	if not _laying or ignited:
		return
	_lay_segment()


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
	total_extinguished = 0
	_wanted_granted = false
	_damage_accum = 0.0
	_time = 0.0


func handle_player_input(p: Node, delta: float) -> void:
	if p == null:
		return
	if Input.is_action_just_pressed("cycle_fuel"):
		var next_kind: int = 1 - int(p.get("active_fuel_kind"))
		p.set("active_fuel_kind", next_kind)
		var hud_node: Variant = p.get("_hud")
		if hud_node != null and (hud_node as Node).has_method("show_toast"):
			var msg: String = "Brennstoff: Alkohol (blaue Flamme, %d)" % int(p.get("alcohol_bottles")) \
				if next_kind == int(FuelType.ALCOHOL) else "Brennstoff: Benzin (%d)" % int(p.get("fuel_canisters"))
			(hud_node as Node).call("show_toast", msg, 1.8)
	var kind: int = int(p.get("active_fuel_kind"))
	var stock: int = int(p.get("alcohol_bottles")) if kind == int(FuelType.ALCOHOL) else int(p.get("fuel_canisters"))
	var was_laying: bool = bool(p.get("_fuel_was_laying"))
	if Input.is_action_pressed("lay_fuel") and stock > 0:
		if not is_laying():
			if not start_trail(kind):
				return
		tick(delta)
		p.set("_fuel_was_laying", true)
	elif was_laying:
		stop_trail()
		if kind == int(FuelType.ALCOHOL):
			p.set("alcohol_bottles", maxi(int(p.get("alcohol_bottles")) - 1, 0))
		else:
			p.set("fuel_canisters", maxi(int(p.get("fuel_canisters")) - 1, 0))
		p.set("_fuel_was_laying", false)
	if Input.is_action_just_pressed("ignite_fuel"):
		ignite_nearest()

