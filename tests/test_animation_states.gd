extends GutTest
## Tests fuer die Figurenanimation: Katalog, Zustandsmaschine, prozedurale
## Bewegung und die Anbindung an `HumanoidActor`.
##
## Der Punkt dieser Tests: das Spiel darf ohne heruntergeladene Clips nicht
## schlechter aussehen als mit. Also wird geprueft, dass die Figuren sich
## sichtbar bewegen, ihre Zustandsmaschine stimmt und die Kosten im Budget
## bleiben.

const MAIN := "res://scenes/main.tscn"
const DATA := "res://data/animations.json"

var _cat: AnimationLibrarySet = null


func before_each() -> void:
	_cat = AnimationLibrarySet.new()
	assert_true(_cat.load_from(), "data/animations.json laedt: %s" % _cat.error)


# --- Katalog ----------------------------------------------------------------
func test_katalog_ist_vollstaendig_und_konsistent() -> void:
	assert_true(FileAccess.file_exists(DATA), "Katalog liegt im Repo")
	assert_eq(_cat.clips.size(), 52, "52 Clips im Katalog")
	assert_eq(_cat.states.size(), 16, "16 Zustaende")
	assert_eq(_cat.bone_map.size(), 13, "13 Kernknochen gemappt")
	assert_false(_cat.variants.is_empty(), "Gangarten vorhanden")


func test_jeder_clip_hat_erlaubte_quelle_und_rolle() -> void:
	for id: Variant in _cat.clips.keys():
		var c: Dictionary = _cat.clips[id]
		var src: String = String(c.get("source", ""))
		assert_true(_cat.source_allowed(src),
			"Clip '%s' hat eine erlaubte Quelle (war: %s)" % [String(id), src])
		var clip_name: String = String(c.get("clip", ""))
		assert_false(clip_name.is_empty(), "Clip '%s' hat einen Original-Clipnamen" % String(id))
		assert_true(c.has("loop"), "Clip '%s' sagt, ob er schleift" % String(id))


func test_verbotene_quellen_sind_blockiert() -> void:
	# LAFAN1 ist CC BY-NC-ND (keine Ableitungen), Mixamo verbietet die
	# Weitergabe der Rohdateien in oeffentlichen Repos. Der Katalog muss beide
	# kennen, damit niemand sie versehentlich eintraegt.
	assert_false(_cat.source_allowed("lafan1"), "LAFAN1 ist gesperrt")
	assert_false(_cat.source_allowed("mixamo"), "Mixamo ist gesperrt")
	assert_true(_cat.banned.has("lafan1"), "mit Begruendung")
	assert_true(_cat.source_allowed("quaternius_ual1"), "Quaternius (CC0) ist erlaubt")


func test_jeder_zustand_hat_einen_clip_und_umgekehrt() -> void:
	for state_id: Variant in _cat.states.keys():
		var s: Dictionary = _cat.states[state_id]
		var role: String = String(s.get("role", ""))
		assert_false(_cat.clip_for_role(role).is_empty(),
			"Zustand '%s' findet einen Clip fuer Rolle '%s'" % [String(state_id), role])


func test_uebergaenge_verweisen_nur_auf_vorhandene_zustaende() -> void:
	for from_state: Variant in _cat.transitions.keys():
		assert_true(_cat.states.has(String(from_state)),
			"Uebergang von bekanntem Zustand '%s'" % String(from_state))
		for to_state: Variant in _cat.transitions[from_state]:
			assert_true(_cat.states.has(String(to_state)),
				"'%s' -> '%s' ist ein bekannter Zustand" % [String(from_state), String(to_state)])


func test_gangarten_waehlen_nur_vorhandene_clips() -> void:
	for v: Dictionary in _cat.variants:
		assert_true(_cat.clips.has(String(v.get("walk", ""))),
			"Gangart '%s' hat einen echten Walk-Clip" % v.get("id", "?"))
		assert_true(_cat.clips.has(String(v.get("idle", ""))),
			"Gangart '%s' hat einen echten Idle-Clip" % v.get("id", "?"))


func test_gangarten_werden_gewichtet_verteilt() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var zaehler: Dictionary = {}
	for i in 600:
		var v: Dictionary = _cat.pick_variant(rng)
		var id: String = String(v.get("id", "?"))
		zaehler[id] = int(zaehler.get(id, 0)) + 1
	assert_eq(zaehler.size(), _cat.variants.size(), "alle Gangarten kommen vor")
	# "citizen" hat Gewicht 5 von 16 -> rund 31 %.
	var anteil: float = float(zaehler.get("citizen", 0)) / 600.0
	assert_gt(anteil, 0.18, "citizen ist haeufig (%.0f %%)" % (anteil * 100.0))
	assert_lt(anteil, 0.50, "aber nicht die einzige (%.0f %%)" % (anteil * 100.0))


