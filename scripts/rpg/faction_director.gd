class_name FactionDirector
extends Node3D
## Spawnt Kiez-Fraktionsgruppen im geladenen 3x3-Chunk-Umkreis,
## steuert Reaktionen nach Ruf + Outfit und loest faire Beute-Drops aus.

signal toast_requested(msg: String)

const MAX_ACTORS_PER_FACTION: int = 3
const REACTION_TICK: float = 0.25
const STREAM_TICK: float = 2.0
const AGGRO_RANGE: float = 22.0
const ASSIST_RANGE: float = 20.0
const CULL_DISTANCE: float = 55.0
const STREAM_ANCHOR_RADIUS: float = 125.0
const DESPAWN_DISTANCE: float = 145.0
const HANGOUT_ANCHORS: Array[Dictionary] = [
	{"faction_id": "arab_clan", "pos": Vector3(32.0, 0.0, -24.0)},
	{"faction_id": "linksautonome", "pos": Vector3(-68.0, 0.0, 62.0)},
	{"faction_id": "neo_nazis", "pos": Vector3(84.0, 0.0, -48.0)},
]

var player: Node3D = null
var actor_root: Node3D = null
var members: Dictionary = {}        ## faction_id -> Array[HumanoidActor]
var _attack_cd: Dictionary = {}     ## instance_id -> float
var _warned_once: Dictionary = {}   ## instance_id -> bool
var _tick_acc: float = 0.0
var _stream_acc: float = 0.0
var _rng := RandomNumberGenerator.new()


func setup(p: Node3D, root: Node3D) -> void:
	player = p
	actor_root = root
	_rng.seed = 0xFA9710
	spawn_all()


func spawn_all() -> void:
	clear_all()
	_stream_nearby_factions()


func _stream_nearby_factions() -> void:
	if player == null or not is_instance_valid(player):
		return
	if GameState.factions == null or actor_root == null:
		return
	var ppos: Vector3 = player.global_position
	_prune_distant_members(ppos)

	# 1) Lokale Kiez-Treffpunkte im geladenen Umkreis
	for h: Dictionary in HANGOUT_ANCHORS:
		var fid: String = String(h.get("faction_id", ""))
		var anchor: Vector3 = h.get("pos", Vector3.ZERO)
		if anchor.distance_to(ppos) <= STREAM_ANCHOR_RADIUS:
			_ensure_faction_group(fid, anchor, ppos)

	# 2) Herrschende Fraktion des aktuellen Bezirks dynamisch um den Spieler spawnen
	var ctrl_fid: String = GameState.factions.controlling_faction_at(ppos)
	if not ctrl_fid.is_empty():
		var ang: float = _rng.randf() * TAU
		var anchor := Vector3(ppos.x + cos(ang) * 65.0, 0.0, ppos.z + sin(ang) * 65.0)
		_ensure_faction_group(ctrl_fid, anchor, ppos)


func _prune_distant_members(ppos: Vector3) -> void:
	for fid: Variant in members.keys():
		var kept: Array = []
		for npc: Variant in (members[fid] as Array):
			if npc == null or not is_instance_valid(npc):
				continue
			var actor := npc as HumanoidActor
			if actor.global_position.distance_to(ppos) > DESPAWN_DISTANCE:
				actor.queue_free()
				continue
			kept.append(actor)
		members[fid] = kept


func _ensure_faction_group(fid: String, anchor: Vector3, ppos: Vector3) -> void:
	if fid.is_empty():
		return
	if not members.has(fid):
		members[fid] = []
	var arr: Array = members[fid] as Array
	while arr.size() < MAX_ACTORS_PER_FACTION:
		var angle: float = _rng.randf() * TAU
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * _rng.randf_range(6.0, 18.0)
		var raw_pos: Vector3 = anchor + offset
		var spawn: Vector3 = WorldBuilder.sidewalk_point_near(raw_pos, 0, _rng)
		if spawn.distance_to(ppos) > DESPAWN_DISTANCE - 10.0:
			spawn = WorldBuilder.sidewalk_point_near(ppos + Vector3(cos(angle), 0.0, sin(angle)) * 48.0, 0, _rng)
		spawn.y = WorldBuilder.ground_height(spawn.x, spawn.z) + 1.0
		var npc := _spawn_member(fid, spawn, arr.size())
		arr.append(npc)


