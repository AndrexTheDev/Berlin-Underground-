class_name WardrobeSystem
extends RefCounted
## Modulares Klamottensystem (5 Slots) mit Identitaets-/Erkennungs-Signatur,
## Fraktions-/Milieu-Wirkung und leichten Schutz-/Tragewerten.

const DATA_PATH := "res://data/clothing.json"
const SLOTS: Array[String] = ["head_face", "torso", "jacket", "legs", "accessory"]
const DEFAULT_EQUIPPED := {
	"head_face": "none_head",
	"torso": "hoodie_grey",
	"jacket": "none_jacket",
	"legs": "jeans_dark",
	"accessory": "none_acc",
}

var catalog: Dictionary = {}          ## item_id -> Dictionary
var owned: Array[String] = []
var equipped: Dictionary = {}


func _init() -> void:
	load_catalog()
	reset()


func load_catalog(path: String = DATA_PATH) -> bool:
	catalog.clear()
	if not FileAccess.file_exists(path):
		return false
	var text: String = FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return false
	var root: Dictionary = json.data as Dictionary
	for raw_item: Variant in root.get("items", []):
		if not (raw_item is Dictionary):
			continue
		var item: Dictionary = (raw_item as Dictionary).duplicate(true)
		var iid: String = String(item.get("id", ""))
		if not iid.is_empty():
			catalog[iid] = item
	return not catalog.is_empty()


func reset() -> void:
	equipped = DEFAULT_EQUIPPED.duplicate()
	owned = []
	for v: Variant in DEFAULT_EQUIPPED.values():
		var id: String = String(v)
		if not owned.has(id):
			owned.append(id)


