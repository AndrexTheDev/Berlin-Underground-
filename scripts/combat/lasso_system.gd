class_name LassoSystem
extends Node3D
## RDR2-inspiriertes 1-Punkt-Lasso UND Just-Cause-/Garry's-Mod-artiges
## physikalisches 2-Punkt-Seilsystem (`RopeTether`).
##
## Modi:
##  1. Klassisches Einhand-Lasso (`throw_lasso`, `attach_to`, `reel_in`, `try_hogtie`)
##  2. Universeller 2-Punkt-Tether (`shoot_tether_point`, `create_tether_between`):
##     Befestigt Seile physikalisch zwischen beliebigen zwei Zielen:
##      * Fahrzeug <-> NPC (NPC geht sofort in Jolt-Ragdoll & wird geschleift!)
##      * Auto <-> Auto / Prop / Gebaeude / Spielplatz / OePNV-Zug

signal lasso_thrown()
signal lasso_attached(target: Node3D)
signal target_hogtied(actor: Node3D)
signal lasso_released()
signal tether_started_point_a(world_pos: Vector3, target_node: Node)
signal tether_created(tether: RopeTether)
signal tether_released_all(count: int)

enum State { IDLE, THROWN, ATTACHED }

const NODE_COUNT: int = 16
const MAX_THROW_RANGE: float = 18.0
const MAX_TETHER_RANGE: float = 30.0
const MAX_TETHERS: int = 8
const THROW_SPEED: float = 28.0
const MAX_ROPE_LENGTH: float = 6.5
const MIN_ROPE_LENGTH: float = 1.4
const HOGTIE_RANGE: float = 2.6
const SOLVER_ITERATIONS: int = 6

var player: Node3D = null
var state: State = State.IDLE
var target: Node3D = null
var rope_length: float = 5.2
var tether_mode: bool = false
var pending_anchor: Dictionary = {}
var active_tethers: Array[RopeTether] = []

var _tip_pos: Vector3 = Vector3.ZERO
var _tip_vel: Vector3 = Vector3.ZERO
var _throw_origin: Vector3 = Vector3.ZERO
var _pts: PackedVector3Array = PackedVector3Array()
var _prev: PackedVector3Array = PackedVector3Array()

var _rope_mesh_inst: MeshInstance3D = null
var _imm: ImmediateMesh = null
var _loop_mesh: MeshInstance3D = null
var _tether_mesh_inst: MeshInstance3D = null
var _tether_imm: ImmediateMesh = null
var _pin_a_marker: MeshInstance3D = null

var total_throws: int = 0
var total_catches: int = 0
var total_hogties: int = 0
var total_tethers_created: int = 0


func setup(p: Node3D) -> void:
	player = p
	_pts.resize(NODE_COUNT)
	_prev.resize(NODE_COUNT)
	_build_visuals()


func _build_visuals() -> void:
	_imm = ImmediateMesh.new()
	_rope_mesh_inst = MeshInstance3D.new()
	_rope_mesh_inst.name = "LassoRopeMesh"
	_rope_mesh_inst.mesh = _imm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.74, 0.58, 0.34)
	mat.roughness = 0.88
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rope_mesh_inst.material_override = mat
	_rope_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rope_mesh_inst.visible = false
	add_child(_rope_mesh_inst)

	_loop_mesh = MeshInstance3D.new()
	_loop_mesh.name = "LassoLoop"
	var tor := TorusMesh.new()
	tor.inner_radius = 0.24
	tor.outer_radius = 0.28
	_loop_mesh.mesh = tor
	_loop_mesh.material_override = mat
	_loop_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_loop_mesh.visible = false
	add_child(_loop_mesh)

	_tether_imm = ImmediateMesh.new()
	_tether_mesh_inst = MeshInstance3D.new()
	_tether_mesh_inst.name = "TwoPointTethersMesh"
	_tether_mesh_inst.mesh = _tether_imm
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(0.86, 0.66, 0.28)
	tmat.roughness = 0.72
	tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tether_mesh_inst.material_override = tmat
	_tether_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tether_mesh_inst.visible = false
	add_child(_tether_mesh_inst)

	_pin_a_marker = MeshInstance3D.new()
	_pin_a_marker.name = "TetherAnchorAMarker"
	var sph := SphereMesh.new()
	sph.radius = 0.11
	sph.height = 0.22
	_pin_a_marker.mesh = sph
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.98, 0.52, 0.18)
	pmat.emission_enabled = true
	pmat.emission = Color(0.98, 0.45, 0.12)
	pmat.emission_energy_multiplier = 2.4
	_pin_a_marker.material_override = pmat
	_pin_a_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pin_a_marker.visible = false
	add_child(_pin_a_marker)


