class_name AcousticDirector
extends Node
## Dynamische Raumakustik fuer Berlin Underground (Paket 12).
##
## Analysiert die Umgebung des Spielers/Listeners (offene Strasse, enge
## Altbau-Haeuserschlucht, Wald/Park/Umland, Spaeti-/Wohnungs-Innenraum,
## Club-Halle, U-Bahn-Tunnel) und blendet weich die DSP-Parameter der
## Subbusse (`Ambience`, `ExteriorSFX`, `InteriorSFX`, `ClubMusic`,
## `OccludedSFX`) unter `&"SFX"`.
##
## Bewusst OHNE zusaetzliche Area3D-/Jolt-Trigger pro Gebaeude: analytische
## Geometrie-Abfragen gegen `NightlifeBuilder`, `InteriorBuilder`,
## `TransitNetwork` & `BerlinGeo` plus maximal 4 kurze `StaticWorld`-Rays.

signal zone_changed(zone_id: String, indoor_factor: float)

const UPDATE_INTERVAL: float = 0.10
const CANYON_RAY_LEN: float = 12.0
const CANYON_DIRS: Array[Vector3] = [
	Vector3(1.0, 0.0, 0.0),
	Vector3(-1.0, 0.0, 0.0),
	Vector3(0.0, 0.0, 1.0),
	Vector3(0.0, 0.0, -1.0),
]

var current_zone: String = "outdoor_open"
var indoor_factor: float = 0.0
var canyon_factor: float = 0.0
var is_underground: bool = false
var current_dsp: Dictionary = {}

var _player: Node3D = null
var _nightlife: NightlifeBuilder = null
var _interiors: InteriorBuilder = null
var _transit: TransitNetwork = null
var _transit_ride: TransitRide = null
var _tick_acc: float = 0.0
var _initialized: bool = false


func setup(p_player: Node3D, p_nightlife: NightlifeBuilder = null,
		p_interiors: InteriorBuilder = null, p_transit: TransitNetwork = null,
		p_transit_ride: TransitRide = null) -> void:
	_player = p_player
	_nightlife = p_nightlife
	_interiors = p_interiors
	_transit = p_transit
	_transit_ride = p_transit_ride
	current_dsp = AcousticPresets.preset_for("outdoor_open")
	_initialized = true
	if AudioDirector != null:
		AudioDirector.set_acoustic_director(self)
	if _player != null and is_instance_valid(_player):
		force_evaluate_at(_player.global_position)


func _exit_tree() -> void:
	if AudioDirector != null and AudioDirector.get_acoustic_director() == self:
		AudioDirector.set_acoustic_director(null)


func _process(delta: float) -> void:
	if not _initialized or _player == null or not is_instance_valid(_player):
		return
	_tick_acc += delta
	if _tick_acc < UPDATE_INTERVAL:
		return
	var step: float = _tick_acc
	_tick_acc = 0.0
	_step_acoustics(_player.global_position, step)


func force_evaluate_at(world_pos: Vector3) -> Dictionary:
	var eval: Dictionary = evaluate_zone_at(world_pos, true)
	current_zone = String(eval["zone"])
	indoor_factor = float(eval["indoor_factor"])
	canyon_factor = float(eval["canyon_factor"])
	is_underground = bool(eval["is_underground"])
	current_dsp = _compute_target_dsp(eval)
	_apply_dsp_to_buses(current_dsp)
	zone_changed.emit(current_zone, indoor_factor)
	return eval


func _step_acoustics(world_pos: Vector3, step: float) -> void:
	var prev_zone: String = current_zone
	var eval: Dictionary = evaluate_zone_at(world_pos, false)
	var target_zone: String = String(eval["zone"])
	var target_indoor: float = float(eval["indoor_factor"])
	var target_canyon: float = float(eval["canyon_factor"])
	is_underground = bool(eval["is_underground"])

	var blend: float = clampf(step * 6.5, 0.0, 1.0)
	indoor_factor = lerpf(indoor_factor, target_indoor, blend)
	canyon_factor = lerpf(canyon_factor, target_canyon, blend)
	current_zone = target_zone

	var target_dsp: Dictionary = _compute_target_dsp(eval)
	_blend_current_dsp(target_dsp, blend)
	_apply_dsp_to_buses(current_dsp)
	if current_zone != prev_zone:
		zone_changed.emit(current_zone, indoor_factor)


