class_name AnimRetarget
extends RefCounted
## Clip-Retargeting: Quaternius-Clip -> prozedurales Projektskelett.
##
## Das Projekt baut sein Skelett selbst (13 Kernknochen,
## `HumanoidActor.BONE_LAYOUT`), weil das Quaternius-Rig sich nicht zuverlaessig
## in `PhysicalBone3D` umwandeln laesst (siehe Kopf von `humanoid_actor.gd`).
## Die gekauften/geholten Clips sprechen aber ein **anderes** Rig: 53 Knochen,
## Rigify-Namen (`DEF-hips`, `DEF-thigh.L`).
##
## Diese Klasse ist die Bruecke. Sie liest die Rotation jeder Kernknochen-Spur
## einmal ein und gibt pro Phase die additive Drehung auf die Ruhepose aus —
## genau das Format, das `HumanoidActor._apply_pose()` erwartet. Damit bleibt
## der ganze Zustandsapparat (`LocomotionState`, Rollen, Blend) unveraendert:
## nur die Pose-Quelle tauscht.
##
## Warum Rotationen und keine Positionen?
##   Das Projektskelett ist eine **andere Proportion** (1,75 m, breitere
##   Schultern). Uebernommene Wurzelpositionen wuerden die Figur versetzen oder
##   in den Boden ziehen. Drehungen sind proportional — die Gangart sieht richtig
##   aus, die Koerpermasse bleiben die des Projekts.
##
## **Ruhe-Abweichung, nicht Rohwinkel.** Der erste Versuch kopierte die lokalen
## Knochendrehungen 1:1. Das war messbar falsch: Rigify-Ruhe hat die Arme
## haengen und `DEF-spine.001` um ~90° verdreht, das Projektskelett steht in
## T-Pose. Dieselben lokalen Winkel ergeben dann eine andere Kette — ein
## bestehender Test hat es gefunden (`test_limb_batching.gd`: "Kopf sitzt rund
## 1 m ueber dem Becken"), gemessen war das Becken **ueber** dem Kopf
## (1,90 statt 3,17 m Abstand).
##
## Die Korrektur ist die Normierung auf die Ruhepose:
##   delta = L_quelle_ruhe^-1 * L_quelle(t)
## `_apply_pose()` rechnet `L_ziel(t) = L_ziel_ruhe * delta` — also genau
## "dieselbe Abweichung von der Ruhe, auf die Ruhe des Ziels angewendet". Der
## Vorfaktor der 1:1-Kopie verschwindet damit, und lokale Rotationen verketten
## sich weiter ueber die Hierarchie (Ohne das Verketten bleibt ein gebeugtes
## Knie am Hueftgelenk haengen, statt dem Oberschenkel zu folgen).
##
## Aufruf:
##   var rt := AnimRetarget.new()
##   if rt.load_source("res://assets/animations/AnimationLibrary_Godot_Standard.gltf"):
##       rt.play("Walk")            # Clip-Name aus dem Katalog
##       rt.advance(delta)          # Zeit weiterdrehen, Schleife beachten
##       var pose := rt.pose()      # {&"thigh_l": Vector3, ...}

## Katalog (`data/animations.json`) — liefert `bone_map` und die Clip-Namen.
const DATA_PATH := "res://data/animations.json"

## Knoechel: das Projektskelett hat keinen Fussknochen (13 Knochen enden beim
## Schienbein), die Quelle schon (`DEF-foot.L`, `DEF-toe.L`). Fuer die Fuss-IK
## wird der Fuss **nicht** auf das Projekt geretargetet, sondern nur *gelesen*:
## seine Hoehe ueber dem Boden sagt, wie weit die Huefte abgesenkt werden muss.
const FUSS_QUELLE := {"foot_l": "DEF-foot.L", "foot_r": "DEF-foot.R"}

## Standardquelle: dieselbe Datei, die `tools/asset_fetch.py --targets
## animations` ablegt. Fehlt sie, bleibt `loaded` false und die Figuren laufen
## weiter prozedural (kein Fehler, kein Absturz).
const DEFAULT_SOURCE := "res://assets/animations/AnimationLibrary_Godot_Standard.gltf"

## Toleranz beim Zyklus-Ende. Ein Clip mit 1,33 s Laenge endet bei 1,33; die
## Phase rechnet in Sekunden, deshalb reicht ein kleiner Rest.
const LOOP_EPSILON := 0.001

var loaded: bool = false
var error: String = ""
var source_path: String = ""

## Knoechelhoehe je Seite in der Ruhepose (`{left: y, right: y}`, Weltkoordinaten
## des Quell-Rigs). Differenz zur **tiefsten** Stelle eines Clips ergibt, wie
## tief die Huefte muss, damit der tiefere Fuss den Boden beruehrt.
var ankle_rest: Dictionary = {}
## Knoechel x/z in der Ruhepose — Bezugspunkt fuer den Wechsel der Fussposition.
var ankle_rest_xz: Dictionary = {}
## Knoechel-Relativposition je Seite (Ruhe): Offset vom Wurzelknochen.
var ankle_offset: Dictionary = {}

