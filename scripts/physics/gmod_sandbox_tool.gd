class_name GmodSandboxTool
extends Node3D
## Garry's-Mod-inspirierte Physik-Toolgun fuer die Berlin-Sandbox:
##   1. PHYSGUN     -- Greifen (Props, Autos, NPCs im Ragdoll!), Abstand regeln,
##                     [RMB] in der Luft einfrieren/loesen!
##   2. THRUSTER    -- Raketenduesen (`PropaneTank.glb`) auf beliebige Koerper
##                     kleben; [7] zuendet/stoppt ALLE Duesten gleichzeitig!
##   3. BALLOON     -- Helium-Ballons mit Auftrieb & Schnur an Props/NPCs/Autos
##                     haengen (ab 2 Ballons schwebt ein NPC weg! Abschiessbar!)
##   4. BEAR_TRAP   -- Schnappfallen (`BearTrap_Open/Closed.glb`) auslegen
##   5. CANNON      -- Schwere Physik-Kanone (`Cannon.glb`) spawnen & feuern
##   6. TOY_SPAWNER -- Trampolin-Bouncer, Stachelkugel, Bombe & Physik-Kiste

signal mode_changed(mode_idx: int, mode_id: String)
signal thruster_state_changed(active: bool, count: int)
signal gadget_spawned(kind: String, node: Node3D)

enum Mode { PHYSGUN, THRUSTER, BALLOON, BEAR_TRAP, CANNON, TOY_SPAWNER }

const MODES: Array[Dictionary] = [
	{"id": "physgun", "label": "PhysGun (Greifen & Freeze)", "hint": "[LMB] Greifen · [RMB] Einfrieren"},
	{"id": "thruster", "label": "Raketen-Thruster", "hint": "[LMB] Anheften · [7] Alle zünden"},
	{"id": "balloon", "label": "Helium-Ballons", "hint": "[LMB] Ballon anhängen (Auftrieb)"},
	{"id": "bear_trap", "label": "Schnappfalle (Bärenfalle)", "hint": "[LMB] Falle platzieren"},
	{"id": "cannon", "label": "Physik-Kanone", "hint": "[LMB] Kanone spawnen · [E/7] Feuern"},
	{"id": "toy_spawner", "label": "Sandbox-Toys (Bouncer/Bomb)", "hint": "[LMB] Toy spawnen · [RMB] Toy-Typ"},
]

const TOY_KINDS: Array[String] = ["bouncer", "spiky_ball", "bomb", "yellow_box"]
const GLB_PATHS := {
	"thruster": "res://assets/props/sandbox/PropaneTank.glb",
	"trap_open": "res://assets/props/sandbox/BearTrap_Open.glb",
	"trap_closed": "res://assets/props/sandbox/BearTrap_Closed.glb",
	"cannon": "res://assets/props/sandbox/Cannon.glb",
	"cannonball": "res://assets/props/sandbox/Cannonball.glb",
	"spiky_ball": "res://assets/props/sandbox/SpikyBall.glb",
	"bomb": "res://assets/props/sandbox/Bomb.glb",
	"yellow_box": "res://assets/props/sandbox/YellowBox.glb",
}

const BALLOON_COLORS: Array[Color] = [
	Color(0.95, 0.22, 0.26), Color(0.24, 0.66, 0.98),
	Color(0.96, 0.82, 0.18), Color(0.26, 0.86, 0.44),
	Color(0.86, 0.34, 0.92),
]

var player: Node3D = null
var camera: Camera3D = null
var current_mode: Mode = Mode.PHYSGUN
var toy_index: int = 0
var thrusters_active: bool = false

var _held_node: Node3D = null
var _held_is_npc: bool = false
var _held_dist: float = 5.5
var _beam_imm: ImmediateMesh = null
var _beam_inst: MeshInstance3D = null

var _thrusters: Array[Dictionary] = []
var _balloons: Array[Dictionary] = []
var _cannons: Array[Node3D] = []
var _spawned_nodes: Array[Node] = []