func evaluate_zone_at(world_pos: Vector3, skip_rays: bool = false) -> Dictionary:
	var underground: bool = _check_underground(world_pos)
	if underground:
		return {
			"zone": "underground_tunnel",
			"indoor_factor": 1.0,
			"canyon_factor": 0.0,
			"is_underground": true,
		}
	var club_eval: Dictionary = _check_club_interior(world_pos)
	if bool(club_eval.get("inside", false)):
		return {
			"zone": "club_interior",
			"indoor_factor": float(club_eval.get("factor", 1.0)),
			"canyon_factor": 0.0,
			"is_underground": false,
		}
	var room_eval: Dictionary = _check_room_interior(world_pos)
	if bool(room_eval.get("inside", false)):
		return {
			"zone": "room_interior",
			"indoor_factor": float(room_eval.get("factor", 1.0)),
			"canyon_factor": 0.0,
			"is_underground": false,
		}
	if BerlinGeo.is_forest(world_pos.x, world_pos.z) \
			or not BerlinGeo.inside_city(world_pos.x, world_pos.z):
		return {
			"zone": "rural_forest",
			"indoor_factor": 0.0,
			"canyon_factor": 0.0,
			"is_underground": false,
		}
	var canyon: float = 0.0 if skip_rays else _measure_canyon(world_pos)
	var zone_name: String = "street_canyon" if canyon >= 0.45 else "outdoor_open"
	return {
		"zone": zone_name,
		"indoor_factor": 0.0,
		"canyon_factor": canyon,
		"is_underground": false,
	}


func _check_underground(world_pos: Vector3) -> bool:
	if _player != null and is_instance_valid(_player):
		var veh: Variant = _player.get("current_vehicle")
		if veh is TransitRide:
			return true
	if world_pos.y < -1.8:
		return true
	if _transit != null and is_instance_valid(_transit):
		if _transit.has_method("is_near_shaft") and bool(_transit.call("is_near_shaft", world_pos, 4.5)):
			return world_pos.y < -0.5
	return false


func _check_club_interior(world_pos: Vector3) -> Dictionary:
	if _nightlife == null or not is_instance_valid(_nightlife):
		return {"inside": false, "factor": 0.0}
	var interiors: Dictionary = _nightlife.interiors_of()
	for vid: Variant in interiors.keys():
		var info: Dictionary = interiors[vid] as Dictionary
		var venue: Dictionary = info.get("venue", {}) as Dictionary
		var club_pos := Vector3(float(venue.get("world_x", 0.0)), WorldBuilder.SIDEWALK_Y,
			float(venue.get("world_z", 0.0)))
		var door_origin: Vector3 = info.get("center", Vector3.ZERO) as Vector3
		var space: InteriorSpace = info.get("space") as InteriorSpace
		if space == null:
			continue
		var world_door: Vector3 = club_pos + door_origin
		var dx: float = absf(world_pos.x - world_door.x)
		var into_room: float = world_door.z - world_pos.z
		var half_w: float = space.extent.x * 0.5 + 0.5
		if dx <= half_w and into_room >= -0.4 and into_room <= space.extent.y + 0.6 \
				and absf(world_pos.y - world_door.y) <= 10.0:
			var t: float = clampf((into_room + 0.4) / 2.6, 0.25, 1.0)
			return {"inside": true, "factor": t}
	# Fallback auf NightlifeBuilder.venue_at fuer einfache Bars/Meilen
	var near_v: Dictionary = _nightlife.venue_at(world_pos, 8.0)
	if not near_v.is_empty() and String(near_v.get("id", "")) != "watergate":
		var vp: Vector3 = near_v.get("pos", Vector3.ZERO) as Vector3
		if world_pos.distance_to(vp) <= 5.5 and world_pos.y >= -0.5 and world_pos.y <= 5.0:
			return {"inside": true, "factor": 0.72}
	return {"inside": false, "factor": 0.0}


