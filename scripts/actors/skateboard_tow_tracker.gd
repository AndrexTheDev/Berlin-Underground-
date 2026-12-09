class_name SkateboardTowTracker
extends RefCounted
## Fahrzeug-Geschwindigkeits- & Abschlepp-Punkt-Tracking fuer `SkateboardSystem`.

var _vehicle_hist: Dictionary = {}


func sample_vehicles(tree: SceneTree, min_tow_speed: float) -> void:
	if tree == null:
		return
	for node in tree.get_nodes_in_group(&"vehicles"):
		if is_instance_valid(node):
			is_really_moving(node as Node3D, min_tow_speed)


func nearest_moving_vehicle(tree: SceneTree, player: Node3D, towed_vehicle: Node3D,
		hook_max_dist: float, min_tow_speed: float) -> Node3D:
	if tree == null or player == null:
		return null
	var best: Node3D = null
	var best_dist: float = hook_max_dist
	for node in tree.get_nodes_in_group(&"vehicles"):
		if not is_instance_valid(node):
			continue
		var v := node as Node3D
		if v == null or v == towed_vehicle:
			continue
		if not is_really_moving(v, min_tow_speed):
			continue
		var anchor: Vector3 = v.global_position
		if v.has_method("get_tow_hook"):
			var hook: Vector3 = v.call("get_tow_hook") as Vector3
			if hook.distance_to(player.global_position) < anchor.distance_to(player.global_position):
				anchor = hook
		var d: float = anchor.distance_to(player.global_position)
		if d < best_dist:
			best_dist = d
			best = v
	return best


func vehicle_speed(v: Node3D) -> float:
	if v == null or not is_instance_valid(v):
		return 0.0
	var measured: float = 0.0
	var h: Variant = _vehicle_hist.get(v.get_instance_id())
	if h != null:
		measured = float((h as Dictionary).get("speed", 0.0))
	return maxf(measured, phys_speed(v))


func tow_target_point(v: Node3D, tow_distance: float) -> Vector3:
	if v == null or not is_instance_valid(v):
		return Vector3.ZERO
	var hook: Vector3 = v.global_position
	if v.has_method("get_tow_hook"):
		hook = v.call("get_tow_hook") as Vector3
	var back: Vector3 = (hook - v.global_position)
	back.y = 0.0
	if back.length() < 0.05:
		back = v.global_transform.basis.z * -1.0
	back = back.normalized()
	return hook + back * tow_distance


func phys_speed(v: Node3D) -> float:
	if v.has_method("get_speed_mps"):
		return float(v.call("get_speed_mps"))
	return 0.0


func is_really_moving(v: Node3D, min_tow_speed: float) -> bool:
	if v == null or not is_instance_valid(v):
		return false
	var key: int = v.get_instance_id()
	var now: float = float(Engine.get_physics_frames()) / maxf(
		float(Engine.physics_ticks_per_second), 1.0)
	var hist: Variant = _vehicle_hist.get(key)
	if hist == null:
		_vehicle_hist[key] = {"samples": [{"t": now, "pos": v.global_position}], "speed": 0.0}
		return false
	var h: Dictionary = hist
	var samples: Array = h["samples"]
	var measured: float = float(h.get("speed", 0.0))
	var newest: Dictionary = {"t": now, "pos": v.global_position}
	for i in range(samples.size() - 1, -1, -1):
		var older: Dictionary = samples[i]
		var span: float = now - float(older["t"])
		if span >= 0.02:
			measured = (newest["pos"] as Vector3).distance_to(older["pos"] as Vector3) / span
			break
	samples.append(newest)
	while samples.size() > 8:
		samples.pop_front()
	h["speed"] = measured
	if v.has_method("get_speed_mps"):
		measured = maxf(measured, float(v.call("get_speed_mps")))
	return measured >= min_tow_speed