func is_active() -> bool:
	return state != State.IDLE or not active_tethers.is_empty() or not pending_anchor.is_empty()


func is_dragging() -> bool:
	return state == State.ATTACHED


func has_tethers() -> bool:
	return not active_tethers.is_empty()


func toggle_tether_mode() -> bool:
	tether_mode = not tether_mode
	if not tether_mode:
		pending_anchor.clear()
		if _pin_a_marker != null:
			_pin_a_marker.visible = false
	return tether_mode


func get_interact_prompt() -> String:
	if can_hogtie():
		return "[E] Ziel fesseln (Hogtie)  |  [RMB] Einholen"
	if not pending_anchor.is_empty():
		return "[RMB/LMB] Zweiten Seilpunkt (B) setzen  |  [H] Abbrechen"
	if not active_tethers.is_empty():
		return "2-Punkt-Seile: %d aktiv  |  [R] Einziehen  |  [H] Alle loesen" % active_tethers.size()
	return "[RMB] 2-Punkt-Seil (A->B)  |  [R] Einziehen  |  [H] Loesen"


func try_hogtie_bound_target() -> bool:
	return try_hogtie()


func release_lasso() -> void:
	release()
	clear_all_tethers()


func can_hogtie() -> bool:
	if state != State.ATTACHED or target == null or not is_instance_valid(target):
		return false
	if not (target is HumanoidActor) or target.get("dead") == true:
		return false
	return _hand_anchor().distance_to(target.global_position) <= HOGTIE_RANGE


func _hand_anchor() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.ZERO
	var cur_veh: Variant = player.get("current_vehicle")
	if cur_veh is Node3D and is_instance_valid(cur_veh):
		return (cur_veh as Node3D).global_position + Vector3(0.0, 1.35, 0.0)
	return player.global_position + Vector3(0.0, 1.25, 0.0)


func _aim_ray_origin_dir() -> Array[Vector3]:
	if player == null or not is_instance_valid(player):
		return [Vector3.ZERO, Vector3.FORWARD]
	var cam: Variant = player.get("camera")
	if cam is Camera3D:
		var c3 := cam as Camera3D
		return [c3.global_position + (-c3.global_transform.basis.z * 0.45), -c3.global_transform.basis.z]
	return [_hand_anchor(), -player.global_transform.basis.z]


func shoot_tether_point(from: Vector3 = Vector3.INF, dir: Vector3 = Vector3.INF,
		max_range: float = MAX_TETHER_RANGE) -> Dictionary:
	if player == null or not is_inside_tree():
		return {"ok": false, "reason": "no_player"}
	if from == Vector3.INF:
		var aim: Array[Vector3] = _aim_ray_origin_dir()
		from = aim[0]
		dir = aim[1]
	var ep: Dictionary = _raycast_tether_endpoint(from, dir.normalized(), max_range)
	if ep.is_empty():
		return {"ok": false, "reason": "no_hit"}
	if pending_anchor.is_empty():
		pending_anchor = ep
		var wp: Vector3 = ep.get("world_pos", Vector3.ZERO) as Vector3
		AudioDirector.play_at(&"lasso_throw", wp, 0.55, 1.15)
		tether_started_point_a.emit(wp, ep.get("node", null) as Node)
		return {"ok": true, "step": "point_a", "pos": wp, "node": ep.get("node", null)}
	var anchor_a: Dictionary = pending_anchor
	pending_anchor = {}
	if _pin_a_marker != null:
		_pin_a_marker.visible = false
	var tether: RopeTether = create_tether(anchor_a, ep)
	return {
		"ok": tether != null,
		"step": "point_b",
		"tether": tether,
		"pos": ep.get("world_pos", Vector3.ZERO),
		"count": active_tethers.size(),
	}


func _raycast_tether_endpoint(from: Vector3, dir: Vector3, max_range: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var params := PhysicsRayQueryParameters3D.create(from, from + dir * max_range)
	params.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4) | (1 << 5)
	params.collide_with_areas = true
	if player is CollisionObject3D:
		params.exclude = [(player as CollisionObject3D).get_rid()]
	var hit: Dictionary = space.intersect_ray(params)
	if hit.is_empty():
		return {}
	var wpos: Vector3 = hit.get("position", Vector3.ZERO) as Vector3
	var col: Object = hit.get("collider")
	return _build_endpoint_from_collider(col, wpos)


