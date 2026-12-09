class_name RopeTether
extends RefCounted
## Physikalisches 2-Punkt-Seil zwischen beliebigen zwei Welt-/Objektankern:
##  * Fahrzeug <-> NPC (bei Abfahrt faellt der NPC sofort in echten Ragdoll
##    und wird ueber `PhysicalBone3D` hinterhergeschleift!)
##  * Fahrzeug <-> Fahrzeug / Prop / Gebaeude / Spielplatzgeraet / OePNV-Zug
##  * Props / Schaukel / Wippe / Karussell untereinander oder an der Welt.
##
## Rendert einen eigenen 12-Punkt-Verlet-Seilzug ueber gemeinsame Punkte.

const ROPE_NODES: int = 12

var end_a: Dictionary = {}
var end_b: Dictionary = {}
var rest_length: float = 4.0
var max_stretch: float = 14.0
var stiffness: float = 340.0
var damping: float = 28.0
var released: bool = false
var last_tension: float = 0.0

var pts: PackedVector3Array = PackedVector3Array()
var prev: PackedVector3Array = PackedVector3Array()
var _ragdoll_actors: Array[HumanoidActor] = []


func init_tether(ep_a: Dictionary, ep_b: Dictionary, override_len: float = -1.0) -> void:
	end_a = ep_a.duplicate()
	end_b = ep_b.duplicate()
	var pa: Vector3 = resolve_point(end_a)
	var pb: Vector3 = resolve_point(end_b)
	var d: float = maxf(pa.distance_to(pb), 0.75)
	rest_length = override_len if override_len > 0.25 else clampf(d * 0.96, 0.8, 32.0)
	pts.resize(ROPE_NODES)
	prev.resize(ROPE_NODES)
	for i: int in ROPE_NODES:
		var p: Vector3 = pa.lerp(pb, float(i) / float(ROPE_NODES - 1))
		pts[i] = p
		prev[i] = p
	_register_ragdoll_endpoints()


func _register_ragdoll_endpoints() -> void:
	for ep: Dictionary in [end_a, end_b]:
		var n: Variant = ep.get("node", null)
		if n is HumanoidActor and is_instance_valid(n):
			var actor := n as HumanoidActor
			_ragdoll_actors.append(actor)


func resolve_point(ep: Dictionary) -> Vector3:
	var n: Variant = ep.get("node", null)
	if n == null or not is_instance_valid(n):
		return ep.get("world_pos", Vector3.ZERO) as Vector3
	if n is HumanoidActor:
		var actor := n as HumanoidActor
		var bn: StringName = ep.get("bone", HumanoidActor.BONE_PELVIS) as StringName
		return actor.bone_world_position(bn)
	if n is Node3D:
		var lpos: Vector3 = ep.get("local_pos", Vector3.ZERO) as Vector3
		return (n as Node3D).to_global(lpos)
	return ep.get("world_pos", Vector3.ZERO) as Vector3


func _endpoint_velocity(ep: Dictionary) -> Vector3:
	var n: Variant = ep.get("node", null)
	if n == null or not is_instance_valid(n):
		return Vector3.ZERO
	if n is RigidBody3D:
		return (n as RigidBody3D).linear_velocity
	if n is TransitVehicle:
		return (n as TransitVehicle).linear_velocity
	if n is CharacterBody3D:
		return (n as CharacterBody3D).velocity
	return Vector3.ZERO


func _is_fixed_anchor(ep: Dictionary) -> bool:
	var n: Variant = ep.get("node", null)
	if n == null or not is_instance_valid(n):
		return true
	if n is StaticBody3D or n is TransitVehicle:
		return true
	if n is RigidBody3D and (n as RigidBody3D).freeze:
		return true
	return false


func is_valid() -> bool:
	if released:
		return false
	for ep: Dictionary in [end_a, end_b]:
		var had_node: bool = ep.get("had_node", false)
		if had_node and not is_instance_valid(ep.get("node", null)):
			return false
	return true


func reel_in(amount: float) -> void:
	rest_length = maxf(rest_length - amount, 0.75)