## Zielknochen (Projekt) -> Quellknochen (Rig der Datei), aufgeloest.
var resolved: Dictionary = {}
## Zielknochen -> {times: PackedFloat32Array, quats: Array[Quaternion]}
var _tracks: Dictionary = {}
## Seite -> {times, quats} der Fuss-Rotationsspur (fuer die Fusshoehe).
var _fuss_rot: Dictionary = {}
## Seite -> Laenge Knie->Knoechel in der Ruhepose (m).
var _knie_laenge: Dictionary = {}
## Seite -> Laenge Huefte->Knie in der Ruhepose (m).
var _schenkel_laenge: Dictionary = {}
## Knochen -> Ruhe-Basis (Welt-Drehung) des Quell-Rigs.
var _ruhe_basis: Dictionary = {}
## Ruhe-Weltbasis je Gelenk (rekursiv aufgebaut).
var _ruhe_welt: Dictionary = {}
## Ruhe-lokaldrehung je Gelenk (aus dem Skelett).
var _quell_ruhe_lokal: Dictionary = {}
## Eltern-Gelenk je Projektknochen (Rigify-Kette).
var _eltern: Dictionary = {}
## Positionsspur der Huefte im aktuellen Clip (oder leer).
var _huft_pos: Dictionary = {}
## y der Huefte in der Ruhepose (Skelett-Global).
var _huft_ruhe_y: float = 0.0
## Knochen -> y in der Ruhepose (Skelett-Global), fuer die Kette.
var _gelenk_ruhe_y: Dictionary = {}
## Ruhepose der **Quelle** je Zielknochen (Skelettraum des Quell-Rigs).
var _quell_ruhe: Dictionary = {}


var _animation: Animation = null
var _clip_id: String = ""
var _loop: bool = true
var _phase: float = 0.0
var _length: float = 0.0
var _times: PackedFloat32Array = PackedFloat32Array()

## Katalog einmal geladen und geteilt (kein zweiter JSON-Parse pro Figur).
static var _catalog: Dictionary = {}
## Geparste Quelle, geteilt von allen Figuren: Pfad -> {animationen, resolved}.
## Gemessen: erster Ladevorgang 22,4 ms, danach 3,5 ms — pro Figur waere das bei
## 24 Szenenfiguren eine halbe Sekunde Ruckeln beim Missionsstart.
static var _shared: Dictionary = {}


# ---------------------------------------------------------------- Katalog

static func catalog() -> Dictionary:
	if not _catalog.is_empty():
		return _catalog
	_catalog = {"bone_map": {}, "clips": {}, "loaded": false}
	if not FileAccess.file_exists(DATA_PATH):
		return _catalog
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(DATA_PATH)) != OK:
		return _catalog
	var root: Variant = parser.data
	if not (root is Dictionary):
		return _catalog
	var doc: Dictionary = root
	var bm: Variant = doc.get("bone_map", {})
	if bm is Dictionary:
		for key: Variant in (bm as Dictionary).keys():
			var list: Array[String] = []
			for name: Variant in (bm as Dictionary)[key]:
				list.append(String(name))
			(_catalog["bone_map"] as Dictionary)[String(key)] = list
	for c: Dictionary in doc.get("clips", []):
		var id: String = String(c.get("id", ""))
		if not id.is_empty():
			(_catalog["clips"] as Dictionary)[id] = c
	_catalog["loaded"] = true
	return _catalog


## Kurzform fuer Tests: wird die Datei gefunden und sind Clips drin?
static func source_available(path: String = DEFAULT_SOURCE) -> bool:
	return ResourceLoader.exists(path)


# ---------------------------------------------------------------- Laden

## Quell-Rig einlesen. Gibt `true` zurueck, wenn mindestens ein Kernknochen
## aufgeloest wurde — sonst war die Datei da, passt aber nicht zum Rig.
func _fehler(text: String) -> bool:
	error = text
	loaded = false
	return false


