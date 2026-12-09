class_name CutsceneDirector
extends Node
## GTA-5-artiger Live-World-Cutscene-Regisseur direkt in der offenen Spielwelt.
##
## Uebernimmt weich eine eigene Cutscene-Kamera mit Kinobalken, sperrt den
## Spieler waehrend der Szene, dirigiert echte `HumanoidActor`- und Spieler-
## Figuren mit jeder Aktion aus `NpcActionLibrary`, Bewegungszielen und
## Simlish-Sprechblasen samt Vertonung, und stellt am Ende (oder per
## Ueberspringen via SPACE / ESC) exakt die Kontrolle wieder her.

signal cutscene_started(cutscene_id: String)
signal cutscene_finished(cutscene_id: String)

var player: Node3D = null
var world_root: Node3D = null
var _actors: Dictionary = {}        ## role_id -> Node3D
var _temp_actors: Array[Node3D] = []

var _cam: Camera3D = null
var _prev_cam: Camera3D = null
var _overlay: CanvasLayer = null
var _top_bar: ColorRect = null
var _bot_bar: ColorRect = null
var _caption_lbl: Label = null
var _skip_lbl: Label = null

var _playing: bool = false
var _active_id: String = ""
var _spec: Dictionary = {}
var _elapsed: float = 0.0
var _duration: float = 0.0
var _fired_events: Dictionary = {}  ## idx -> true
var _move_orders: Dictionary = {}   ## role_id -> {"target": Vector3, "speed": float}
var _anchor_pos: Vector3 = Vector3.ZERO
var _anchor_basis: Basis = Basis.IDENTITY


func setup(p_player: Node3D, p_world_root: Node3D) -> void:
	player = p_player
	world_root = p_world_root
	if p_player != null:
		register_actor("player", p_player)


func register_actor(role_id: String, node: Node3D) -> void:
	if node != null and is_instance_valid(node):
		_actors[role_id] = node


func unregister_actor(role_id: String) -> void:
	_actors.erase(role_id)


func is_playing() -> bool:
	return _playing


func active_cutscene_id() -> String:
	return _active_id


static func list_cutscenes() -> Array[String]:
	return ["alex_intro", "kotti_deal", "spree_ambush", "police_shakedown", "berghain_vip"]


static func cutscene_for_mission(mission_id: String) -> String:
	var low: String = mission_id.to_lower()
	if low.contains("alex"):
		return "alex_intro"
	if low.contains("kotti"):
		return "kotti_deal"
	if low.contains("spree") or low.contains("warschauer"):
		return "spree_ambush"
	if low.contains("police") or low.contains("fahndung") or low.contains("bulle"):
		return "police_shakedown"
	if low.contains("berghain") or low.contains("club"):
		return "berghain_vip"
	return ""