static var _glb_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}


func setup(p_player: Node3D, p_cam: Camera3D) -> void:
	player = p_player
	camera = p_cam
	name = "GmodSandboxTool"
	add_to_group(&"gmod_sandbox_tool")
	_build_beam_visual()


func _build_beam_visual() -> void:
	_beam_imm = ImmediateMesh.new()
	_beam_inst = MeshInstance3D.new()
	_beam_inst.name = "PhysGunBeam"
	_beam_inst.mesh = _beam_imm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.88, 1.0, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(0.18, 0.84, 1.0)
	mat.emission_energy_multiplier = 3.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_inst.material_override = mat
	_beam_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_inst.visible = false
	add_child(_beam_inst)


static func _load_glb(key: String) -> Node3D:
	var path: String = String(GLB_PATHS.get(key, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	if not _glb_cache.has(path):
		_glb_cache[path] = load(path) as PackedScene
	var ps: PackedScene = _glb_cache.get(path) as PackedScene
	return ps.instantiate() as Node3D if ps != null else null


static func _mat(key: String, col: Color, emit: bool = false) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.45
	if emit:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 2.4
	_mat_cache[key] = m
	return m


func current_mode_info() -> Dictionary:
	return MODES[clampi(int(current_mode), 0, MODES.size() - 1)]


func cycle_mode(step: int = 1) -> Dictionary:
	release_physgun(false)
	var nxt: int = posmod(int(current_mode) + step, MODES.size())
	current_mode = nxt as Mode
	var info: Dictionary = current_mode_info()
	AudioDirector.play_ui(&"ui_click", 0.42)
	mode_changed.emit(nxt, String(info["id"]))
	return info


func get_hud_status() -> String:
	var info: Dictionary = current_mode_info()
	var extra: String = ""
	if current_mode == Mode.TOY_SPAWNER:
		extra = " (%s)" % TOY_KINDS[toy_index].capitalize()
	elif not _thrusters.is_empty():
		extra = " · Düsen: %d (%s)" % [_thrusters.size(), "AN" if thrusters_active else "AUS"]
	return "TOOLGUN: %s%s  |  %s  |  [6] Modus" % [String(info["label"]), extra, String(info["hint"])]


func primary_fire() -> Dictionary:
	var res: Dictionary = {"ok": false}
	if player != null and is_inside_tree():
		match current_mode:
			Mode.PHYSGUN:
				if _held_node != null:
					release_physgun(true)
					res = {"ok": true, "action": "physgun_launch"}
				else:
					res = _physgun_grab_aim()
			Mode.THRUSTER:
				res = _attach_thruster_at_aim()
			Mode.BALLOON:
				res = _attach_balloon_at_aim()
			Mode.BEAR_TRAP:
				res = _spawn_bear_trap_at_aim()
			Mode.CANNON:
				res = _spawn_cannon_at_aim()
			Mode.TOY_SPAWNER:
				res = _spawn_toy_at_aim()
	return res


func secondary_fire() -> Dictionary:
	if current_mode == Mode.PHYSGUN and _held_node != null and is_instance_valid(_held_node):
		return _toggle_freeze_held()
	if current_mode == Mode.TOY_SPAWNER:
		toy_index = (toy_index + 1) % TOY_KINDS.size()
		AudioDirector.play_ui(&"ui_click", 0.35)
		return {"ok": true, "action": "toy_cycle", "toy": TOY_KINDS[toy_index]}
	var nxt: Dictionary = cycle_mode(1)
	return {"ok": true, "action": "mode_cycle", "mode": String(nxt["id"])}


func toggle_thrusters() -> bool:
	thrusters_active = not thrusters_active
	if thrusters_active and not _thrusters.is_empty():
		AudioDirector.play_at(&"thruster_ignite", player.global_position, 0.72, 1.0)
	if not _cannons.is_empty():
		fire_all_cannons()
	thruster_state_changed.emit(thrusters_active, _thrusters.size())
	return thrusters_active


func _aim_ray() -> Array[Vector3]:
	if camera != null:
		return [camera.global_position, -camera.global_transform.basis.z]
	return [player.global_position + Vector3(0.0, 1.5, 0.0), -player.global_transform.basis.z]


func _raycast_aim(max_dist: float = 28.0) -> Dictionary:
	var aim: Array[Vector3] = _aim_ray()
	var space := get_world_3d().direct_space_state
	var params := PhysicsRayQueryParameters3D.create(aim[0], aim[0] + aim[1] * max_dist)
	params.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4) | (1 << 5)
	params.collide_with_areas = true
	if player is CollisionObject3D:
		params.exclude = [(player as CollisionObject3D).get_rid()]
	return space.intersect_ray(params)


func _resolve_hit_target(hit: Dictionary) -> Node3D:
	var col: Object = hit.get("collider")
	if col is Node3D:
		var c3 := col as Node3D
		if c3.has_meta(&"owner_actor"):
			var own: Variant = c3.get_meta(&"owner_actor")
			if own is HumanoidActor and is_instance_valid(own):
				return own as HumanoidActor
		if c3 is PhysicalBone3D:
			var cur: Node = c3.get_parent()
			while cur != null and not (cur is HumanoidActor):
				cur = cur.get_parent()
			if cur is HumanoidActor:
				return cur as HumanoidActor
		return c3
	return null


func _physgun_grab_aim() -> Dictionary:
	var hit: Dictionary = _raycast_aim(26.0)
	if hit.is_empty():
		return {"ok": false}
	var obj: Node3D = _resolve_hit_target(hit)
	return grab_node(obj)


func grab_node(obj: Node3D) -> Dictionary:
	if obj == null or not is_instance_valid(obj) or obj is StaticBody3D:
		return {"ok": false}
	if obj is VehicleController and (obj as VehicleController).kinematic_mode:
		(obj as VehicleController).set_kinematic_traffic(false)
	if obj is HumanoidActor:
		var actor := obj as HumanoidActor
		if actor.dead:
			return {"ok": false}
		actor.enter_ragdoll_tether(HumanoidActor.BONE_PELVIS, Vector3.UP * 2.5)
		_held_node = actor
		_held_is_npc = true
		_held_dist = clampf(player.global_position.distance_to(actor.global_position), 3.0, 18.0)
		AudioDirector.play_at(&"physgun_hum", actor.global_position, 0.55, 1.0)
		return {"ok": true, "target": actor, "kind": "npc"}
	if obj is RigidBody3D:
		var rb := obj as RigidBody3D
		rb.freeze = false
		rb.linear_damp = maxf(rb.linear_damp, 1.2)
		_held_node = rb
		_held_is_npc = false
		_held_dist = clampf(player.global_position.distance_to(rb.global_position), 3.0, 20.0)
		AudioDirector.play_at(&"physgun_hum", rb.global_position, 0.55, 1.05)
		return {"ok": true, "target": rb, "kind": "rigidbody"}
	return {"ok": false}


func release_physgun(launch: bool) -> void:
	if _held_node == null or not is_instance_valid(_held_node):
		_held_node = null
		_held_is_npc = false
		if _beam_inst != null:
			_beam_inst.visible = false
		return
	var aim: Array[Vector3] = _aim_ray()
	if _held_is_npc and _held_node is HumanoidActor:
		var actor := _held_node as HumanoidActor
		actor.release_ragdoll_tether()
		if launch:
			var pb: PhysicalBone3D = actor.get_physical_bone(HumanoidActor.BONE_PELVIS)
			if pb != null:
				pb.apply_central_impulse(aim[1] * 24.0 * pb.mass)
	elif _held_node is RigidBody3D:
		var rb := _held_node as RigidBody3D
		if launch:
			rb.apply_central_impulse(aim[1] * rb.mass * 22.0)
	_held_node = null
	_held_is_npc = false
	if _beam_inst != null:
		_beam_inst.visible = false


func _toggle_freeze_held() -> Dictionary:
	if _held_node == null or not is_instance_valid(_held_node):
		return {"ok": false}
	if _held_node is RigidBody3D:
		var rb := _held_node as RigidBody3D
		rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		rb.freeze = not rb.freeze
		AudioDirector.play_at(&"physgun_hum", rb.global_position, 0.65, 1.35 if rb.freeze else 0.78)
		var was_frozen: bool = rb.freeze
		_held_node = null
		_held_is_npc = false
		return {"ok": true, "action": "freeze", "frozen": was_frozen}
	if _held_node is HumanoidActor:
		var actor := _held_node as HumanoidActor
		actor.enter_ragdoll_tether(HumanoidActor.BONE_PELVIS)
		AudioDirector.play_at(&"physgun_hum", actor.global_position, 0.65, 1.32)
		_held_node = null
		_held_is_npc = false
		return {"ok": true, "action": "freeze_npc"}
	return {"ok": false}


func _attach_thruster_at_aim() -> Dictionary:
	var hit: Dictionary = _raycast_aim(28.0)
	if hit.is_empty():
		return {"ok": false}
	var target: Node3D = _resolve_hit_target(hit)
	var pos: Vector3 = hit.get("position", Vector3.ZERO) as Vector3
	var nrm: Vector3 = (hit.get("normal", Vector3.UP) as Vector3).normalized()
	return attach_thruster_to(target, pos, -nrm)


func attach_thruster_to(target: Node3D, world_pos: Vector3,
		push_dir_world: Vector3) -> Dictionary:
	if target == null or not is_instance_valid(target) or target is StaticBody3D:
		return {"ok": false}
	if target is VehicleController and (target as VehicleController).kinematic_mode:
		(target as VehicleController).set_kinematic_traffic(false)
	var nozzle := Node3D.new()
	nozzle.name = "Thruster_%d" % _thrusters.size()
	var glb: Node3D = _load_glb("thruster")
	if glb != null:
		glb.scale = Vector3.ONE * 0.45
		nozzle.add_child(glb)
	else:
		var fb_nozzle: Node3D = SharedMaterials.instantiate_glb(
			"res://assets/models/generated/props/sandbox_thruster_fb.glb")
		if fb_nozzle != null:
			nozzle.add_child(fb_nozzle)
	target.add_child(nozzle)
	nozzle.global_position = world_pos
	if push_dir_world.length_squared() > 0.01:
		var up_ref: Vector3 = Vector3.RIGHT if absf(push_dir_world.y) > 0.92 else Vector3.UP
		nozzle.look_at(world_pos + push_dir_world.normalized(), up_ref)
	nozzle.set_meta(&"on_interact", Callable(self, "toggle_thrusters"))
	var rec: Dictionary = {
		"target": target,
		"node": nozzle,
		"local_pos": target.to_local(world_pos),
		"local_dir": (target.global_transform.basis.inverse() * push_dir_world).normalized(),
	}
	_thrusters.append(rec)
	GameState.record_stat("sandbox_spawns", 1)
	AudioDirector.play_at(&"thruster_ignite", world_pos, 0.55, 1.2)
	gadget_spawned.emit("thruster", nozzle)
	return {"ok": true, "node": nozzle, "count": _thrusters.size()}


func _attach_balloon_at_aim() -> Dictionary:
	var hit: Dictionary = _raycast_aim(28.0)
	if hit.is_empty():
		return {"ok": false}
	return attach_balloon_to(_resolve_hit_target(hit), hit.get("position", Vector3.ZERO) as Vector3)


func attach_balloon_to(target: Node3D, world_pos: Vector3) -> Dictionary:
	if target == null or not is_instance_valid(target) or target is StaticBody3D:
		return {"ok": false}
	if target is VehicleController and (target as VehicleController).kinematic_mode:
		(target as VehicleController).set_kinematic_traffic(false)
	var host: Node = get_parent() if get_parent() != null else self
	var balloon := Area3D.new()
	balloon.name = "HeliumBalloon_%d" % _balloons.size()
	balloon.collision_layer = 1 << 5
	balloon.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.34
	cs.shape = sph
	balloon.add_child(cs)

	var col: Color = BALLOON_COLORS[_balloons.size() % BALLOON_COLORS.size()]
	var mi := MeshInstance3D.new()
	mi.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/props/sandbox_balloon.glb",
		"", Vector3.ONE, false, false, true)
	mi.material_override = _mat("gm_bal_" + col.to_html(false), col)
	balloon.add_child(mi)

	var string_mi := MeshInstance3D.new()
	string_mi.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", Vector3(0.014, 1.55, 0.014), false, false, true)
	string_mi.position = Vector3(0.0, -0.92, 0.0)
	string_mi.material_override = _mat("gm_str", Color(0.95, 0.95, 0.95))
	balloon.add_child(string_mi)

	host.add_child(balloon)
	balloon.global_position = world_pos + Vector3(0.0, 1.65, 0.0)
	var rec := {
		"target": target,
		"balloon": balloon,
		"local_pos": target.to_local(world_pos),
		"lift": 260.0 if target is VehicleController else 145.0,
		"popped": false,
	}
	if target is HumanoidActor:
		(target as HumanoidActor).enter_ragdoll_tether(HumanoidActor.BONE_CHEST, Vector3.UP * 2.0)
	balloon.set_meta(&"balloon_rec", rec)
	balloon.set_meta(&"apply_hit_proxy", Callable(self, "_pop_balloon").bind(rec))
	_balloons.append(rec)
	_spawned_nodes.append(balloon)
	GameState.record_stat("sandbox_spawns", 1)
	AudioDirector.play_at(&"pop", world_pos, 0.50, 1.35)
	gadget_spawned.emit("balloon", balloon)
	return {"ok": true, "node": balloon, "count": _balloons.size()}