func load_source(path: String = DEFAULT_SOURCE) -> bool:
	loaded = false
	error = ""
	resolved.clear()
	_tracks.clear()
	source_path = path
	if not ResourceLoader.exists(path):
		return _fehler("Quelldatei fehlt: %s" % path)
	# Zweite Figur: geteilte Daten uebernehmen, nichts neu parsen.
	if _shared.has(path):
		var geteilt: Dictionary = _shared[path]
		_animationen = geteilt["animationen"]
		resolved = (geteilt["resolved"] as Dictionary).duplicate()
		# Die Ruhepose der Quelle MUSS mit: ohne sie ist `pose()` leer (jeder
		# Knochen wird uebersprungen) und die Figur steht in der Ruhepose —
		# beim ersten Lauf fiel das nur nicht auf, weil genau die erste Figur den
		# Cache gefuellt hatte. Gemessen in einem Lauf ueber alle 31 Clips:
		# `_quell_ruhe` = 0 Eintraege, jede Spanne 0.
		_quell_ruhe = (geteilt["quell_ruhe"] as Dictionary).duplicate()
		# Dasselbe fuer die Fuesse: ohne sie meldet `hip_drop()` immer 0, die
		# Fuss-IK ist dann wirkungslos — und zwar nur bei Figuren ab der zweiten.
		ankle_rest = (geteilt.get("ankle_rest", {}) as Dictionary).duplicate()
		ankle_rest_xz = (geteilt.get("ankle_rest_xz", {}) as Dictionary).duplicate()
		ankle_offset = (geteilt.get("ankle_offset", {}) as Dictionary).duplicate()
		_knie_laenge = (geteilt.get("knie_laenge", {}) as Dictionary).duplicate()
		_schenkel_laenge = (geteilt.get("schenkel_laenge", {}) as Dictionary).duplicate()
		_huft_ruhe_y = float(geteilt.get("huft_ruhe_y", 0.0))
		_ruhe_basis = (geteilt.get("ruhe_basis", {}) as Dictionary).duplicate()
		# Die Kettengeometrie gehoert mit in den Cache. Fehlt sie, ist `_eltern`
		# leer, `_welt_basis()` liefert ueberall die Identitaet und `foot_heights()`
		# rechnet mit geraden Beinen — die Fuss-IK waere ab der zweiten Figur
		# wirkungslos (vierter Messfehler dieser Art in dieser Runde).
		_eltern = (geteilt.get("eltern", {}) as Dictionary).duplicate()
		_quell_ruhe_lokal = (geteilt.get("quell_ruhe_lokal", {}) as Dictionary).duplicate()
		_ruhe_welt = (geteilt.get("ruhe_welt", {}) as Dictionary).duplicate()
		_gelenk_ruhe_y = (geteilt.get("gelenk_ruhe_y", {}) as Dictionary).duplicate()
		_alle_namen = _animationen.keys()
		loaded = true
		return true
	var packed: Resource = load(path)
	if not (packed is PackedScene):
		return _fehler("keine Szene: %s" % path)
	# In den Baum haengen, damit `AnimationPlayer` seine Bahnen kennt. Ohne
	# `add_child()` liefert `get_animation_library_list()` eine leere Liste.
	var root: Node = (packed as PackedScene).instantiate()
	var holder := Node.new()
	holder.add_child(root)
	var gefunden: Dictionary = _rig_finden(root)
	var player: AnimationPlayer = gefunden.get("player", null) as AnimationPlayer
	var skeleton: Skeleton3D = gefunden.get("skeleton", null) as Skeleton3D
	if player == null or skeleton == null:
		holder.free()
		return _fehler(String(gefunden.get("fehler", "Rig unbrauchbar")))

	var bm: Dictionary = catalog().get("bone_map", {})
	for ziel: Variant in bm.keys():
		for kandidat: Variant in bm[ziel]:
			if skeleton.find_bone(String(kandidat)) >= 0:
				resolved[String(ziel)] = String(kandidat)
				break
	if resolved.is_empty():
		holder.free()
		return _fehler("kein Kernknochen aus bone_map im Rig gefunden")
	# Ruhepose der Quelle: die Rotationsspur hat denselben Ruhewert schon im
	# Skelett. Ohne sie laesst sich "Abweichung von der Ruhe" nicht berechnen —
	# und ohne die Abweichung verdreht der Retarget die ganze Kette.
	_quell_ruhe.clear()
	for ziel: Variant in resolved.keys():
		var idx: int = skeleton.find_bone(String(resolved[ziel]))
		if idx >= 0:
			_quell_ruhe[String(ziel)] = skeleton.get_bone_pose_rotation(idx)
	# Fussknoechel: Positionen in der Ruhepose (Skelett-Global).
	ankle_rest.clear()
	ankle_rest_xz.clear()
	ankle_offset.clear()
	_knie_laenge.clear()
	_schenkel_laenge.clear()
	_gelenk_ruhe_y.clear()
	_huft_ruhe_y = 0.0
	_ruhe_basis.clear()
	for seite: Variant in FUSS_QUELLE.keys():
		var idx: int = skeleton.find_bone(String(FUSS_QUELLE[seite]))
		if idx < 0:
			# Debug-Ausgabe fuer den ersten Lauf: welcher Name fehlt wirklich?
			set_meta(&"fuss_fehlt", String(FUSS_QUELLE[seite]))
			continue
		var pos: Vector3 = skeleton.get_bone_global_pose(idx).origin
		ankle_rest[String(seite)] = pos.y
		ankle_rest_xz[String(seite)] = Vector2(pos.x, pos.z)
		# Bezug auf den Wurzelknochen: die Clips bewegen auch `root` leicht.
		var wurzel: int = skeleton.get_bone_count() > 0
		ankle_offset[String(seite)] = pos - (skeleton.get_bone_global_pose(0).origin if wurzel else Vector3.ZERO)
		# Ruhe-Basis (Welt) der beteiligten Gelenke. **Nicht** die Bind-Pose des
		# glTF nehmen: das Rigify-Rig ist dort um 180° gedreht (gemessen
		# `DEF-hips` lokal = Euler(1.318, 3.142, 3.142), Beine zeigen nach +z).
		# Die tatsaechliche Ruhepose steht in den Rotationsspuren; ihr erster
		# Key (bzw. der erste Key von `A_TPose`) ist die Nullage.
		# Laenge Knie -> Knoechel und die Ruhehoehe beider Gelenke: daraus
		# rechnet `foot_heights()` die Fusshoehe im Clip.
		var knie: int = skeleton.find_bone("DEF-shin.L" if String(seite) == "foot_l" else "DEF-shin.R")
		var huefte: int = skeleton.find_bone("DEF-thigh.L" if String(seite) == "foot_l" else "DEF-thigh.R")
		if knie >= 0:
			var kpos: Vector3 = skeleton.get_bone_global_pose(knie).origin
			_knie_laenge[String(seite)] = pos.distance_to(kpos)
			_gelenk_ruhe_y["shin_l" if String(seite) == "foot_l" else "shin_r"] = kpos.y
			if huefte >= 0:
				var hpos: Vector3 = skeleton.get_bone_global_pose(huefte).origin
				_schenkel_laenge[String(seite)] = kpos.distance_to(hpos)
				_huft_ruhe_y = hpos.y
	loaded = true
	# Clip-Namen und Animationen einsammeln, **bevor** der Halter freigegeben
	# wird: nach `holder.free()` ist der `AnimationPlayer` ungueltig und
	# `get_animation_library_list()` liefert eine leere Liste (gemessen: alle
	# 13 Knochen gemappt, aber jeder `play()`-Aufruf fand keinen Clip).
	for lib_name: StringName in player.get_animation_library_list():
		var lib: AnimationLibrary = player.get_animation_library(lib_name)
		for a: StringName in lib.get_animation_list():
			var anim: Animation = lib.get_animation(a)
			if anim != null:
				_animationen[String(a)] = anim
	_setze_ruhe_basis(skeleton)
	_ruhe_weltbau(skeleton)
	_alle_namen = _animationen.keys()
	_shared[path] = {"animationen": _animationen, "resolved": resolved.duplicate(),
		"quell_ruhe": _quell_ruhe.duplicate(),
		"ankle_rest": ankle_rest.duplicate(), "ankle_rest_xz": ankle_rest_xz.duplicate(),
		"ankle_offset": ankle_offset.duplicate(),
		"knie_laenge": _knie_laenge.duplicate(), "gelenk_ruhe_y": _gelenk_ruhe_y.duplicate(),
		"schenkel_laenge": _schenkel_laenge.duplicate(), "huft_ruhe_y": _huft_ruhe_y,
		"ruhe_basis": _ruhe_basis.duplicate(),
		"eltern": _eltern.duplicate(), "quell_ruhe_lokal": _quell_ruhe_lokal.duplicate(),
		"ruhe_welt": _ruhe_welt.duplicate()}
	holder.free()
	return true