func play_for_mission(mission: Dictionary, anchor: Vector3 = Vector3.INF) -> bool:
	if mission.is_empty():
		return false
	var mid: String = String(mission.get("id", "custom"))
	var title: String = String(mission.get("title", mid))
	var briefing: String = String(mission.get("briefing", ""))
	var base_pos: Vector3 = anchor
	if base_pos == Vector3.INF:
		base_pos = player.global_position if player != null and is_instance_valid(player) else Vector3.ZERO
	var preset_id: String = cutscene_for_mission(mid)
	var spec: Dictionary = _build_preset(preset_id, base_pos) if not preset_id.is_empty() else {}
	if spec.is_empty():
		spec = {
			"id": "mission_%s" % mid,
			"duration": 5.5,
			"anchor": base_pos,
			"cast": [
				{"role_id": "player", "pos": Vector3(-1.1, 0, 0), "reposition": false},
				{"role_id": "fixer", "pos": Vector3(1.5, 0, -1.5), "tint": Color(0.28, 0.34, 0.42)},
			],
			"camera_shots": [
				{"t": 0.0, "pos": Vector3(2.8, 2.0, 2.8), "look": Vector3(0.4, 1.35, -0.8), "fov": 52.0},
				{"t": 5.5, "pos": Vector3(-2.2, 1.8, 2.4), "look": Vector3(0.6, 1.4, -1.0), "fov": 45.0},
			],
			"events": [
				{"t": 0.0, "type": "look_at", "actor": "fixer", "target": "player"},
				{"t": 0.0, "type": "look_at", "actor": "player", "target": "fixer"},
				{"t": 0.1, "type": "caption", "text": "%s — %s" % [title, briefing.left(78)]},
				{"t": 0.2, "type": "action", "actor": "fixer", "action": "talk_explain", "dur": 2.4},
				{"t": 0.4, "type": "simlish", "actor": "fixer", "mood": "question", "dur": 2.2},
				{"t": 2.6, "type": "action", "actor": "fixer", "action": "point_direction", "dur": 1.8},
				{"t": 2.9, "type": "simlish", "actor": "player", "mood": "greet", "dur": 1.8},
				{"t": 4.2, "type": "sfx", "sound": &"mission_start", "actor": "player"},
			],
		}
	elif not title.is_empty():
		var evs: Array = (spec.get("events", []) as Array).duplicate()
		evs.insert(0, {"t": 0.05, "type": "caption", "text": "%s — %s" % [title, briefing.left(78)]})
		spec["events"] = evs
	return play_cutscene(spec)


func play_contact_briefing(contact: Node3D, title: String, briefing: String) -> bool:
	if contact == null or not is_instance_valid(contact):
		return false
	register_actor("contact", contact)
	var mid_pos: Vector3 = contact.global_position
	var spec: Dictionary = {
		"id": "contact_briefing",
		"duration": 4.5,
		"anchor": mid_pos,
		"cast": [{"role_id": "player", "pos": Vector3(0, 0, 2.1), "reposition": false}],
		"camera_shots": [
			{"t": 0.0, "pos": Vector3(2.2, 1.85, 2.4), "look": Vector3(0.0, 1.4, 0.4), "fov": 48.0},
			{"t": 4.5, "pos": Vector3(-2.0, 1.75, 2.2), "look": Vector3(0.0, 1.4, 0.2), "fov": 44.0},
		],
		"events": [
			{"t": 0.0, "type": "look_at", "actor": "contact", "target": "player"},
			{"t": 0.0, "type": "look_at", "actor": "player", "target": "contact"},
			{"t": 0.1, "type": "caption", "text": "%s: %s" % [title, briefing.left(82)]},
			{"t": 0.2, "type": "action", "actor": "contact", "action": "talk_explain", "dur": 2.2},
			{"t": 0.3, "type": "simlish", "actor": "contact", "mood": "question", "dur": 2.2},
			{"t": 2.5, "type": "action", "actor": "contact", "action": "point_direction", "dur": 1.6},
			{"t": 2.6, "type": "simlish", "actor": "player", "mood": "chill", "dur": 1.6},
		],
	}
	return play_cutscene(spec)


func play_cutscene_id(cutscene_id: String, anchor: Vector3 = Vector3.INF) -> bool:
	var base_pos: Vector3 = anchor
	if base_pos == Vector3.INF:
		base_pos = player.global_position if player != null and is_instance_valid(player) else Vector3.ZERO
	var spec: Dictionary = _build_preset(cutscene_id, base_pos)
	if spec.is_empty():
		return false
	return play_cutscene(spec)


