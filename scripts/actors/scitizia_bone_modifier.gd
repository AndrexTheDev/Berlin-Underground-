class_name ScitiziaBoneModifier
extends SkeletonModifier3D
## SkeletonModifier3D nach AnimationPlayer & Knochen-Sync fuer alle Scitizia-Rigs:
## haelt abgetrennte Gliedmassen ausgeblendet, ueberlagert Kopf-Mikrogestik und
## rechnet GTA-5-Aktionsposen exakt in den jeweiligen Knochenraum jedes Rigs um.

const GTA_REF_HIP_Y: float = 0.896877

const UPPER_BONE_KEYS := {
	"Coluna": true, "Peito": true, "Pescoco": true, "Cabeca": true,
	"Ombro_E": true, "Braco_E": true, "Antebraco_E": true, "Mao_E": true,
	"Ombro_D": true, "Braco_D": true, "Antebraco_D": true, "Mao_D": true,
}

const BONE_ORDER: Array[String] = [
	"Quadril", "Coluna", "Peito", "Pescoco", "Cabeca",
	"Braco_E", "Antebraco_E", "Mao_E",
	"Braco_D", "Antebraco_D", "Mao_D",
	"Coxa_E", "Canela_E", "Pe_E",
	"Coxa_D", "Canela_D", "Pe_D",
]

var hidden_indices: PackedInt32Array = PackedInt32Array()
var cabeca_idx: int = -1
var quadril_idx: int = -1
var rest_hip_y: float = GTA_REF_HIP_Y
var scale_gta_hip: bool = false
var player_ref: AnimationPlayer = null
var head_offset_euler: Vector3 = Vector3.ZERO
var action_offsets: Dictionary = {}
var action_blend: float = 0.0
var hip_offset_y: float = 0.0
var upper_only: bool = false
var _bone_idx_cache: Dictionary = {}


func _process_modification_with_delta(_delta: float) -> void:
	_apply_modifications()


func _process_modification() -> void:
	_apply_modifications()


func _apply_modifications() -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null:
		return
	for idx: int in hidden_indices:
		if idx >= 0 and idx < sk.get_bone_count():
			sk.set_bone_pose_scale(idx, Vector3(0.0001, 0.0001, 0.0001))
	if quadril_idx >= 0 and action_blend <= 0.002:
		var uses_gta: bool = scale_gta_hip
		if not uses_gta and player_ref != null and is_instance_valid(player_ref):
			uses_gta = player_ref.current_animation.begins_with("gta/")
		if uses_gta and absf(rest_hip_y - GTA_REF_HIP_Y) > 0.001:
			var qpos: Vector3 = sk.get_bone_pose_position(quadril_idx)
			var delta_y: float = qpos.y - GTA_REF_HIP_Y
			qpos.y = rest_hip_y + delta_y * (rest_hip_y / GTA_REF_HIP_Y)
			sk.set_bone_pose_position(quadril_idx, qpos)
	if action_blend > 0.002 and (not action_offsets.is_empty() or absf(hip_offset_y) > 0.002):
		if absf(hip_offset_y) > 0.002 and quadril_idx >= 0:
			var qpos: Vector3 = sk.get_bone_pose_position(quadril_idx)
			qpos.y = rest_hip_y + hip_offset_y * action_blend
			sk.set_bone_pose_position(quadril_idx, qpos)
		for mname: String in BONE_ORDER:
			if not action_offsets.has(mname):
				continue
			if upper_only and not UPPER_BONE_KEYS.has(mname):
				continue
			if not _bone_idx_cache.has(mname):
				_bone_idx_cache[mname] = sk.find_bone(mname)
			var bidx: int = int(_bone_idx_cache[mname])
			if bidx < 0:
				continue
			var euler: Vector3 = (action_offsets[mname] as Vector3) * action_blend
			if euler.length_squared() < 0.00001:
				continue
			var g_basis: Basis = sk.get_bone_global_pose(bidx).basis
			var local_rot := Basis(Quaternion.from_euler(euler))
			var delta_basis: Basis = g_basis.inverse() * local_rot * g_basis
			var cur_rot: Quaternion = sk.get_bone_pose_rotation(bidx)
			sk.set_bone_pose_rotation(bidx, (cur_rot * Quaternion(delta_basis)).normalized())
	if cabeca_idx >= 0 and head_offset_euler.length_squared() > 0.00001:
		var cur: Quaternion = sk.get_bone_pose_rotation(cabeca_idx)
		sk.set_bone_pose_rotation(cabeca_idx, cur * Quaternion.from_euler(head_offset_euler))