func _build_endpoint_from_collider(col: Object, wpos: Vector3) -> Dictionary:
	var target_node: Node3D = null
	var bone_name: StringName = HumanoidActor.BONE_PELVIS
	if col is Node3D:
		var c3 := col as Node3D
		if c3.has_meta(&"owner_actor"):
			var own: Variant = c3.get_meta(&"owner_actor")
			if own is HumanoidActor and is_instance_valid(own):
				target_node = own as HumanoidActor
				bone_name = c3.get_meta(&"bone", HumanoidActor.BONE_PELVIS) as StringName
		elif c3.has_meta(&"transit_vehicle"):
			var tv: Variant = c3.get_meta(&"transit_vehicle")
			if tv is TransitVehicle and is_instance_valid(tv):
				target_node = tv as TransitVehicle
		elif c3 is PhysicalBone3D:
			var cur: Node = c3.get_parent()
			while cur != null and not (cur is HumanoidActor):
				cur = cur.get_parent()
			if cur is HumanoidActor:
				target_node = cur as HumanoidActor
				bone_name = (c3 as PhysicalBone3D).bone_name
		else:
			target_node = c3
	if target_node is HumanoidActor:
		var actor := target_node as HumanoidActor
		if bone_name == HumanoidActor.BONE_PELVIS:
			bone_name = actor.nearest_bone_name(wpos)
		return {
			"node": actor,
			"bone": bone_name,
			"local_pos": Vector3.ZERO,
			"world_pos": wpos,
			"had_node": true,
		}
	if target_node != null and not (target_node is StaticBody3D):
		return {
			"node": target_node,
			"local_pos": target_node.to_local(wpos),
			"world_pos": wpos,
			"had_node": true,
		}
	return {
		"node": null,
		"local_pos": wpos,
		"world_pos": wpos,
		"had_node": false,
	}


func create_tether_between(node_a: Node3D, world_a: Vector3,
		node_b: Node3D, world_b: Vector3, rest_len: float = -1.0) -> RopeTether:
	var ep_a: Dictionary = _build_endpoint_from_collider(node_a, world_a)
	var ep_b: Dictionary = _build_endpoint_from_collider(node_b, world_b)
	return create_tether(ep_a, ep_b, rest_len)


func create_tether(ep_a: Dictionary, ep_b: Dictionary, rest_len: float = -1.0) -> RopeTether:
	var na: Variant = ep_a.get("node", null)
	var nb: Variant = ep_b.get("node", null)
	if na != null and na == nb and na is HumanoidActor:
		return null
	if active_tethers.size() >= MAX_TETHERS:
		var oldest: RopeTether = active_tethers.pop_front() as RopeTether
		if oldest != null:
			oldest.release()
	var tether := RopeTether.new()
	tether.init_tether(ep_a, ep_b, rest_len)
	active_tethers.append(tether)
	total_tethers_created += 1
	var snd_pos: Vector3 = tether.resolve_point(ep_b)
	AudioDirector.play_at(&"lasso_tie", snd_pos, 0.72, randf_range(0.92, 1.08))
	tether_created.emit(tether)
	return tether


func reel_all_tethers(delta: float) -> void:
	for t: RopeTether in active_tethers:
		if t != null and t.is_valid():
			t.reel_in(5.0 * delta)


func clear_all_tethers() -> int:
	var count: int = active_tethers.size()
	for t: RopeTether in active_tethers:
		if t != null:
			t.release()
	active_tethers.clear()
	pending_anchor.clear()
	if _pin_a_marker != null:
		_pin_a_marker.visible = false
	if _tether_mesh_inst != null:
		_tether_mesh_inst.visible = false
	if count > 0:
		tether_released_all.emit(count)
	return count


func throw_lasso(from: Vector3 = Vector3.INF, dir: Vector3 = Vector3.INF) -> bool:
	if player == null or not is_inside_tree():
		return false
	if tether_mode:
		var r: Dictionary = shoot_tether_point(from, dir)
		return bool(r.get("ok", false))
	if state == State.ATTACHED:
		release()
		return false
	if state == State.THROWN:
		return false
	if from == Vector3.INF:
		var aim: Array[Vector3] = _aim_ray_origin_dir()
		from = aim[0]
		dir = aim[1]
	var d: Vector3 = dir.normalized()
	if d.length_squared() < 0.01:
		d = Vector3.FORWARD
	state = State.THROWN
	target = null
	rope_length = 5.2
	_throw_origin = from
	_tip_pos = from + d * 0.45
	_tip_vel = d * THROW_SPEED + Vector3(0.0, 3.4, 0.0)
	for i in NODE_COUNT:
		var t: float = float(i) / float(NODE_COUNT - 1)
		var p: Vector3 = from.lerp(_tip_pos, t)
		_pts[i] = p
		_prev[i] = p
	_rope_mesh_inst.visible = true
	_loop_mesh.visible = true
	total_throws += 1
	AudioDirector.play_at(&"lasso_throw", from, 0.65, randf_range(0.92, 1.08))
	lasso_thrown.emit()
	return true


