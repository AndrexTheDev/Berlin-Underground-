class_name NpcPropHelper
extends RefCounted
## Prozedurale Hand-Requisiten fuer lebendige NPC- & Cutscene-Animationen
## (Handy, Zigarette, Spaeti-Flasche, Kaffeebecher, Kamera, Einkaufstueten,
## Besen, Schraubenschluessel, Gitarre, Pistole, Gewehr, Klemmbrett, Angel).
##
## Teilt alle Meshes und Materialien statisch ueber alle Figuren hinweg.

const HAND_GLB_MAP := {
	"phone": {"path": "res://assets/props/hand/smartphone.glb", "pos": Vector3(0.0, 0.07, 0.02), "rot": Vector3.ZERO, "scale": 1.0},
	"cigarette": {"path": "res://assets/props/hand/cigarette.glb", "pos": Vector3(0.0, 0.05, 0.04), "rot": Vector3.ZERO, "scale": 1.0},
	"bottle": {"path": "res://assets/props/hand/beer_bottle.glb", "pos": Vector3(0.0, 0.02, 0.02), "rot": Vector3.ZERO, "scale": 1.0},
	"coffee": {"path": "res://assets/props/hand/coffee_cup.glb", "pos": Vector3(0.0, 0.02, 0.02), "rot": Vector3.ZERO, "scale": 1.0},
	"camera": {"path": "res://assets/props/hand/slr_camera.glb", "pos": Vector3(0.0, 0.06, 0.04), "rot": Vector3.ZERO, "scale": 1.0},
	"bag": {"path": "res://assets/props/hand/shopping_bag.glb", "pos": Vector3(0.0, -0.26, 0.0), "rot": Vector3.ZERO, "scale": 1.0},
	"broom": {"path": "res://assets/props/hand/broom.glb", "pos": Vector3(0.0, -0.90, 0.04), "rot": Vector3.ZERO, "scale": 1.0},
	"wrench": {"path": "res://assets/props/hand/wrench.glb", "pos": Vector3(0.0, 0.04, 0.02), "rot": Vector3.ZERO, "scale": 1.0},
	"guitar": {"path": "res://assets/props/hand/acoustic_guitar.glb", "pos": Vector3(-0.18, -0.22, 0.18), "rot": Vector3(0.0, 0.0, 0.45), "scale": 1.0},
	"baton": {"path": "res://assets/props/hand/police_baton.glb", "pos": Vector3(0.0, 0.02, 0.02), "rot": Vector3.ZERO, "scale": 1.0},
	"bat": {"path": "res://assets/props/hand/baseball_bat.glb", "pos": Vector3(0.0, 0.02, 0.02), "rot": Vector3.ZERO, "scale": 1.0},
	"clipboard": {"path": "res://assets/props/hand/clipboard.glb", "pos": Vector3(0.0, 0.08, 0.06), "rot": Vector3(-0.6, 0.0, 0.0), "scale": 1.0},
	"umbrella": {"path": "res://assets/props/hand/umbrella_open.glb", "pos": Vector3(0.0, 0.02, 0.04), "rot": Vector3.ZERO, "scale": 1.0},
	"joint": {"path": "res://assets/props/hand/joint_cone.glb", "pos": Vector3(0.0, 0.05, 0.045), "rot": Vector3.ZERO, "scale": 1.0},
	"vodka_bottle": {"path": "res://assets/props/hand/vodka_bottle.glb", "pos": Vector3(0.0, 0.02, 0.02), "rot": Vector3.ZERO, "scale": 1.0},
	"molotov": {"path": "res://assets/props/hand/molotov.glb", "pos": Vector3(0.0, 0.02, 0.02), "rot": Vector3.ZERO, "scale": 1.0},
	"radio": {"path": "res://assets/models/generated/props/hand_radio_fb.glb", "pos": Vector3(0.0, 0.02, 0.02), "rot": Vector3.ZERO, "scale": 1.0},
	"rolled_note": {"path": "res://assets/models/generated/props/hand_rolled_note.glb", "pos": Vector3(0.0, 0.05, 0.03), "rot": Vector3.ZERO, "scale": 1.0},
	"pill_bag": {"path": "res://assets/models/generated/props/hand_pill_bag.glb", "pos": Vector3(0.0, 0.05, 0.02), "rot": Vector3.ZERO, "scale": 1.0},
	"middle_finger": {"path": "res://assets/models/generated/props/hand_middle_finger.glb", "pos": Vector3(0.0, 0.04, 0.01), "rot": Vector3.ZERO, "scale": 0.9},
	"torch": {"path": "res://assets/props/survival/Torch.glb", "pos": Vector3(0.0, 0.04, 0.02), "rot": Vector3.ZERO, "scale": 0.65},
	"pistol": {"path": "res://assets/weapons/pistol.glb", "pos": Vector3(0.0, 0.06, 0.04), "rot": Vector3(0.0, PI, 0.0), "scale": 0.95},
	"rifle": {"path": "res://assets/weapons/machinegun.glb", "pos": Vector3(0.0, 0.08, 0.14), "rot": Vector3(0.0, PI, 0.0), "scale": 0.95},
}

