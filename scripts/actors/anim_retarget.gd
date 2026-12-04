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

## Zielknochen (Projekt) -> Quellknochen (Rig der Datei), aufgeloest.
var resolved: Dictionary = {}
## Zielknochen -> {times: PackedFloat32Array, quats: Array[Quaternion]}
var _tracks: Dictionary = {}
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
	_alle_namen = _animationen.keys()
	_shared[path] = {"animationen": _animationen, "resolved": resolved.duplicate(),
		"quell_ruhe": _quell_ruhe.duplicate()}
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
	return true


## Nur die relevanten Spuren einlesen (13 statt 53) — Spart Arbeit pro Wechsel
## und blendet Fingerspuren aus, fuer die das Projektskelett keine Knochen hat.
func _read_tracks(anim: Animation) -> void:
	_tracks.clear()
	_times = PackedFloat32Array()
	for track: int in anim.get_track_count():
		if anim.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var pfad: NodePath = anim.track_get_path(track)
		var knochen: String = String(pfad.get_concatenated_subnames())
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