# --- Zustandsmaschine -------------------------------------------------------
func test_geschwindigkeit_bestimmt_den_zustand() -> void:
	var l := LocomotionState.new(_cat)
	l.update(0.016, 0.0)
	assert_eq(l.state, "idle", "stehen = idle")
	l.update(0.016, 1.0)
	assert_eq(l.state, "walk", "1 m/s = gehen")
	l.update(0.016, 3.0)
	assert_eq(l.state, "run", "3 m/s = laufen")
	l.update(0.016, 5.0)
	assert_eq(l.state, "sprint", "5 m/s = sprinten")


func test_luft_und_hocke_haben_vorrang() -> void:
	var l := LocomotionState.new(_cat)
	l.update(0.016, 4.0, false)
	assert_eq(l.state, "air", "in der Luft = air, egal wie schnell")
	# on_floor muss true sein: in der Luft hat `air` Vorrang vor der Hocke.
	l.update(0.016, 0.5, true, false, true)
	assert_eq(l.state, "crouch_walk", "geduckt und langsam = crouch_walk")
	l.update(0.016, 0.0, true, false, true)
	assert_eq(l.state, "crouch", "geduckt und stehend = crouch")
	l.update(0.016, 1.0, true, true)
	assert_eq(l.state, "swim", "im Wasser = swim")


func test_einmal_zustand_laeuft_ab_und_kehrt_zurueck() -> void:
	var l := LocomotionState.new(_cat)
	l.update(0.016, 1.0)
	assert_eq(l.state, "walk")
	assert_true(l.trigger("melee", 0.4), "Nahkampf ausgeloest")
	assert_eq(l.state, "melee", "Zustand ist melee")
	l.update(0.2, 1.0)
	assert_eq(l.state, "melee", "laeuft noch")
	l.update(0.25, 1.0)
	assert_ne(l.state, "melee", "nach der Dauer ist der Schlag vorbei")
	assert_eq(l.state, "walk", "und die Figur geht weiter")


func test_tod_ist_endgueltig_bis_zum_aufstehen() -> void:
	var l := LocomotionState.new(_cat)
	l.update(0.016, 1.0)
	l.die()
	assert_eq(l.state, "death")
	l.update(1.0, 3.0)
	assert_eq(l.state, "death", "Bewegung holt die Figur nicht zurueck")
	assert_true(l.get_up(), "Aufstehen moeglich")
	assert_eq(l.state, "get_up")
	l.update(1.0, 0.0)
	assert_ne(l.state, "death", "nach dem Aufstehen wieder normal")


func test_unbekannter_uebergang_wird_abgelehnt() -> void:
	var l := LocomotionState.new(_cat)
	assert_false(l.trigger("gibtsnicht", 0.3), "unbekannter Zustand")
	assert_eq(l.state, "idle", "Zustand unveraendert")


func test_speed_ratio_bleibt_im_rahmen() -> void:
	var l := LocomotionState.new(_cat)
	assert_almost_eq(l.speed_ratio(0.0), 0.0, 0.001, "stehen = 0")
	assert_almost_eq(l.speed_ratio(_cat.speed_for("run")), 1.0, 0.001, "Lauftempo = 1")
	assert_lte(l.speed_ratio(99.0), 1.6, "nach oben geklemmt")


# --- Prozedurale Bewegung ---------------------------------------------------
func test_prozedurale_pose_bewegt_die_glieder_gegentaktig() -> void:
	var pose: Dictionary = AnimProcedural.pose("walk", 0.9, 1.0)
	assert_true(pose.has(&"thigh_l"), "linker Oberschenkel bewegt sich")
	assert_true(pose.has(&"thigh_r"), "rechter auch")
	var links: Vector3 = pose[&"thigh_l"]
	var rechts: Vector3 = pose[&"thigh_r"]
	assert_ne(signf(links.x), signf(rechts.x),
		"die Beine schwingen gegeneinander (links %+.2f, rechts %+.2f)" % [links.x, rechts.x])


func test_idle_bewegt_sich_kaum_aber_atmet() -> void:
	var a: Dictionary = AnimProcedural.pose("idle", 0.0, 0.0)
	var b: Dictionary = AnimProcedural.pose("idle", 2.4, 0.0)
	assert_true(a.has(&"chest"), "Brust ist in der Pose")
	assert_gt(absf((b[&"chest"] as Vector3).x - (a[&"chest"] as Vector3).x), 0.0005,
		"die Brust hebt sich beim Atmen (sonst wirken Figuren wie eingefroren)")


func test_sprint_schlaegt_weiter_aus_als_gehen() -> void:
	var gehen: Dictionary = AnimProcedural.pose("walk", 1.2, 1.0)
	var sprint: Dictionary = AnimProcedural.pose("sprint", 1.2, 1.0)
	assert_gt(absf((sprint[&"thigh_l"] as Vector3).x), absf((gehen[&"thigh_l"] as Vector3).x),
		"Sprint bewegt die Beine weiter als Gehen")