func _pop_balloon(rec: Dictionary) -> void:
	if bool(rec.get("popped", false)):
		return
	rec["popped"] = true
	var b: Node3D = rec.get("balloon") as Node3D
	if b != null and is_instance_valid(b):
		AudioDirector.play_at(&"balloon_pop", b.global_position, 0.75, 1.1)
		b.queue_free()
	var tgt: Variant = rec.get("target", null)
	if tgt is HumanoidActor and is_instance_valid(tgt):
		(tgt as HumanoidActor).release_ragdoll_tether()


func _spawn_bear_trap_at_aim() -> Dictionary:
	var hit: Dictionary = _raycast_aim(22.0)
	if hit.is_empty():
		return {"ok": false}
	return spawn_bear_trap_at(hit.get("position", Vector3.ZERO) as Vector3)


func spawn_bear_trap_at(world_pos: Vector3) -> Dictionary:
	var host: Node = get_parent() if get_parent() != null else self
	var trap := Area3D.new()
	trap.name = "BearTrap_%d" % _spawned_nodes.size()
	trap.collision_layer = 0
	trap.collision_mask = (1 << 2) | (1 << 4)
	trap.monitoring = true
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(0.75, 0.35, 0.75)
	cs.shape = bx
	cs.position = Vector3(0.0, 0.16, 0.0)
	trap.add_child(cs)

	var open_v: Node3D = _load_glb("trap_open")
	if open_v == null:
		open_v = SharedMaterials.instantiate_glb(
			"res://assets/models/generated/props/sandbox_beartrap_fb.glb")
	else:
		open_v.scale = Vector3.ONE * 0.75
	if open_v != null:
		trap.add_child(open_v)

	var closed_v: Node3D = _load_glb("trap_closed")
	if closed_v != null:
		closed_v.scale = Vector3.ONE * 0.75
		closed_v.visible = false
		trap.add_child(closed_v)

	host.add_child(trap)
	trap.global_position = world_pos
	trap.body_entered.connect(func(body: Node3D) -> void:
		if trap.get_meta(&"sprung", false):
			return
		trap.set_meta(&"sprung", true)
		open_v.visible = false
		if closed_v != null:
			closed_v.visible = true
		AudioDirector.play_at(&"beartrap_snap", trap.global_position, 0.85, 1.0)
		if body is HumanoidActor:
			var actor := body as HumanoidActor
			actor.apply_hit({"damage": 38.0, "position": trap.global_position, "direction": Vector3.UP, "source": &"beartrap", "attacker": player})
			actor.stun(5.0, Vector3.UP)
		elif body is VehicleController:
			var vc := body as VehicleController
			var best_idx: int = 0
			var best_d: float = 1e9
			for wi: int in mini(vc.wheel_points.size(), 4):
				var wp_w: Vector3 = vc.to_global(vc.wheel_points[wi])
				var d: float = wp_w.distance_to(trap.global_position)
				if d < best_d:
					best_d = d
					best_idx = wi
			vc.damage_tire(best_idx, 50.0, trap.global_position, Vector3.UP)
		elif body == player and player.has_method("apply_hit"):
			player.call("apply_hit", {"damage": 18.0, "position": trap.global_position, "direction": Vector3.UP, "source": &"beartrap"}))
	_spawned_nodes.append(trap)
	GameState.record_stat("sandbox_spawns", 1)
	AudioDirector.play_at(&"canister_pickup", world_pos, 0.5, 0.9)
	gadget_spawned.emit("bear_trap", trap)
	return {"ok": true, "node": trap}


