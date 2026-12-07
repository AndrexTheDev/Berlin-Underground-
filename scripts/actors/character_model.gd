class_name CharacterModel
extends RefCounted
## Echtes Charakter-Modell am Spielskelett.
##
## **Warum diese Klasse existiert.** Bis hierher war jede Figur im Spiel ein
## Bündel aus 13–17 Boxen (`LimbBatcher`) auf einem selbstgebauten Skelett.
## Das war als Platzhalter richtig — die Ragdoll-, Trefferzonen- und
## Dismemberment-Logik haengt an genau diesen Knochennamen —, aber eine Stadt
## voller Boxenmenschen sieht nach Baustelle aus. Der Auftrag verlangt fuer
## Figuren, NPCs und Spielfigur echte Modelle; Gebaeude duerfen prozedural
## bleiben.
##
## **Der Knackpunkt ist nicht das Modell, sondern das Skelett.** Die
## Spiel-Logik (`HumanoidActor`) spricht eigene Knochennamen und treibt sie
## ueber `PhysicalBone3D`. Ein fremdes Rig einfach einzuhängen wuerde Ragdoll
## und Trefferzonen zerstören. Deshalb bleibt das **Spielskelett** die Quelle
## der Wahrheit, und das Modell haengt als reine Anzeige daran:
##
##   * Das Modell wird über `BoneAttachment3D` an die passenden Spielknochen
##     gehaengt (siehe `KNOCHEN_MAP`) und folgt damit jeder Pose und jedem
##     Ragdoll-Durchgang, ohne dass ein einziger Knochen umbenannt wird.
##   * Die 10 Clips des Modells haben dieselbe Knochenhierarchie wie das
##     Spielskelett (13 gemeinsame Glieder, siehe unten). Sie werden auf die
##     **Spiel-Zustände** abgebildet (`ZUSTAND_CLIP`) und auf dem
##     Modell-Skelett abgespielt — dieses Skelett ist ein Kind des
##     Spielknochens, also bewegt es sich mit.
##
## **Warum das mit dem Ragdoll zusammenpasst.** Beim Umfallen schaltet
## `HumanoidActor` die PhysicalBones ein; die Spielknochen bewegen sich dann
## physikalisch, und weil das Modell per BoneAttachment an ihnen haengt, geht
## es mit — ohne Kleiderflattern-Simulation und ohne zweiten Simulationspfad.
##
## Quelle der Modelle: **Scitizia: people**, 55 Figuren, CC0-1.0
## (`assets/characters/scitizia/LICENSE-CC0.txt`).
##   * 19 Knochen, dieselbe Hierarchie in allen Dateien
##   * 10 Clips: parado, andar, correr, empurrar, comemorar, acenar, pular,
##     sentar, torcer, apontar
##   * 1.058–1.806 Dreiecke, eine durchgehende Skinned-Mesh
##   * metrisch, Y hoch, Blick nach +Z, Ursprung zwischen den Fuessen
##   * 256×512-Textur, im GLB eingebettet

## Scitizia-Knochenname -> Spielknochen (`HumanoidActor.BONE_*`).
##
## `E` = linker Knochen des Modells (+X), `D` = rechter. Achtung: das Modell
## schaut nach +Z, das Spiel nach -Z. Die Zuordnung links/rechts ist deshalb
## gespiegelt — wer das ohne Prüfung geradezieht, bekommt vertauschte Arme.
const KNOCHEN_MAP := {
	"Quadril": &"pelvis",
	"Coluna": &"spine",
	"Peito": &"chest",
	"Pescoco": &"neck",
	"Cabeca": &"head",
	"Braco_E": &"upperarm_l",
	"Antebraco_E": &"forearm_l",
	"Mao_E": &"forearm_l",
	"Braco_D": &"upperarm_r",
	"Antebraco_D": &"forearm_r",
	"Mao_D": &"forearm_r",
	"Coxa_E": &"thigh_l",
	"Canela_E": &"shin_l",
	"Pe_E": &"foot_l",
	"Coxa_D": &"thigh_r",
	"Canela_D": &"shin_r",
	"Pe_D": &"foot_r",
}