func _check_room_interior(world_pos: Vector3) -> Dictionary:
	if _interiors == null or not is_instance_valid(_interiors):
		return {"inside": false, "factor": 0.0}
	for entry: Dictionary in _interiors.entries:
		var iid: String = String(entry.get("id", ""))
		var node: Node3D = _interiors.active_nodes.get(iid) as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var sz_raw: Array = entry.get("size", [8.5, 7.0]) as Array
		var sx: float = float(sz_raw[0]) if sz_raw.size() > 0 else 8.5
		var sz: float = float(sz_raw[1]) if sz_raw.size() > 1 else 7.0
		var height: float = float(entry.get("height", 3.4))
		# InteriorBuilder platziert Shell bei `(0, ENTRANCE_LIFT, sz * 0.5)` lokal;
		# der Innenraum erstreckt sich in -Z von der Schwelle bis `-sz`.
		var shell_z: float = node.position.z + sz * 0.5
		var dx: float = absf(world_pos.x - node.position.x)
		var into_room: float = shell_z - world_pos.z
		var dy: float = world_pos.y - node.position.y
		if dx <= sx * 0.5 + 0.35 and into_room >= -0.3 and into_room <= sz + 0.4 \
				and dy >= -0.5 and dy <= height + 2.5:
			var t: float = clampf((into_room + 0.3) / 2.0, 0.3, 1.0)
			return {"inside": true, "factor": t}
	return {"inside": false, "factor": 0.0}


func _measure_canyon(world_pos: Vector3) -> float:
	if not is_inside_tree():
		return 0.0
	var world3d: World3D = get_viewport().find_world_3d()
	if world3d == null:
		return 0.0
	var space: PhysicsDirectSpaceState3D = world3d.direct_space_state
	if space == null:
		return 0.0
	var origin: Vector3 = world_pos + Vector3(0.0, 1.5, 0.0)
	var hits: int = 0
	var closeness_sum: float = 0.0
	for dir: Vector3 in CANYON_DIRS:
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * CANYON_RAY_LEN)
		q.collision_mask = 1 << 0
		var res: Dictionary = space.intersect_ray(q)
		if not res.is_empty():
			hits += 1
			var d: float = origin.distance_to(res["position"] as Vector3)
			closeness_sum += clampf(1.0 - d / CANYON_RAY_LEN, 0.15, 1.0)
	if hits < 2:
		return 0.0
	return clampf(closeness_sum / 3.0, 0.2, 1.0)


func _compute_target_dsp(eval: Dictionary) -> Dictionary:
	var zone: String = String(eval["zone"])
	var fac: float = float(eval["indoor_factor"])
	var can: float = float(eval["canyon_factor"])
	if zone == "underground_tunnel":
		return AcousticPresets.preset_for("underground_tunnel")
	if zone == "club_interior" or zone == "room_interior":
		return AcousticPresets.blend_presets("outdoor_open", zone, fac)
	if zone == "rural_forest":
		return AcousticPresets.preset_for("rural_forest")
	if can > 0.02:
		return AcousticPresets.blend_presets("outdoor_open", "street_canyon", can)
	return AcousticPresets.preset_for("outdoor_open")


func _blend_current_dsp(target: Dictionary, weight: float) -> void:
	for k: Variant in target.keys():
		var key: String = String(k)
		var tv: Variant = target[k]
		if tv is bool:
			current_dsp[key] = tv
		elif tv is float or tv is int:
			var cur: float = float(current_dsp.get(key, float(tv)))
			current_dsp[key] = lerpf(cur, float(tv), weight)