static var _cache: Dictionary = {}

var _host: Node3D = null
var _anchor: Node3D = null
var _current_prop: String = ""
var _active_node: Node3D = null


func attach_to_actor(parent_node: Node3D, model_skeleton: Skeleton3D,
		fallback_skeleton: Skeleton3D) -> void:
	_host = parent_node
	_anchor = null
	if model_skeleton != null and is_instance_valid(model_skeleton):
		var idx: int = model_skeleton.find_bone("Mao_D")
		if idx >= 0:
			var att := BoneAttachment3D.new()
			att.name = "HandPropAnchor"
			att.bone_idx = idx
			model_skeleton.add_child(att)
			_anchor = att
			return
	if fallback_skeleton != null and is_instance_valid(fallback_skeleton):
		var fidx: int = fallback_skeleton.find_bone("forearm_r")
		if fidx >= 0:
			var fatt := BoneAttachment3D.new()
			fatt.name = "HandPropAnchor"
			fatt.bone_idx = fidx
			fallback_skeleton.add_child(fatt)
			_anchor = fatt
			return
	_anchor = parent_node


func set_prop(prop_id: String) -> void:
	if prop_id == _current_prop:
		return
	_current_prop = prop_id
	if _active_node != null and is_instance_valid(_active_node):
		_active_node.queue_free()
		_active_node = null
	if prop_id.is_empty() or _anchor == null or not is_instance_valid(_anchor):
		return
	_active_node = _build_prop_node(prop_id)
	if _active_node != null:
		_anchor.add_child(_active_node)


func clear_prop() -> void:
	set_prop("")


func current_prop() -> String:
	return _current_prop


static func _shared_mat(key: String, col: Color, emissive: bool = false) -> StandardMaterial3D:
	var mkey: String = "mat_%s" % key
	if _cache.has(mkey):
		return _cache[mkey] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.65
	if emissive:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 2.0
	_cache[mkey] = mat
	return mat


static func _shared_box(key: String, size: Vector3) -> ArrayMesh:
	var bkey: String = "box_%s" % key
	if _cache.has(bkey):
		return _cache[bkey] as ArrayMesh
	var m: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", size, false, false, true)
	_cache[bkey] = m
	return m


static func _shared_cyl(key: String, r_top: float, r_bot: float, h: float) -> ArrayMesh:
	var ckey: String = "cyl_%s" % key
	if _cache.has(ckey):
		return _cache[ckey] as ArrayMesh
	var rad: float = maxf(r_top, r_bot)
	var m: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/ubahn_tunnel_tube.glb",
		"", Vector3(rad, h, rad), false, false, true)
	_cache[ckey] = m
	return m


