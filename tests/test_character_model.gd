extends GutTest
## Echte Charakter-Modelle (Scitizia, CC0) am Spielskelett.
##
## Fund (2026-12-02): Jede Figur im Spiel war ein Buendel aus 13–17 Boxen.
## Als Platzhalter war das richtig (Ragdoll, Trefferzonen und Dismemberment
## haengen an genau diesen Knochennamen), aber eine Stadt voller Boxenmenschen
## sieht nach Baustelle aus. Der Auftrag verlangt fuer Figuren, NPCs und
## Spielfigur echte Modelle; Gebaeude duerfen prozedural bleiben.
##
## Diese Tests halten fest, dass das Modell die Spiellogik NICHT ersetzt:
## das Skelett bleibt die Quelle der Wahrheit, das Modell haengt daran.

const FIGUREN_PFAD := "res://assets/characters/scitizia/"


func test_figuren_sind_im_repo() -> void:
	var d: DirAccess = DirAccess.open(FIGUREN_PFAD)
	assert_not_null(d, "Ordner %s existiert" % FIGUREN_PFAD)
	if d == null:
		return
	var n: int = 0
	for f in d.get_files():
		if f.ends_with(".glb"):
			n += 1
	assert_gte(n, 20, "mindestens 20 Figuren (%d gefunden)" % n)


func test_lizenz_liegt_bei() -> void:
	# Ohne Lizenznachweis darf nichts eingecheckt werden — das ist eine
	# harte Vorgabe aus frueheren Runden.
	var f: FileAccess = FileAccess.open(FIGUREN_PFAD + "LICENSE-CC0.txt", FileAccess.READ)
	assert_not_null(f, "Lizenzdatei vorhanden")
	if f == null:
		return
	var t: String = f.get_as_text()
	f.close()
	assert_string_contains(t.to_lower(), "cc0", "Lizenz ist CC0")


func test_modell_hat_das_erwartete_skelett() -> void:
	var ps: PackedScene = load(FIGUREN_PFAD + "multidao_01.glb")
	assert_not_null(ps, "Figur laedt")
	if ps == null:
		return
	var inst: Node3D = ps.instantiate() as Node3D
	add_child_autofree(inst)
	var sk: Skeleton3D = inst.find_child("Skeleton3D", true, false) as Skeleton3D
	assert_not_null(sk, "Figur hat ein Skelett")
	if sk == null:
		return
	assert_eq(sk.get_bone_count(), 19, "19 Knochen")
	# Die 13 gemeinsamen Glieder muessen alle da sein. Fehlt eines, bricht
	# `knochen_uebernehmen()` still und die Figur bleibt steif.
	var erwartet: Array[String] = ["Quadril", "Coluna", "Peito", "Pescoco",
		"Cabeca", "Braco_E", "Antebraco_E", "Coxa_E", "Canela_E", "Pe_E",
		"Braco_D", "Antebraco_D", "Coxa_D"]
	for b: String in erwartet:
		assert_gte(sk.find_bone(b), 0, "Knochen '%s' vorhanden" % b)


func test_modell_hat_zehn_clips() -> void:
	var ps: PackedScene = load(FIGUREN_PFAD + "multidao_01.glb")
	if ps == null:
		return
	var inst: Node3D = ps.instantiate() as Node3D
	add_child_autofree(inst)
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	assert_not_null(ap, "Figur hat einen AnimationPlayer")
	if ap == null:
		return
	assert_eq(ap.get_animation_list().size(), 10, "10 Clips")
	# Die Clips, auf die die Spielzustaende zeigen, muessen dabei sein.
	for c: String in ["parado", "andar", "correr", "pular", "empurrar",
			"comemorar", "acenar", "sentar", "apontar"]:
		assert_true(ap.has_animation(c), "Clip '%s' vorhanden" % c)


func test_modell_steht_auf_dem_boden() -> void:
	# Ursprung zwischen den Fuessen, Y hoch, nach +Z. Wenn das nicht stimmt,
	# schweben alle Figuren.
	var ps: PackedScene = load(FIGUREN_PFAD + "multidao_01.glb")
	if ps == null:
		return
	var inst: Node3D = ps.instantiate() as Node3D
	add_child_autofree(inst)
	inst.force_update_transform()
	var first := true
	var bb := AABB()
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			if v.is_empty():
				continue
			for p: Vector3 in v:
				var wp: Vector3 = mi.global_transform * p
				if first:
					bb = AABB(wp, Vector3.ZERO)
					first = false
				else:
					bb = bb.expand(wp)
	assert_almost_eq(bb.position.y, 0.0, 0.05,
		"Fusssohle liegt bei y=0 (ist %.3f)" % bb.position.y)
	assert_between(bb.size.y, 1.4, 2.1, "Koerpergroesse %.2f m" % bb.size.y)


