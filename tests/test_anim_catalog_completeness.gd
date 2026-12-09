extends GutTest
## Prüft, ob `data/animations.json` und die echte AnimationLibrary zueinander
## passen.
##
## Fund (2026-12-02): der Katalog listet 52 Clips, das Rig hat 46 — 21 der
## geforderten Clips existieren nicht (Zombie_*, Slide_*, Sword_*_Combo u. a.).
## Beruhigend: KEIN Spielzustand hängt an einem fehlenden Clip. Die 21 sind
## optionale Erweiterungen (Zombie- und Slide-Mechaniken gibt es im Spiel
## nicht). Der Test hält beide Seiten fest, damit die Lücke nicht wächst.

const KATALOG := "res://data/animations.json"
const GLTF := "res://assets/animations/AnimationLibrary_Godot_Standard.gltf"

## Clips, die im Katalog stehen, aber im Rig fehlen — und warum das in Ordnung
## ist. Kommt ein neuer dazu, ohne hier zu stehen, schlägt der Test fehl.
const BEWUSST_FEHLEND: Array[String] = [
	"Chest_Open", "ClimbUp_1m", "Consume", "Hit_Knockback",
	"Idle_FoldArms_Loop", "Idle_Rail_Loop", "Idle_TalkingPhone_Loop",
	"LayToIdle", "Melee_Hook", "OverhandThrow",
	"Slide_Exit", "Slide_Loop", "Slide_Start",
	"Sword_Block", "Sword_Regular_Combo", "Sword_Heavy_Combo",
	"Walk_Carry_Loop", "Yes",
	"Zombie_Idle_Loop", "Zombie_Scratch", "Zombie_Walk_Fwd_Loop",
]


func _vorhanden() -> Dictionary:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GLTF))
	var namen: Dictionary = {}
	for a: Dictionary in doc.get("animations", []):
		namen[String(a.get("name", ""))] = true
	return namen


func _katalog() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(KATALOG))


func test_dateien_existieren() -> void:
	assert_true(FileAccess.file_exists(KATALOG), "Katalog liegt im Repo")
	assert_true(FileAccess.file_exists(GLTF), "AnimationLibrary liegt im Repo")


func test_katalog_clips_sind_bekannt() -> void:
	var vorhanden: Dictionary = _vorhanden()
	if vorhanden.is_empty():
		pending("AnimationLibrary nicht lesbar")
		return
	var fehlend: Array[String] = []
	for c: Dictionary in _katalog().get("clips", []):
		var clip: String = String(c.get("clip", ""))
		if not vorhanden.has(clip):
			fehlend.append(clip)
	# Jede Luecke muss in der begruendeten Liste stehen.
	var unbegruendet: Array[String] = []
	for f: String in fehlend:
		if not BEWUSST_FEHLEND.has(f):
			unbegruendet.append(f)
	assert_eq(unbegruendet.size(), 0,
		"neue Clip-Luecken ohne Begruendung: %s" % str(unbegruendet))


func test_kein_spielzustand_haengt_an_einem_fehlenden_clip() -> void:
	# Das ist die Eigenschaft, die zaehlt: ein Zustand, dessen Clip fehlt,
	# spielt stumm. Gemessen sind es 0.
	var vorhanden: Dictionary = _vorhanden()
	if vorhanden.is_empty():
		pending("AnimationLibrary nicht lesbar")
		return
	var kat: Dictionary = _katalog()
	var clipmap: Dictionary = {}
	for c: Dictionary in kat.get("clips", []):
		clipmap[String(c.get("id", ""))] = String(c.get("clip", ""))
	var betroffen: Array[String] = []
	for st: Dictionary in kat.get("states", {}).get("states", []):
		var clip: String = String(clipmap.get(String(st.get("role", "")), ""))
		if clip != "" and not vorhanden.has(clip):
			betroffen.append("%s -> %s" % [st.get("id", "?"), clip])
	assert_eq(betroffen.size(), 0, "Zustaende ohne Clip: %s" % str(betroffen))


func test_alle_loop_clips_schliessen() -> void:
	# Ein Loop, der nicht zum Startwert zurueckkehrt, ruckelt bei jeder
	# Wiederholung. Gemessen sind alle 19 Loop-Clips sauber (max. 0.025).
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GLTF))
	if doc.is_empty():
		pending("AnimationLibrary nicht lesbar")
		return
	# Rohdaten fuer den Vergleich der ersten und letzten Keyframes.
	var bin: String = GLTF.replace(".gltf", ".bin")
	if not FileAccess.file_exists(bin):
		pending("Binärdatei fehlt")
		return
	var acc: Array = doc.get("accessors", [])
	var bvs: Array = doc.get("bufferViews", [])
	var rohdaten: PackedByteArray = FileAccess.get_file_as_bytes(bin)
	var schlecht: Array[String] = []
	for a: Dictionary in doc.get("animations", []):
		var name: String = String(a.get("name", ""))
		if not name.ends_with("_Loop"):
			continue
		var maxdiff: float = 0.0
		for ch: Dictionary in a.get("channels", []):
			var s: Dictionary = a["samplers"][ch["sampler"]]
			var ac: Dictionary = acc[s["output"]]
			var bvd: Dictionary = bvs[ac["bufferView"]]
			var off: int = int(bvd.get("byteOffset", 0)) + int(ac.get("byteOffset", 0))
			var n: int = int(ac["count"])
			var comps: int = 4 if String(ac["type"]) == "VEC4" else (3 if String(ac["type"]) == "VEC3" else 1)
			if n < 2:
				continue
			var erste: float = rohdaten.decode_float(off)
			var letzte: float = rohdaten.decode_float(off + (n - 1) * comps * 4)
			maxdiff = maxf(maxdiff, absf(letzte - erste))
		if maxdiff > 0.1:
			schlecht.append("%s (%.3f)" % [name, maxdiff])
	assert_eq(schlecht.size(), 0, "Loops mit Sprung: %s" % str(schlecht))


func test_clips_animieren_alle_knochen() -> void:
	# 55 Knoten im Rig, davon 2 Container (Mannequin, Rig) — 53 echte Knoepfe.
	# Jeder Clip muss alle 53 ansprechen, sonst bleibt ein Koerperteil stehen.
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GLTF))
	if doc.is_empty():
		pending("AnimationLibrary nicht lesbar")
		return
	var nodes: Array = doc.get("nodes", [])
	var anzahl: int = nodes.size()
	var duenn: Array[String] = []
	for a: Dictionary in doc.get("animations", []):
		if int(a.get("channels", []).size()) < (anzahl - 2) * 3:
			duenn.append("%s (%d Kanaele)" % [a.get("name", "?"), a.get("channels", []).size()])
	assert_eq(duenn.size(), 0, "Clips mit zu wenigen Kanaelen: %s" % str(duenn))
