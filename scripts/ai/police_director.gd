class_name PoliceDirector
extends Node3D
## Fahndungs- & Polizei-KI.
##
## GTA-Regeln, nur guenstiger:
##   * Wanted-Level bestimmt Anzahl aktiver Einheiten (1 Stern = 1 Wagen, 5 = 4 Wagen + 6 Beamte).
##   * Verfolgung laeuft ueber direkte Vektor-Steering-Bewegung plus
##     NavigationAgent3D, sobald ein NavigationMesh vorhanden ist.
##     (Kein NavMesh-Bake im ersten Build -> Fallback: Strassen-Snap-Steering.)
##   * Sichtkontakt-Cooldown: verliert der Spieler die Sicht 18 s lang,
##     sinkt das Wanted-Level.
##   * Ordnungskraefte tragen eine Pistole; ab 4 Sternen Schrotflinte.

signal officer_spawned(officer: Node3D)
signal pursuit_started(level: int)

const RANGER_PER_STAR: Array[int] = [0, 1, 1, 2, 3, 4]
const OFFICERS_PER_STAR: Array[int] = [0, 2, 3, 4, 6, 8]
const K9_PER_STAR: Array[int] = [0, 0, 0, 1, 1, 2]
const ROADBLOCKS_PER_STAR: Array[int] = [0, 0, 0, 0, 1, 2]
const SPIKES_PER_STAR: Array[int] = [0, 0, 0, 1, 2, 3]
const HELIS_PER_STAR: Array[int] = [0, 0, 0, 0, 1, 1]
const SPAWN_DISTANCE: float = 95.0
const CONTACT_COOLDOWN: float = 18.0
const DISMEMBER_CHANCE_PISTOL: float = 0.12
const DISMEMBER_CHANCE_SHOTGUN: float = 0.8
const K9_GLB_PATH := "res://assets/characters/animals/Husky.glb"
const BARRIER_GLB_PATH := "res://assets/props/quaternius/Fence.glb"

var player: Node3D = null
var officers: Array[HumanoidActor] = []
var police_cars: Array[VehicleController] = []
var k9_units: Array[PoliceK9Unit] = []
var roadblocks: Array[Node3D] = []
var spike_strips: Array[PoliceSpikeStrip] = []
var helicopters: Array[PoliceHelicopter] = []
var contact_timer: float = 0.0
var _spawn_cooldown: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(&"police_director")


func setup(p: Node3D) -> void:
	player = p
	_rng.seed = 0xC0FFEE
	if GameState.wanted_level_changed.is_connected(_on_wanted_changed) == false:
		GameState.wanted_level_changed.connect(_on_wanted_changed)


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_spawn_cooldown = maxf(_spawn_cooldown - delta, 0.0)
	_prune()
	if GameState.wanted_level == 0:
		return
	_update_contact(delta)
	if _spawn_cooldown <= 0.0:
		_spawn_cooldown = 1.5
		_ensure_strength()
	_tick_officers(delta)
	_tick_k9(delta)
	_tick_cars(delta)
	_tick_helicopters(delta)


func _prune() -> void:
	var kept: Array[HumanoidActor] = []
	for o in officers:
		if o != null and is_instance_valid(o) and not o.is_dead():
			kept.append(o)
	officers = kept
	var kept_cars: Array[VehicleController] = []
	for c in police_cars:
		if c != null and is_instance_valid(c):
			kept_cars.append(c)
	police_cars = kept_cars
	var kept_k9: Array[PoliceK9Unit] = []
	for dog: PoliceK9Unit in k9_units:
		if dog != null and is_instance_valid(dog) and not dog.dead:
			kept_k9.append(dog)
	k9_units = kept_k9
	var kept_rb: Array[Node3D] = []
	for rb: Node3D in roadblocks:
		if rb != null and is_instance_valid(rb):
			kept_rb.append(rb)
	roadblocks = kept_rb
	var kept_sp: Array[PoliceSpikeStrip] = []
	for sp: PoliceSpikeStrip in spike_strips:
		if sp != null and is_instance_valid(sp):
			kept_sp.append(sp)
	spike_strips = kept_sp
	var kept_hl: Array[PoliceHelicopter] = []
	for hl: PoliceHelicopter in helicopters:
		if hl != null and is_instance_valid(hl) and not hl.destroyed:
			kept_hl.append(hl)
	helicopters = kept_hl