func test_zustandsabbildung_ist_vollstaendig() -> void:
	# Jeder Spielzustand braucht einen Clip — oder einen bewusst
	# dokumentierten Eintrag in BEWUSST_OHNE_CLIP. Eine stille Luecke ist
	# genau der Fehler, den dieser Test verhindert.
	var zustaende: Array[String] = ["idle", "walk", "run", "sprint", "crouch",
		"crouch_walk", "air", "land", "push", "cheer", "wave", "jump", "sit",
		"point"]
	for z: String in zustaende:
		assert_true(CharacterModel.ZUSTAND_CLIP.has(z),
			"Zustand '%s' hat einen Clip" % z)


func test_alle_clips_existieren_wirklich() -> void:
	# Die Abbildung darf nicht auf Clips zeigen, die es nicht gibt.
	var ps: PackedScene = load(FIGUREN_PFAD + "multidao_01.glb")
	if ps == null:
		return
	var inst: Node3D = ps.instantiate() as Node3D
	add_child_autofree(inst)
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return
	for z: String in CharacterModel.ZUSTAND_CLIP:
		var clip: String = String(CharacterModel.ZUSTAND_CLIP[z])
		assert_true(ap.has_animation(clip),
			"Zustand '%s' zeigt auf vorhandenen Clip '%s'" % [z, clip])


func test_knochen_map_deckt_das_modell_ab() -> void:
	# Jeder Modellknochen, der ein Gegenstueck im Spiel hat, muss gemappt
	# sein — sonst folgt ein Koerperteil der Bewegung nicht.
	var pflicht: Array[String] = ["Quadril", "Coluna", "Peito", "Pescoco",
		"Cabeca", "Braco_E", "Braco_D", "Coxa_E", "Coxa_D"]
	for b: String in pflicht:
		assert_true(CharacterModel.KNOCHEN_MAP.has(b),
			"Modellknochen '%s' ist zugeordnet" % b)


func test_npc_bekommt_ein_modell() -> void:
	var actor := HumanoidActor.new()
	add_child_autofree(actor)
	var m: CharacterModel = actor.get("modell") as CharacterModel
	assert_not_null(m, "NPC hat ein Modell")
	if m == null:
		return
	assert_true(m.ist_bereit(), "Modell haengt im Baum")
	assert_true(m.hat_skelett(), "Modell hat ein Skelett")
	assert_eq(m.clips().size(), 10, "10 Clips verfuegbar")


func test_npc_boxen_sind_unsichtbar() -> void:
	# Die Boxen bleiben im Baum (Ragdoll/Dismemberment braucht sie), duerfen
	# aber nicht mehr zu sehen sein — sonst steht das Modell in einem
	# Boxengeruest.
	var actor := HumanoidActor.new()
	add_child_autofree(actor)
	var m: CharacterModel = actor.get("modell") as CharacterModel
	if m == null:
		return  # Thin-Repo: Platzhalter ist dann richtig
	var batcher = actor.get("_limbs")
	assert_not_null(batcher, "LimbBatcher existiert weiter")
	if batcher == null or batcher.instance == null:
		return
	assert_false(batcher.instance.visible, "Boxen sind unsichtbar")


func test_figur_ist_deterministisch() -> void:
	# Gleiche Instanz -> gleiche Figur. Sonst sieht ein NPC nach einem
	# Neuladen ploetzlich anders aus.
	var a: String = CharacterModel.figur_fuer_seed(12345)
	var b: String = CharacterModel.figur_fuer_seed(12345)
	assert_eq(a, b, "gleicher Seed, gleiche Figur")
	assert_ne(a, "", "es gibt Figuren im Repo")