static func _build_prop_node(prop_id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Prop_%s" % prop_id
	if HAND_GLB_MAP.has(prop_id):
		var spec: Dictionary = HAND_GLB_MAP[prop_id] as Dictionary
		var gpath: String = String(spec.get("path", ""))
		if ResourceLoader.exists(gpath):
			var ps: PackedScene = _cache.get("ps_" + gpath) as PackedScene
			if ps == null:
				ps = load(gpath) as PackedScene
				if ps != null:
					_cache["ps_" + gpath] = ps
			if ps != null:
				var inst: Node3D = ps.instantiate() as Node3D
				if inst != null:
					inst.position = spec.get("pos", Vector3.ZERO) as Vector3
					inst.rotation = spec.get("rot", Vector3.ZERO) as Vector3
					inst.scale = Vector3.ONE * float(spec.get("scale", 1.0))
					for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					root.add_child(inst)
					return root
	match prop_id:
		"phone":
			var mi := MeshInstance3D.new()
			mi.mesh = _shared_box("phone", Vector3(0.075, 0.14, 0.014))
			mi.material_override = _shared_mat("phone", Color(0.10, 0.12, 0.16))
			mi.position = Vector3(0.0, 0.07, 0.02)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
			var scr := MeshInstance3D.new()
			scr.mesh = _shared_box("phone_scr", Vector3(0.062, 0.115, 0.004))
			scr.material_override = _shared_mat("phone_scr", Color(0.42, 0.68, 0.96), true)
			scr.position = Vector3(0.0, 0.07, 0.029)
			scr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(scr)
		"cigarette":
			var cig := MeshInstance3D.new()
			cig.mesh = _shared_cyl("cig", 0.006, 0.006, 0.09)
			cig.material_override = _shared_mat("cig", Color(0.92, 0.90, 0.86))
			cig.rotation.x = PI * 0.5
			cig.position = Vector3(0.0, 0.05, 0.04)
			cig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(cig)
			var ember := MeshInstance3D.new()
			ember.mesh = _shared_cyl("ember", 0.0065, 0.0065, 0.015)
			ember.material_override = _shared_mat("ember", Color(1.0, 0.38, 0.08), true)
			ember.rotation.x = PI * 0.5
			ember.position = Vector3(0.0, 0.05, 0.088)
			ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(ember)
		"bottle":
			var btl := MeshInstance3D.new()
			btl.mesh = _shared_cyl("bottle", 0.022, 0.036, 0.24)
			btl.material_override = _shared_mat("bottle", Color(0.22, 0.44, 0.18))
			btl.position = Vector3(0.0, 0.11, 0.02)
			btl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(btl)
		"coffee":
			var cup := MeshInstance3D.new()
			cup.mesh = _shared_cyl("coffee", 0.044, 0.032, 0.13)
			cup.material_override = _shared_mat("coffee", Color(0.84, 0.78, 0.68))
			cup.position = Vector3(0.0, 0.07, 0.02)
			cup.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(cup)
		"camera":
			var cam := MeshInstance3D.new()
			cam.mesh = _shared_box("camera", Vector3(0.14, 0.09, 0.06))
			cam.material_override = _shared_mat("camera", Color(0.14, 0.14, 0.16))
			cam.position = Vector3(0.0, 0.06, 0.03)
			root.add_child(cam)
			var lens := MeshInstance3D.new()
			lens.mesh = _shared_cyl("lens", 0.028, 0.028, 0.05)
			lens.material_override = _shared_mat("lens", Color(0.08, 0.10, 0.12))
			lens.rotation.x = PI * 0.5
			lens.position = Vector3(0.0, 0.06, 0.07)
			root.add_child(lens)
		"bag":
			var bag := MeshInstance3D.new()
			bag.mesh = _shared_box("bag", Vector3(0.18, 0.28, 0.12))
			bag.material_override = _shared_mat("bag", Color(0.76, 0.62, 0.36))
			bag.position = Vector3(0.0, -0.14, 0.0)
			root.add_child(bag)
		"broom":
			var pole := MeshInstance3D.new()
			pole.mesh = _shared_cyl("broom_pole", 0.016, 0.016, 1.35)
			pole.material_override = _shared_mat("wood", Color(0.54, 0.38, 0.20))
			pole.position = Vector3(0.0, -0.25, 0.04)
			root.add_child(pole)
			var head := MeshInstance3D.new()
			head.mesh = _shared_box("broom_head", Vector3(0.32, 0.09, 0.08))
			head.material_override = _shared_mat("bristle", Color(0.66, 0.52, 0.24))
			head.position = Vector3(0.0, -0.92, 0.04)
			root.add_child(head)
		"wrench":
			var wr := MeshInstance3D.new()
			wr.mesh = _shared_box("wrench", Vector3(0.035, 0.28, 0.018))
			wr.material_override = _shared_mat("metal", Color(0.55, 0.58, 0.62))
			wr.position = Vector3(0.0, 0.12, 0.02)
			root.add_child(wr)
		"guitar":
			var gbody := MeshInstance3D.new()
			gbody.mesh = _shared_box("gbody", Vector3(0.34, 0.42, 0.10))
			gbody.material_override = _shared_mat("wood_g", Color(0.64, 0.34, 0.14))
			gbody.position = Vector3(-0.18, 0.06, 0.18)
			gbody.rotation.z = 0.45
			root.add_child(gbody)
			var gneck := MeshInstance3D.new()
			gneck.mesh = _shared_box("gneck", Vector3(0.05, 0.52, 0.03))
			gneck.material_override = _shared_mat("gneck", Color(0.24, 0.16, 0.10))
			gneck.position = Vector3(-0.34, 0.34, 0.18)
			gneck.rotation.z = 0.45
			root.add_child(gneck)
		"pistol":
			var barrel := MeshInstance3D.new()
			barrel.mesh = _shared_box("pistol_b", Vector3(0.032, 0.05, 0.19))
			barrel.material_override = _shared_mat("gunmetal", Color(0.14, 0.15, 0.17))
			barrel.position = Vector3(0.0, 0.07, 0.08)
			root.add_child(barrel)
			var grip := MeshInstance3D.new()
			grip.mesh = _shared_box("pistol_g", Vector3(0.03, 0.10, 0.045))
			grip.material_override = _shared_mat("grip", Color(0.08, 0.08, 0.09))
			grip.position = Vector3(0.0, 0.01, 0.01)
			root.add_child(grip)
		"rifle":
			var rbody := MeshInstance3D.new()
			rbody.mesh = _shared_box("rifle", Vector3(0.05, 0.08, 0.68))
			rbody.material_override = _shared_mat("gunmetal", Color(0.14, 0.15, 0.17))
			rbody.position = Vector3(0.0, 0.08, 0.24)
			root.add_child(rbody)
		"baton":
			var bat := MeshInstance3D.new()
			bat.mesh = _shared_cyl("baton", 0.02, 0.02, 0.48)
			bat.material_override = _shared_mat("grip", Color(0.08, 0.08, 0.09))
			bat.position = Vector3(0.0, 0.20, 0.02)
			root.add_child(bat)
		"clipboard":
			var cb := MeshInstance3D.new()
			cb.mesh = _shared_box("clip", Vector3(0.22, 0.30, 0.015))
			cb.material_override = _shared_mat("wood", Color(0.54, 0.38, 0.20))
			cb.position = Vector3(0.0, 0.12, 0.06)
			cb.rotation.x = -0.6
			root.add_child(cb)
		"umbrella":
			var shaft := MeshInstance3D.new()
			shaft.mesh = _shared_cyl("umb_shaft", 0.014, 0.014, 0.85)
			shaft.material_override = _shared_mat("grip", Color(0.08, 0.08, 0.09))
			shaft.position = Vector3(0.0, 0.36, 0.04)
			root.add_child(shaft)
			var canopy := MeshInstance3D.new()
			canopy.mesh = _shared_cyl("umb_canopy", 0.04, 0.56, 0.22)
			canopy.material_override = _shared_mat("umb_canopy", Color(0.16, 0.18, 0.24))
			canopy.position = Vector3(0.0, 0.78, 0.04)
			root.add_child(canopy)
		"radio":
			var body_r := MeshInstance3D.new()
			body_r.mesh = _shared_box("radio_body", Vector3(0.06, 0.12, 0.035))
			body_r.material_override = _shared_mat("grip", Color(0.08, 0.08, 0.09))
			body_r.position = Vector3(0.0, 0.05, 0.02)
			root.add_child(body_r)
			var ant := MeshInstance3D.new()
			ant.mesh = _shared_cyl("radio_ant", 0.006, 0.006, 0.12)
			ant.material_override = _shared_mat("metal", Color(0.55, 0.58, 0.62))
			ant.position = Vector3(0.018, 0.15, 0.02)
			root.add_child(ant)
		"joint":
			var jnt := MeshInstance3D.new()
			jnt.mesh = _shared_cyl("joint", 0.009, 0.005, 0.11)
			jnt.material_override = _shared_mat("joint", Color(0.88, 0.85, 0.78))
			jnt.rotation.x = PI * 0.5
			jnt.position = Vector3(0.0, 0.05, 0.045)
			jnt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(jnt)
			var jember := MeshInstance3D.new()
			jember.mesh = _shared_cyl("jember", 0.0095, 0.0095, 0.014)
			jember.material_override = _shared_mat("ember", Color(1.0, 0.38, 0.08), true)
			jember.rotation.x = PI * 0.5
			jember.position = Vector3(0.0, 0.05, 0.102)
			jember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(jember)
		"vodka_bottle":
			var vb := MeshInstance3D.new()
			vb.mesh = _shared_cyl("vodka", 0.024, 0.034, 0.22)
			vb.material_override = _shared_mat("vodka", Color(0.76, 0.88, 0.94))
			vb.position = Vector3(0.0, 0.10, 0.02)
			vb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(vb)
		"rolled_note":
			var rn := MeshInstance3D.new()
			rn.mesh = _shared_cyl("rolled_note", 0.007, 0.007, 0.075)
			rn.material_override = _shared_mat("rolled_note", Color(0.45, 0.72, 0.48))
			rn.rotation.x = PI * 0.5
			rn.position = Vector3(0.0, 0.05, 0.03)
			rn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(rn)
		"pill_bag":
			var pb := MeshInstance3D.new()
			pb.mesh = _shared_box("pill_bag", Vector3(0.035, 0.045, 0.010))
			pb.material_override = _shared_mat("pill_bag", Color(0.92, 0.32, 0.72), true)
			pb.position = Vector3(0.0, 0.05, 0.02)
			pb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(pb)
		"torch":
			var handle := MeshInstance3D.new()
			handle.mesh = _shared_cyl("torch_h", 0.022, 0.018, 0.42)
			handle.material_override = _shared_mat("wood", Color(0.54, 0.38, 0.20))
			handle.position = Vector3(0.0, 0.18, 0.02)
			root.add_child(handle)
			var flame := MeshInstance3D.new()
			flame.mesh = _shared_box("torch_f", Vector3(0.07, 0.12, 0.07))
			flame.material_override = _shared_mat("flame", Color(1.0, 0.55, 0.12))
			flame.position = Vector3(0.0, 0.42, 0.02)
			root.add_child(flame)
		"middle_finger":
			var skin: StandardMaterial3D = _shared_mat("hand_skin", Color(0.84, 0.68, 0.55))
			var palm := MeshInstance3D.new()
			palm.mesh = _shared_box("mf_palm", Vector3(0.075, 0.080, 0.036))
			palm.material_override = skin
			palm.position = Vector3(0.0, 0.04, 0.01)
			palm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(palm)
			var mid_f := MeshInstance3D.new()
			mid_f.mesh = _shared_cyl("mf_digit", 0.010, 0.012, 0.095)
			mid_f.material_override = skin
			mid_f.position = Vector3(0.0, 0.125, 0.01)
			mid_f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mid_f)
			for fx: float in [-0.022, 0.022, 0.036]:
				var curl := MeshInstance3D.new()
				curl.mesh = _shared_box("mf_curl", Vector3(0.016, 0.032, 0.038))
				curl.material_override = skin
				curl.position = Vector3(fx, 0.078, 0.020)
				curl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(curl)
		_:
			root.free()
			return null
	return root
