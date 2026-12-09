class_name LassoPhysicsHelper
extends RefCounted
## Visuals-Bau, Verlet-Seilsimulation & ImmediateMesh-Rendering fuer `LassoSystem`.


static func build_visuals(parent: Node3D) -> Dictionary:
	var imm := ImmediateMesh.new()
	var rope_mesh_inst := MeshInstance3D.new()
	rope_mesh_inst.name = "LassoRopeMesh"
	rope_mesh_inst.mesh = imm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.74, 0.58, 0.34)
	mat.roughness = 0.88
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rope_mesh_inst.material_override = mat
	rope_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rope_mesh_inst.visible = false
	parent.add_child(rope_mesh_inst)

	var loop_mesh := MeshInstance3D.new()
	loop_mesh.name = "LassoLoop"
	var tor := TorusMesh.new()
	tor.inner_radius = 0.24
	tor.outer_radius = 0.28
	loop_mesh.mesh = tor
	loop_mesh.material_override = mat
	loop_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	loop_mesh.visible = false
	parent.add_child(loop_mesh)

	var tether_imm := ImmediateMesh.new()
	var tether_mesh_inst := MeshInstance3D.new()
	tether_mesh_inst.name = "TwoPointTethersMesh"
	tether_mesh_inst.mesh = tether_imm
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(0.86, 0.66, 0.28)
	tmat.roughness = 0.72
	tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tether_mesh_inst.material_override = tmat
	tether_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tether_mesh_inst.visible = false
	parent.add_child(tether_mesh_inst)

	var pin_a := MeshInstance3D.new()
	pin_a.name = "TetherAnchorAMarker"
	var sph := SphereMesh.new()
	sph.radius = 0.11
	sph.height = 0.22
	pin_a.mesh = sph
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.98, 0.52, 0.18)
	pmat.emission_enabled = true
	pmat.emission = Color(0.98, 0.45, 0.12)
	pmat.emission_energy_multiplier = 2.4
	pin_a.material_override = pmat
	pin_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pin_a.visible = false
	parent.add_child(pin_a)

	return {
		"imm": imm, "rope": rope_mesh_inst, "loop": loop_mesh,
		"tether_imm": tether_imm, "tether": tether_mesh_inst, "pin_a": pin_a,
	}


static func step_drag(target: Node3D, anchor: Vector3, rope_length: float, delta: float) -> Vector3:
	var tip_pos: Vector3 = target.global_position + Vector3(0.0, 0.8, 0.0)
	var to_target: Vector3 = target.global_position - anchor
	var dist: float = to_target.length()
	if dist <= rope_length:
		return tip_pos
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
	return tip_pos


static func solve_verlet(pts: PackedVector3Array, prev: PackedVector3Array,
		start_pt: Vector3, end_pt: Vector3, rope_length: float,
		attached: bool, node_count: int, solver_iterations: int, delta: float) -> void:
	var dt2: float = delta * delta
	var span: float = start_pt.distance_to(end_pt)
	var seg_len: float = maxf(span, rope_length if attached else span) / float(node_count - 1)
	for i in range(1, node_count - 1):
		var cur: Vector3 = pts[i]
		var vel: Vector3 = (cur - prev[i]) * 0.96
		prev[i] = cur
		cur += vel + Vector3(0.0, -9.81, 0.0) * dt2
		var gy: float = WorldBuilder.ground_height(cur.x, cur.z) + 0.04
		if cur.y < gy:
			cur.y = gy
		pts[i] = cur
	pts[0] = start_pt
	pts[node_count - 1] = end_pt
	for _it in solver_iterations:
		pts[0] = start_pt
		pts[node_count - 1] = end_pt
		for i in node_count - 1:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var diff: Vector3 = b - a
			var d: float = diff.length()
			if d < 0.0001:
				continue
			var err: float = (d - seg_len) / d
			if i == 0:
				pts[i + 1] = b - diff * err
			elif i + 1 == node_count - 1:
				pts[i] = a + diff * err
			else:
				pts[i] = a + diff * (err * 0.5)
				pts[i + 1] = b - diff * (err * 0.5)


static func emit_rope_quad(imm: ImmediateMesh, a: Vector3, b: Vector3, half_w: float) -> void:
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


static func redraw_rope(imm: ImmediateMesh, loop_mesh: MeshInstance3D,
		pts: PackedVector3Array, node_count: int, attached: bool) -> void:
	if imm == null:
		return
	imm.clear_surfaces()
	imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in node_count - 1:
		emit_rope_quad(imm, pts[i], pts[i + 1], 0.018)
	imm.surface_end()
	if loop_mesh != null:
		loop_mesh.global_position = pts[node_count - 1]
		loop_mesh.scale = Vector3.ONE * (0.65 if attached else 1.0)