func _spawn_cannon_at_aim() -> Dictionary:
	var hit: Dictionary = _raycast_aim(24.0)
	if hit.is_empty():
		return {"ok": false}
	return spawn_cannon_at(hit.get("position", Vector3.ZERO) as Vector3, player.global_transform.basis)


func spawn_cannon_at(world_pos: Vector3, orient: Basis = Basis.IDENTITY) -> Dictionary:
	var host: Node = get_parent() if get_parent() != null else self
	var cannon := StaticBody3D.new()
	cannon.name = "PhysicsCannon_%d" % _cannons.size()
	cannon.collision_layer = 1
	cannon.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.1, 0.95, 1.3)
	cs.shape = bx
	cs.position = Vector3(0.0, 0.48, 0.0)
	cannon.add_child(cs)
	var vis: Node3D = _load_glb("cannon")
	if vis != null:
		vis.scale = Vector3.ONE * 0.72
		cannon.add_child(vis)
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/buildings/unit_box_beveled.glb",
			"", bx.size, false, false, true)
		mi.material_override = _mat("gm_can", Color(0.18, 0.20, 0.22))
		mi.position = cs.position
		cannon.add_child(mi)
	host.add_child(cannon)
	cannon.global_position = world_pos
	cannon.global_transform.basis = orient
	cannon.set_meta(&"on_interact", Callable(self, "fire_cannon").bind(cannon))
	_cannons.append(cannon)
	_spawned_nodes.append(cannon)
	GameState.record_stat("sandbox_spawns", 1)
	AudioDirector.play_at(&"car_door_close", world_pos, 0.6, 0.85)
	gadget_spawned.emit("cannon", cannon)
	return {"ok": true, "node": cannon}


