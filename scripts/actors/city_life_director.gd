class_name CityLifeDirector
extends Node3D
## Lebendiges Berlin & Brandenburger Umland abseits der Standard-Passanten:
##  * CC0-Hunde (`Husky`, `ShibaInu`) mit Halter + Streichel-Interaktion (`[E]`)
##  * Stadtfuechse (`Fox`), Straßenkatzen (`Cat`), Ratten (`Rat`), Vögel (`Bird`),
##    Eichhörnchen (`Squirrel`) & Insekten (`Butterfly`, `Bee`, `Wasp`)
##  * Wald-/Brandenburg-Wild: Wildschwein (`Boar`), Reh (`Deer`), Hirsch (`Stag`)
##  * Alle 13 CC0-Modelle werden ueber ihre echte Welt-AABB auf Zielhoehe
##    normiert und mit `min_y == 0` buendig auf dem Boden abgesetzt.

const ANIMAL_MODELS: Dictionary = {
	"husky": {"path": "res://assets/characters/animals/Husky.glb", "height": 0.68, "sound": &"dog_bark"},
	"shiba": {"path": "res://assets/characters/animals/ShibaInu.glb", "height": 0.56, "sound": &"dog_bark"},
	"fox": {"path": "res://assets/characters/animals/Fox.glb", "height": 0.48, "sound": &"fox_yip"},
	"cat": {"path": "res://assets/characters/animals/Cat.glb", "height": 0.34, "sound": &"cat_meow"},
	"rat": {"path": "res://assets/characters/animals/Rat.glb", "height": 0.16, "sound": &"rat_squeak"},
	"bird": {"path": "res://assets/characters/animals/Bird.glb", "height": 0.24, "sound": &"bird_chirp", "fly_y": 0.35},
	"squirrel": {"path": "res://assets/models/animated/characters/squirrel_animated.glb", "height": 0.22, "sound": &"squirrel_chatter"},
	"boar": {"path": "res://assets/models/animated/characters/boar_animated.glb", "height": 0.85, "sound": &"boar_grunt"},
	"deer": {"path": "res://assets/characters/animals/Deer.glb", "height": 1.25, "sound": &"deer_call"},
	"stag": {"path": "res://assets/characters/animals/Stag.glb", "height": 1.65, "sound": &"deer_call"},
	"butterfly": {"path": "res://assets/characters/animals/Butterfly.glb", "height": 0.12, "sound": &"", "fly_y": 1.15},
	"bee": {"path": "res://assets/characters/animals/Bee.glb", "height": 0.08, "sound": &"insect_buzz", "fly_y": 1.25},
	"wasp": {"path": "res://assets/characters/animals/Wasp.glb", "height": 0.09, "sound": &"insect_buzz", "fly_y": 1.35},
}
const RELOCATE_DISTANCE: float = 250.0
const FOX_FLEE_DISTANCE: float = 7.5
const FOX_FLEE_SPEED: float = 5.4

var player: Node3D = null
var _walkers: Array[Dictionary] = []
var _anglers: Array[Node3D] = []
var _foxes: Array[Dictionary] = []
var _wildlife: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _animal_sound_t: float = 0.0
var _relocate_t: float = 0.0


func setup(p: Node3D) -> void:
	player = p
	name = "CityLifeDirector"
	_rng.seed = 20261201
	_spawn_dog_owners()
	_spawn_urban_foxes()
	_spawn_wildlife_ring()
	_spawn_spree_anglers()


func _spawn_dog_owners() -> void:
	var origin: Vector3 = player.global_position if player != null else WorldBuilder.player_spawn()
	for i: int in range(4):
		var owner_npc := HumanoidActor.new()
		owner_npc.name = "DogWalker_%d" % i
		owner_npc.max_health = 90.0
		owner_npc.health = 90.0
		owner_npc.walk_speed = 1.9
		owner_npc.body_tint = Color(0.32, 0.45, 0.56) if i % 2 == 0 else Color(0.55, 0.42, 0.34)
		add_child(owner_npc)
		var ang: float = float(i) * (TAU * 0.25) + 0.4
		var base_p: Vector3 = origin + Vector3(cos(ang), 0.0, sin(ang)) * _rng.randf_range(26.0, 68.0)
		var pt: Vector3 = WorldBuilder.sidewalk_point_near(base_p, i + 2, _rng)
		owner_npc.global_position = pt + Vector3(0.0, 0.9, 0.0)
		var breed: String = "husky" if i % 2 == 0 else "shiba"
		var dog: Node3D = _spawn_animal(breed, pt + Vector3(1.1, 0.0, 0.6))
		if dog != null:
			_walkers.append({"owner": owner_npc, "dog": dog, "phase": float(i) * 1.3})