func _spawn_member(fid: String, spawn: Vector3, idx: int) -> HumanoidActor:
	var npc := HumanoidActor.new()
	npc.name = "Faction_%s_%d" % [fid, idx]
	npc.max_health = 115.0
	npc.health = 115.0
	npc.walk_speed = 2.4
	npc.body_tint = GameState.factions.body_tint_for(fid)
	var fig: String = GameState.factions.scitizia_for(fid, idx + hash(fid))
	if not fig.is_empty():
		npc.figur_id = fig
	npc.set_meta(&"faction_id", fid)
	npc.set_meta(&"on_interact", Callable(self, "_on_member_interacted").bind(npc, fid))
	npc.add_to_group(&"faction_actors")
	actor_root.add_child(npc)
	npc.global_position = spawn
	for node: Node in npc.find_children("*", "MeshInstance3D", true, true):
		var mi := node as MeshInstance3D
		mi.visibility_range_end = CULL_DISTANCE
		mi.visibility_range_end_margin = 8.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	npc.damaged.connect(_on_member_damaged.bind(npc, fid))
	npc.died.connect(_on_member_died.bind(fid))
	return npc


func clear_all() -> void:
	for fid: Variant in members.keys():
		for npc: Variant in (members[fid] as Array):
			if npc != null and is_instance_valid(npc):
				(npc as Node).queue_free()
	members.clear()
	_attack_cd.clear()
	_warned_once.clear()


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player) or GameState.factions == null:
		return
	_stream_acc += delta
	if _stream_acc >= STREAM_TICK:
		_stream_acc = 0.0
		_stream_nearby_factions()
	_tick_acc += delta
	if _tick_acc < REACTION_TICK:
		return
	var step: float = _tick_acc
	_tick_acc = 0.0
	var tags: Array[String] = GameState.wardrobe.milieu_tags() if GameState.wardrobe != null else []
	for fid: Variant in members.keys():
		var f_str: String = String(fid)
		var tier: String = GameState.factions.tier_of(f_str, tags)
		var list: Array = members[fid] as Array
		for npc: Variant in list:
			if npc == null or not is_instance_valid(npc):
				continue
			var actor := npc as HumanoidActor
			if actor.is_dead():
				continue
			_tick_actor_behavior(actor, f_str, tier, step)


func _tick_actor_behavior(actor: HumanoidActor, fid: String, tier: String, step: float) -> void:
	var id: int = actor.get_instance_id()
	var cd: float = maxf(0.0, float(_attack_cd.get(id, 0.0)) - step)
	_attack_cd[id] = cd
	var dist: float = actor.global_position.distance_to(player.global_position)
	if int(actor.get_meta(&"swear_aggro_until", 0)) > Time.get_ticks_msec():
		tier = "hostile"
	actor.is_hostile = tier == "hostile"
	actor.has_gun = tier == "hostile" or tier == "allied" or tier == "respected"
	if tier == "hostile" and dist <= AGGRO_RANGE:
		var to_p: Vector3 = player.global_position - actor.global_position
		to_p.y = 0.0
		if dist > 1.9:
			actor.set_nav_direction(to_p.normalized(), 1.35)
		else:
			actor.clear_nav_direction()
		if dist <= 2.2 and cd <= 0.0:
			_attack_cd[id] = 1.15
			actor.play_action("melee_jab", 0.45, false)
			actor.speak_simlish("angry", 1.8)
			player.call("apply_hit", {
				"damage": 9.0,
				"position": player.global_position + Vector3.UP,
				"direction": to_p.normalized(),
				"source": &"faction",
				"dismember": false,
			})
		elif dist <= 16.0 and cd <= 0.0 and _rng.randf() < 0.35:
			_attack_cd[id] = 1.65
			actor.play_action("shoot_recoil", 0.35, false)
			player.call("apply_hit", {
				"damage": 7.5,
				"position": player.global_position + Vector3.UP,
				"direction": to_p.normalized(),
				"source": &"pistol",
				"dismember": false,
			})
			AudioDirector.play_at(&"gunshot_pistol", actor.global_position, 0.55, 1.0)
	elif tier == "wary" and dist <= 4.5:
		actor.clear_nav_direction()
		if not bool(_warned_once.get(id, false)):
			_warned_once[id] = true
			actor.play_action("point_direction", 1.6, false)
			actor.speak_simlish("angry", 2.2)
			toast_requested.emit("%s: Verpiss dich aus unserem Kiez." % GameState.factions.faction_name(fid))
	elif (tier == "allied" or tier == "respected") and dist <= ASSIST_RANGE and GameState.wanted_level > 0:
		var target := _nearest_police(actor.global_position)
		if target != null:
			var to_cop: Vector3 = target.global_position - actor.global_position
			actor.set_nav_direction(to_cop, 1.25)
			if to_cop.length() <= 16.0 and cd <= 0.0:
				_attack_cd[id] = 1.2
				target.apply_hit({
					"damage": 12.0,
					"position": target.global_position + Vector3.UP,
					"direction": to_cop.normalized(),
					"source": &"faction",
					"dismember": false,
				})
	else:
		if actor.has_nav_direction():
			actor.clear_nav_direction()