func fire_all_cannons() -> int:
	var fired: int = 0
	for c: Node3D in _cannons:
		if is_instance_valid(c):
			fire_cannon(player, c)
			fired += 1
	return fired


func fire_cannon(_who: Node3D, cannon: Node3D) -> RigidBody3D:
	if cannon == null or not is_instance_valid(cannon):
		return null
	var host: Node = get_parent() if get_parent() != null else self
	var ball := PhysicsProp3D.new()
	ball.name = "CannonBall"
	ball.prop_id = &"cannonball"
	ball.mass = 24.0
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.28
	cs.shape = sph
	ball.add_child(cs)
	var vis: Node3D = _load_glb("cannonball")
	if vis != null:
		vis.scale = Vector3.ONE * 0.65
		ball.add_child(vis)
	else:
		var fb_ball: Node3D = SharedMaterials.instantiate_glb(
			"res://assets/models/generated/props/sandbox_cannonball_fb.glb")
		if fb_ball != null:
			ball.add_child(fb_ball)
	host.add_child(ball)
	var dir: Vector3 = (-cannon.global_transform.basis.z + Vector3.UP * 0.16).normalized()
	ball.global_position = cannon.global_position + Vector3(0.0, 0.65, 0.0) + dir * 1.15
	ball.linear_velocity = dir * 32.0
	_spawned_nodes.append(ball)
	AudioDirector.play_at(&"cannon_boom", cannon.global_position, 0.88, randf_range(0.92, 1.06))
	return ball