func play_cutscene(spec: Dictionary) -> bool:
	if _playing:
		stop_cutscene(true)
	_active_id = String(spec.get("id", "custom"))
	_spec = spec
	_duration = maxf(float(spec.get("duration", 6.0)), 0.5)
	_elapsed = 0.0
	_fired_events.clear()
	_move_orders.clear()
	_anchor_pos = spec.get("anchor", player.global_position if player != null else Vector3.ZERO) as Vector3
	var yaw: float = float(spec.get("yaw", 0.0))
	_anchor_basis = Basis(Vector3.UP, yaw)

	_ensure_ui_and_camera()
	_spawn_missing_cast(spec.get("cast", []) as Array)

	if player != null and is_instance_valid(player):
		player.set("cutscene_locked", true)
		var p_cam: Variant = player.get("camera") if player.has_method("get_camera") == false else player.call("get_camera")
		if p_cam is Camera3D:
			_prev_cam = p_cam as Camera3D
	if _cam != null:
		_cam.current = true
	if _overlay != null:
		_overlay.visible = true
	_playing = true
	_process_cutscene_step(0.0)
	cutscene_started.emit(_active_id)
	return true


func skip() -> void:
	if _playing:
		stop_cutscene(true)


func stop_cutscene(skipped: bool = false) -> void:
	if not _playing:
		return
	var finished_id: String = _active_id
	_playing = false
	_active_id = ""
	_move_orders.clear()
	for k: Variant in _actors.keys():
		var n: Node3D = _actors[k] as Node3D
		if n != null and is_instance_valid(n):
			if n == player:
				n.set("cutscene_locked", false)
			elif n is HumanoidActor:
				var hb: Variant = n.get("behavior")
				if hb is NpcBehaviorController:
					(hb as NpcBehaviorController).stop_action(true)
	for tmp: Node3D in _temp_actors:
		if tmp != null and is_instance_valid(tmp):
			tmp.queue_free()
	_temp_actors.clear()
	_actors.erase("contact")
	if _prev_cam != null and is_instance_valid(_prev_cam):
		_prev_cam.current = true
	elif player != null and player.has_method("get_camera"):
		var pc: Variant = player.call("get_camera")
		if pc is Camera3D:
			(pc as Camera3D).current = true
	if _overlay != null:
		_overlay.visible = false
	if _caption_lbl != null:
		_caption_lbl.text = ""
	if skipped and AudioDirector != null and AudioDirector.has_method("play_ui"):
		AudioDirector.play_ui(&"ui_click", 0.32)
	cutscene_finished.emit(finished_id)


func _unhandled_input(event: InputEvent) -> void:
	if not _playing:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: Key = (event as InputEventKey).keycode
		if kc == KEY_SPACE or kc == KEY_ESCAPE or kc == KEY_ENTER:
			skip()


func _process(delta: float) -> void:
	if not _playing:
		return
	_elapsed += delta
	_process_cutscene_step(delta)
	if _elapsed >= _duration:
		stop_cutscene(false)


func _process_cutscene_step(delta: float) -> void:
	_update_letterbox(delta)
	_update_camera()
	_trigger_due_events()
	_tick_actor_moves(delta)


func _ensure_ui_and_camera() -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.name = "CutsceneCamera"
		_cam.far = 900.0
		_cam.fov = 52.0
		add_child(_cam)
	if _overlay == null:
		_overlay = CanvasLayer.new()
		_overlay.name = "CutsceneLetterbox"
		_overlay.layer = 20
		_overlay.visible = false
		add_child(_overlay)

		_top_bar = ColorRect.new()
		_top_bar.color = Color(0.02, 0.02, 0.03, 0.98)
		_top_bar.anchor_left = 0.0
		_top_bar.anchor_right = 1.0
		_top_bar.anchor_top = 0.0
		_top_bar.offset_bottom = 0.0
		_overlay.add_child(_top_bar)

		_bot_bar = ColorRect.new()
		_bot_bar.color = Color(0.02, 0.02, 0.03, 0.98)
		_bot_bar.anchor_left = 0.0
		_bot_bar.anchor_right = 1.0
		_bot_bar.anchor_top = 1.0
		_bot_bar.anchor_bottom = 1.0
		_bot_bar.offset_top = 0.0
		_overlay.add_child(_bot_bar)

		_caption_lbl = Label.new()
		_caption_lbl.anchor_left = 0.1
		_caption_lbl.anchor_right = 0.9
		_caption_lbl.anchor_top = 1.0
		_caption_lbl.anchor_bottom = 1.0
		_caption_lbl.offset_top = -54.0
		_caption_lbl.offset_bottom = -8.0
		_caption_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_caption_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_caption_lbl.add_theme_font_size_override("font_size", 18)
		_caption_lbl.add_theme_color_override("font_color", Color(0.95, 0.92, 0.78))
		_overlay.add_child(_caption_lbl)

		_skip_lbl = Label.new()
		_skip_lbl.text = "[LEERTASTE / ESC] Ueberspringen"
		_skip_lbl.anchor_left = 1.0
		_skip_lbl.anchor_right = 1.0
		_skip_lbl.anchor_top = 0.0
		_skip_lbl.offset_left = -280.0
		_skip_lbl.offset_right = -16.0
		_skip_lbl.offset_top = 12.0
		_skip_lbl.offset_bottom = 40.0
		_skip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_skip_lbl.add_theme_font_size_override("font_size", 13)
		_skip_lbl.add_theme_color_override("font_color", Color(0.75, 0.78, 0.84))
		_overlay.add_child(_skip_lbl)