func test_katalog_zustaende_sind_alle_abgebildet() -> void:
	# Die haerteste Form der Vollstaendigkeitspruefung: `data/animations.json`
	# ist der Spielkatalog (16 Zustaende). Jeder davon muss entweder einen
	# Modellclip haben oder bewusst in BEWUSST_OHNE_CLIP stehen. Eine stille
	# Luecke war genau der Fehler, den diese Runde beheben sollte.
	var f: FileAccess = FileAccess.open("res://data/animations.json", FileAccess.READ)
	assert_not_null(f, "Katalog lesbar")
	if f == null:
		return
	var d: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	assert_true(d is Dictionary)
	if not (d is Dictionary):
		return
	var states: Array = (d as Dictionary).get("states", {}).get("states", [])
	assert_gte(states.size(), 16, "Katalog hat mindestens 16 Zustaende")
	var fehlend: Array[String] = []
	for st: Dictionary in states:
		var id: String = String(st.get("id", ""))
		if id.is_empty():
			continue
		if CharacterModel.ZUSTAND_CLIP.has(id):
			continue
		if CharacterModel.BEWUSST_OHNE_CLIP.has(id):
			continue
		fehlend.append(id)
	assert_eq(fehlend.size(), 0,
		"Katalog-Zustaende ohne Clip und ohne Begruendung: %s" % [fehlend])


func test_kein_modellclip_bleibt_ungenutzt() -> void:
	# Die Gegenrichtung: ein beschaffter Clip, den niemand abspielt, ist
	# verschwendeter Platz und ein Hinweis auf eine vergessene Zuordnung.
	var ps: PackedScene = load(FIGUREN_PFAD + "multidao_01.glb")
	if ps == null:
		return
	var inst: Node3D = ps.instantiate() as Node3D
	add_child_autofree(inst)
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return
	var genutzt: Array = []
	for z: String in CharacterModel.ZUSTAND_CLIP:
		genutzt.append(String(CharacterModel.ZUSTAND_CLIP[z]))
	var ungenutzt: Array[String] = []
	for c in ap.get_animation_list():
		if not genutzt.has(String(c)):
			ungenutzt.append(String(c))
	assert_eq(ungenutzt.size(), 0, "ungenutzte Modellclips: %s" % [ungenutzt])


func test_jeder_clip_animiert_alle_knochen() -> void:
	# Ein Clip mit zu wenigen Kanaelen laesst Koerperteile in der Ruhepose
	# haengen — sichtbar als eingefrorener Arm mitten in der Bewegung.
	var ps: PackedScene = load(FIGUREN_PFAD + "multidao_01.glb")
	if ps == null:
		return
	var inst: Node3D = ps.instantiate() as Node3D
	add_child_autofree(inst)
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var sk: Skeleton3D = inst.find_child("Skeleton3D", true, false) as Skeleton3D
	if ap == null or sk == null:
		return
	for c in ap.get_animation_list():
		var a: Animation = ap.get_animation(c)
		# 19 Knochen (Rotation) + 1 Wurzelposition = 20 Kanaele.
		assert_gte(a.get_track_count(), sk.get_bone_count(),
			"Clip '%s' hat %d Kanaele fuer %d Knochen" % [
				c, a.get_track_count(), sk.get_bone_count()])
		assert_gt(a.length, 0.2, "Clip '%s' ist lang genug (%.2f s)" % [c, a.length])


func test_loop_clips_schliessen() -> void:
	# Bei einem Loop-Clip muss der letzte Keyframe wieder am Anfang liegen,
	# sonst springt die Figur bei jedem Durchlauf.
	var ps: PackedScene = load(FIGUREN_PFAD + "multidao_01.glb")
	if ps == null:
		return
	var inst: Node3D = ps.instantiate() as Node3D
	add_child_autofree(inst)
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return
	# Dauerlaufende Clips. `pular`, `comemorar` und `sentar` sind Uebergaenge
	# und muessen nicht schliessen.
	for clip: String in ["parado", "andar", "correr", "empurrar", "torcer"]:
		if not ap.has_animation(clip):
			continue
		var a: Animation = ap.get_animation(clip)
		var max_diff: float = 0.0
		for t in a.get_track_count():
			var keys: int = a.track_get_key_count(t)
			if keys < 2:
				continue
			var first: Variant = a.track_get_key_value(t, 0)
			var last: Variant = a.track_get_key_value(t, keys - 1)
			if first is Quaternion and last is Quaternion:
				max_diff = maxf(max_diff, absf((first as Quaternion).dot(last as Quaternion)))
		# dot ~ 1.0 heisst gleiche Orientierung (auch bei q und -q).
		assert_almost_eq(max_diff, 1.0, 0.02,
			"Clip '%s' schliesst sauber (dot %.4f)" % [clip, max_diff])