func _update_contact(delta: float) -> void:
	if _has_sight_on_player():
		contact_timer = 0.0
		return
	var speed_mult: float = 1.0
	if GameState.wardrobe != null:
		speed_mult += GameState.wardrobe.concealment() * 0.8
	if GameState.heat != null and GameState.factions != null and GameState.wardrobe != null:
		var sig: String = GameState.wardrobe.outfit_signature()
		var dist_name: String = GameState.factions.district_at(player.global_position)
		if not GameState.heat.wanted_outfit_sig.is_empty() and GameState.heat.wanted_outfit_sig != sig:
			speed_mult += 0.85
		if not GameState.heat.last_crime_district.is_empty() and GameState.heat.last_crime_district != dist_name:
			speed_mult += 0.70
	contact_timer += delta * speed_mult
	if contact_timer > CONTACT_COOLDOWN:
		contact_timer = 0.0
		GameState.set_wanted(maxi(GameState.wanted_level - 1, 0))


func _has_sight_on_player() -> bool:
	if player == null:
		return false
	var conceal: float = GameState.wardrobe.concealment() if GameState.wardrobe != null else 0.0
	var weather_sight: float = 1.0
	if is_inside_tree():
		var wn: Node = get_tree().get_first_node_in_group(&"weather_system")
		if wn != null and wn.has_method("sight_multiplier"):
			weather_sight = float(wn.call("sight_multiplier"))
	var sight_limit: float = 45.0 * (1.0 - 0.35 * conceal) * weather_sight
	for o in officers:
		if o == null or not is_instance_valid(o) or o.is_dead():
			continue
		if o.global_position.distance_to(player.global_position) < sight_limit \
				and _clear_line_to_player(o.global_position):
			return true
	for hl: PoliceHelicopter in helicopters:
		if hl != null and is_instance_valid(hl) and not hl.crashing and not hl.destroyed:
			if hl.global_position.distance_to(player.global_position) < 90.0 * weather_sight \
					and _clear_line_to_player(hl.global_position):
				return true
	return false


func _ensure_strength() -> void:
	var level: int = clampi(GameState.wanted_level, 0, RANGER_PER_STAR.size() - 1)
	var target_officers: int = OFFICERS_PER_STAR[level]
	var target_cars: int = RANGER_PER_STAR[level]
	var target_k9: int = K9_PER_STAR[level]
	var target_rb: int = ROADBLOCKS_PER_STAR[level]
	var target_sp: int = SPIKES_PER_STAR[level]
	var target_hl: int = HELIS_PER_STAR[level]
	while officers.size() < target_officers:
		_spawn_officer(level)
	while police_cars.size() < target_cars:
		_spawn_car()
	while k9_units.size() < target_k9:
		_spawn_k9()
	while roadblocks.size() < target_rb:
		_spawn_roadblock()
	while spike_strips.size() < target_sp:
		_spawn_spike_strip()
	while helicopters.size() < target_hl:
		_spawn_helicopter()


func _spawn_point() -> Vector3:
	var angle: float = _rng.randf() * TAU
	var p: Vector3 = player.global_position + Vector3(cos(angle), 0, sin(angle)) * SPAWN_DISTANCE
	return WorldBuilder.nearest_street_point(p) + Vector3(0, 1.0, 0)