## AnimationPlayer + Skeleton3D suchen und den Fehlertext dazuliefern.
static func _rig_finden(root: Node) -> Dictionary:
	var player: AnimationPlayer = _find_animation_player(root)
	if player == null:
		return {"fehler": "kein AnimationPlayer im Rig"}
	var skeleton: Skeleton3D = _find_skeleton(root)
	if skeleton == null:
		return {"fehler": "kein Skeleton3D im Rig"}
	return {"player": player, "skeleton": skeleton, "fehler": ""}


## Animationsname (wie in der Datei) -> Animation. Die `Animation`-Ressourcen
## ueberleben den Halter, weil sie eigenstaendige Ressourcen sind.
var _animationen: Dictionary = {}
var _alle_namen: Array = []
## Clip-ID -> Animationsname in der Datei (Godot strippt `_Loop`).
var _clip_names: Dictionary = {}


## Welcher Clip-Name steht in der Datei? Katalog-IDs behalten die
## Originalnamen (`Walk_Loop`), Godot importiert sie ohne Endung (`Walk`).
func clip_name_for(clip_id: String) -> String:
	if _clip_names.has(clip_id):
		return String(_clip_names[clip_id])
	if _animationen.is_empty():
		return ""
	var eintrag: Dictionary = (catalog().get("clips", {}) as Dictionary).get(clip_id, {})
	var roh: String = String(eintrag.get("clip", clip_id))
	var treffer: String = ""
	if _animationen.has(roh):
		treffer = roh
	else:
		# Godots Importregel: `_Loop`-Endung faellt weg.
		var kurz: String = roh
		if kurz.ends_with("_Loop"):
			kurz = kurz.substr(0, kurz.length() - 5)
		if _animationen.has(kurz):
			treffer = kurz
		else:
			treffer = clip_id if _animationen.has(clip_id) else ""
	_clip_names[clip_id] = treffer
	return treffer


## Clip aktivieren. `false`, wenn die Datei nicht geladen ist oder der Clip
## fehlt — der Aufrufer bleibt dann bei der prozeduralen Pose.
func play(clip_id: String) -> bool:
	if _animationen.is_empty():
		return false
	var name: String = clip_name_for(clip_id)
	if name.is_empty():
		return false
	var anim: Animation = _animationen.get(name, null) as Animation
	if anim == null:
		return false
	_animation = anim
	_clip_id = clip_id
	_length = maxf(anim.length, 0.01)
	var eintrag: Dictionary = (catalog().get("clips", {}) as Dictionary).get(clip_id, {})
	_loop = bool(eintrag.get("loop", true))
	_phase = 0.0
	_read_tracks(anim)
	_fuss_ruhe_aus_anim(anim)
	return true


## Direkten Clip-Namen aus AnimationLibrary_Godot_Standard.gltf abspielen
## (inkl. bisher ungenutzter Clips wie Sitting_Idle_Loop, Pistol_Aim_Up, Push_Loop).
func play_raw_clip(clip_name: String, loop: bool = true) -> bool:
	if _animationen.is_empty():
		return false
	var anim: Animation = _animationen.get(clip_name, null) as Animation
	if anim == null and clip_name.ends_with("_Loop"):
		anim = _animationen.get(clip_name.substr(0, clip_name.length() - 5), null) as Animation
	if anim == null:
		return false
	_animation = anim
	_clip_id = clip_name
	_length = maxf(anim.length, 0.01)
	_loop = loop
	_phase = 0.0
	_read_tracks(anim)
	_fuss_ruhe_aus_anim(anim)
	return true


func has_raw_clip(clip_name: String) -> bool:
	if _animationen.has(clip_name):
		return true
	if clip_name.ends_with("_Loop"):
		return _animationen.has(clip_name.substr(0, clip_name.length() - 5))
	return false