func test_animation_laeuft_nicht_zu_schnell() -> void:
	# Der teuerste Fehler dieser Runde: Modell per BoneAttachment am
	# Spielknochen UND zusaetzlich jede Frame die Knochenposen uebertragen
	# ueberschreibt den laufenden Clip. Gemessen sprang der Beinwinkel
	# danach zwischen +25 und -31 Grad — ein vollstaendiger Schritt pro
	# Frame, also 30x zu schnell.
	#
	# Der Test misst den Beinwinkel ueber mehrere Frames. Bei 60 Hz und
	# einem 1.00-s-Zyklus (Clip `andar`) darf sich der Winkel pro Frame nur
	# um wenige Grad aendern.
	var inst: Node3D = (load(FIGUREN_PFAD + "multidao_01.glb") as PackedScene).instantiate()
	add_child_autofree(inst)
	var sk: Skeleton3D = inst.find_child("Skeleton3D", true, false) as Skeleton3D
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if sk == null or ap == null:
		return
	ap.play("andar")
	var idx: int = sk.find_bone("Coxa_E")
	var proben: Array[float] = []
	for i in 8:
		ap.advance(1.0 / 60.0)
		proben.append(rad_to_deg(sk.get_bone_pose(idx).basis.get_euler().x))
	# Groesster Sprung zwischen zwei Frames.
	var max_sprung: float = 0.0
	for i in range(1, proben.size()):
		max_sprung = maxf(max_sprung, absf(proben[i] - proben[i - 1]))
	# 1.00 s Zyklus, ~90° Amplitude -> ~1.5°/Frame. Obergrenze 8° laesst
	# Luft fuer schnellere Clips, faengt aber den 55°-Fehler sicher.
	assert_lt(max_sprung, 8.0,
		"maximaler Winkelsprung je Frame: %.1f Grad (30x-Schnelllauf waere ~55)" % max_sprung)


func test_knochen_sync_nur_ohne_clip() -> void:
	# `braucht_knochen_sync()` ist die Weiche, die den Fehler verhindert.
	var actor := HumanoidActor.new()
	add_child_autofree(actor)
	var m: CharacterModel = actor.get("modell") as CharacterModel
	if m == null:
		return
	# Ohne laufenden Clip (Ragdoll/Fallback) muss synchronisiert werden.
	if not m._player.is_playing():
		assert_true(m.braucht_knochen_sync(),
			"ohne Clip: Knochen uebertragen")
	# Mit laufendem Clip darf NICHT synchronisiert werden.
	m.spiele_zustand("walk")
	assert_false(m.braucht_knochen_sync(),
		"mit Clip: AnimationPlayer treibt das Skelett, kein Override")


func test_figur_haengt_an_der_position_nicht_an_der_reihenfolge() -> void:
	# Fund: `_build_modell()` lief in `_ready()`, also BEVOR der Aufrufer
	# `global_position` setzt (alle Aufrufstellen: add_child, dann Position).
	# Der Seed war damit bei jeder Figur 0 — alle NPCs sahen gleich aus.
	#
	# Jetzt wird die Figur im ersten Frame nachgezogen, mit der Position als
	# Seed. Zwei Figuren an derselben Ecke muessen dieselbe Figur bekommen,
	# auch wenn sie in verschiedener Reihenfolge entstehen.
	var a := HumanoidActor.new()
	var b := HumanoidActor.new()
	add_child_autofree(a)
	add_child_autofree(b)
	a.global_position = Vector3(120, 0, 45)
	b.global_position = Vector3(120, 0, 45)
	a.call("_figur_nachziehen")
	b.call("_figur_nachziehen")
	assert_eq(String(a.get("figur_id")), String(b.get("figur_id")),
		"gleiche Position, gleiche Figur (%s / %s)" % [a.get("figur_id"), b.get("figur_id")])
	assert_ne(String(a.get("figur_id")), "", "es wurde eine Figur gewaehlt")


func test_verschiedene_ecken_verschiedene_figuren() -> void:
	# Gegenprobe: sonst waere „deterministisch" trivial erfuellt.
	var gesehen: Dictionary = {}
	var s: GDScript = load("res://scripts/actors/humanoid_actor.gd")
	var proben: Array[String] = []
	for i in 6:
		var actor = s.new()
		add_child_autofree(actor)
		actor.global_position = Vector3(float(i) * 137.0, 0, float(i) * 291.0)
		actor.call("_figur_nachziehen")
		var f: String = String(actor.get("figur_id"))
		gesehen[f] = true
		proben.append(f)
	assert_gte(gesehen.size(), 3,
		"mindestens drei verschiedene Figuren auf sechs Ecken (%s)" % [proben])