func _spawn_officer(level: int) -> void:
	var officer := HumanoidActor.new()
	officer.is_police = true
	var is_sek: bool = level >= 5
	officer.max_health = (260.0 if is_sek else 130.0 + float(level) * 25.0)
	officer.health = officer.max_health
	officer.body_tint = Color(0.06, 0.08, 0.11) if is_sek else Color(0.12, 0.18, 0.30)
	officer.name = "%s_%d" % ["SEK" if is_sek else "Officer", _rng.randi() % 9999]
	officer.set_meta(&"sek_unit", is_sek)
	# Eigene Gruppe fuer Zeugen-Abfragen (Feuer, HUD): wer in der Naehe ist,
	# ohne durch den Director zu greifen.
	officer.add_to_group(&"police_officers")
	add_child(officer)
	officer.global_position = _spawn_point()
	officers.append(officer)
	officer_spawned.emit(officer)
	if officers.size() == 1:
		pursuit_started.emit(level)
	AudioDirector.play_at(&"siren", officer.global_position, 0.6, 1.0)


func _spawn_k9() -> void:
	var dog := PoliceK9Unit.new()
	dog.name = "PoliceK9_%d" % (_rng.randi() % 9999)
	dog.collision_layer = 1 << 2
	dog.collision_mask = 1
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 0.85
	col.shape = cap
	col.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	col.position = Vector3(0.0, 0.38, 0.0)
	dog.add_child(col)
	var vis_added: bool = false
	if ResourceLoader.exists(K9_GLB_PATH):
		var ps: PackedScene = load(K9_GLB_PATH) as PackedScene
		if ps != null:
			var inst: Node3D = ps.instantiate() as Node3D
			if inst != null:
				inst.scale = Vector3.ONE * 0.42
				dog.add_child(inst)
				for ap: AnimationPlayer in inst.find_children("*", "AnimationPlayer", true, false):
					for an: StringName in ap.get_animation_list():
						if String(an).containsn("run") or String(an).containsn("gallop"):
							var anim: Animation = ap.get_animation(an)
							if anim != null:
								anim.loop_mode = Animation.LOOP_LINEAR
							ap.play(an)
							break
				vis_added = true
	if not vis_added:
		var mi := MeshInstance3D.new()
		mi.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/buildings/unit_box_beveled.glb",
			"", Vector3(0.32, 0.42, 0.72), false, false, true)
		mi.position = Vector3(0.0, 0.35, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.22, 0.24, 0.28)
		mi.material_override = mat
		dog.add_child(mi)
	add_child(dog)
	dog.global_position = _spawn_point()
	k9_units.append(dog)
	AudioDirector.play_at(&"dog_bark", dog.global_position, 0.65, 0.94)


func _spawn_roadblock() -> void:
	roadblocks.append(PoliceSpikeStrip.spawn_roadblock(self, player, _rng, BARRIER_GLB_PATH))


func _spawn_car() -> void:
	var car := VehicleController.new()
	car.skin = &"police"
	car.name = "PoliceCar_%d" % (_rng.randi() % 9999)
	car.add_to_group(&"police_cars")
	add_child(car)
	car.global_position = _spawn_point()
	car.honk()
	police_cars.append(car)


func _spawn_spike_strip() -> void:
	spike_strips.append(PoliceSpikeStrip.spawn_ahead_of(self, player, _rng))


func _spawn_helicopter() -> void:
	helicopters.append(PoliceHelicopter.spawn_above(self, player, _rng))


## Sichtlinie vom Beamten zum Spieler (Wand dazwischen?).
func _clear_line_to_player(from: Vector3) -> bool:
	var space := (Engine.get_main_loop() as SceneTree).root.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		from + Vector3(0, 1.4, 0), player.global_position + Vector3(0, 1.2, 0))
	q.collision_mask = 1 << 0  # nur StaticWorld (Gebaeude/Boden)
	return space.intersect_ray(q).is_empty()


