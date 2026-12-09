class_name RemotePlayerAvatar
extends Node3D
## 3D-Repraesentation eines verbundenen Online-Koop-Mitspielers.
## Interpoliert 20-Hz-Netzwerk-Snapshots (Position, Yaw, Animation, Aktion,
## Waffe, Lebenspunkte, Downed-Zustand) und erlaubt [E]-Wiederbelebung.

signal revive_interacted(peer_id: int)

var peer_id: int = 0
var player_name: String = "Partner"
var health: float = 100.0
var max_health: float = 100.0
var downed: bool = false
var in_vehicle: bool = false
var current_anim: String = "idle"
var current_action: String = ""
var current_weapon: String = "fists"

var _target_pos: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _initialized_pos: bool = false
var _action_t: float = 0.0
var _modell: Variant = null
var _fallback_mesh: MeshInstance3D = null
var _label: Label3D = null
var _revive_body: StaticBody3D = null
var _prop_helper: NpcPropHelper = null


func setup(p_peer_id: int, p_name: String, initial_pos: Vector3 = Vector3.ZERO) -> void:
	peer_id = p_peer_id
	player_name = p_name if not p_name.is_empty() else ("Spieler_%d" % p_peer_id)
	name = "KoopAvatar_%d" % p_peer_id
	_target_pos = initial_pos
	if is_inside_tree():
		global_position = initial_pos
	else:
		position = initial_pos
	_initialized_pos = initial_pos.length_squared() > 0.01
	_build_visual()
	_build_revive_interactable()


func _build_visual() -> void:
	var fig_root := Node3D.new()
	fig_root.name = "Figur"
	fig_root.rotation.y = PI
	add_child(fig_root)

	var cm: GDScript = load("res://scripts/actors/character_model.gd") as GDScript
	if cm != null:
		var fig_id: String = String(cm.call("figur_fuer_seed", abs(peer_id) + 17))
		if not fig_id.is_empty():
			_modell = cm.call("instance", fig_root, fig_id, null)
	if _modell == null or not bool(_modell.call("ist_bereit")):
		_fallback_mesh = MeshInstance3D.new()
		_fallback_mesh.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/props/club_guest_fallback.glb",
			"", Vector3(1.0, 1.15, 1.0), false, false, true)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.24, 0.68, 0.94)
		mat.roughness = 0.6
		_fallback_mesh.material_override = mat
		add_child(_fallback_mesh)

	_label = Label3D.new()
	_label.name = "NameTag"
	_label.position = Vector3(0.0, 2.22, 0.0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.0055
	_label.font_size = 28
	_label.outline_size = 6
	_label.modulate = Color(0.55, 0.95, 1.0)
	_label.no_depth_test = false
	add_child(_label)
	_refresh_label()

	_prop_helper = NpcPropHelper.new()
	var m_skel: Skeleton3D = _modell.call("get_modell_skeleton") if _modell != null and _modell.has_method("get_modell_skeleton") else null
	_prop_helper.attach_to_actor(self, m_skel, null)


func _build_revive_interactable() -> void:
	_revive_body = StaticBody3D.new()
	_revive_body.name = "KoopRevive_%d" % peer_id
	_revive_body.collision_layer = 1
	_revive_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.85
	cs.shape = sph
	cs.position = Vector3(0.0, 0.75, 0.0)
	_revive_body.add_child(cs)
	_revive_body.set_meta(&"interactive", false)
	_revive_body.set_meta(&"on_interact", func(_who: Node3D) -> void:
		revive_interacted.emit(peer_id))
	add_child(_revive_body)


func push_snapshot(data: Dictionary) -> void:
	var pos: Vector3 = data.get("pos", _target_pos) as Vector3
	if not _initialized_pos:
		global_position = pos
		_initialized_pos = true
	_target_pos = pos
	_target_yaw = float(data.get("yaw", _target_yaw))
	current_anim = String(data.get("anim", "idle"))
	var next_act: String = String(data.get("action", ""))
	if next_act != current_action:
		current_action = next_act
		_action_t = 0.0
	health = float(data.get("hp", health))
	max_health = maxf(float(data.get("max_hp", max_health)), 1.0)
	downed = bool(data.get("downed", false))
	in_vehicle = bool(data.get("in_vehicle", false))
	current_weapon = String(data.get("weapon", "fists"))
	if _revive_body != null:
		_revive_body.set_meta(&"interactive", downed)
	visible = not in_vehicle
	_refresh_label()


func _refresh_label() -> void:
	if _label == null:
		return
	var pct: int = clampi(int(round(health / maxf(max_health, 1.0) * 100.0)), 0, 100)
	if downed:
		_label.text = "%s [VERWUNDET — E: Aufhelfen]" % player_name
		_label.modulate = Color(1.0, 0.35, 0.28)
	else:
		_label.text = "%s (%d%%)" % [player_name, pct]
		_label.modulate = Color(0.55, 0.95, 1.0)


func _process(delta: float) -> void:
	if not is_inside_tree():
		return
	if _initialized_pos:
		global_position = global_position.lerp(_target_pos, clampf(delta * 14.0, 0.0, 1.0))
		rotation.y = lerp_angle(rotation.y, _target_yaw, clampf(delta * 14.0, 0.0, 1.0))
	_action_t += delta
	if _modell != null:
		var act: String = "cower_cover_head" if downed else current_action
		if not act.is_empty() and NpcActionLibrary.has_action(act):
			_modell.call("apply_action_pose", NpcActionLibrary.evaluate(act, _action_t, _action_t * 3.0), 1.0)
		else:
			_modell.call("clear_action_pose")
			_modell.call("spiele_zustand", current_anim)
		_modell.call("update_face", delta, current_anim, downed)
	if _prop_helper != null:
		var prop_id: String = ""
		if current_weapon in ["pistol", "smg"]:
			prop_id = "pistol"
		elif current_weapon in ["rifle", "shotgun", "sniper", "launcher"]:
			prop_id = "rifle"
		elif current_weapon == "bottle":
			prop_id = "bottle"
		_prop_helper.set_prop(prop_id)