func _update_letterbox(_delta: float) -> void:
	if _top_bar == null or _bot_bar == null:
		return
	var k_in: float = clampf(_elapsed / 0.45, 0.0, 1.0)
	var k_out: float = clampf((_duration - _elapsed) / 0.40, 0.0, 1.0)
	var h: float = 58.0 * minf(k_in, k_out)
	_top_bar.offset_bottom = h
	_bot_bar.offset_top = -h


func _to_world(local_p: Vector3) -> Vector3:
	return _anchor_pos + _anchor_basis * local_p


func _update_camera() -> void:
	if _cam == null:
		return
	var shots: Array = _spec.get("camera_shots", []) as Array
	if shots.is_empty():
		return
	var a_shot: Dictionary = shots[0] as Dictionary
	var b_shot: Dictionary = shots[shots.size() - 1] as Dictionary
	for i: int in range(shots.size() - 1):
		var cur: Dictionary = shots[i] as Dictionary
		var nxt: Dictionary = shots[i + 1] as Dictionary
		if _elapsed >= float(cur.get("t", 0.0)) and _elapsed <= float(nxt.get("t", _duration)):
			a_shot = cur
			b_shot = nxt
			break
	if _elapsed >= float(b_shot.get("t", 0.0)):
		a_shot = b_shot
	var t0: float = float(a_shot.get("t", 0.0))
	var t1: float = float(b_shot.get("t", _duration))
	var w: float = 0.0 if t1 <= t0 else clampf((_elapsed - t0) / (t1 - t0), 0.0, 1.0)
	w = smoothstep(0.0, 1.0, w)
	var pos: Vector3 = _to_world((a_shot.get("pos", Vector3(0, 2, 5)) as Vector3).lerp(
		b_shot.get("pos", Vector3(0, 2, 5)) as Vector3, w))
	var look: Vector3 = _to_world((a_shot.get("look", Vector3(0, 1.3, 0)) as Vector3).lerp(
		b_shot.get("look", Vector3(0, 1.3, 0)) as Vector3, w))
	_cam.global_position = pos
	if pos.distance_squared_to(look) > 0.01:
		_cam.look_at(look, Vector3.UP)
	_cam.fov = lerpf(float(a_shot.get("fov", 52.0)), float(b_shot.get("fov", 46.0)), w)