func _tick_officers(_delta: float) -> void:
	var hs: Variant = player.get("hostage_system") if player != null else null
	var in_standoff: bool = hs != null and hs.has_method("is_holding_hostage") \
		and bool(hs.call("is_holding_hostage")) and not bool(hs.get("standoff_aggravated"))
	for o in officers:
		if o == null or not is_instance_valid(o) or o.is_dead():
			continue
		var to_player: Vector3 = player.global_position - o.global_position
		var dist: float = to_player.length()
		var sees_player: bool = dist < SPAWN_DISTANCE and _clear_line_to_player(o.global_position)
		o.is_hostile = true
		o.has_gun = true
		if in_standoff:
			if dist > 14.5:
				o.set_nav_direction(Vector3(to_player.x, 0.0, to_player.z).normalized(), 0.95)
			elif dist < 10.5:
				o.set_nav_direction(-Vector3(to_player.x, 0.0, to_player.z).normalized(), 0.70)
			else:
				o.clear_nav_direction()
				if sees_player:
					o.play_action("aim_pistol_idle", 0.5, false)
					if _rng.randf() < _delta * 0.25:
						o.speak_simlish("police", 2.0)
			if not o.damaged.is_connected(_on_officer_damaged):
				o.damaged.connect(_on_officer_damaged)
			continue
		if dist > 3.0:
			var want: Vector3
			if sees_player:
				want = player.global_position
			else:
				want = WorldBuilder.nearest_street_point(player.global_position, 12.0)
			var move_dir: Vector3 = want - o.global_position
			move_dir.y = 0.0
			if move_dir.length() > 0.5:
				o.set_nav_direction(move_dir.normalized(), 1.55)
			else:
				o.clear_nav_direction()
		if sees_player and dist < 22.0 and _rng.randf() < _delta * 0.85:
			var shotgun: bool = GameState.wanted_level >= 4
			o.play_action("shoot_recoil", 0.35, false)
			if _rng.randf() < 0.32:
				o.speak_simlish("police", 2.0)
			player.call("apply_hit", {
				"damage": 14.0 if not shotgun else 34.0,
				"position": player.global_position + Vector3.UP,
				"direction": to_player.normalized(),
				"source": &"police",
				"dismember": false,
			})
			AudioDirector.play_at(&"enemy_attack", o.global_position, 0.42, randf_range(0.92, 1.08))
			AudioDirector.play_at(&"gunshot_pistol" if not shotgun else &"gunshot_shotgun", o.global_position, 0.7, 1.0)
		# Verletzt der Spieler einen Beamten, eskaliert die Fahndung.
		if not o.damaged.is_connected(_on_officer_damaged):
			o.damaged.connect(_on_officer_damaged)