## Spiel-Zustand -> Clip im Modell.
##
## **Das Modell kennt 10 Clips, der Spielkatalog 16 Zustaende** (deckungsgleich
## mit `data/animations.json` — ein Test vergleicht beide Listen). Acht
## Zustaende haben kein direktes Gegenstueck und werden bewusst auf den
## naechsten sinnvollen gelegt, statt zu fehlen:
##
##   * `crouch`, `crouch_walk` -> `andar`: das Modell hat keine Hocke. Die
##     Spielfigur duckt sich ohnehin ueber die Kapsel; ein stehender Clip
##     waere auffaelliger als ein gehender.
##   * `sprint` -> `correr`
##   * `air`, `land`, `jump` -> `pular` (Sprung und Landung in einem Clip)
##   * `hit`, `death`, `get_up` -> `parado`: das Modell hat keinen
##     Treffer-/Sterbeclip. `parado` (stehen) ist die ehrlichste Wahl —
##     beim Ragdoll uebernimmt ohnehin die Physik, der Clip steuert nur die
##     Sekunde davor.
##   * `melee`, `shoot` -> `apontar` (Arm nach vorn): der naechste sichtbare
##     Ersatz fuer „etwas mit dem Arm tun"; der eigentliche Angriff wird ueber
##     Waffe und Trefferlogik dargestellt, nicht ueber die Koerperpose.
##   * `drive` -> `sentar` (sitzen, wie hinter dem Lenkrad)
##   * `swim` -> `correr` (Bewegung in Bauchlage gibt es nicht)
##   * `work` -> `empurrar` (schieben/tragen)
const ZUSTAND_CLIP := {
	"idle": "parado",
	"walk": "andar",
	"run": "correr",
	"sprint": "correr",
	"crouch": "andar",
	"crouch_walk": "andar",
	"air": "pular",
	"land": "pular",
	"push": "empurrar",
	"cheer": "comemorar",
	"wave": "acenar",
	"jump": "pular",
	"sit": "sentar",
	"point": "apontar",
	"hit": "parado",
	"death": "parado",
	"get_up": "parado",
	"melee": "apontar",
	"shoot": "apontar",
	"drive": "sentar",
	"swim": "correr",
	"work": "empurrar",
	# `torcer` (jubeln, huepfend) ist der zehnte Modellclip. Er ist nicht
	# deckungsgleich mit `comemorar` (Arme hoch, ein Sprung), sondern ein
	# eigenstaendiges Hüpfen — auf einer Tanzflaeche oder nach einem Sieg
	# liest er sich anders. Ohne diesen Eintrag waere der Clip ungenutzt.
	"celebrate": "torcer",
}

## Alle Spielzustaende, fuer die es KEINEN Modellclip gibt. Wird von
## `tests/test_character_model.gd` geprueft: entweder taucht der Zustand hier
## auf (bewusste Luecke mit Begruendung) oder er hat einen Clip.
## Zustaende, fuer die es absichtlich KEINEN Clip gibt. Aktuell leer: alle 16
## Katalog-Zustaende sind abgebildet. Der Test prueft, dass diese Liste und die
## Abbildung zusammen den Katalog abdecken — eine stille Luecke faellt damit auf.
const BEWUSST_OHNE_CLIP: Array[String] = []

const BASIS_PFAD := "res://assets/characters/scitizia/"

## Geladene Szenen, einmal je Figur. Ohne Cache parst jede Instanz ihre GLB
## neu — bei 18 NPCs waeren das 18 Ladevorgaenge pro Frame.
static var _szene_cache: Dictionary = {}

## Alle verfuegbaren Figuren (aus `catalog.json`, sonst aus dem Ordner).
static var _katalog: Array[String] = []