func _apply_dsp_to_buses(dsp: Dictionary) -> void:
	if AudioDirector == null:
		return
	var main_sfx_bus: int = AudioDirector.get_bus_index_safe(&"SFX")
	var interior_bus: int = AudioDirector.get_bus_index_safe(&"InteriorSFX")
	var exterior_bus: int = AudioDirector.get_bus_index_safe(&"ExteriorSFX")
	var ambience_bus: int = AudioDirector.get_bus_index_safe(&"Ambience")
	var club_bus: int = AudioDirector.get_bus_index_safe(&"ClubMusic")

	if main_sfx_bus != -1:
		var mlpf := AudioServer.get_bus_effect(main_sfx_bus, 0) as AudioEffectLowPassFilter
		if mlpf != null:
			var tgt_lpf: float = float(dsp.get("interior_lpf_hz", 19500.0)) if indoor_factor >= 0.45 else float(dsp.get("exterior_lpf_hz", 19500.0))
			mlpf.cutoff_hz = tgt_lpf
		var mrev := AudioServer.get_bus_effect(main_sfx_bus, 1) as AudioEffectReverb
		if mrev != null:
			AudioServer.set_bus_effect_enabled(main_sfx_bus, 1, bool(dsp.get("reverb_enabled", false)))
			mrev.room_size = float(dsp.get("room_size", 0.34))
			mrev.damping = float(dsp.get("damping", 0.62))
			mrev.predelay_msec = float(dsp.get("predelay_msec", 18.0))
			mrev.wet = float(dsp.get("wet", 0.14))
			mrev.dry = 1.0 - mrev.wet * 0.35
		var mdel := AudioServer.get_bus_effect(main_sfx_bus, 2) as AudioEffectDelay
		if mdel != null:
			AudioServer.set_bus_effect_enabled(main_sfx_bus, 2, bool(dsp.get("delay_enabled", false)))
			mdel.tap1_delay_ms = float(dsp.get("delay_tap1_ms", 68.0))
			mdel.tap1_level_db = float(dsp.get("delay_tap1_db", -15.5))
			mdel.tap2_delay_ms = float(dsp.get("delay_tap2_ms", 142.0))
			mdel.tap2_level_db = float(dsp.get("delay_tap2_db", -22.0))

	if interior_bus != -1:
		var ilpf := AudioServer.get_bus_effect(interior_bus, 0) as AudioEffectLowPassFilter
		if ilpf != null:
			ilpf.cutoff_hz = float(dsp.get("interior_lpf_hz", 18500.0))
		var irev := AudioServer.get_bus_effect(interior_bus, 1) as AudioEffectReverb
		if irev != null:
			AudioServer.set_bus_effect_enabled(interior_bus, 1, bool(dsp.get("reverb_enabled", false)))
			irev.room_size = float(dsp.get("room_size", 0.34))
			irev.damping = float(dsp.get("damping", 0.62))
			irev.predelay_msec = float(dsp.get("predelay_msec", 18.0))
			irev.wet = float(dsp.get("wet", 0.24))
			irev.dry = 1.0 - irev.wet * 0.35
		var idel := AudioServer.get_bus_effect(interior_bus, 2) as AudioEffectDelay
		if idel != null:
			var d_on: bool = bool(dsp.get("delay_enabled", false)) and (current_zone == "underground_tunnel" or current_zone == "club_interior")
			AudioServer.set_bus_effect_enabled(interior_bus, 2, d_on)
			idel.tap1_delay_ms = float(dsp.get("delay_tap1_ms", 90.0))
			idel.tap1_level_db = float(dsp.get("delay_tap1_db", -14.0))
			idel.tap2_delay_ms = float(dsp.get("delay_tap2_ms", 180.0))
			idel.tap2_level_db = float(dsp.get("delay_tap2_db", -20.0))

	if exterior_bus != -1:
		var elpf := AudioServer.get_bus_effect(exterior_bus, 0) as AudioEffectLowPassFilter
		if elpf != null:
			elpf.cutoff_hz = float(dsp.get("exterior_lpf_hz", 19500.0))
		AudioServer.set_bus_volume_db(exterior_bus, float(dsp.get("exterior_gain_db", 0.0)))
		var edel := AudioServer.get_bus_effect(exterior_bus, 1) as AudioEffectDelay
		if edel != null:
			var canyon_del: bool = bool(dsp.get("delay_enabled", false)) and indoor_factor < 0.35
			AudioServer.set_bus_effect_enabled(exterior_bus, 1, canyon_del)
			edel.tap1_delay_ms = float(dsp.get("delay_tap1_ms", 68.0))
			edel.tap1_level_db = float(dsp.get("delay_tap1_db", -15.5))
			edel.tap2_delay_ms = float(dsp.get("delay_tap2_ms", 142.0))
			edel.tap2_level_db = float(dsp.get("delay_tap2_db", -22.0))
		var erev := AudioServer.get_bus_effect(exterior_bus, 2) as AudioEffectReverb
		if erev != null:
			var ext_rev_on: bool = bool(dsp.get("reverb_enabled", false)) and indoor_factor < 0.45
			AudioServer.set_bus_effect_enabled(exterior_bus, 2, ext_rev_on)
			erev.room_size = float(dsp.get("room_size", 0.4))
			erev.damping = float(dsp.get("damping", 0.55))
			erev.wet = float(dsp.get("wet", 0.14))

	if ambience_bus != -1:
		var alpf := AudioServer.get_bus_effect(ambience_bus, 0) as AudioEffectLowPassFilter
		if alpf != null:
			alpf.cutoff_hz = float(dsp.get("ambience_lpf_hz", 16500.0))
		AudioServer.set_bus_volume_db(ambience_bus, float(dsp.get("ambience_gain_db", 0.0)))
		var arev := AudioServer.get_bus_effect(ambience_bus, 1) as AudioEffectReverb
		if arev != null:
			arev.room_size = float(dsp.get("room_size", 0.3))
			arev.wet = clampf(float(dsp.get("wet", 0.05)) * 0.5, 0.02, 0.25)

	if club_bus != -1:
		var clpf := AudioServer.get_bus_effect(club_bus, 0) as AudioEffectLowPassFilter
		if clpf != null:
			clpf.cutoff_hz = float(dsp.get("club_lpf_hz", 320.0))
		AudioServer.set_bus_volume_db(club_bus, float(dsp.get("club_gain_db", -6.0)))
		var crev := AudioServer.get_bus_effect(club_bus, 1) as AudioEffectReverb
		if crev != null:
			crev.room_size = 0.72
			crev.wet = 0.32 if current_zone == "club_interior" else 0.15


func route_bus_for_sound(world_pos: Vector3, stream_key: StringName) -> StringName:
	if stream_key == &"club_techno":
		return &"ClubMusic"
	if stream_key == &"city_ambience" or stream_key == &"rain_ambience":
		return &"Ambience"
	if indoor_factor >= 0.45 or is_underground:
		if _listener_and_source_separated_by_wall(world_pos):
			return &"OccludedSFX"
		return &"InteriorSFX"
	if _listener_and_source_separated_by_wall(world_pos):
		return &"OccludedSFX"
	return &"ExteriorSFX"


func _listener_and_source_separated_by_wall(world_pos: Vector3) -> bool:
	if _player == null or not is_instance_valid(_player) or not is_inside_tree():
		return false
	var from: Vector3 = _player.global_position + Vector3(0.0, 1.5, 0.0)
	var to: Vector3 = world_pos + Vector3(0.0, 1.0, 0.0)
	if from.distance_squared_to(to) < 12.25:
		return false
	var world3d: World3D = get_viewport().find_world_3d()
	if world3d == null or world3d.direct_space_state == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = 1 << 0
	return not world3d.direct_space_state.intersect_ray(q).is_empty()