func _tick_k9(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var hs: Variant = player.get("hostage_system")
	var in_standoff: bool = hs != null and hs.has_method("is_holding_hostage") \
		and bool(hs.call("is_holding_hostage")) and not bool(hs.get("standoff_aggravated"))
	for dog: PoliceK9Unit in k9_units:
		if dog == null or not is_instance_valid(dog) or dog.dead:
			continue
		var diff: Vector3 = player.global_position - dog.global_position
		diff.y = 0.0
		var dist: float = diff.length()
		dog.bite_cd = maxf(dog.bite_cd - delta, 0.0)
		dog.bark_cd = maxf(dog.bark_cd - delta, 0.0)
		if dist > 0.2:
			dog.look_at(dog.global_position + diff.normalized(), Vector3.UP)
		if in_standoff and dist <= 9.5:
			if dog.bark_cd <= 0.0:
				dog.bark_cd = 2.6
				AudioDirector.play_at(&"dog_bark", dog.global_position, 0.65, randf_range(0.92, 1.08))
			continue
		if dist > 1.55:
			var step: Vector3 = diff.normalized() * 7.2 * delta
			dog.global_position += step
			dog.global_position.y = WorldBuilder.ground_height(dog.global_position.x, dog.global_position.z)
		elif dog.bite_cd <= 0.0:
			dog.bite_cd = 1.45
			AudioDirector.play_at(&"dog_bark", dog.global_position, 0.72, 1.06)
			player.call("apply_hit", {
				"damage": 9.0,
				"position": player.global_position + Vector3.UP * 0.5,
				"direction": diff.normalized(),
				"source": &"police_k9",
				"dismember": false,
			})
		if dog.bark_cd <= 0.0 and dist < 24.0:
			dog.bark_cd = 3.5
			AudioDirector.play_at(&"dog_bark", dog.global_position, 0.52, randf_range(0.95, 1.12))


func _tick_cars(_delta: float) -> void:
	for c in police_cars:
		if c == null or not is_instance_valid(c):
			continue
		var to_player: Vector3 = player.global_position - c.global_position
		if to_player.length() < 4.0:
			continue
		var dir: Vector3 = WorldBuilder.nearest_street_point(c.global_position + to_player.normalized() * 30.0) - c.global_position
		dir.y = 0
		if dir.length() > 0.5:
			c.global_position = c.global_position + dir.normalized() * 14.0 * _delta
			c.look_at(c.global_position + dir.normalized(), Vector3.UP)


func _tick_helicopters(delta: float) -> void:
	var hs: Variant = player.get("hostage_system") if player != null else null
	var in_standoff: bool = hs != null and hs.has_method("is_holding_hostage") \
		and bool(hs.call("is_holding_hostage")) and not bool(hs.get("standoff_aggravated"))
	for hl: PoliceHelicopter in helicopters:
		if hl == null or not is_instance_valid(hl) or hl.destroyed:
			continue
		var clear: bool = _clear_line_to_player(hl.global_position)
		hl.tick(delta, player, clear, not in_standoff)


func _on_officer_damaged(_amount: float, _source: StringName) -> void:
	GameState.escalate_wanted(1)


func _on_wanted_changed(level: int) -> void:
	if level == 0:
		_cleanup_units()
		contact_timer = 0.0
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if is_inside_tree() and gs != null and gs.has_method("emit_subtitle"):
		var msg: String = ""
		if level == 1:
			msg = "Streife im Sektor alarmiert — Verdächtigen stellen!"
		elif level == 3:
			msg = "Verstärkung mit K9-Diensthund unterwegs!"
		elif level == 4:
			msg = "Straßensperren und Schrotflinten-Einheiten freigegeben!"
		elif level >= 5:
			msg = "SEK-Vollzugriff! Alle Einheiten zum Einsatzort!"
		if not msg.is_empty():
			gs.call("emit_subtitle", "Polizeifunk", msg, "police", 3.2, Vector3.ZERO)


func _cleanup_units() -> void:
	for o in officers:
		if o != null and is_instance_valid(o):
			o.queue_free()
	officers.clear()
	for c in police_cars:
		if c != null and is_instance_valid(c):
			c.queue_free()
	police_cars.clear()
	for dog: PoliceK9Unit in k9_units:
		if dog != null and is_instance_valid(dog):
			dog.queue_free()
	k9_units.clear()
	for rb: Node3D in roadblocks:
		if rb != null and is_instance_valid(rb):
			rb.queue_free()
	roadblocks.clear()
	for sp: PoliceSpikeStrip in spike_strips:
		if sp != null and is_instance_valid(sp):
			sp.queue_free()
	spike_strips.clear()
	for hl: PoliceHelicopter in helicopters:
		if hl != null and is_instance_valid(hl):
			hl.queue_free()
	helicopters.clear()


func officer_count() -> int:
	return officers.size()


func k9_count() -> int:
	return k9_units.size()


func roadblock_count() -> int:
	return roadblocks.size()


func spike_strip_count() -> int:
	return spike_strips.size()


func helicopter_count() -> int:
	return helicopters.size()


func reset() -> void:
	_cleanup_units()
	contact_timer = 0.0