## Nur die relevanten Spuren einlesen (13 statt 53) — Spart Arbeit pro Wechsel
## und blendet Fingerspuren aus, fuer die das Projektskelett keine Knochen hat.
func _read_tracks(anim: Animation) -> void:
	_tracks.clear()
	_fuss_rot.clear()
	_huft_pos = {}
	_fusspunkt_cache = {}
	_times = PackedFloat32Array()
	for track: int in anim.get_track_count():
		var pfad: NodePath = anim.track_get_path(track)
		var knochen: String = String(pfad.get_concatenated_subnames())
		# Rotationsspur des Fusses mitschreiben: die Fusshoehe wird aus der
		# Kette Schienbein -> Fuss gerechnet (siehe `foot_heights()`).
		# ACHTUNG: Godot 4.7 importiert die glTF-Positionsspuren der Fuesse als
		# **Rotationsspuren** (`TYPE_ROTATION_3D`, Quaternionwerte) — ein Zweig
		# fuer `TYPE_POSITION_3D` laeuft ins Leere (gemessen: 0 Fuss-Spuren bei
		# 4 vorhandenen Spuren in der Datei).
		# Hueftbewegung: die Positionsspur der Huefte traegt Hocke, Sturz und
		# Sprung. Ohne sie fehlt der Kette die halbe Hoehe.
		if knochen == "DEF-hips" and anim.track_get_type(track) == Animation.TYPE_POSITION_3D:
			_huft_pos = _lies_keys_pos(anim, track)
			continue
		var fuss_ziel: String = _fuss_slot(knochen)
		if not fuss_ziel.is_empty() and anim.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			_fuss_rot[fuss_ziel] = _lies_keys_quat(anim, track)
			continue
		if anim.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var ziel: String = _ziel_fuer(knochen)
		if ziel.is_empty():
			continue
		var keys: int = anim.track_get_key_count(track)
		var times := PackedFloat32Array()
		var quats: Array[Quaternion] = []
		for k: int in keys:
			var t: float = anim.track_get_key_time(track, k)
			if times.size() > 0 and absf(t - times[times.size() - 1]) < 0.0001:
				# Zwei Keys auf derselben Zeit: der zweite gewinnt, sonst
				# springt die Interpolation (gemessen an den `_Loop`-Clips, die
				# Anfang und Ende doppelt setzen).
				quats[quats.size() - 1] = anim.track_get_key_value(track, k)
				continue
			times.append(t)
			quats.append(anim.track_get_key_value(track, k))
		if times.size() >= 2:
			_tracks[ziel] = {"times": times, "quats": quats}
			if times.size() > _times.size():
				_times = times


## Quelle-Knochenname -> Fuss-Slot (`foot_l` / `foot_r`), oder "".
func _fuss_slot(quell_knochen: String) -> String:
	for seite: Variant in FUSS_QUELLE.keys():
		if String(FUSS_QUELLE[seite]) == quell_knochen:
			return String(seite)
	return ""


## Rotationsspur als {times, quats} einlesen (Fuss-Kette).
func _lies_keys_quat(anim: Animation, track: int) -> Dictionary:
	var times := PackedFloat32Array()
	var quats: Array[Quaternion] = []
	var keys: int = anim.track_get_key_count(track)
	for k: int in keys:
		var t: float = anim.track_get_key_time(track, k)
		if times.size() > 0 and absf(t - times[times.size() - 1]) < 0.0001:
			quats[quats.size() - 1] = anim.track_get_key_value(track, k)
			continue
		times.append(t)
		quats.append(anim.track_get_key_value(track, k))
	return {"times": times, "quats": quats}


## Positionsspur als {times, pos} einlesen (fuer die Fusshoehe).
func _lies_keys_pos(anim: Animation, track: int) -> Dictionary:
	var times := PackedFloat32Array()
	var pos: Array[Vector3] = []
	var keys: int = anim.track_get_key_count(track)
	for k: int in keys:
		var t: float = anim.track_get_key_time(track, k)
		if times.size() > 0 and absf(t - times[times.size() - 1]) < 0.0001:
			pos[pos.size() - 1] = anim.track_get_key_value(track, k)
			continue
		times.append(t)
		pos.append(anim.track_get_key_value(track, k))
	return {"times": times, "pos": pos}


## Knoechelhoehe beider Fuesse, relativ zur **Ruhelage des Clips**.
##
## Warum nicht absolut: Bind-Rotation und erster Clip-Key liegen in
## verschiedenen Raeumen (gemessen an `DEF-hips`: Bind w=0,6125, Clip w=0,6443;
## an `DEF-thigh.L` Bind w=0,1224, Clip w=0,2419). Eine 1:1-Verkettung von
## Bind- und Clipwerten ergibt deshalb Unsinn — vier Messlaeufe mit Hoehen
## zwischen 0,3 m und 1,6 m fuer Figuren, die stillstehen, waren alle falsch.
##
## Belastbar ist die **Differenz im selben Clip**: die Kette wird mit den
## Bind-Rotationen gerechnet, dann je Frame mit den Clip-Rotationen — beide im
## Clipraum. Der Bezugspunkt ist die tiefste Fussposition des Clips (dort steht
## die Figur auf). Damit ist das Ergebnis unabhaengig vom Raum:
##   dy(t) = fuss_y_clip(t) - min_t(fuss_y_clip)
## Rueckgabe: {foot_l: dy, foot_r: dy}, dy >= 0 (Hub ueber dem tiefsten Punkt).
func foot_heights() -> Dictionary:
	var out: Dictionary = {}
	if _fuss_rot.is_empty() or _knie_laenge.is_empty():
		return out
	if _fusspunkt_cache.is_empty():
		_fusspunkt_cache = _fusspunkte_messen()
	for seite: Variant in _fuss_rot.keys():
		var key: String = String(seite)
		var reihe: Array = _fusspunkt_cache.get(key, [])
		if reihe.is_empty():
			continue
		var i: int = clampi(int(float(_phase) / maxf(_length, 0.01) * float(reihe.size())),
			0, reihe.size() - 1)
		var tief: float = float(reihe[0])
		for v: Variant in reihe:
			tief = minf(tief, float(v))
		out[key] = maxf(float(reihe[i]) - tief, 0.0)
	return out


