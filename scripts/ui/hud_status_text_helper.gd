class_name HudStatusTextHelper
extends RefCounted
## Computes contextual status strings shown by `GameHUD`.

static func update_debug_text(label: Label, debug_visible: bool) -> void:
	if label == null or not debug_visible:
		return
	var frame_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var objects: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var draw_calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var mem_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	label.text = "%.2f ms Frame | %d Nodes | %d Draws | %.1f MB" % [
		frame_ms, objects, draw_calls, mem_mb]


## Gang-Leiste: je Mitglied Name, Leben und Abschuesse. Ohne Gang bleibt die
## Zeile leer (kein Platzhalter — das HUD soll nicht rauschen).
static func update_gang_text(label: Label, gang: Node) -> void:
	if label == null:
		return
	if gang == null or not is_instance_valid(gang) or not gang.has_method("roster"):
		label.text = ""
		return
	var rows: Array = gang.call("roster")
	if rows.is_empty():
		label.text = "Gang: - (G rekrutiert, %d EUR)" % int(GangSystem.COST)
		return
	var lines: Array[String] = ["Gang (%d/%d):" % [rows.size(), int(GangSystem.MAX_MEMBERS)]]
	for row: Dictionary in rows:
		lines.append("  %s  %d HP  %d Kills" % [
			String(row.get("name", "")),
			int(round(float(row.get("health", 0.0)))),
			int(row.get("kills", 0)),
		])
	label.text = "\n".join(lines)


## Nachtleben-Zeile: Name, Stilrichtung und Tuerpolitik des Clubs, in dem der
## Spieler steht. Ohne Club in Reichweite bleibt sie leer — das HUD soll nicht
## dauerhaft "berghain" anzeigen, waehrend man am Alex steht.
##
## Die Tuerpolitik ist der einzige Spielwert, den ein Club aus den Daten hat,
## ohne dass es dafuer eine Mechanik gibt (Tueren filtern nicht). Sie steht
## hier als Text, NICHT als erfundene Zahl — ehrlicher als ein "Erfolgsquote
## 20 %"-Balken, der nichts tut.
static func update_club_text(label: Label, nightlife: Node, player: Node3D) -> void:
	if label == null:
		return
	if nightlife == null or not is_instance_valid(nightlife):
		label.text = ""
		return
	if player == null or not is_instance_valid(player):
		label.text = ""
		return
	var here: Dictionary = nightlife.call("venue_at", player.global_position)
	if here.is_empty():
		label.text = ""
		return
	# Der Name, die Musikrichtung und - wenn man drin steht - der Tresen. Der
	# Tresen-Hinweis haengt an `is_inside()`: ein Clubname ueber der Strasse
	# soll nicht "E = bestellen" versprechen, wo keine Theke steht.
	var zusatz: String = ""
	if bool(nightlife.call("is_inside")):
		zusatz = "   [E] Getraenk"
	label.text = "%s  ·  %s%s" % [
		String(here.get("name", "")), String(here.get("music", "")).left(48), zusatz]


## OePNV-Zeile: im Zug den naechsten Halt, am Bahnsteig die Einladung
## einzusteigen. Ausserhalb des Netzes bleibt sie leer — der Spieler soll
## nicht dauerhaft "U-Bahn" lesen, wenn keine in der Naehe ist.
static func update_transit_text(label: Label, player: Node3D, train_surf: Node,
		public_transit: PublicTransitSystem, transit_ride: Node3D) -> void:
	if label == null:
		return
	var txt: String = ""
	if player != null and is_instance_valid(player):
		var cur_veh: Variant = player.get("current_vehicle")
		if cur_veh is TransitVehicle:
			txt = (cur_veh as TransitVehicle).get_transit_hud_line()
	if txt.is_empty() and train_surf != null and is_instance_valid(train_surf) and bool(train_surf.get("is_surfing")):
		txt = String(train_surf.call("get_hud_status"))
	if txt.is_empty() and public_transit != null and is_instance_valid(public_transit) and player != null and is_instance_valid(player):
		txt = public_transit.get_nearest_prompt(player.global_position)
	if txt.is_empty() and transit_ride != null and is_instance_valid(transit_ride):
		var state: String = String(transit_ride.get("state"))
		if state == "moving":
			txt = "U-Bahn faehrt — naechster Halt ..."
		elif state == "dwell" and transit_ride.get("rider") != null:
			txt = "U-Bahn haelt — F zum Aussteigen"
		elif player != null and is_instance_valid(player):
			var line: String = String(transit_ride.call("line_at", player.global_position))
			if not line.is_empty():
				txt = "Linie %s — F zum Einsteigen" % line
	label.text = txt