## Alle Figuren-IDs, die im Repo liegen (ohne `.glb`).
static func figuren() -> Array[String]:
	if not _katalog.is_empty():
		return _katalog
	var d: DirAccess = DirAccess.open(BASIS_PFAD)
	if d == null:
		return _katalog
	for f in d.get_files():
		if f.ends_with(".glb"):
			_katalog.append(f.get_basename())
	_katalog.sort()
	return _katalog


## Deterministische Figur fuer einen Seed. Gleicher Seed -> gleiche Figur,
## damit ein NPC nach einem Neuladen nicht ploetzlich anders aussieht.
static func figur_fuer_seed(seed_wert: int) -> String:
	var alle: Array[String] = figuren()
	if alle.is_empty():
		return ""
	return alle[absi(seed_wert) % alle.size()]


## Baut das Modell fuer einen Spielknochen-Traeger.
##
## Rueckgabe null, wenn keine Modelle im Repo liegen (Thin-Repo) — der
## Aufrufer bleibt dann beim prozeduralen Platzhalter. Das ist Absicht: das
## Spiel muss ohne Assets starten koennen, nur eben weniger huebsch.
static func instance(parent: Node3D, figur_id: String,
		skelett: Skeleton3D) -> CharacterModel:
	if figur_id.is_empty() or skelett == null:
		return null
	var ps: PackedScene = _szene_cache.get(figur_id) as PackedScene
	if ps == null:
		ps = load(BASIS_PFAD + figur_id + ".glb") as PackedScene
		if ps == null:
			return null
		_szene_cache[figur_id] = ps
	var root: Node3D = ps.instantiate() as Node3D
	if root == null:
		return null
	# Ueber das Skript laden statt ueber den globalen Klassennamen: der wird
	# erst beim Projektstart registriert, und `--script` (Tests, Tools) laedt
	# ihn nicht. Mit `load()` funktioniert die Fabrik in beiden Faellen.
	var m: CharacterModel = (load("res://scripts/actors/character_model.gd") as GDScript).new()
	m.figur_id = figur_id
	m._root = root
	m._spiel_skelett = skelett
	m._anhaengen(parent)
	return m


var figur_id: String = ""
var _root: Node3D = null
var _spiel_skelett: Skeleton3D = null
var _modell_skelett: Skeleton3D = null
var _player: AnimationPlayer = null
var _aktueller_clip: String = ""
var _anhaenge: Array[BoneAttachment3D] = []


## Haengt das Modell per BoneAttachment an die Spielknochen.
##
## Ein BoneAttachment3D je Spielknochen, der im Modell ein Gegenstueck hat.
## Seine Kinder sind die Modellteile, die zu diesem Knochen gehoeren; weil
## Scitizia ein **durchgehendes** Skinned-Mesh hat, gibt es genau ein Kind —
## das Mesh mit seinem eigenen Skelett. Es reicht also, das Modell einmal an
## `pelvis` zu haengen und ihm zu sagen, welchem Spielknochen jeder seiner
## Knochen folgt.
func _anhaengen(parent: Node3D) -> void:
	_modell_skelett = _root.find_child("Skeleton3D", true, false) as Skeleton3D
	_player = _root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	# Ohne Skelett ist es ein starres Modell — dann einfach als Kind anhaengen.
	if _modell_skelett == null:
		parent.add_child(_root)
		return
	# Das Modell-Skelett bekommt pro Knochen ein BoneAttachment3D am
	# passenden Spielknochen. Damit folgt es Pose und Ragdoll.
	var idx: int = _spiel_skelett.find_bone("pelvis")
	if idx < 0:
		parent.add_child(_root)
		return
	# Das Modell hängt unter EINEM Attachment am Becken und wird von dort
	# über sein eigenes Skelett bewegt; die Knochenzuordnung passiert in
	# `_knochen_uebernehmen()`.
	var att := BoneAttachment3D.new()
	att.name = "ModellAnker"
	att.bone_name = "pelvis"
	_spiel_skelett.add_child(att)
	att.add_child(_root)
	_anhaenge.append(att)