func attach_to(hit_target: Node3D) -> void:
	if hit_target == null or not is_instance_valid(hit_target):
		return
	target = hit_target
	state = State.ATTACHED
	var dist: float = _hand_anchor().distance_to(hit_target.global_position)
	rope_length = clampf(dist, 2.2, MAX_ROPE_LENGTH)
	total_catches += 1
	if hit_target is HumanoidActor:
		var actor := hit_target as HumanoidActor
		actor.lassoed = true
		if not actor.dead:
			actor.knocked_down = true
			actor.set("_stun_t", maxf(float(actor.get("_stun_t")), 2.0))
	_rope_mesh_inst.visible = true
	_loop_mesh.visible = true
	AudioDirector.play_at(&"lasso_tie", hit_target.global_position, 0.72, 1.0)
	lasso_attached.emit(hit_target)


func reel_in(delta: float) -> void:
	if state == State.ATTACHED:
		rope_length = maxf(rope_length - 3.6 * delta, MIN_ROPE_LENGTH)
	reel_all_tethers(delta)


func try_hogtie() -> bool:
	if not can_hogtie():
		return false
	var actor := target as HumanoidActor
	actor.set_hogtied(true)
	total_hogties += 1
	target_hogtied.emit(actor)
	if player != null and actor.role != HumanoidActor.Role.GUARD:
		GameState.report_crime_event(8.0, actor.global_position)
	release()
	return true


func release() -> void:
	if target != null and is_instance_valid(target) and target is HumanoidActor:
		(target as HumanoidActor).lassoed = false
	target = null
	state = State.IDLE
	if _rope_mesh_inst != null:
		_rope_mesh_inst.visible = false
	if _loop_mesh != null:
		_loop_mesh.visible = false
	lasso_released.emit()


func _physics_process(delta: float) -> void:
	_step_tethers(delta)
	if state == State.IDLE:
		return
	if player == null or not is_instance_valid(player):
		release()
		return
	var anchor: Vector3 = _hand_anchor()
	if state == State.THROWN:
		_step_flight(anchor, delta)
	elif state == State.ATTACHED:
		if target == null or not is_instance_valid(target):
			release()
			return
		_step_drag(anchor, delta)
	_solve_verlet(anchor, _tip_pos, delta)
	_redraw_rope()


func _step_tethers(delta: float) -> void:
	var kept: Array[RopeTether] = []
	for t: RopeTether in active_tethers:
		if t == null or not t.is_valid():
			if t != null:
				t.release()
			continue
		t.step(delta)
		kept.append(t)
	active_tethers = kept
	_redraw_tethers()


func _redraw_tethers() -> void:
	if _tether_imm == null or _tether_mesh_inst == null:
		return
	var show_pending: bool = not pending_anchor.is_empty() and player != null and is_instance_valid(player)
	if _pin_a_marker != null:
		_pin_a_marker.visible = show_pending
		if show_pending:
			_pin_a_marker.global_position = RopeTether.new().resolve_point(pending_anchor)
	if active_tethers.is_empty() and not show_pending:
		_tether_mesh_inst.visible = false
		return
	_tether_mesh_inst.visible = true
	_tether_imm.clear_surfaces()
	_tether_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for t: RopeTether in active_tethers:
		for i: int in t.pts.size() - 1:
			_emit_rope_quad(_tether_imm, t.pts[i], t.pts[i + 1], 0.022)
	if show_pending:
		var pa: Vector3 = _pin_a_marker.global_position
		var aim: Array[Vector3] = _aim_ray_origin_dir()
		var pb: Vector3 = aim[0] + aim[1] * 8.0
		_emit_rope_quad(_tether_imm, pa, pb, 0.014)
	_tether_imm.surface_end()