static func update_weapon_text(weapon_label: Label, ammo_label: Label, player: Node3D) -> void:
	var w: Dictionary = GameState.current_weapon()
	var title: String = String(w.get("name", ""))
	if String(w.get("id", "")) == "sandbox_tool" and player != null:
		var st: Variant = player.get("sandbox_tool")
		if st is GmodSandboxTool:
			title = (st as GmodSandboxTool).get_hud_status()
	var oh: Dictionary = GameState.current_offhand_weapon()
	if not oh.is_empty():
		title += "  +  Links: %s [RMB]" % String(oh.get("name", ""))
	if player != null and is_instance_valid(player) and player.get("active_fuel_kind") != null:
		var fk: int = int(player.get("active_fuel_kind"))
		var ab_v: Variant = player.get("alcohol_bottles")
		var fc_v: Variant = player.get("fuel_canisters")
		var fcnt: int = int(ab_v) if (fk == 1 and ab_v != null) else (int(fc_v) if fc_v != null else 0)
		title += "  |  %s:%d [T]" % ["Alk" if fk == 1 else "Bzn", fcnt]
	weapon_label.text = title
	var ammo: int = int(w.get("ammo", -1))
	ammo_label.text = "∞" if ammo < 0 else str(ammo)


static func update_vehicle_text(vehicle_label: Label, player: Node3D) -> void:
	if vehicle_label == null:
		return
	if player == null or not is_instance_valid(player):
		vehicle_label.text = ""
		return
	var veh: Variant = player.get("current_vehicle")
	if veh == null or not (veh is Node):
		vehicle_label.text = ""
		return
	if veh is TransitVehicle:
		vehicle_label.text = (veh as TransitVehicle).get_transit_hud_line()
		return
	if veh is VehicleController:
		var vc := veh as VehicleController
		var spd: float = vc.current_speed_kmh
		var ltxt: String = "Licht AN" if vc.headlights_on else "Licht AUS"
		var rtxt: String = vc.radio_name()
		var hp_txt: String = " | %.0f%% [R] Rep." % vc.vehicle_health if vc.vehicle_health < 99.0 else ""
		vehicle_label.text = "%.0f km/h%s  ·  %s  ·  Radio: %s  [L/Q/N]  ·  [P] Mittelfinger" % [
			spd, hp_txt, ltxt, rtxt]
	elif veh is TransitRide:
		vehicle_label.text = (veh as TransitRide).status_line()
	else:
		vehicle_label.text = "Unterwegs mit U-Bahn  [F] Aussteigen"


static func active_mission_pos(mission_system: MissionSystem) -> Vector3:
	if mission_system == null or not is_instance_valid(mission_system):
		return Vector3.INF
	if mission_system.active_mission.is_empty():
		return Vector3.INF
	var stage: Variant = mission_system.call("_current_stage")
	if stage is Dictionary:
		var tp: Variant = (stage as Dictionary).get("target_pos", null)
		if tp is Array and (tp as Array).size() >= 3:
			var arr := tp as Array
			return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3.INF


static func cardinal_from_deg(deg: float) -> String:
	const DIRS := ["N", "NO", "O", "SO", "S", "SW", "W", "NW"]
	var idx: int = int(floor((fposmod(deg + 22.5, 360.0)) / 45.0)) % 8
	return DIRS[idx]


static func update_compass(compass_label: Label, player: Node3D,
		mission_system: MissionSystem, custom_waypoint: Vector3) -> void:
	if compass_label == null:
		return
	if player == null or not is_instance_valid(player):
		compass_label.text = ""
		return
	var fwd: Vector3 = -player.global_transform.basis.z
	var deg: float = fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0)
	const DIRS := ["N", "NO", "O", "SO", "S", "SW", "W", "NW"]
	var idx: int = int(floor((fposmod(deg + 22.5, 360.0)) / 45.0)) % 8
	var left_dir: String = DIRS[(idx + 7) % 8]
	var cur_dir: String = DIRS[idx]
	var right_dir: String = DIRS[(idx + 1) % 8]
	var text: String = "%s  ·  [ %s %03d° ]  ·  %s" % [left_dir, cur_dir, int(round(deg)) % 360, right_dir]
	var mpos: Vector3 = active_mission_pos(mission_system)
	if mpos != Vector3.INF:
		var dv := Vector2(mpos.x - player.global_position.x, mpos.z - player.global_position.z)
		var dist: int = int(round(dv.length()))
		var m_deg: float = fposmod(rad_to_deg(atan2(dv.x, -dv.y)), 360.0)
		text += "   |   Ziel: %d m (%s)" % [dist, cardinal_from_deg(m_deg)]
	if custom_waypoint != Vector3.INF:
		var gdv := Vector2(custom_waypoint.x - player.global_position.x, custom_waypoint.z - player.global_position.z)
		var gdist: int = int(round(gdv.length()))
		var g_deg: float = fposmod(rad_to_deg(atan2(gdv.x, -gdv.y)), 360.0)
		text += "   |   GPS: %d m (%s)" % [gdist, cardinal_from_deg(g_deg)]
	compass_label.text = text
