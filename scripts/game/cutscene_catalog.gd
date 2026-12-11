class_name CutsceneCatalog
extends RefCounted
## Static cutscene metadata and reusable scene specifications.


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


static func build_preset(cutscene_id: String, base_pos: Vector3) -> Dictionary:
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