func _step_flight(anchor: Vector3, delta: float) -> void:
	var prev_tip: Vector3 = _tip_pos
	_tip_vel.y -= 9.81 * delta
	_tip_pos += _tip_vel * delta
	if anchor.distance_to(_tip_pos) > MAX_THROW_RANGE:
		release()
		return
	var space := get_world_3d().direct_space_state
	var params := PhysicsRayQueryParameters3D.create(prev_tip, _tip_pos)
	params.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4)
	if player is CollisionObject3D:
		params.exclude = [(player as CollisionObject3D).get_rid()]
	var hit: Dictionary = space.intersect_ray(params)
	if not hit.is_empty():
		var col: Object = hit.get("collider")
		if col is HumanoidActor or col is RigidBody3D:
			attach_to(col as Node3D)
			return
		release()
		return
	var sp := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.42
	sp.shape = sphere
	sp.transform = Transform3D(Basis.IDENTITY, _tip_pos)
	sp.collision_mask = (1 << 1) | (1 << 2)
	sp.collide_with_bodies = true
	for entry: Dictionary in space.intersect_shape(sp, 4):
		var obj: Object = entry.get("collider")
		if obj != player and (obj is HumanoidActor or obj is RigidBody3D):
			attach_to(obj as Node3D)
			return


func _step_drag(anchor: Vector3, delta: float) -> void:
	var target_pt: Vector3 = target.global_position + Vector3(0.0, 0.8, 0.0)
	_tip_pos = target_pt
	var to_target: Vector3 = target.global_position - anchor
	var dist: float = to_target.length()
	if dist <= rope_length:
		return
	var pull_dir: Vector3 = -to_target / maxf(dist, 0.001)
	var stretch: float = dist - rope_length
	if target is HumanoidActor:
		var actor := target as HumanoidActor
		var pull_step: Vector3 = pull_dir * minf(stretch * 9.0 * delta, stretch)
		actor.global_position += Vector3(pull_step.x, 0.0, pull_step.z)
		var gy: float = WorldBuilder.ground_height(actor.global_position.x, actor.global_position.z)
		if actor.global_position.y < gy:
			actor.global_position.y = gy
		if not actor.dead:
			actor.knocked_down = true
			actor.set("_stun_t", maxf(float(actor.get("_stun_t")), 0.6))
	elif target is RigidBody3D:
		(target as RigidBody3D).apply_central_force(pull_dir * stretch * 48.0)


func _solve_verlet(start_pt: Vector3, end_pt: Vector3, delta: float) -> void:
	var dt2: float = delta * delta
	var span: float = start_pt.distance_to(end_pt)
	var seg_len: float = maxf(span, rope_length if state == State.ATTACHED else span) / float(NODE_COUNT - 1)
	for i in range(1, NODE_COUNT - 1):
		var cur: Vector3 = _pts[i]
		var vel: Vector3 = (cur - _prev[i]) * 0.96
		_prev[i] = cur
		cur += vel + Vector3(0.0, -9.81, 0.0) * dt2
		var gy: float = WorldBuilder.ground_height(cur.x, cur.z) + 0.04
		if cur.y < gy:
			cur.y = gy
		_pts[i] = cur
	_pts[0] = start_pt
	_pts[NODE_COUNT - 1] = end_pt
	for _it in SOLVER_ITERATIONS:
		_pts[0] = start_pt
		_pts[NODE_COUNT - 1] = end_pt
		for i in NODE_COUNT - 1:
			var a: Vector3 = _pts[i]
			var b: Vector3 = _pts[i + 1]
			var diff: Vector3 = b - a
			var d: float = diff.length()
			if d < 0.0001:
				continue
			var err: float = (d - seg_len) / d
			if i == 0:
				_pts[i + 1] = b - diff * err
			elif i + 1 == NODE_COUNT - 1:
				_pts[i] = a + diff * err
			else:
				_pts[i] = a + diff * (err * 0.5)
				_pts[i + 1] = b - diff * (err * 0.5)


func _emit_rope_quad(imm: ImmediateMesh, a: Vector3, b: Vector3, half_w: float) -> void:
	var diff: Vector3 = b - a
	if diff.length_squared() < 0.00001:
		return
	var tangent: Vector3 = diff.normalized()
	var side: Vector3 = tangent.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = tangent.cross(Vector3.RIGHT)
	side = side.normalized() * half_w
	imm.surface_add_vertex(a - side)
	imm.surface_add_vertex(a + side)
	imm.surface_add_vertex(b + side)
	imm.surface_add_vertex(a - side)
	imm.surface_add_vertex(b + side)
	imm.surface_add_vertex(b - side)


func _redraw_rope() -> void:
	if _imm == null:
		return
	_imm.clear_surfaces()
	_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in NODE_COUNT - 1:
		_emit_rope_quad(_imm, _pts[i], _pts[i + 1], 0.018)
	_imm.surface_end()
	if _loop_mesh != null:
		_loop_mesh.global_position = _pts[NODE_COUNT - 1]
		_loop_mesh.scale = Vector3.ONE * (0.65 if state == State.ATTACHED else 1.0)