func items_for_slot(slot: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for iid: Variant in catalog.keys():
		var d: Dictionary = catalog[iid] as Dictionary
		if String(d.get("slot", "")) == slot:
			out.append(d)
	return out


func is_owned(item_id: String) -> bool:
	return owned.has(item_id)


func equip(item_id: String) -> bool:
	if not catalog.has(item_id) or not is_owned(item_id):
		return false
	var d: Dictionary = catalog[item_id] as Dictionary
	var slot: String = String(d.get("slot", ""))
	if slot.is_empty():
		return false
	equipped[slot] = item_id
	return true


func buy_and_equip(item_id: String, try_spend_cb: Callable) -> Dictionary:
	if not catalog.has(item_id):
		return {"ok": false, "reason": "Unbekanntes Kleidungsstück"}
	if is_owned(item_id):
		equip(item_id)
		return {"ok": true, "bought": false, "reason": "Angelegt"}
	var d: Dictionary = catalog[item_id] as Dictionary
	var price: int = int(d.get("price_eur", 0))
	if price > 0:
		if not try_spend_cb.is_valid() or not bool(try_spend_cb.call(price)):
			return {"ok": false, "reason": "Zu wenig Geld (%d EUR)" % price}
	owned.append(item_id)
	equip(item_id)
	return {"ok": true, "bought": true, "reason": "Gekauft & angelegt"}


func outfit_signature() -> String:
	var parts: PackedStringArray = []
	for slot: String in ["head_face", "torso", "jacket", "legs"]:
		parts.append(String(equipped.get(slot, "")))
	return "|".join(parts)


func milieu_tags() -> Array[String]:
	var seen: Dictionary = {}
	var out: Array[String] = []
	for slot: String in SLOTS:
		var iid: String = String(equipped.get(slot, ""))
		var d: Dictionary = catalog.get(iid, {})
		for raw_t: Variant in d.get("milieu_tags", []):
			var t: String = String(raw_t)
			if not t.is_empty() and not seen.has(t):
				seen[t] = true
				out.append(t)
	return out


func is_masked() -> bool:
	var head_id: String = String(equipped.get("head_face", "none_head"))
	var d: Dictionary = catalog.get(head_id, {})
	return bool(d.get("masked", false))


func concealment() -> float:
	var sum_val: float = 0.0
	for slot: String in SLOTS:
		var d: Dictionary = catalog.get(String(equipped.get(slot, "")), {})
		sum_val += float(d.get("concealment", 0.0))
	return clampf(sum_val, 0.0, 0.85)


func melee_armor() -> float:
	var sum_val: float = 0.0
	for slot: String in SLOTS:
		var d: Dictionary = catalog.get(String(equipped.get(slot, "")), {})
		var st: Dictionary = d.get("stats", {})
		sum_val += float(st.get("melee_armor", 0.0))
	return clampf(sum_val, 0.0, 0.35)


func weather_resist() -> float:
	var sum_val: float = 0.0
	for slot: String in SLOTS:
		var d: Dictionary = catalog.get(String(equipped.get(slot, "")), {})
		var st: Dictionary = d.get("stats", {})
		sum_val += float(st.get("weather_resist", 0.0))
	return clampf(sum_val, 0.0, 1.0)


func mobility_mod() -> float:
	var mult: float = 1.0
	for slot: String in SLOTS:
		var d: Dictionary = catalog.get(String(equipped.get(slot, "")), {})
		var st: Dictionary = d.get("stats", {})
		mult *= float(st.get("mobility_mod", 1.0))
	return clampf(mult, 0.80, 1.15)


func carry_bonus_kg() -> float:
	var bonus: float = 0.0
	for slot: String in SLOTS:
		var d: Dictionary = catalog.get(String(equipped.get(slot, "")), {})
		var st: Dictionary = d.get("stats", {})
		bonus += float(st.get("carry_bonus_kg", 0.0))
	return clampf(bonus, 0.0, 30.0)


func club_door_bonus() -> int:
	var tags: Array[String] = milieu_tags()
	var bonus: int = 0
	if tags.has("luxury_street"):
		bonus += 1
	if tags.has("scene_right"):
		bonus -= 2
	if is_masked():
		bonus -= 2
	return bonus


func preferred_scitizia_id() -> String:
	for slot: String in ["jacket", "torso"]:
		var d: Dictionary = catalog.get(String(equipped.get(slot, "")), {})
		var ov: String = String(d.get("scitizia_override", ""))
		if not ov.is_empty():
			return ov
	return "bento"


## Haengt sichtbare Kleidungs-Accessoires (Cap, Beanie, Sturmhaube, Brille,
## Rucksack) direkt an den Scitizia-Kopf/Brustkorb ohne Materialfehler.
func apply_visual_accessories(model_root: Node3D) -> void:
	if model_root == null or not is_instance_valid(model_root):
		return
	for old_gear: Node in model_root.find_children("WardrobeGear*", "Node3D", true, false):
		if old_gear.get_parent() != null:
			old_gear.get_parent().remove_child(old_gear)
		old_gear.queue_free()
	var sk: Skeleton3D = model_root.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null:
		return
	var head_id: String = String(equipped.get("head_face", "none_head"))
	var head_def: Dictionary = catalog.get(head_id, {})
	var head_kind: String = String(head_def.get("visual_kind", "none"))
	if head_kind != "none" and sk.find_bone("Cabeca") >= 0:
		var att_h := BoneAttachment3D.new()
		att_h.name = "WardrobeGear_Head"
		att_h.bone_name = "Cabeca"
		sk.add_child(att_h)
		att_h.add_child(_build_gear_node(head_kind, head_def.get("tint", [0.1, 0.1, 0.1])))
	var acc_id: String = String(equipped.get("accessory", "none_acc"))
	var acc_def: Dictionary = catalog.get(acc_id, {})
	var acc_kind: String = String(acc_def.get("visual_kind", "none"))
	if acc_kind != "none" and sk.find_bone("Peito") >= 0:
		var att_c := BoneAttachment3D.new()
		att_c.name = "WardrobeGear_Chest"
		att_c.bone_name = "Peito"
		sk.add_child(att_c)
		att_c.add_child(_build_gear_node(acc_kind, acc_def.get("tint", [0.15, 0.15, 0.15])))


const GEAR_GLB_MAP := {
	"cap": "res://assets/props/hand/cap.glb",
	"beanie": "res://assets/props/hand/beanie.glb",
	"mask": "res://assets/props/hand/ski_mask.glb",
	"glasses": "res://assets/props/hand/sunglasses.glb",
	"vest": "res://assets/props/hand/tactical_vest.glb",
}


static func _gear_glb_offset(kind: String) -> Vector3:
	const GLB_OFFSETS := {
		"cap": Vector3(0.0, 0.12, 0.01),
		"beanie": Vector3(0.0, 0.12, 0.0),
		"mask": Vector3(0.0, 0.0, 0.0),
		"glasses": Vector3(0.0, 0.09, 0.05),
		"vest": Vector3(0.0, -0.08, 0.0),
	}
	return GLB_OFFSETS.get(kind, Vector3.ZERO)


func _build_gear_node(kind: String, tint_arr: Variant) -> Node3D:
	if GEAR_GLB_MAP.has(kind):
		var gpath: String = String(GEAR_GLB_MAP[kind])
		if ResourceLoader.exists(gpath):
			var ps: PackedScene = load(gpath) as PackedScene
			if ps != null:
				var inst: Node3D = ps.instantiate() as Node3D
				if inst != null:
					inst.position = _gear_glb_offset(kind)
					var ov_mat: StandardMaterial3D = _gear_mat(tint_arr)
					for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						if kind in ["cap", "beanie", "mask"]:
							mi.material_override = ov_mat
					return inst
	var mi := MeshInstance3D.new()
	mi.mesh = _gear_mesh(kind)
	mi.material_override = _gear_mat(tint_arr)
	mi.position = _gear_offset(kind)
	return mi


func _gear_mesh(kind: String) -> Mesh:
	const FB_MAP := {
		"cap": "res://assets/models/generated/props/wardrobe_cap_fb.glb",
		"beanie": "res://assets/models/generated/props/wardrobe_cap_fb.glb",
		"mask": "res://assets/models/generated/props/wardrobe_cap_fb.glb",
		"glasses": "res://assets/models/generated/props/wardrobe_glasses_fb.glb",
		"backpack": "res://assets/models/generated/props/wardrobe_backpack_fb.glb",
		"duffel": "res://assets/models/generated/props/wardrobe_backpack_fb.glb",
		"vest": "res://assets/models/generated/props/wardrobe_vest_fb.glb",
	}
	if FB_MAP.has(kind):
		return SharedMaterials.load_glb_array_mesh(
			String(FB_MAP[kind]), "", Vector3.ONE, false, false, true)
	return SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/unit_box_beveled.glb",
		"", Vector3(0.16, 0.16, 0.16), false, false, true)