func _spawn_urban_foxes() -> void:
	var origin: Vector3 = player.global_position if player != null else WorldBuilder.player_spawn()
	for i: int in range(3):
		var ang: float = float(i) * (TAU / 3.0) + 1.1
		var p: Vector3 = origin + Vector3(cos(ang), 0.0, sin(ang)) * _rng.randf_range(35.0, 88.0)
		var pt: Vector3 = WorldBuilder.sidewalk_point_near(p, i + 7, _rng)
		var fox: Node3D = _spawn_animal("fox", pt)
		if fox != null:
			_foxes.append({
				"node": fox, "home": pt, "angle": _rng.randf() * TAU,
				"radius": _rng.randf_range(5.0, 11.0), "flee_timer": 0.0, "flee_dir": Vector3.ZERO,
			})


func _spawn_wildlife_ring() -> void:
	var origin: Vector3 = player.global_position if player != null else WorldBuilder.player_spawn()
	var urban_kinds: Array[String] = ["cat", "cat", "rat", "rat", "bird", "bird", "squirrel", "butterfly", "bee", "wasp"]
	var wild_kinds: Array[String] = ["boar", "deer", "stag"]
	var pool: Array[String] = urban_kinds + wild_kinds
	for i: int in range(pool.size()):
		var kind: String = pool[i]
		var ang: float = float(i) * (TAU / float(pool.size())) + 0.35
		var dist: float = _rng.randf_range(18.0, 62.0) if i < urban_kinds.size() else _rng.randf_range(55.0, 108.0)
		var probe: Vector3 = origin + Vector3(cos(ang), 0.0, sin(ang)) * dist
		var pt: Vector3 = WorldBuilder.sidewalk_point_near(probe, i + 19, _rng) if i < 6 else probe
		var node: Node3D = _spawn_animal(kind, pt)
		if node != null:
			var cfg: Dictionary = ANIMAL_MODELS[kind] as Dictionary
			_wildlife.append({
				"node": node, "kind": kind, "home": pt, "angle": _rng.randf() * TAU,
				"radius": _rng.randf_range(2.4, 8.5), "speed": 2.2 if kind == "rat" else (0.9 if kind == "cat" else 1.5),
				"fly_y": float(cfg.get("fly_y", 0.0)), "sound": cfg.get("sound", &""),
				"flee_timer": 0.0, "flee_dir": Vector3.ZERO,
			})


func _spawn_spree_anglers() -> void:
	var origin: Vector3 = player.global_position if player != null else WorldBuilder.player_spawn()
	for i: int in range(3):
		var wx: float = origin.x - 50.0 + float(i) * 55.0
		var rz: float = WorldBuilder.river_center_z(wx)
		var half_w: float = WorldBuilder.RIVER_HALF_WIDTH if "RIVER_HALF_WIDTH" in WorldBuilder else 22.0
		var bank_pos := Vector3(wx, 0.0, rz - half_w - 2.6)
		if bank_pos.distance_to(origin) <= 135.0:
			_create_angler_at(i, bank_pos, rz)


func _create_angler_at(idx: int, bank_pos: Vector3, rz: float) -> void:
	var gy: float = WorldBuilder.ground_height(bank_pos.x, bank_pos.z)
	var angler := HumanoidActor.new()
	angler.name = "SpreeAngler_%d" % idx
	angler.max_health = 85.0
	angler.health = 85.0
	angler.walk_speed = 0.0
	angler.body_tint = Color(0.28, 0.42, 0.30)
	angler.set_meta(&"mission_role", "angler")
	add_child(angler)
	angler.global_position = Vector3(bank_pos.x, gy + 0.9, bank_pos.z)
	angler.look_at(Vector3(bank_pos.x, gy + 0.9, rz), Vector3.UP)
	var rod := MeshInstance3D.new()
	rod.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/props/fishing_rod.glb",
		"", Vector3.ONE, false, false, true)
	rod.position = Vector3(0.32, 1.35, 1.15)
	rod.rotation = Vector3(-0.95, 0.0, 0.0)
	rod.visibility_range_end = 90.0
	rod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	angler.add_child(rod)
	angler.play_action("fishing_idle", -1.0, true)
	_anglers.append(angler)


