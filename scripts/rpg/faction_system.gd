class_name FactionSystem
extends RefCounted
## Drei Kernfraktionen Berlins (Neo-Nazis, Linksautonome, Arabischer Familienklan),
## dynamische Konfliktkopplung und Kiez-Reviere.

const DATA_PATH := "res://data/factions.json"
const REP_MIN: float = -100.0
const REP_MAX: float = 100.0
const TIER_HOSTILE: float = -50.0
const TIER_WARY: float = -15.0
const TIER_RESPECTED: float = 25.0
const TIER_ALLIED: float = 60.0

var definitions: Dictionary = {}    ## faction_id -> Dictionary
var district_zones: Array[Dictionary] = []
var reputation: Dictionary = {
	"neo_nazis": -10.0,
	"linksautonome": 0.0,
	"arab_clan": 0.0,
}


func _init() -> void:
	load_definitions()
	reset()


func load_definitions(path: String = DATA_PATH) -> bool:
	definitions.clear()
	district_zones.clear()
	if not FileAccess.file_exists(path):
		return false
	var text: String = FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return false
	var root: Dictionary = json.data as Dictionary
	for raw_f: Variant in root.get("factions", []):
		if not (raw_f is Dictionary):
			continue
		var f: Dictionary = (raw_f as Dictionary).duplicate(true)
		var fid: String = String(f.get("id", ""))
		if not fid.is_empty():
			definitions[fid] = f
	for raw_z: Variant in root.get("district_zones", []):
		if raw_z is Dictionary:
			district_zones.append((raw_z as Dictionary).duplicate(true))
	return not definitions.is_empty()


func reset() -> void:
	reputation = {
		"neo_nazis": -10.0,
		"linksautonome": 0.0,
		"arab_clan": 0.0,
	}


func all_ids() -> Array[String]:
	var out: Array[String] = []
	for k: Variant in definitions.keys():
		out.append(String(k))
	out.sort()
	return out


func faction_name(faction_id: String) -> String:
	var f: Dictionary = definitions.get(faction_id, {})
	return String(f.get("name", faction_id))


func reputation_of(faction_id: String) -> float:
	return float(reputation.get(faction_id, 0.0))


func tier_of(faction_id: String, outfit_tags: Array[String] = []) -> String:
	var score: float = float(effective_attitude(faction_id, outfit_tags))
	if score <= TIER_HOSTILE:
		return "hostile"
	if score <= TIER_WARY:
		return "wary"
	if score < TIER_RESPECTED:
		return "neutral"
	if score < TIER_ALLIED:
		return "respected"
	return "allied"


func effective_attitude(faction_id: String, outfit_tags: Array[String] = []) -> int:
	var base: float = reputation_of(faction_id)
	var def: Dictionary = definitions.get(faction_id, {})
	var aff: Dictionary = def.get("outfit_affinity", {})
	var mod: float = 0.0
	for tag: String in outfit_tags:
		if aff.has(tag):
			mod += float(aff[tag])
	return int(roundf(clampf(base + mod, REP_MIN, REP_MAX)))


func change_reputation(faction_id: String, delta: float, apply_spillover: bool = true) -> Dictionary:
	var changes: Dictionary = {}
	if not reputation.has(faction_id):
		return changes
	var before: float = float(reputation[faction_id])
	var after: float = clampf(before + delta, REP_MIN, REP_MAX)
	reputation[faction_id] = after
	changes[faction_id] = after - before
	if apply_spillover:
		var def: Dictionary = definitions.get(faction_id, {})
		var spillover: Dictionary = def.get("spillover", {})
		for other_id: Variant in spillover.keys():
			var oid: String = String(other_id)
			if not reputation.has(oid):
				continue
			var mult: float = float(spillover[other_id])
			var o_before: float = float(reputation[oid])
			var o_after: float = clampf(o_before + delta * mult, REP_MIN, REP_MAX)
			reputation[oid] = o_after
			changes[oid] = o_after - o_before
	return changes


func district_at(world_pos: Vector3) -> String:
	var p := Vector2(world_pos.x, world_pos.z)
	var best_district: String = "mitte"
	var best_score: float = INF
	for z: Dictionary in district_zones:
		var c_arr: Array = z.get("center", [0.0, 0.0])
		if c_arr.size() < 2:
			continue
		var center := Vector2(float(c_arr[0]), float(c_arr[1]))
		var rad: float = maxf(float(z.get("radius", 1000.0)), 1.0)
		var norm_d: float = p.distance_to(center) / rad
		if norm_d <= 1.0 and norm_d < best_score:
			best_score = norm_d
			best_district = String(z.get("district", "mitte"))
	return best_district


func controlling_faction_at(world_pos: Vector3) -> String:
	var p := Vector2(world_pos.x, world_pos.z)
	var best_faction: String = "arab_clan"
	var best_score: float = INF
	for z: Dictionary in district_zones:
		var c_arr: Array = z.get("center", [0.0, 0.0])
		if c_arr.size() < 2:
			continue
		var center := Vector2(float(c_arr[0]), float(c_arr[1]))
		var rad: float = maxf(float(z.get("radius", 1000.0)), 1.0)
		var norm_d: float = p.distance_to(center) / rad
		if norm_d <= 1.0 and norm_d < best_score:
			best_score = norm_d
			best_faction = String(z.get("faction_id", ""))
	return best_faction


func price_multiplier(faction_id: String, outfit_tags: Array[String] = []) -> float:
	if faction_id.is_empty():
		return 1.0
	match tier_of(faction_id, outfit_tags):
		"allied":
			return 1.25
		"respected":
			return 1.15
		"wary":
			return 0.80
		"hostile":
			return 0.0
		_:
			return 1.0


func is_hostile(faction_id: String, outfit_tags: Array[String] = []) -> bool:
	if faction_id.is_empty():
		return false
	return tier_of(faction_id, outfit_tags) == "hostile"


func backup_allowed(faction_id: String) -> bool:
	if faction_id.is_empty():
		return false
	return tier_of(faction_id) == "allied" or tier_of(faction_id) == "respected"


func scitizia_for(faction_id: String, seed_val: int) -> String:
	var def: Dictionary = definitions.get(faction_id, {})
	var pool: Array = def.get("scitizia_pool", [])
	if pool.is_empty():
		return ""
	return String(pool[absi(seed_val) % pool.size()])


func body_tint_for(faction_id: String) -> Color:
	var def: Dictionary = definitions.get(faction_id, {})
	var arr: Array = def.get("body_tint", [0.4, 0.4, 0.4])
	if arr.size() < 3:
		return Color(0.4, 0.4, 0.4)
	return Color(float(arr[0]), float(arr[1]), float(arr[2]))


func to_dict() -> Dictionary:
	return reputation.duplicate(true)


func from_dict(raw: Variant) -> void:
	reset()
	if not (raw is Dictionary):
		return
	var d: Dictionary = raw as Dictionary
	for fid: String in reputation.keys():
		if d.has(fid):
			reputation[fid] = clampf(float(d[fid]), REP_MIN, REP_MAX)