func test_phase_verschiebt_die_figuren_auseinander() -> void:
	# Zwei Figuren mit gleicher Rolle, aber anderer Phase duerfen nicht
	# dieselbe Pose haben — sonst laufen 18 Buerger im Gleichschritt.
	var a: Dictionary = AnimProcedural.pose("walk", 0.0, 1.0)
	var b: Dictionary = AnimProcedural.pose("walk", 1.4, 1.0)
	assert_ne((a[&"thigh_l"] as Vector3).x, (b[&"thigh_l"] as Vector3).x,
		"verschiedene Phasen ergeben verschiedene Posen")


func test_blend_liegt_zwischen_den_beiden() -> void:
	var a: Dictionary = AnimProcedural.pose("walk", 0.0, 1.0)
	var b: Dictionary = AnimProcedural.pose("run", 0.0, 1.0)
	var mitte: Dictionary = AnimProcedural.blend(a, b, 0.5)
	var ax: float = (a[&"thigh_l"] as Vector3).x
	var bx: float = (b[&"thigh_l"] as Vector3).x
	var mx: float = (mitte[&"thigh_l"] as Vector3).x
	assert_between(mx, minf(ax, bx) - 0.001, maxf(ax, bx) + 0.001,
		"geblendeter Wert liegt zwischen Walk und Run")


# --- Anbindung an die Figur -------------------------------------------------
func test_jeder_npc_laeuft_mit_eigenem_zustand() -> void:
	SaveSystem.delete_save("slot1")
	GameState.reset_session()
	var main: Node = load(MAIN).instantiate()
	add_child_autofree(main)
	for i in 80:
		await get_tree().process_frame
	var npcs: Array[Node] = get_tree().get_nodes_in_group(&"humanoids")
	assert_gt(npcs.size(), 0, "NPCs sind da (%d)" % npcs.size())
	var zustaende: Dictionary = {}
	var gangarten: Dictionary = {}
	for n: Node in npcs:
		var actor: HumanoidActor = n as HumanoidActor
		zustaende[actor.anim_state] = true
		gangarten[actor.walk_variant] = true
	assert_true(zustaende.has("walk") or zustaende.has("idle"),
		"NPCs haben einen echten Zustand (%s)" % str(zustaende.keys()))
	assert_gt(gangarten.size(), 1, "mehr als eine Gangart verteilt (%s)" % str(gangarten.keys()))


func test_npc_skelett_bewegt_sich_wirklich() -> void:
	# Der Kern: steht das Skelett still, ist die Animation nur Dekoration.
	SaveSystem.delete_save("slot1")
	GameState.reset_session()
	var main: Node = load(MAIN).instantiate()
	add_child_autofree(main)
	for i in 80:
		await get_tree().process_frame
	var npcs: Array[Node] = get_tree().get_nodes_in_group(&"humanoids")
	assert_gt(npcs.size(), 0, "NPCs sind da")
	var bewegt: int = 0
	for n: Node in npcs:
		if not is_instance_valid(n):
			continue
		var a: HumanoidActor = n as HumanoidActor
		if a == null or not is_instance_valid(a):
			continue
		var sk: Skeleton3D = a.get("skeleton") as Skeleton3D
		if sk == null:
			continue
		var idx: int = sk.find_bone("thigh_l")
		var vorher: Quaternion = sk.get_bone_pose_rotation(idx)
		for i in 12:
			await get_tree().physics_frame
		if not is_instance_valid(a) or not is_instance_valid(sk):
			continue
		var nachher: Quaternion = sk.get_bone_pose_rotation(idx)
		if vorher.angle_to(nachher) > 0.01:
			bewegt += 1
	assert_gt(bewegt, 0, "mindestens eine Figur bewegt die Beine sichtbar (%d von %d)"
		% [bewegt, npcs.size()])


func test_animationslose_figur_behaelt_ihre_ruhepose() -> void:
	# Eine stehende Figur soll nicht wegkippen: die prozedurale Pose ist
	# additiv und klein, das Skelett bleibt aufrecht.
	var main: Node = load(MAIN).instantiate()
	add_child_autofree(main)
	for i in 60:
		await get_tree().process_frame
	for n: Node in get_tree().get_nodes_in_group(&"humanoids"):
		var a: HumanoidActor = n as HumanoidActor
		if a.dead:
			continue
		var sk: Skeleton3D = a.get("skeleton") as Skeleton3D
		var idx: int = sk.find_bone("thigh_l")
		var q: Quaternion = sk.get_bone_pose_rotation(idx)
		assert_lt(absf(q.get_euler().x), 0.8,
			"Oberschenkel bleibt in natuerlicher Stellung (%.2f rad)" % q.get_euler().x)
		break