func _spawn_toy_at_aim() -> Dictionary:
	var hit: Dictionary = _raycast_aim(24.0)
	if hit.is_empty():
		return {"ok": false}
	return spawn_toy_at(TOY_KINDS[toy_index], hit.get("position", Vector3.ZERO) as Vector3)


func spawn_toy_at(kind: String, world_pos: Vector3) -> Dictionary:
	var host: Node = get_parent() if get_parent() != null else self
	if kind == "bouncer":
		var pad: StaticBody3D = PlaygroundBuilder.build_bouncer_pad(host as Node3D, world_pos)
		_spawned_nodes.append(pad)
		GameState.record_stat("sandbox_spawns", 1)
		AudioDirector.play_at(&"boing_spring", world_pos, 0.6, 1.1)
		gadget_spawned.emit("bouncer", pad)
		return {"ok": true, "kind": "bouncer", "node": pad}
	var prop := PhysicsProp3D.new()
	prop.prop_id = StringName(kind)
	prop.explosive = (kind == "bomb")
	prop.mass = 52.0 if kind == "spiky_ball" else 16.0
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.55 if kind == "spiky_ball" else 0.42
	cs.shape = sph
	prop.add_child(cs)
	var vis: Node3D = _load_glb(kind)
	if vis != null:
		vis.scale = Vector3.ONE * (0.72 if kind == "spiky_ball" else 0.65)
		prop.add_child(vis)
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/props/loot_crate_fallback.glb",
			"", Vector3(0.80, 1.10, 1.20), false, false, true)
		mi.material_override = _mat("gm_toy_" + kind, Color(0.95, 0.72, 0.16))
		prop.add_child(mi)
	host.add_child(prop)
	prop.global_position = world_pos + Vector3(0.0, 0.75, 0.0)
	_spawned_nodes.append(prop)
	GameState.record_stat("sandbox_spawns", 1)
	AudioDirector.play_at(&"canister_pickup", world_pos, 0.55, 1.0)
	gadget_spawned.emit(kind, prop)
	return {"ok": true, "kind": kind, "node": prop}