func _spawn_missing_cast(cast_list: Array) -> void:
	var host: Node = world_root if world_root != null else get_parent()
	for entry_var: Variant in cast_list:
		var entry: Dictionary = entry_var as Dictionary
		var rid: String = String(entry.get("role_id", ""))
		if rid.is_empty():
			continue
		var local_pos: Vector3 = entry.get("pos", Vector3.ZERO) as Vector3
		var wpos: Vector3 = _to_world(local_pos)
		if is_inside_tree():
			wpos.y = WorldBuilder.ground_height(wpos.x, wpos.z)
		var existing: Node3D = _actors.get(rid, null) as Node3D
		if existing != null and is_instance_valid(existing):
			if entry.get("reposition", false) == true:
				existing.global_position = wpos
			continue
		if host == null:
			continue
		var npc := HumanoidActor.new()
		npc.name = "Cutscene_%s" % rid
		npc.body_tint = entry.get("tint", Color(0.45, 0.48, 0.56)) as Color
		if entry.has("figur"):
			npc.figur_id = String(entry["figur"])
		host.add_child(npc)
		npc.global_position = wpos
		npc.apply_mission_role(String(entry.get("role", "contact")))
		_actors[rid] = npc
		_temp_actors.append(npc)


func _trigger_due_events() -> void:
	var events: Array = _spec.get("events", []) as Array
	for i: int in events.size():
		if _fired_events.has(i):
			continue
		var ev: Dictionary = events[i] as Dictionary
		if _elapsed < float(ev.get("t", 0.0)):
			continue
		_fired_events[i] = true
		_run_event(ev)


func _run_event(ev: Dictionary) -> void:
	var kind: String = String(ev.get("type", ""))
	var rid: String = String(ev.get("actor", ""))
	var actor: Node3D = _actors.get(rid, null) as Node3D
	match kind:
		"action":
			if actor != null and is_instance_valid(actor) and actor.has_method("play_action"):
				if actor == player:
					actor.call("play_action", String(ev.get("action", "idle_relaxed")), float(ev.get("dur", 2.0)))
				else:
					actor.call("play_action", String(ev.get("action", "idle_relaxed")), float(ev.get("dur", 2.0)), true)
		"look_at":
			var tr_id: String = String(ev.get("target", ""))
			var target_node: Node3D = _actors.get(tr_id, null) as Node3D
			if actor != null and target_node != null and is_instance_valid(actor) and is_instance_valid(target_node):
				var p: Vector3 = target_node.global_position
				p.y = actor.global_position.y
				if p.distance_squared_to(actor.global_position) > 0.04:
					actor.look_at(p, Vector3.UP)
		"move":
			if actor != null and is_instance_valid(actor):
				_move_orders[rid] = {
					"target": _to_world(ev.get("to", Vector3.ZERO) as Vector3),
					"speed": float(ev.get("speed", 2.1)),
				}
		"simlish":
			var mood: String = String(ev.get("mood", "chat"))
			var dur: float = float(ev.get("dur", 2.2))
			var spoken: Dictionary = {}
			if actor != null and is_instance_valid(actor) and actor.has_method("speak_simlish"):
				var res: Variant = actor.call("speak_simlish", mood, dur)
				if res is Dictionary:
					spoken = res as Dictionary
			if _caption_lbl != null:
				var cap: String = String(ev.get("caption", ""))
				if cap.is_empty():
					var tr_txt: String = String(spoken.get("translation", ""))
					if tr_txt.is_empty():
						tr_txt = SimlishVoice.translate_mood(rid.hash() + mood.hash(), mood)
					var speaker: String = _speaker_label_for(rid)
					cap = "%s: „%s“" % [speaker, tr_txt]
				_caption_lbl.text = cap
		"caption":
			if _caption_lbl != null:
				_caption_lbl.text = String(ev.get("text", ""))
		"sfx":
			var sname: StringName = StringName(ev.get("sound", &"ui_confirm"))
			if AudioDirector != null:
				if actor != null and is_instance_valid(actor):
					AudioDirector.play_at(sname, actor.global_position, 0.72, 1.0)
				else:
					AudioDirector.play_ui(sname, 0.6)


const SPEAKER_LABELS: Dictionary = {
	"player": "Du",
	"fixer": "Fixer",
	"dealer": "Dealer",
	"bodyguard": "Leibwächter",
	"thug_a": "Schläger",
	"thug_b": "Schütze",
	"cop": "Beamter",
	"bouncer": "Türsteher",
	"vip": "VIP",
}