func _nearest_police(pos: Vector3) -> HumanoidActor:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var best: HumanoidActor = null
	var best_d: float = 20.0
	for n: Node in tree.get_nodes_in_group(&"police_officers"):
		if n is HumanoidActor and is_instance_valid(n) and not (n as HumanoidActor).is_dead():
			var d: float = (n as Node3D).global_position.distance_to(pos)
			if d < best_d:
				best_d = d
				best = n as HumanoidActor
	return best


func _on_member_interacted(_by: Node3D, _npc: HumanoidActor, fid: String) -> void:
	if GameState.factions == null:
		return
	var tags: Array[String] = GameState.wardrobe.milieu_tags() if GameState.wardrobe != null else []
	var tier: String = GameState.factions.tier_of(fid, tags)
	var fname: String = GameState.factions.faction_name(fid)
	if _npc != null:
		_npc.play_action("talk_argue" if tier in ["hostile", "wary"] else "talk_casual", 2.4, false)
		_npc.speak_simlish("angry" if tier in ["hostile", "wary"] else "chill", 2.4)
	match tier:
		"allied":
			toast_requested.emit("%s: Alles sicher hier, Bruder. Sag Bescheid, wenn was brennt." % fname)
		"respected":
			toast_requested.emit("%s: Respekt. Hehler zahlen dir bessere Kurse." % fname)
		"wary":
			toast_requested.emit("%s: Pass auf, was du hier traegst und machst." % fname)
		"hostile":
			toast_requested.emit("%s: Lauf lieber!" % fname)
		_:
			toast_requested.emit("%s: Halt den Kopf unten im Kiez." % fname)


func _on_member_damaged(_amount: float, _source: StringName, npc: HumanoidActor, fid: String) -> void:
	if npc == null or not is_instance_valid(npc):
		return
	if npc.get("_last_attacker") == player:
		GameState.change_faction_rep(fid, -8.0, true)


func _on_member_died(npc: HumanoidActor, fid: String) -> void:
	if npc != null and npc.get("_last_attacker") == player:
		GameState.change_faction_rep(fid, -16.0, true)
		_grant_drop(fid)


func _grant_drop(fid: String) -> void:
	if GameState.inventory == null:
		return
	var cash: int = _rng.randi_range(45, 115)
	GameState.inventory.add_dirty_cash(cash)
	var item_pool := ["copper_cable", "stolen_phone", "car_parts", "weed_brick"]
	if fid == "arab_clan":
		item_pool = ["watch_luxury", "club_cashbox", "coke_brick"]
	elif fid == "neo_nazis":
		item_pool = ["copper_cable", "car_parts", "weapons_crate"]
	var item_id: String = item_pool[_rng.randi() % item_pool.size()]
	var bonus_kg: float = GameState.wardrobe.carry_bonus_kg() if GameState.wardrobe != null else 0.0
	if GameState.inventory.add_loot(item_id, 1, bonus_kg):
		var def: Dictionary = GameState.inventory.item_def(item_id)
		toast_requested.emit("Beute: +%d EUR Schwarzgeld & %s" % [cash, String(def.get("name", item_id))])
	else:
		toast_requested.emit("Beute: +%d EUR Schwarzgeld (Beutel voll)" % cash)