func _physics_process(delta: float) -> void:
	_step_physgun(delta)
	_step_thrusters(delta)
	_step_balloons(delta)


func _step_physgun(delta: float) -> void:
	if _held_node == null or not is_instance_valid(_held_node) or player == null:
		if _beam_inst != null:
			_beam_inst.visible = false
		return
	var aim: Array[Vector3] = _aim_ray()
	var target_pt: Vector3 = aim[0] + aim[1] * _held_dist
	var node_pt: Vector3 = _held_node.global_position
	if _held_is_npc and _held_node is HumanoidActor:
		var actor := _held_node as HumanoidActor
		var pb: PhysicalBone3D = actor.get_physical_bone(HumanoidActor.BONE_PELVIS)
		if pb != null:
			node_pt = pb.global_position
			var f: Vector3 = (target_pt - node_pt) * pb.mass * 24.0 + Vector3(0.0, 9.81 * pb.mass, 0.0)
			pb.apply_central_impulse(f * delta)
	elif _held_node is RigidBody3D:
		var rb := _held_node as RigidBody3D
		var f: Vector3 = (target_pt - rb.global_position) * rb.mass * 34.0 - rb.linear_velocity * rb.mass * 6.5
		rb.apply_central_force((f + Vector3(0.0, 9.81 * rb.mass, 0.0)).limit_length(rb.mass * 180.0))
	_beam_inst.visible = true
	_beam_imm.clear_surfaces()
	_beam_imm.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var start_p: Vector3 = aim[0] + aim[1] * 0.45 + Vector3(0.14, -0.10, 0.0)
	var seg: Vector3 = node_pt - start_p
	if seg.length_squared() > 0.001:
		var side: Vector3 = seg.normalized().cross(Vector3.UP)
		if side.length_squared() < 0.001:
			side = Vector3.RIGHT
		side = side.normalized() * 0.025
		_beam_imm.surface_add_vertex(start_p - side)
		_beam_imm.surface_add_vertex(start_p + side)
		_beam_imm.surface_add_vertex(node_pt + side)
		_beam_imm.surface_add_vertex(start_p - side)
		_beam_imm.surface_add_vertex(node_pt + side)
		_beam_imm.surface_add_vertex(node_pt - side)
	_beam_imm.surface_end()


