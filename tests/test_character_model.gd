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