func _gear_offset(kind: String) -> Vector3:
	const OFFSETS := {
		"cap": Vector3(0.0, 0.15, 0.03),
		"beanie": Vector3(0.0, 0.16, 0.0),
		"mask": Vector3(0.0, 0.07, 0.0),
		"glasses": Vector3(0.0, 0.09, 0.11),
		"backpack": Vector3(0.0, 0.08, -0.18),
		"duffel": Vector3(0.0, 0.08, -0.18),
		"vest": Vector3(0.0, 0.08, 0.0),
	}
	return OFFSETS.get(kind, Vector3.ZERO)


func _gear_mat(tint_arr: Variant) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if tint_arr is Array and (tint_arr as Array).size() >= 3:
		var a: Array = tint_arr as Array
		mat.albedo_color = Color(float(a[0]), float(a[1]), float(a[2]))
	else:
		mat.albedo_color = Color(0.14, 0.14, 0.16)
	mat.roughness = 0.78
	return mat


func to_dict() -> Dictionary:
	return {
		"equipped": equipped.duplicate(true),
		"owned": owned.duplicate(),
	}


func from_dict(raw: Variant) -> void:
	reset()
	if not (raw is Dictionary):
		return
	var d: Dictionary = raw as Dictionary
	var saved_owned: Variant = d.get("owned", [])
	if saved_owned is Array:
		for v: Variant in (saved_owned as Array):
			var iid: String = String(v)
			if catalog.has(iid) and not owned.has(iid):
				owned.append(iid)
	var saved_eq: Variant = d.get("equipped", {})
	if saved_eq is Dictionary:
		for slot: String in SLOTS:
			var iid: String = String((saved_eq as Dictionary).get(slot, ""))
			if not iid.is_empty() and is_owned(iid):
				equipped[slot] = iid