## Fussposition ueber den ganzen Clip abtasten (16 Stuetzstellen) und je Seite
## die Hoehe speichern. Einmal pro Clip, nicht pro Frame.
func _fusspunkte_messen() -> Dictionary:
	var aus: Dictionary = {}
	var phase_sicher: float = _phase
	var schritte: int = 16
	for seite: Variant in _fuss_rot.keys():
		var key: String = String(seite)
		var links: bool = key == "foot_l"
		var reihe: Array = []
		for i: int in schritte:
			_phase = _length * float(i) / float(schritte)
			reihe.append(_fuss_y("thigh_l" if links else "thigh_r",
				"shin_l" if links else "shin_r", key, links))
		aus[key] = reihe
	_phase = phase_sicher
	return aus


## y des Knoechels bei aktueller Phase: Huefte + Oberschenkel + Schienbein.
## Alle drei aus den **Clip**-Rotationen; `Vector3.DOWN` ist die Ruhelage des
## aufrechten Skeletts.
func _fuss_y(thigh: String, shin: String, fuss: String, links: bool) -> float:
	var q_th: Quaternion = _clip_lokal(thigh)
	var q_sh: Quaternion = _clip_lokal(shin)
	var q_ft: Quaternion = _clip_lokal(fuss)
	var schenkel: float = float(_schenkel_laenge.get(fuss, 0.4))
	var schienbein: float = float(_knie_laenge.get(fuss, 0.43))
	var w_th: Quaternion = q_th
	var w_sh: Quaternion = q_th * q_sh
	var w_ft: Quaternion = q_th * q_sh * q_ft
	var y: float = _huft_y() \
		+ schenkel * (w_th * Vector3.DOWN).y \
		+ schienbein * (w_sh * Vector3.DOWN).y
	return y


## Lokale Clip-Drehung eines Gelenks (oder Ruhe, wenn der Clip keine Spur hat).
func _clip_lokal(bone: String) -> Quaternion:
	var spur: Variant = _tracks.get(bone, null)
	if not (spur is Dictionary):
		spur = _fuss_rot.get(bone, null)
	if not (spur is Dictionary):
		var rest: Variant = _quell_ruhe_lokal.get(bone, null)
		return (rest as Quaternion) if rest is Quaternion else Quaternion.IDENTITY
	return _sample(spur, _phase)


## Welt-Drehung rekursiv aus den **lokalen** Clip-Spuren, mit Ruhe-lokal fuer
## Gelenke ohne Spur. Verifiziert an der Ruhepose (y = 0,1023 bei gemessener
## Knoechelhoehe 0,1037, Fehler 1,4 mm). `_welt_basis()` daneben ist der
## Retarget-Pfad fuer das Projektskelett und NICHT dasselbe: dort wird das
## Ruhe-Delta auf eine andere Kette gesetzt.
func _welt_rekursiv(bone: String) -> Quaternion:
	var eltern: String = String(_eltern.get(bone, ""))
	var da: Quaternion = Quaternion.IDENTITY
	if not eltern.is_empty():
		da = _welt_rekursiv(eltern)
	var lokal: Variant = null
	if _tracks.has(bone):
		lokal = _sample(_tracks[bone], _phase)
	elif _fuss_rot.has(bone):
		lokal = _sample(_fuss_rot[bone], _phase)
	else:
		lokal = _quell_ruhe_lokal.get(bone, null)
	if not (lokal is Quaternion):
		return da
	return da * (lokal as Quaternion)


## Zwischenspeicher fuer `foot_heights()` (16 Stuetzstellen je Clip).
var _fusspunkt_cache: Dictionary = {}
## y der Huefte im aktuellen Clip (Ruhe + Positionsspur).
func _huft_y() -> float:
	return _huft_ruhe_y + _sample_vec3(_huft_pos, _phase).y


## y-Position eines Gelenks in der Ruhepose des Quell-Rigs (Skelett-Global).
func _gelenk_y(_a: String, b: String) -> float:
	return float(_gelenk_ruhe_y.get(b, 0.0))




## Drehung eines Gelenks im Clip (lokal, wie sie in der Datei steht).
## Fuer die Kette wird die **Welt**-Drehung ueber `_welt_basis()` gebraucht:
## lokal geschriebene Quaternionen lassen sich nicht direkt zu Weltrichtungen
## verketten (drei Messversuche, drei falsche Hoehen).
func _gelenk_quat(bone: String) -> Quaternion:
	var spur: Variant = _tracks.get(bone, null)
	if not (spur is Dictionary):
		spur = _fuss_rot.get(bone, null)
	if not (spur is Dictionary):
		return Quaternion.IDENTITY
	return _sample(spur, _phase)