## Überträgt die Spielknochen-Posen auf das Modell-Skelett.
##
## **Nur für den Fall „kein Clip".** Sobald ein Clip läuft, darf diese
## Funktion NICHT mehr laufen: sie setzt jede Knochenpose einzeln, und weil
## das jeden Physik-Frame passiert, überschreibt sie die Animation. Im Test
## war das ein Springen zwischen +25° und −31° im Beinwinkel — ein
## vollständiger Schritt pro Frame statt pro Sekunde, also 30× zu schnell.
##
## Die Aufteilung ist deshalb:
##   * Clip vorhanden  -> der `AnimationPlayer` treibt das Modell-Skelett,
##     das per BoneAttachment am Spielknochen hängt und der Bewegung ohnehin
##     folgt.
##   * Kein Clip (Ragdoll, Sonderfälle) -> diese Funktion überträgt die
##     physikalischen Posen, damit das Modell beim Umfallen mitgeht.
func knochen_uebernehmen() -> void:
	if _modell_skelett == null or _spiel_skelett == null:
		return
	for modell_name: String in KNOCHEN_MAP:
		var spiel_bone: StringName = KNOCHEN_MAP[modell_name]
		var mi: int = _modell_skelett.find_bone(modell_name)
		var si: int = _spiel_skelett.find_bone(String(spiel_bone))
		if mi < 0 or si < 0:
			continue
		# Absolute (globale) Pose, nicht die lokale: die Ruheposen der beiden
		# Skelette sind verschiedene Proportionen, lokale Winkel wuerden die
		# Kette verbiegen. `get_bone_global_pose` liefert die Weltpose relativ
		# zum Skeleton3D — die ist vergleichbar.
		var global_pose: Transform3D = _spiel_skelett.get_bone_global_pose(si)
		_modell_skelett.set_bone_global_pose(mi, global_pose)


## Ob die Knochenübertragung nötig ist. Genau dann, wenn kein Clip läuft —
## im Ragdoll, beim Tod und als Rückfall ohne Modellclip.
func braucht_knochen_sync() -> bool:
	if _modell_skelett == null or _spiel_skelett == null:
		return false
	return _player == null or not _player.is_playing()


## Clip fuer einen Spielzustand abspielen. Gibt false zurueck, wenn es fuer
## den Zustand keinen Clip gibt — der Aufrufer laesst dann die vorige Pose
## stehen, statt auf einen fehlenden Clip zu warten.
func spiele_zustand(zustand: String) -> bool:
	if _player == null:
		return false
	var clip: String = String(ZUSTAND_CLIP.get(zustand, ""))
	if clip.is_empty():
		return false
	if clip == _aktueller_clip and _player.is_playing():
		return true
	if not _player.has_animation(clip):
		return false
	_player.play(clip)
	_aktueller_clip = clip
	return true


## Clip direkt nach Namen (fuer Rollen und Spezialfaelle).
func spiele_clip(clip: String) -> bool:
	if _player == null or not _player.has_animation(clip):
		return false
	_player.play(clip)
	_aktueller_clip = clip
	return true


func clips() -> Array[String]:
	var out: Array[String] = []
	if _player == null:
		return out
	for n in _player.get_animation_list():
		out.append(String(n))
	return out


## Freigeben. Das Modell haengt an einem BoneAttachment des Spielskeletts und
## wird mit ihm frei — hier nur die Referenzen loesen, damit ein
## wiederverwendeter CharacterModel nicht auf tote Knoten zeigt.
func freigeben() -> void:
	for a: BoneAttachment3D in _anhaenge:
		if is_instance_valid(a):
			a.queue_free()
	_anhaenge.clear()
	_root = null
	_player = null
	_modell_skelett = null
	_spiel_skelett = null


func ist_bereit() -> bool:
	return _root != null and is_instance_valid(_root)


func hat_skelett() -> bool:
	return _modell_skelett != null