static func compute_world_aabb(node: Node3D) -> AABB:
	var box := AABB()
	var has_box: bool = false
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var lb: AABB = mi.mesh.get_aabb()
		var xf: Transform3D = mi.transform
		var cur: Node = mi.get_parent()
		while cur != null and cur != node:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		for ci: int in range(8):
			var pt: Vector3 = xf * lb.get_endpoint(ci)
			if not has_box:
				box = AABB(pt, Vector3.ZERO)
				has_box = true
			else:
				box = box.expand(pt)
	return box


static func normalize_animal_visual(vis: Node3D, target_h: float) -> void:
	var aabb: AABB = compute_world_aabb(vis)
	var raw_h: float = maxf(aabb.size.y, 0.02)
	var scale_f: float = target_h / raw_h
	vis.scale = Vector3.ONE * scale_f
	vis.position = Vector3(0.0, -aabb.position.y * scale_f, 0.0)


func _spawn_animal(kind: String, pos: Vector3) -> Node3D:
	var cfg: Dictionary = ANIMAL_MODELS.get(kind, {}) as Dictionary
	var path: String = String(cfg.get("path", ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = load(path) as PackedScene
	if ps == null:
		return null
	var root := Node3D.new()
	root.name = "Animal_%s" % kind
	var vis: Node3D = ps.instantiate() as Node3D
	if vis == null:
		return null
	var target_h: float = float(cfg.get("height", 0.5))
	normalize_animal_visual(vis, target_h)
	if kind == "cat":
		_tint_white_cat(vis)
	AssetStyleHarmonizer.harmonize_tree(vis, 0.7)
	var critter_vis_end: float = 140.0 if kind in ["boar", "deer", "stag"] else (
		80.0 if kind in ["rat", "bird", "squirrel", "butterfly", "bee", "wasp"] else 105.0)
	var no_animal_shadow: bool = kind in ["rat", "bird", "squirrel", "butterfly", "bee", "wasp", "cat"]
	for mi: MeshInstance3D in vis.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = critter_vis_end
		if no_animal_shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.set_meta(&"target_height", target_h)
	root.add_child(vis)
	if kind == "husky" or kind == "shiba" or kind == "cat":
		_attach_pet_body(root, kind)
	add_child(root)
	var gy: float = WorldBuilder.ground_height(pos.x, pos.z)
	root.global_position = Vector3(pos.x, gy + float(cfg.get("fly_y", 0.0)), pos.z)
	var ap_found: AnimationPlayer = vis.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap_found != null:
		vis.set_meta(&"anim_player", ap_found)
	_play_animal_clip(vis, "Walk" if float(cfg.get("fly_y", 0.0)) <= 0.0 else "Fly")
	return root


func _tint_white_cat(vis: Node3D) -> void:
	var coat := Color(0.54, 0.34, 0.20) if _rng.randf() < 0.5 else Color(0.26, 0.26, 0.28)
	for mi: MeshInstance3D in vis.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s: int in range(mi.mesh.get_surface_count()):
			var mat := mi.mesh.surface_get_material(s)
			if mat is StandardMaterial3D and (mat as StandardMaterial3D).albedo_color.is_equal_approx(Color.WHITE):
				var dup := mat.duplicate() as StandardMaterial3D
				dup.albedo_color = coat
				mi.set_surface_override_material(s, dup)


func _attach_pet_body(root: Node3D, kind: String) -> void:
	var body := StaticBody3D.new()
	body.name = "AnimalInteract_%s" % kind
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.45
	cs.shape = sphere
	cs.position = Vector3(0.0, 0.36, 0.0)
	body.add_child(cs)
	body.set_meta(&"interactive", true)
	body.set_meta(&"on_interact", Callable(self, "_on_animal_petted").bind(root, kind))
	root.add_child(body)


func _on_animal_petted(who: Node3D, animal: Node3D, kind: String) -> void:
	if animal == null or not is_instance_valid(animal):
		return
	animal.set_meta(&"pet_bounce_t", 0.55)
	if who != null and is_instance_valid(who):
		var dir: Vector3 = who.global_position - animal.global_position
		dir.y = 0.0
		if dir.length_squared() > 0.04:
			animal.look_at(animal.global_position + dir, Vector3.UP)
		var stam_v: Variant = who.get("stamina")
		if stam_v is float or stam_v is int:
			who.set("stamina", minf(100.0, float(stam_v) + 12.0))
		var hud_v: Variant = who.get("_hud")
		if hud_v != null and is_instance_valid(hud_v) and hud_v.has_method("show_toast"):
			var lbl: String = "Katze" if kind == "cat" else ("Husky" if kind == "husky" else "Shiba")
			hud_v.call("show_toast", "Gute %s! (+Ausdauer)" % lbl if kind == "cat" else "Guter %s! (+Ausdauer)" % lbl, 2.2)
	if animal.is_inside_tree():
		var snd: StringName = &"cat_meow" if kind == "cat" else &"dog_bark"
		AudioDirector.play_at(snd, animal.global_position, 0.65, randf_range(0.96, 1.12))


func _play_animal_clip(vis: Node3D, clip_hint: String, blend_sec: float = 0.18,
		speed_scale: float = 1.0) -> void:
	var ap: AnimationPlayer = vis.get_meta(&"anim_player", null) as AnimationPlayer
	var aps: Array[AnimationPlayer] = []
	if ap != null:
		aps.append(ap)
	if aps.is_empty():
		for child_ap: AnimationPlayer in vis.find_children("*", "AnimationPlayer", true, false):
			aps.append(child_ap)
	for cur_ap: AnimationPlayer in aps:
		var chosen: String = ""
		for anim_name: StringName in cur_ap.get_animation_list():
			var s: String = String(anim_name)
			if s.containsn(clip_hint):
				chosen = s
				break
		if chosen.is_empty() and not cur_ap.get_animation_list().is_empty():
			chosen = String(cur_ap.get_animation_list()[0])
		if not chosen.is_empty():
			var anim: Animation = cur_ap.get_animation(chosen)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
			if cur_ap.current_animation != chosen or not cur_ap.is_playing():
				cur_ap.play(chosen, blend_sec, speed_scale)
			else:
				cur_ap.speed_scale = speed_scale


func _physics_process(delta: float) -> void:
	_animal_sound_t = maxf(_animal_sound_t - delta, 0.0)
	_relocate_t -= delta
	if _relocate_t <= 0.0:
		_relocate_t = 3.0
		_relocate_distant_entities()
	_tick_anglers()
	_tick_dogs(delta)
	_tick_foxes(delta)
	_tick_wildlife(delta)


func _tick_anglers() -> void:
	if player != null and is_instance_valid(player) and _anglers.is_empty():
		var px: float = player.global_position.x
		var rz: float = WorldBuilder.river_center_z(px)
		var half_w: float = WorldBuilder.RIVER_HALF_WIDTH if "RIVER_HALF_WIDTH" in WorldBuilder else 22.0
		var bank_pos := Vector3(px, 0.0, rz - half_w - 2.6)
		if bank_pos.distance_to(player.global_position) <= 135.0:
			for i: int in range(3):
				_create_angler_at(i, Vector3(px - 35.0 + float(i) * 35.0, 0.0, rz - half_w - 2.6), rz)
	for ang: HumanoidActor in _anglers:
		if ang == null or not is_instance_valid(ang) or ang.is_dead() or ang.hogtied:
			continue
		if ang.active_action.is_empty():
			ang.play_action("fishing_idle", -1.0, true)
		elif _animal_sound_t <= 0.0 and player != null \
				and ang.global_position.distance_to(player.global_position) < 28.0 and randf() < 0.08:
			_animal_sound_t = 4.5
			ang.play_action("fishing_cast", 1.6, true)
			AudioDirector.play_at(&"fishing_splash",
				ang.global_position + ang.global_transform.basis.z * 3.0, 0.55, randf_range(0.92, 1.1))
			if randf() < 0.4:
				ang.speak_simlish("angler", 2.2)


func _tick_dogs(delta: float) -> void:
	for entry: Dictionary in _walkers:
		var owner_npc: HumanoidActor = entry["owner"] as HumanoidActor
		var dog: Node3D = entry["dog"] as Node3D
		if owner_npc == null or not is_instance_valid(owner_npc) or dog == null or not is_instance_valid(dog):
			continue
		var phase: float = float(entry["phase"]) + delta * 1.4
		entry["phase"] = phase
		var target: Vector3 = owner_npc.global_position + Vector3(cos(phase * 1.4), 0.0, sin(phase * 1.4)) * 1.8 \
			if (owner_npc.is_dead() or owner_npc.hogtied) else \
			owner_npc.global_position + owner_npc.global_transform.basis.x * 0.9 - owner_npc.global_transform.basis.z * 1.4
		var bounce_t: float = float(dog.get_meta(&"pet_bounce_t", 0.0))
		var hop: float = 0.0
		if bounce_t > 0.0:
			bounce_t = maxf(bounce_t - delta, 0.0)
			dog.set_meta(&"pet_bounce_t", bounce_t)
			hop = absf(sin(bounce_t * 14.0)) * 0.16
		target.y = WorldBuilder.ground_height(target.x, target.z) + hop
		var prev_pos: Vector3 = dog.global_position
		dog.global_position = prev_pos.lerp(target, clampf(delta * 3.5, 0.0, 1.0))
		var move_dir := Vector3(dog.global_position.x - prev_pos.x, 0.0, dog.global_position.z - prev_pos.z)
		if move_dir.length_squared() > 0.0002:
			dog.look_at(dog.global_position + move_dir.normalized(), Vector3.UP)
		if _animal_sound_t <= 0.0 and player != null and dog.global_position.distance_to(player.global_position) < 22.0 and randf() < 0.06:
			_animal_sound_t = 5.0
			var snd: StringName = &"dog_bark" if (owner_npc.is_dead() or randf() < 0.55) else &"dog_pant"
			AudioDirector.play_at(snd, dog.global_position, 0.50, randf_range(0.9, 1.15))


func _tick_foxes(delta: float) -> void:
	var player_fast: bool = _is_player_loud()
	for fx: Dictionary in _foxes:
		_step_roaming_animal(fx, delta, player_fast, FOX_FLEE_DISTANCE, FOX_FLEE_SPEED, &"fox_yip", 0.42, 0.0)


func _tick_wildlife(delta: float) -> void:
	var player_fast: bool = _is_player_loud()
	for w: Dictionary in _wildlife:
		var kind: String = String(w.get("kind", ""))
		var flee_dist: float = 6.5 if kind in ["rat", "bird", "deer", "stag", "squirrel"] else 0.0
		var flee_spd: float = 5.8 if kind in ["deer", "stag"] else 4.2
		_step_roaming_animal(w, delta, player_fast, flee_dist, flee_spd, w.get("sound", &""),
			float(w.get("speed", 1.2)), float(w.get("fly_y", 0.0)))


func _is_player_loud() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var vel_v: Variant = player.get("velocity")
	var muz_v: Variant = player.get("_muzzle_timer")
	return (vel_v is Vector3 and (vel_v as Vector3).length() > 4.2) \
		or (muz_v is float and float(muz_v) > 0.0)


func _step_roaming_animal(entry: Dictionary, delta: float, loud: bool, flee_dist: float,
		flee_spd: float, snd: StringName, orbit_spd: float, base_fly_y: float) -> void:
	var node: Node3D = entry["node"] as Node3D
	if node == null or not is_instance_valid(node):
		return
	var flee_t: float = float(entry.get("flee_timer", 0.0))
	if flee_dist > 0.0 and player != null and is_instance_valid(player) and loud \
			and node.global_position.distance_to(player.global_position) < flee_dist:
		var away := node.global_position - player.global_position
		away.y = 0.0
		if away.length_squared() > 0.01:
			entry["flee_dir"] = away.normalized()
			if flee_t <= 0.0 and node.is_inside_tree() and snd != &"":
				AudioDirector.play_at(snd, node.global_position, 0.50, randf_range(0.95, 1.15))
			flee_t = 3.6
	var old_p: Vector3 = node.global_position
	var np: Vector3
	var bob: float = absf(sin(float(entry.get("angle", 0.0)) * 3.0)) * (0.28 if base_fly_y > 0.0 else 0.0)
	var bounce_t: float = float(node.get_meta(&"pet_bounce_t", 0.0))
	if bounce_t > 0.0:
		bounce_t = maxf(bounce_t - delta, 0.0)
		node.set_meta(&"pet_bounce_t", bounce_t)
		bob += absf(sin(bounce_t * 14.0)) * 0.14
	var vis: Node3D = node.get_child(0) as Node3D if node.get_child_count() > 0 else null
	var was_fleeing: bool = flee_t > 0.0
	if flee_t > 0.0:
		flee_t = maxf(flee_t - delta, 0.0)
		entry["flee_timer"] = flee_t
		np = old_p + (entry.get("flee_dir", Vector3.FORWARD) as Vector3) * flee_spd * delta
		np.y = WorldBuilder.ground_height(np.x, np.z) + base_fly_y + (0.9 if base_fly_y > 0.0 else 0.0)
		if flee_t <= 0.0:
			entry["home"] = np
			if vis != null and base_fly_y <= 0.0:
				_play_animal_clip(vis, "Walk", 0.22, 1.0)
		elif vis != null and base_fly_y <= 0.0 and not bool(entry.get("_flee_clip_active", false)):
			entry["_flee_clip_active"] = true
			_play_animal_clip(vis, "Run" if String(entry.get("kind", "")) in ["boar", "squirrel", "rat"] else "Gallop", 0.16, 1.25)
	else:
		if was_fleeing or bool(entry.get("_flee_clip_active", false)):
			entry["_flee_clip_active"] = false
			if vis != null and base_fly_y <= 0.0:
				_play_animal_clip(vis, "Walk", 0.22, 1.0)
		var ang: float = float(entry["angle"]) + delta * orbit_spd
		entry["angle"] = ang
		var home: Vector3 = entry["home"] as Vector3
		var rad: float = float(entry["radius"])
		np = Vector3(home.x + cos(ang) * rad, 0.0, home.z + sin(ang) * rad)
		np.y = WorldBuilder.ground_height(np.x, np.z) + base_fly_y + bob
	node.global_position = np
	var dvec := Vector3(np.x - old_p.x, 0.0, np.z - old_p.z)
	if dvec.length_squared() > 0.0001:
		var target_yaw: float = atan2(-dvec.x, -dvec.z)
		node.rotation.y = lerp_angle(node.rotation.y, target_yaw, clampf(delta * 9.0, 0.0, 1.0))
	if _animal_sound_t <= 0.0 and snd != &"" and player != null \
			and node.global_position.distance_to(player.global_position) < 22.0 and randf() < 0.04:
		_animal_sound_t = 5.0
		AudioDirector.play_at(snd, node.global_position, 0.42, randf_range(0.92, 1.14))


func _relocate_distant_entities() -> void:
	if player == null or not is_instance_valid(player):
		return
	var origin: Vector3 = player.global_position
	for list: Array in [_foxes, _wildlife]:
		for i: int in range(list.size()):
			var entry: Dictionary = list[i] as Dictionary
			var node: Node3D = entry["node"] as Node3D
			if node == null or not is_instance_valid(node):
				continue
			if node.global_position.distance_to(origin) > RELOCATE_DISTANCE:
				var ang: float = float(i) * (TAU / maxf(float(list.size()), 1.0)) + _rng.randf_range(0.0, 0.8)
				var dist: float = _rng.randf_range(36.0, 95.0)
				var probe: Vector3 = origin + Vector3(cos(ang), 0.0, sin(ang)) * dist
				var pt: Vector3 = WorldBuilder.sidewalk_point_near(probe, i + 13, _rng) \
					if BerlinGeo.inside_city(probe.x, probe.z) else probe
				pt.y = WorldBuilder.ground_height(pt.x, pt.z) + float(entry.get("fly_y", 0.0))
				entry["home"] = pt
				entry["flee_timer"] = 0.0
				node.global_position = pt