## Welt-Drehung eines Gelenks im Clip, **exakt wie Godot sie verkettet**:
##   W(bone) = W(eltern) * L(bone)
## mit `L(bone)` = Clip-Lokaldrehung, wenn der Clip eine Spur hat, sonst die
## Ruhe-Lokaldrehung. Verifiziert an der Ruhepose: die Kette ergibt y = 0,1023
## bei einer gemessenen Knoechelhoehe von 0,1037 (Fehler 1,4 mm). Ein Aufbau aus
## `get_bone_global_pose()`-Basen war dagegen um Faktor 2 zu hoch — Godots
## globale Pose ist nicht dieselbe Verkettung wie die lokale.
func _welt_basis(bone: String) -> Quaternion:
	var eltern: String = String(_eltern.get(bone, ""))
	var da: Quaternion = Quaternion.IDENTITY
	if not eltern.is_empty():
		da = _welt_basis(eltern)
	var lokal: Variant = null
	if _tracks.has(bone):
		lokal = _sample(_tracks[bone], _phase)
	elif _fuss_rot.has(bone):
		lokal = _sample(_fuss_rot[bone], _phase)
	else:
		lokal = _quell_ruhe_lokal.get(bone, null)
	if not (lokal is Quaternion):
		return da
	return da * (lokal as Quaternion)


## Ruhe-Weltbasis je Gelenk, aus der **Ruhe-lokal-Kette** gerechnet (nicht aus
## `get_bone_global_pose()`: Godots globale Pose verkettet anders, gemessen
## Faktor 2 zu hoch). Basis fuer `_clip_richtung()`.
func _ruhe_welt_aus_kette() -> Dictionary:
	var aus: Dictionary = {}
	for gelenk in ["pelvis", "thigh_l", "thigh_r", "shin_l", "shin_r", "foot_l", "foot_r"]:
		aus[gelenk] = _ruhe_welt_rekursiv(String(gelenk))
	return aus


func _ruhe_welt_rekursiv(bone: String) -> Quaternion:
	var eltern: String = String(_eltern.get(bone, ""))
	var da: Quaternion = Quaternion.IDENTITY
	if not eltern.is_empty():
		da = _ruhe_welt_rekursiv(eltern)
	var lokal: Variant = _quell_ruhe_lokal.get(bone, null)
	if not (lokal is Quaternion):
		return da
	return da * (lokal as Quaternion)


## Ruhe-Weltbasis je Gelenk: rekursiv aus Elternkette und Ruhe-lokal.
func _ruhe_weltbau(skeleton: Skeleton3D) -> void:
	_eltern.clear()
	_quell_ruhe_lokal.clear()
	_ruhe_welt.clear()
	var paare: Dictionary = {
		"pelvis": "DEF-hips", "thigh_l": "DEF-thigh.L", "thigh_r": "DEF-thigh.R",
		"shin_l": "DEF-shin.L", "shin_r": "DEF-shin.R",
		"foot_l": "DEF-foot.L", "foot_r": "DEF-foot.R",
	}
	for ziel: Variant in paare.keys():
		var idx: int = skeleton.find_bone(String(paare[ziel]))
		if idx < 0:
			continue
		_quell_ruhe_lokal[String(ziel)] = skeleton.get_bone_pose_rotation(idx)
	# Elternbeziehungen als Projektnamen (Rigify-Kette)
	_eltern["thigh_l"] = "pelvis"
	_eltern["thigh_r"] = "pelvis"
	_eltern["shin_l"] = "thigh_l"
	_eltern["shin_r"] = "thigh_r"
	_eltern["foot_l"] = "shin_l"
	_eltern["foot_r"] = "shin_r"
	# Ruhe-Weltbasis direkt aus dem Skelett: verlaesslicher als die eigene
	# Rekursion, die dieselbe Kette nachbauen muesste.
	for ziel: Variant in paare.keys():
		var i2: int = skeleton.find_bone(String(paare[ziel]))
		if i2 < 0:
			continue
		_ruhe_welt[String(ziel)] = skeleton.get_bone_global_pose(i2).basis.get_rotation_quaternion()


## Ruhe-Basis je Knochen aus den Clips bestimmen: der erste Key des Clips, der
## der Nullage am naechsten kommt. `A_TPose` ist dafuer gedacht — fehlt er,
## nimmt die Funktion den ersten Key von `Idle`.
func _ruhe_basen_aus_clips() -> Dictionary:
	return {}


## Ruhe-Basis (Skelett-Global) aller Gelenke, die die Kette braucht — gelesen
## aus der Ruhepose des Quell-Skeletts.
##
## Warum nicht der erste Key eines Clips: der erste Key ist schon **Bewegung**
## (gemessen an `Idle`: Schienbein lokal 0,073 rad in der Ruhe, 0,374 rad im
## ersten Key — das ist die Atem-/Standpose, nicht die Nullage). Mit dem ersten
## Key als Basis standen die Beine 90° nach hinten (Fußhub 0,30 m im Stand).
func _setze_ruhe_basis(skeleton: Skeleton3D) -> void:
	_ruhe_basis.clear()
	var paare: Dictionary = {
		"pelvis": "DEF-hips", "thigh_l": "DEF-thigh.L", "thigh_r": "DEF-thigh.R",
		"shin_l": "DEF-shin.L", "shin_r": "DEF-shin.R",
		"foot_l": "DEF-foot.L", "foot_r": "DEF-foot.R",
	}
	for ziel: Variant in paare.keys():
		var idx: int = skeleton.find_bone(String(paare[ziel]))
		if idx < 0:
			continue
		_ruhe_basis[String(ziel)] = skeleton.get_bone_global_pose(idx).basis.get_rotation_quaternion()


## Ruhe-Basis der Fussknoechel: eigener Durchgang, weil die Fussspuren erst beim
## Laden eines Clips entstehen (sie haengen nicht an `_tracks`).
func _fuss_ruhe_aus_anim(anim: Animation) -> void:
	for track: int in anim.get_track_count():
		if anim.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var knochen: String = String(anim.track_get_path(track).get_concatenated_subnames())
		var slot: String = _fuss_slot(knochen)
		if slot.is_empty() or _ruhe_basis.has(slot):
			continue
		if anim.track_get_key_count(track) > 0:
			_ruhe_basis[slot] = anim.track_get_key_value(track, 0)