func release() -> void:
	if released:
		return
	released = true
	for actor: HumanoidActor in _ragdoll_actors:
		if actor != null and is_instance_valid(actor) and actor.has_method("release_ragdoll_tether"):
			actor.release_ragdoll_tether()
	_ragdoll_actors.clear()


func step(delta: float) -> void:
	if not is_valid():
		return
	var pa: Vector3 = resolve_point(end_a)
	var pb: Vector3 = resolve_point(end_b)
	var diff: Vector3 = pb - pa
	var dist: float = diff.length()
	if dist > rest_length + 0.02:
		var dir: Vector3 = diff / maxf(dist, 0.001)
		var stretch: float = minf(dist - rest_length, max_stretch)
		var rel_v: float = (_endpoint_velocity(end_b) - _endpoint_velocity(end_a)).dot(dir)
		var force_mag: float = clampf(stretch * stiffness + maxf(rel_v, 0.0) * damping, 0.0, 22000.0)
		last_tension = clampf(stretch / 2.2, 0.0, 1.0)
		var fixed_a: bool = _is_fixed_anchor(end_a)
		var fixed_b: bool = _is_fixed_anchor(end_b)
		if not fixed_a:
			_apply_to_endpoint(end_a, dir * force_mag, pb, stretch, delta, fixed_b)
		if not fixed_b:
			_apply_to_endpoint(end_b, -dir * force_mag, pa, stretch, delta, fixed_a)
	else:
		last_tension = 0.0
	_solve_verlet(pa, pb, delta)


func _apply_to_endpoint(ep: Dictionary, force: Vector3, opposite_world: Vector3,
		stretch: float, delta: float, other_is_fixed: bool) -> void:
	var n: Variant = ep.get("node", null)
	if n == null or not is_instance_valid(n):
		return
	var wpos: Vector3 = resolve_point(ep)
	if n is HumanoidActor:
		var actor := n as HumanoidActor
		var bn: StringName = ep.get("bone", HumanoidActor.BONE_PELVIS) as StringName
		actor.apply_tether_drag_force(bn, force * 0.42, opposite_world, rest_length, delta)
		return
	if n is VehicleController:
		var vc := n as VehicleController
		if vc.kinematic_mode and (other_is_fixed or stretch > 1.2):
			vc.set_kinematic_traffic(false)
		if not vc.freeze:
			var scale_f: float = 0.25 if vc.has_driver() else 1.0
			vc.apply_force(force * scale_f, wpos - vc.global_position)
		return
	if n is RigidBody3D:
		var rb := n as RigidBody3D
		if not rb.freeze:
			rb.apply_force(force.limit_length(8500.0), wpos - rb.global_position)


func _solve_verlet(start_pt: Vector3, end_pt: Vector3, delta: float) -> void:
	var dt2: float = delta * delta
	var span: float = start_pt.distance_to(end_pt)
	var seg_len: float = maxf(span, rest_length) / float(ROPE_NODES - 1)
	pts[0] = start_pt
	pts[ROPE_NODES - 1] = end_pt
	for i: int in range(1, ROPE_NODES - 1):
		var cur: Vector3 = pts[i]
		var vel: Vector3 = (cur - prev[i]) * 0.94
		prev[i] = cur
		cur += vel + Vector3(0.0, -9.81, 0.0) * dt2
		var gy: float = WorldBuilder.ground_height(cur.x, cur.z) + 0.04
		if cur.y < gy:
			cur.y = gy
		pts[i] = cur
	for _it: int in 5:
		pts[0] = start_pt
		pts[ROPE_NODES - 1] = end_pt
		for i: int in ROPE_NODES - 1:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var d: Vector3 = b - a
			var len_d: float = d.length()
			if len_d < 0.0001:
				continue
			var err: float = (len_d - seg_len) / len_d
			if i == 0:
				pts[i + 1] = b - d * err
			elif i + 1 == ROPE_NODES - 1:
				pts[i] = a + d * err
			else:
				pts[i] = a + d * (err * 0.5)
				pts[i + 1] = b - d * (err * 0.5)
