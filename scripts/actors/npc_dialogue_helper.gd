class_name NpcDialogueHelper
extends RefCounted
## Kontextbezogene Kiez-Dialoge & Interaktionshinweise fuer lebende NPCs.
##
## Trennt die Interaktions-Auswahl von `HumanoidActor` und `PlayerController`,
## damit beide Dateien kompakt bleiben und jede Rolle (Missionskontakt, Gang,
## Polizei, Nachtleben, Passant) passende Geste, Simlish-Stimmung und
## optionalen Briefing-Hinweis bekommt.


static func interact_prompt_for(node: Object) -> String:
	var prompt: String = ""
	if node is HumanoidActor:
		var actor := node as HumanoidActor
		if not actor.dead and not actor.hogtied:
			var role: String = String(actor.get_meta(&"mission_role", "civilian"))
			if actor.has_meta(&"mission_briefing"):
				prompt = "[E] Kontakt befragen"
			elif actor.has_meta(&"gang_member") or actor.name.begins_with("GangMember_"):
				prompt = "[E] Gang-Mitglied ansprechen"
			elif actor.has_meta(&"faction_id"):
				prompt = "[E] Fraktion ansprechen"
			elif actor.is_police:
				prompt = "[E] Beamten ansprechen"
			elif role == "guard":
				prompt = "[E] Wache ansprechen"
			elif role == "bartender":
				prompt = "[E] Barkeeper ansprechen"
			elif role == "club_guest":
				prompt = "[E] Clubgast ansprechen"
			elif role == "angler":
				prompt = "[E] Angler ansprechen"
			else:
				prompt = "[E] Ansprechen"
	return prompt


static func interact_hint_for_node(node: Node) -> String:
	const PREFIX_HINTS: Array = [
		["Workbench", "[E] Werkbank oeffnen"],
		["InteriorWorkbench", "[E] Werkbank oeffnen"],
		["Fence_", "[E] Hehler & Spaeti ansprechen"],
		["Interact_counter_bar", "[E] Laden & Ausruestung / Tresen"],
		["Interact_desk", "[E] Kiez-Praxis / Heilung & Medizin"],
		["Interact_bed", "[E] Ausruhen & Heilen"],
		["Interact_coat_rack", "[E] Kleiderschrank / Identitaet"],
		["Safehouse_", "[E] Unterschlupf verwalten"],
		["AnimalInteract_cat", "[E] Katze streicheln"],
		["AnimalInteract_", "[E] Hund streicheln"],
		["WreckInteract_", "[E] Autowrack durchsuchen"],
		["LadderUp_", "[E] Leiter hochklettern"],
		["LadderDown_", "[E] Leiter hinunterklettern"],
		["TreehouseCrate", "[E] Baumhaus-Kiste plündern"],
		["KoopRevive_", "[E] Mitspieler aufhelfen"],
	]
	for entry: Array in PREFIX_HINTS:
		if node.name.begins_with(String(entry[0])):
			return String(entry[1])
	return "[E] Interagieren"


static func perform_talk(actor: HumanoidActor, interactor: Node3D = null) -> Dictionary:
	if actor == null or not is_instance_valid(actor) or actor.dead or actor.hogtied:
		return {}
	if interactor != null and is_instance_valid(interactor):
		var d: Vector3 = interactor.global_position - actor.global_position
		d.y = 0.0
		if d.length_squared() > 0.04:
			actor.look_at(actor.global_position + d, Vector3.UP)
	var role: String = String(actor.get_meta(&"mission_role", "civilian"))
	var briefing: String = String(actor.get_meta(&"mission_briefing", ""))
	var mtitle: String = String(actor.get_meta(&"mission_title", ""))
	var action: String = "talk_casual"
	var mood: String = "greet"
	if actor.is_hostile:
		action = "talk_argue"
		mood = "angry"
	elif not briefing.is_empty() or role == "contact":
		action = "talk_explain"
		mood = "question"
	elif actor.has_meta(&"gang_member") or actor.name.begins_with("GangMember_"):
		action = "cheer_victory" if (actor.get_instance_id() % 2 == 0) else "handshake_deal"
		mood = "chill"
	elif actor.is_police:
		action = "point_direction"
		mood = "police"
	elif role == "angler":
		action = "idle_cool"
		mood = "angler"
	elif role == "club_guest" or role == "bartender":
		action = "wave_hello"
		mood = "music"
	elif actor.get_instance_id() % 3 == 0:
		action = "wave_hello"
		mood = "chat"
	actor.play_action(action, 2.6, false)
	var spoken: Dictionary = actor.speak_simlish(mood, 2.5)
	var translation: String = String(spoken.get("translation", ""))
	if interactor != null and interactor.is_inside_tree():
		var hud: Variant = interactor.get("_hud")
		if hud != null and is_instance_valid(hud) and hud.has_method("show_toast"):
			if not briefing.is_empty():
				var prefix: String = mtitle if not mtitle.is_empty() else actor.name
				hud.call("show_toast", "%s: %s" % [prefix, briefing.left(90)], 3.8)
			elif not translation.is_empty():
				var who: String = "Kiez-Bewohner"
				if actor.is_police:
					who = "Polizist"
				elif actor.has_meta(&"gang_member") or actor.name.begins_with("GangMember_"):
					who = "Crew"
				elif role == "angler":
					who = "Angler"
				elif role == "bartender":
					who = "Barkeeper"
				elif role == "club_guest":
					who = "Clubgast"
				elif role == "guard":
					who = "Wache"
				hud.call("show_toast", "%s: „%s“" % [who, translation], 3.0)
	return {
		"action": action,
		"mood": mood,
		"briefing": briefing,
		"spoken": spoken,
		"translation": translation,
	}