func _step_thrusters(delta: float) -> void:
	if not thrusters_active or _thrusters.is_empty():
		return
	var kept: Array[Dictionary] = []
	for rec: Dictionary in _thrusters:
		var tgt: Variant = rec.get("target", null)
		var noz: Variant = rec.get("node", null)
		if tgt == null or not is_instance_valid(tgt) or noz == null or not is_instance_valid(noz):
			continue
		kept.append(rec)
		var lpos: Vector3 = rec.get("local_pos", Vector3.ZERO) as Vector3
		var ldir: Vector3 = rec.get("local_dir", Vector3.FORWARD) as Vector3
		var n3 := tgt as Node3D
		var wpos: Vector3 = n3.to_global(lpos)
		var wdir: Vector3 = (n3.global_transform.basis * ldir).normalized()
		if n3 is RigidBody3D and not (n3 as RigidBody3D).freeze:
			var rb := n3 as RigidBody3D
			var thrust: float = 16500.0 if n3 is VehicleController else clampf(rb.mass * 55.0, 650.0, 6500.0)
			rb.apply_force(wdir * thrust, wpos - rb.global_position)
		elif n3 is HumanoidActor:
			(n3 as HumanoidActor).apply_tether_drag_force(
				HumanoidActor.BONE_CHEST, wdir * 380.0, wpos + wdir * 4.0, 0.5, delta)
	_thrusters = kept


func _step_balloons(delta: float) -> void:
	if _balloons.is_empty():
		return
	var kept: Array[Dictionary] = []
	for rec: Dictionary in _balloons:
		if bool(rec.get("popped", false)):
			continue
		var tgt: Variant = rec.get("target", null)
		var bal: Variant = rec.get("balloon", null)
		if tgt == null or not is_instance_valid(tgt) or bal == null or not is_instance_valid(bal):
			continue
		kept.append(rec)
		var t3 := tgt as Node3D
		var b3 := bal as Node3D
		var lpos: Vector3 = rec.get("local_pos", Vector3.ZERO) as Vector3
		var attach_w: Vector3 = t3.to_global(lpos)
		if t3 is HumanoidActor:
			attach_w = (t3 as HumanoidActor).bone_world_position(HumanoidActor.BONE_CHEST)
		b3.global_position = b3.global_position.lerp(attach_w + Vector3(0.0, 1.85, 0.0), clampf(delta * 12.0, 0.0, 1.0))
		var lift: float = float(rec.get("lift", 145.0))
		if t3 is RigidBody3D and not (t3 as RigidBody3D).freeze:
			var rb := t3 as RigidBody3D
			rb.apply_force(Vector3.UP * (lift + rb.mass * 4.8), attach_w - rb.global_position)
		elif t3 is HumanoidActor:
			var actor := t3 as HumanoidActor
			actor.apply_tether_drag_force(
				HumanoidActor.BONE_CHEST, Vector3.UP * lift, attach_w + Vector3.UP * 8.0, 0.2, delta)
	_balloons = kept