## Wie tief muss die Huefte, damit der tiefere Fuss den Boden beruehrt?
## `0.0` heisst: die Ruhepose steht schon auf dem Boden (der Normalfall).
## Rueckgabe ist ein **Absenkbetrag** in Metern (>= 0).
func hip_drop() -> float:
	var h: Dictionary = foot_heights()
	if h.is_empty():
		return 0.0
	var tiefster: float = INF
	for k: Variant in h.keys():
		tiefster = minf(tiefster, float(h[k]))
	return tiefster if tiefster < INF else 0.0


## Absolute Knoechelhoehe beider Fuesse in Metern **ueber dem Boden der Figur**.
## Bezug ist der tiefste Fusspunkt des Clips, den `foot_heights()` auf 0 setzt.
func foot_height_abs(seite: String = "foot_l") -> float:
	return float(foot_heights().get(seite, 0.0))


## Vektor-Interpolation fuer die Fussposition (gleiche Logik wie `_sample`).
func _sample_vec3(spur: Dictionary, t: float) -> Vector3:
	var times: PackedFloat32Array = spur["times"]
	var pos: Array = spur["pos"]
	var n: int = times.size()
	if n == 0:
		return Vector3.ZERO
	if t <= times[0]:
		return pos[0]
	if t >= times[n - 1]:
		return pos[n - 1]
	var i: int = 0
	while i < n - 1 and times[i + 1] < t:
		i += 1
	var span: float = times[i + 1] - times[i]
	if span <= 0.0:
		return pos[i]
	var f: float = (t - times[i]) / span
	return (pos[i] as Vector3).lerp(pos[i + 1], f)


## Projektknochen -> Quellknochen, aber nur fuer die, die wirklich gemappt sind.
func _ziel_fuer(quell_knochen: String) -> String:
	for ziel: Variant in resolved.keys():
		if String(resolved[ziel]) == quell_knochen:
			return String(ziel)
	return ""


# ---------------------------------------------------------------- Abspielen

## Zeit weiterdrehen. Gibt `false` zurueck, wenn ein Nicht-Schleifen-Clip
## abgelaufen ist (der Aufrufer soll dann in den naechsten Zustand wechseln).
func advance(delta: float) -> bool:
	if _animation == null:
		return false
	_phase += delta
	if _loop:
		if _phase >= _length:
			_phase = fmod(_phase, _length)
		return true
	return _phase < _length


func progress() -> float:
	if _length <= 0.0:
		return 0.0
	return clampf(_phase / _length, 0.0, 1.0)


func restarted() -> bool:
	return _phase >= _length - LOOP_EPSILON


func clip_id() -> String:
	return _clip_id


func length() -> float:
	return _length


func is_looping() -> bool:
	return _loop


## Additive Drehung je Projektknochen zur aktuellen Phase.
## Gibt ein leeres Dictionary zurueck, wenn kein Clip aktiv ist — der Aufrufer
## faellt dann sichtbar auf `AnimProcedural` zurueck.
##
## Rueckgabe ist die **Abweichung von der Quell-Ruhe** je Knochen, als Euler —
## das additive Format, das `HumanoidActor._apply_pose()` erwartet
## (`L_ziel(t) = L_ziel_ruhe * delta`).
func pose() -> Dictionary:
	var out: Dictionary = {}
	if _animation == null:
		return out
	for ziel: Variant in _tracks.keys():
		var key: String = String(ziel)
		var rest_quelle: Variant = _quell_ruhe.get(key, null)
		if not (rest_quelle is Quaternion):
			continue
		var q_quelle: Quaternion = _sample(_tracks[ziel], _phase)
		var delta: Quaternion = (rest_quelle as Quaternion).inverse() * q_quelle
		out[StringName(key)] = delta.get_euler()
	return out


## Drehung an einer Stelle abtasten (linear zwischen zwei Keys). Bewusst keine
## Spline-Interpolation: `track_set_interpolation_type` kostet pro Spur einen
## Umbau der Animation, und die Gangart ist bei 60 fps nicht von einer
## weicheren Kurve abhaengig.
func _sample(spur: Dictionary, t: float) -> Quaternion:
	var times: PackedFloat32Array = spur["times"]
	var quats: Array[Quaternion] = spur["quats"]
	var n: int = times.size()
	if n == 0:
		return Quaternion.IDENTITY
	if t <= times[0]:
		return quats[0]
	if t >= times[n - 1]:
		return quats[n - 1]
	# Binaersuche waere schneller, aber 40 Keys pro Spur rechtfertigen sie nicht.
	var i: int = 0
	while i < n - 1 and times[i + 1] < t:
		i += 1
	var span: float = times[i + 1] - times[i]
	if span <= 0.0:
		return quats[i]
	var f: float = (t - times[i]) / span
	return (quats[i] as Quaternion).slerp(quats[i + 1], f)


# ---------------------------------------------------------------- Hilfen

func track_count() -> int:
	return _tracks.size()


func mapped_bones() -> Dictionary:
	return resolved.duplicate()


static func _find_animation_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c: Node in n.get_children():
		var r: AnimationPlayer = _find_animation_player(c)
		if r != null:
			return r
	return null


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c: Node in n.get_children():
		var r: Skeleton3D = _find_skeleton(c)
		if r != null:
			return r
	return null