func _speaker_label_for(rid: String) -> String:
	return String(SPEAKER_LABELS.get(rid, rid.capitalize()))


func _tick_actor_moves(delta: float) -> void:
	for rid_var: Variant in _move_orders.keys().duplicate():
		var rid: String = String(rid_var)
		var actor: Node3D = _actors.get(rid, null) as Node3D
		if actor == null or not is_instance_valid(actor):
			_move_orders.erase(rid)
			continue
		var ord: Dictionary = _move_orders[rid] as Dictionary
		var target: Vector3 = ord["target"] as Vector3
		var diff: Vector3 = target - actor.global_position
		diff.y = 0.0
		if diff.length() <= 0.35:
			_move_orders.erase(rid)
			if actor is HumanoidActor:
				(actor as HumanoidActor).clear_nav_direction()
			continue
		var step_dir: Vector3 = diff.normalized()
		if actor is HumanoidActor:
			(actor as HumanoidActor).set_nav_direction(step_dir, float(ord.get("speed", 2.1)) / 2.2)
		else:
			actor.global_position += step_dir * float(ord.get("speed", 2.1)) * delta
			actor.look_at(actor.global_position + step_dir, Vector3.UP)


func _build_preset(cutscene_id: String, base_pos: Vector3) -> Dictionary:
	match cutscene_id:
		"alex_intro":
			return {
				"id": "alex_intro",
				"duration": 8.0,
				"anchor": base_pos,
				"cast": [
					{"role_id": "player", "pos": Vector3(-1.4, 0, 0), "reposition": true},
					{"role_id": "fixer", "pos": Vector3(2.2, 0, -1.6), "tint": Color(0.28, 0.32, 0.42)},
				],
				"camera_shots": [
					{"t": 0.0, "pos": Vector3(3.6, 2.6, 4.2), "look": Vector3(0.4, 1.4, -0.6), "fov": 54.0},
					{"t": 4.0, "pos": Vector3(0.5, 1.7, 2.4), "look": Vector3(1.2, 1.5, -1.0), "fov": 44.0},
					{"t": 8.0, "pos": Vector3(-2.8, 2.2, 3.2), "look": Vector3(0.2, 1.4, -0.4), "fov": 50.0},
				],
				"events": [
					{"t": 0.0, "type": "look_at", "actor": "fixer", "target": "player"},
					{"t": 0.0, "type": "look_at", "actor": "player", "target": "fixer"},
					{"t": 0.1, "type": "action", "actor": "fixer", "action": "idle_phone_call", "dur": 2.2},
					{"t": 0.2, "type": "caption", "text": "BERLIN UNDERGROUND — ALEXANDERPLATZ"},
					{"t": 0.6, "type": "simlish", "actor": "fixer", "mood": "greet", "dur": 2.4, "caption": "Fixer: „Willkommen am Alex, Neuling. Halt bloß die Augen offen.“"},
					{"t": 2.4, "type": "action", "actor": "fixer", "action": "wave_hello", "dur": 1.6},
					{"t": 2.6, "type": "move", "actor": "fixer", "to": Vector3(-0.2, 0, -0.4), "speed": 1.8},
					{"t": 3.4, "type": "simlish", "actor": "player", "mood": "chill", "dur": 2.0, "caption": "Du: „Kein Ding — sag mir, wo das Geld liegt.“"},
					{"t": 4.2, "type": "action", "actor": "fixer", "action": "talk_explain", "dur": 2.2},
					{"t": 5.8, "type": "action", "actor": "fixer", "action": "handshake_deal", "dur": 1.8},
					{"t": 5.9, "type": "action", "actor": "player", "action": "handshake_deal", "dur": 1.8},
					{"t": 6.4, "type": "sfx", "sound": &"mission_start", "actor": "player"},
				],
			}
		"kotti_deal":
			return {
				"id": "kotti_deal",
				"duration": 7.5,
				"anchor": base_pos,
				"cast": [
					{"role_id": "player", "pos": Vector3(-1.2, 0, 0.4), "reposition": false},
					{"role_id": "dealer", "pos": Vector3(1.6, 0, -1.2), "tint": Color(0.55, 0.22, 0.24)},
					{"role_id": "bodyguard", "pos": Vector3(2.8, 0, -2.0), "tint": Color(0.16, 0.16, 0.18)},
				],
				"camera_shots": [
					{"t": 0.0, "pos": Vector3(-3.2, 2.0, 3.0), "look": Vector3(1.2, 1.4, -1.0), "fov": 50.0},
					{"t": 3.8, "pos": Vector3(0.4, 1.6, 1.8), "look": Vector3(1.4, 1.45, -1.1), "fov": 42.0},
					{"t": 7.5, "pos": Vector3(2.5, 2.3, 2.6), "look": Vector3(0.0, 1.3, -0.3), "fov": 52.0},
				],
				"events": [
					{"t": 0.0, "type": "look_at", "actor": "dealer", "target": "player"},
					{"t": 0.0, "type": "look_at", "actor": "bodyguard", "target": "player"},
					{"t": 0.1, "type": "action", "actor": "bodyguard", "action": "idle_cool", "dur": 7.0},
					{"t": 0.2, "type": "action", "actor": "dealer", "action": "talk_whisper", "dur": 2.4},
					{"t": 0.5, "type": "simlish", "actor": "dealer", "mood": "question", "dur": 2.4, "caption": "Dealer: „Hast du die Scheine dabei? Am Kotti wird nicht diskutiert.“"},
					{"t": 2.9, "type": "action", "actor": "dealer", "action": "point_direction", "dur": 1.6},
					{"t": 3.2, "type": "simlish", "actor": "player", "mood": "angry", "dur": 2.0, "caption": "Du: „Spar dir das Gelaber und leg die Ware auf den Tisch.“"},
					{"t": 4.9, "type": "action", "actor": "dealer", "action": "handshake_deal", "dur": 2.0},
				],
			}
		"spree_ambush":
			return {
				"id": "spree_ambush",
				"duration": 6.5,
				"anchor": base_pos,
				"cast": [
					{"role_id": "player", "pos": Vector3(0, 0, 0), "reposition": false},
					{"role_id": "thug_a", "pos": Vector3(-2.4, 0, -3.2), "tint": Color(0.50, 0.18, 0.18)},
					{"role_id": "thug_b", "pos": Vector3(2.2, 0, -3.0), "tint": Color(0.32, 0.34, 0.36)},
				],
				"camera_shots": [
					{"t": 0.0, "pos": Vector3(0.0, 2.2, 3.8), "look": Vector3(0.0, 1.3, -2.2), "fov": 56.0},
					{"t": 3.2, "pos": Vector3(-2.6, 1.8, 1.2), "look": Vector3(0.6, 1.4, -2.5), "fov": 44.0},
					{"t": 6.5, "pos": Vector3(1.8, 2.4, 3.2), "look": Vector3(0.0, 1.4, -0.5), "fov": 52.0},
				],
				"events": [
					{"t": 0.0, "type": "look_at", "actor": "thug_a", "target": "player"},
					{"t": 0.0, "type": "look_at", "actor": "thug_b", "target": "player"},
					{"t": 0.1, "type": "action", "actor": "thug_a", "action": "talk_argue", "dur": 2.2},
					{"t": 0.3, "type": "simlish", "actor": "thug_a", "mood": "angry", "dur": 2.4, "caption": "Schläger: „Du bist genau in unsere Falle gelaufen, Penner!“"},
					{"t": 2.3, "type": "action", "actor": "thug_b", "action": "aim_pistol_idle", "dur": 3.5},
					{"t": 2.8, "type": "simlish", "actor": "thug_b", "mood": "alarm", "dur": 2.0, "caption": "Schütze: „Er zieht — macht ihn kalt!“"},
					{"t": 3.2, "type": "action", "actor": "player", "action": "aim_pistol_idle", "dur": 2.5},
					{"t": 4.2, "type": "sfx", "sound": &"wanted_up", "actor": "player"},
				],
			}
		"police_shakedown":
			return {
				"id": "police_shakedown",
				"duration": 6.5,
				"anchor": base_pos,
				"cast": [
					{"role_id": "player", "pos": Vector3(0, 0, 0), "reposition": false},
					{"role_id": "cop", "pos": Vector3(0.8, 0, -2.6), "tint": Color(0.14, 0.24, 0.44)},
				],
				"camera_shots": [
					{"t": 0.0, "pos": Vector3(-2.5, 1.9, 2.2), "look": Vector3(0.4, 1.4, -1.6), "fov": 50.0},
					{"t": 6.5, "pos": Vector3(2.2, 1.8, 2.0), "look": Vector3(0.2, 1.4, -1.2), "fov": 46.0},
				],
				"events": [
					{"t": 0.0, "type": "look_at", "actor": "cop", "target": "player"},
					{"t": 0.2, "type": "action", "actor": "cop", "action": "point_direction", "dur": 2.0},
					{"t": 0.4, "type": "simlish", "actor": "cop", "mood": "police", "dur": 2.4, "caption": "Beamter: „Stehen bleiben! Hände hoch, wo ich sie sehen kann!“"},
					{"t": 2.2, "type": "action", "actor": "player", "action": "surrender_hands_up", "dur": 2.2},
					{"t": 3.5, "type": "simlish", "actor": "player", "mood": "surrender", "dur": 2.0, "caption": "Du: „Alles cool, Officer — ich hab nichts einstecken.“"},
					{"t": 4.6, "type": "action", "actor": "cop", "action": "talk_argue", "dur": 1.8},
				],
			}
		"berghain_vip":
			return {
				"id": "berghain_vip",
				"duration": 7.0,
				"anchor": base_pos,
				"cast": [
					{"role_id": "player", "pos": Vector3(0, 0, 0), "reposition": false},
					{"role_id": "bouncer", "pos": Vector3(1.2, 0, -2.2), "tint": Color(0.12, 0.12, 0.14)},
					{"role_id": "vip", "pos": Vector3(-1.4, 0, -1.8), "tint": Color(0.68, 0.28, 0.56)},
				],
				"camera_shots": [
					{"t": 0.0, "pos": Vector3(3.0, 2.0, 2.4), "look": Vector3(0.0, 1.4, -1.4), "fov": 52.0},
					{"t": 7.0, "pos": Vector3(-2.6, 1.7, 2.2), "look": Vector3(0.2, 1.4, -1.6), "fov": 44.0},
				],
				"events": [
					{"t": 0.0, "type": "look_at", "actor": "bouncer", "target": "player"},
					{"t": 0.1, "type": "action", "actor": "bouncer", "action": "idle_cool", "dur": 3.0},
					{"t": 0.2, "type": "action", "actor": "vip", "action": "dance_techno", "dur": 6.5},
					{"t": 0.8, "type": "simlish", "actor": "vip", "mood": "music", "dur": 2.2, "caption": "VIP: „Der Techno reißt heute jede Betonwand ein — komm rein!“"},
					{"t": 3.2, "type": "action", "actor": "bouncer", "action": "beckon_come", "dur": 1.8},
					{"t": 3.4, "type": "simlish", "actor": "bouncer", "mood": "greet", "dur": 2.0, "caption": "Türsteher: „Heute Abend kommst du rein. Keine Fotos drinnen.“"},
					{"t": 5.0, "type": "action", "actor": "player", "action": "cheer_victory", "dur": 1.8},
				],
			}
		_:
			return {}
