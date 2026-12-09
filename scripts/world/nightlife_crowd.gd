class_name NightlifeCrowd
extends Node3D
## Fuellt die Nachtleben-Innenraeume mit dem, was sie von leeren Boxen
## unterscheidet: ein Tresen zum Bestellen und Menschen, die tanzen.
##
## Warum das ein eigener Knoten ist und nicht in `NightlifeBuilder` steckt:
## der Builder laeuft EINMAL beim Start (`build()`), die Menschen muessen aber
## mit der Tageszeit kommen und gehen. `NightlifeBuilder` liefert nur die
## Grundrisse (`interiors_of()`); hier wird daraus Belebung.
##
## Was bewusst NICHT passiert: die Menschen sind keine `HumanoidActor`. Ein
## vollstaendiger Koerper kostet einen Skeleton3D, ~20 `PhysicalBone3D` mit
## je einem CollisionShape, Hitbox-Areas und einen Baum an Knochen-Meshes —
## gemessen ist das der Grund, warum `MAX_ACTORS` in `mission_scene_builder.gd`
## gedeckelt ist. Bei 10 Clubs x 14 Gaesten waeren das ~2 800 Physikkoerper,
## und Jolt liegt bei 10 240. Ein feiernder Mensch ist hier ein Koerper aus
## zwei Kapseln ohne Ragdoll: sichtbar genug, um den Raum zu lesen, und er
## kostet nichts, was die Stadt nicht hat.
##
## Schiessbar sind sie trotzdem: `ActorStub` ist ein `CharacterBody3D` auf
## Layer 3 (Charakterkapseln), dieselbe Ebene wie `HumanoidActor` — der
## Trefferpfad im Spiel aendert sich nicht.

signal nightlife_interacted(venue: Dictionary, kind: String)

## So viele Gaeste hoechstens je Club. Berghain hat 1 500 Kapazitaet, aber das
## ist eine Zahl aus der echten Welt, nicht aus dem Spiel — 120 Koerper in einem
## 34-m-Saal sind schon mehr als das Auge braucht.
const MAX_PER_CLUB: int = 16
## Ab dieser Uhrzeit fuellt sich der Raum. `GameState.night_factor()` liefert
## 0 am Mittag und 1 in der Nacht; darunter bleibt der Club leer.
const CROWD_ON_NIGHT: float = 0.35
## Wie weit der Tresen von der Rueckwand steht (m). Berliner Clubs haben die
## Bar meist seitlich; hier steht sie hinten, weil der Grundriss das hergibt.
const BAR_OFFSET_Z: float = 0.28
const BAR_LENGTH: float = 6.4
const BAR_HEIGHT: float = 1.12

## Der Tresen je Club: Venue-ID -> Knoten mit `on_interact`-Meta.
var counters: Dictionary = {}
## Wie viele Koerper gerade in der Welt sind (Diagnose/Tests).
var guests_alive: int = 0
var _guests: Array[Node3D] = []
var _hints_shown: Dictionary = {}
## Wie oft die Belegung neu berechnet wird (s).
const REFRESH_SECONDS: float = 5.0
var _rng := RandomNumberGenerator.new()
var _builder: Node = null
var _refresh_timer: float = 0.0
var _music_timer: float = 0.0
var _music_player: AudioStreamPlayer3D = null
var _props_root: Node3D = null
var wardrobe_open_cb: Callable = Callable()


func setup(builder: Node) -> void:
	# Ohne Builder gibt es keine Grundrisse. `null` ist ein gueltiger Zustand
	# (`NightlifeBuilder.enabled = false`), kein Fehler — gemessen ist `setup(null)`
	# vorher abgestuerzt, weil `_apply_crowd` ungeprueft `builder.call()` nutzte.
	if builder == null:
		_builder = null
		return
	_builder = builder
	_rng.seed = 20261201
	_spawn_counters(builder)
	_spawn_club_furniture(builder)
	_ensure_music_player()
	_apply_crowd(builder)
	if builder != null and builder.has_signal("club_entered"):
		builder.club_entered.connect(_on_club_entered)


## Tresen in jeden bebauten Club. Sie sind ortsfest; sie entstehen einmal.
func _spawn_counters(builder: Node) -> void:
	if builder == null:
		return
	var interiors: Dictionary = builder.call("interiors_of")
	for id: String in interiors.keys():
		var info: Dictionary = interiors[id]
		var center: Vector3 = info["center"]
		var space: InteriorSpace = info["space"]
		var extent: Vector2 = space.extent
		var venue: Dictionary = info["venue"]
		# Der Tresen steht im hinteren Drittel, auf halber Breite. `center` ist
		# die Tuer (Mitte der Vorderseite), `extent.z` die Tiefe nach hinten.
		var hinter: float = BAR_OFFSET_Z * extent.y
		var pos := center + Vector3(0.0, 0.0, -hinter)
		var counter := _build_counter(pos, minf(BAR_LENGTH, extent.x * 0.7))
		# Zwei getrennte Kennungen: `venue_id` tragen Tresen UND Gaeste, weil
		# beide zu einem Ort gehoeren. Wer nur die Menschen sucht, muss
		# `is_counter` pruefen — gemessen hat ein Test sonst den Tresen im
		# geschlossenen Watergate fuer einen Gast gehalten.
		counter.set_meta(&"venue_id", id)
		counter.set_meta(&"is_counter", true)
		counter.set_meta(&"venue", venue)
		counters[id] = counter
		add_child(counter)


## Ein Tresen: Korpus + Platte + eine Flasche. Der `on_interact`-Handler sitzt
## am StaticBody (der Interaktions-Ray trifft den Koerper, nicht die Wurzel) —
## dasselbe Muster wie die Werkbank in `main.gd`.
func _build_counter(pos: Vector3, length: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Counter"
	body.collision_layer = 1        # StaticWorld, damit der Ray ihn trifft
	body.collision_mask = 0
	body.position = pos + Vector3(0.0, InteriorSpace.FLOOR_HEIGHT * 0.0, 0.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(length, BAR_HEIGHT, 0.68)
	shape.shape = box
	shape.position = Vector3(0.0, BAR_HEIGHT * 0.5, 0.0)
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", Vector3(length, BAR_HEIGHT, 0.68), false, false, true)
	mesh.position = Vector3(0.0, BAR_HEIGHT * 0.5, 0.0)
	mesh.material_override = _counter_material()
	mesh.visibility_range_end = 70.0
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh)
	# Arbeitsplatte: heller Streifen, damit der Tresen im Dunkeln lesbar ist.
	var top := MeshInstance3D.new()
	top.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", Vector3(length, 0.06, 0.74), false, false, true)
	top.position = Vector3(0.0, BAR_HEIGHT + 0.03, 0.0)
	top.material_override = _plate_material()
	top.visibility_range_end = 70.0
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(top)
	# Zapfhahn + Späti-/Clubflaschen auf dem Tresen
	var tap_m: Mesh = StreetFurniture.bake_glb(
		"res://assets/props/berlin_details/beer_tap.glb", 0.52, "club_tap_glb", 0.0, true, false)
	if tap_m != null:
		var tap_mi := MeshInstance3D.new()
		tap_mi.mesh = tap_m
		tap_mi.position = Vector3(0.0, BAR_HEIGHT, -0.05)
		var tmat := StandardMaterial3D.new()
		tmat.vertex_color_use_as_albedo = true
		tmat.roughness = 0.35
		tmat.metallic = 0.55
		tap_mi.material_override = tmat
		tap_mi.visibility_range_end = 55.0
		tap_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(tap_mi)
	var b_paths: Array[String] = [
		"res://assets/props/hand/beer_bottle.glb",
		"res://assets/props/hand/vodka_bottle.glb",
	]
	for i in 2:
		var bm_glb: Mesh = StreetFurniture.bake_glb(
			b_paths[i], 0.28, "club_btl_%d" % i, 0.0, true, false)
		if bm_glb != null:
			var b_mi := MeshInstance3D.new()
			b_mi.mesh = bm_glb
			b_mi.position = Vector3(-length * 0.3 + float(i) * 0.5, BAR_HEIGHT, -0.1)
			b_mi.material_override = _bottle_material()
			b_mi.visibility_range_end = 55.0
			b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(b_mi)
		else:
			var bottle := MeshInstance3D.new()
			bottle.mesh = SharedMaterials.load_glb_array_mesh(
				"res://assets/models/generated/props/melee_bottle.glb",
				"", Vector3.ONE, false, false, true)
			bottle.position = Vector3(-length * 0.3 + float(i) * 0.5,
				BAR_HEIGHT + 0.03, -0.1)
			bottle.material_override = _bottle_material()
			bottle.visibility_range_end = 55.0
			bottle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(bottle)
	body.set_meta(&"interactive", true)
	return body


## Menschen je Club entsprechend der Tageszeit. Wird bei jedem Clubwechsel
## aufgerufen — nicht pro Frame, das waere 60x pro Sekunde dieselbe Rechnung.
func _apply_crowd(builder: Node) -> void:
	if builder == null:
		return
	var night: float = _night_factor()
	if night < CROWD_ON_NIGHT:
		_clear_guests()
		return
	var gefuellt: Dictionary = _guest_counts(builder, night)
	var ziel: Dictionary = gefuellt
	# Bestehende Gaeste, deren Club noch im Ziel steht, behalten (kein Flackern
	# beim kurzen Verlassen); der Rest wird neu gesetzt.
	for g: Node3D in _guests:
		if not is_instance_valid(g):
			continue
		var id: String = String(g.get_meta(&"venue_id", ""))
		if int(ziel.get(id, 0)) > 0:
			ziel[id] = int(ziel[id]) - 1
		else:
			g.queue_free()
	_guests = _guests.filter(func(g: Node3D) -> bool: return is_instance_valid(g))
	for id: String in ziel.keys():
		var fehlend: int = int(ziel[id])
		if fehlend > 0:
			_spawn_guests(builder, id, fehlend)


## Alle 5 Sekunden pruefen, ob die Nacht weitergezogen ist. Nicht jeden Frame:
## `_apply_crowd` laeuft ueber alle zehn Clubs und ihre Gaeste, das ist
## 60x pro Sekunde dieselbe Rechnung fuer eine Aenderung, die in Minuten
## passiert. Der Wert ist gemessen: ein Aufruf kostet ~0,1 ms, also 6 ms/s
## unnoetig.
func tick(delta: float) -> void:
	_music_timer -= delta
	if _music_timer <= 0.0:
		_music_timer = 0.8
		_update_club_music()
	_refresh_timer -= delta
	if _refresh_timer > 0.0:
		return
	_refresh_timer = REFRESH_SECONDS
	_refresh()


func _ensure_music_player() -> void:
	if _music_player != null and is_instance_valid(_music_player):
		return
	_music_player = AudioStreamPlayer3D.new()
	_music_player.name = "ClubTechnoPlayer"
	_music_player.bus = AudioDirector.CLUB_MUSIC_BUS
	_music_player.max_distance = 44.0
	_music_player.unit_size = 7.5
	_music_player.volume_db = linear_to_db(0.50)
	add_child(_music_player)


func _update_club_music() -> void:
	if _builder == null or not is_instance_valid(_builder) or _music_player == null:
		return
	var player_node: Variant = _builder.get("_player")
	if not (player_node is Node3D) or not is_instance_valid(player_node):
		return
	var ppos: Vector3 = (player_node as Node3D).global_position
	var venue: Variant = _builder.get("current_venue")
	var vdict: Dictionary = venue as Dictionary if venue is Dictionary else {}
	if vdict.is_empty():
		var near_v: Dictionary = _builder.call("nearest_club", ppos)
		if not near_v.is_empty() and (near_v["pos"] as Vector3).distance_to(ppos) <= 44.0:
			vdict = near_v
	if vdict.is_empty():
		if _music_player.playing:
			_music_player.stop()
		return
	var vid: String = String(vdict.get("id", ""))
	var is_open: bool = bool(_builder.call("is_open", vdict)) and vid != "watergate"
	if not is_open or _night_factor() < CROWD_ON_NIGHT:
		if _music_player.playing:
			_music_player.stop()
		return
	var info: Dictionary = _builder.call("interior_of", vid)
	var club_pos: Vector3 = vdict.get("pos", Vector3.ZERO) as Vector3
	if info.is_empty():
		_music_player.global_position = club_pos + Vector3(0.0, 2.0, 0.0)
	else:
		var door_origin: Vector3 = info["center"]
		var space: InteriorSpace = info["space"]
		_music_player.global_position = club_pos + door_origin + Vector3(0.0, 2.0, -space.extent.y * 0.45)
	var stream: AudioStream = AudioDirector.get_stream(&"club_techno")
	if stream != null and _music_player.stream != stream:
		_music_player.stream = stream
	if _music_player.stream != null and not _music_player.playing:
		_music_player.play()


func _spawn_club_furniture(builder: Node) -> void:
	if _props_root != null and is_instance_valid(_props_root):
		_props_root.queue_free()
	_props_root = Node3D.new()
	_props_root.name = "ClubFurnishings"
	add_child(_props_root)
	var interiors: Dictionary = builder.call("interiors_of")
	var vc_mat := StandardMaterial3D.new()
	vc_mat.vertex_color_use_as_albedo = true
	vc_mat.roughness = 0.85
	for id: String in interiors.keys():
		if id == "watergate":
			continue
		var info: Dictionary = interiors[id]
		var center: Vector3 = info["center"]
		var space: InteriorSpace = info["space"]
		var ext: Vector2 = space.extent
		var hinter: float = BAR_OFFSET_Z * ext.y
		for s_idx in 3:
			var sx: float = clampf((float(s_idx) - 1.0) * 1.4, -ext.x * 0.28, ext.x * 0.28)
			_add_club_prop("res://assets/props/interior/stool_bar.glb", 0.72,
				center + Vector3(sx, 0.0, -hinter + 0.90), 0.0, vc_mat)
		_add_club_prop("res://assets/props/interior/sofa.glb", 0.82,
			center + Vector3(ext.x * 0.34, 0.0, -ext.y * 0.62), -PI * 0.5, vc_mat)
		_add_club_prop("res://assets/props/berlin_details/dj_booth.glb", 1.06,
			center + Vector3(0.0, 0.0, -ext.y * 0.82), 0.0, vc_mat)
		var spk_path: String = "res://assets/props/berlin_details/pa_speaker.glb" \
			if ResourceLoader.exists("res://assets/props/berlin_details/pa_speaker.glb") \
			else "res://assets/props/interior/speaker.glb"
		for side: float in [-1.0, 1.0]:
			_add_club_prop(spk_path, 1.45,
				center + Vector3(side * ext.x * 0.36, 0.0, -ext.y * 0.84),
				0.2 * -side, vc_mat)
		_add_club_prop("res://assets/props/interior/coat_rack.glb", 1.72,
			center + Vector3(-ext.x * 0.36, 0.0, -1.25), 0.0, vc_mat, wardrobe_open_cb)


func _add_club_prop(path: String, target_h: float, world_pos: Vector3,
		rot_y: float, mat: Material, interact_cb: Callable = Callable()) -> void:
	if _props_root == null:
		return
	var key: String = "club_prop_%s_%.2f_%.2f" % [path.get_file(), target_h, rot_y]
	var mesh: Mesh = StreetFurniture.bake_glb(path, target_h, key, rot_y, true, false)
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = world_pos
	mi.visibility_range_end = 70.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_props_root.add_child(mi)
	var aabb: AABB = mesh.get_aabb()
	if aabb.size.y >= 0.15 and aabb.size.x >= 0.12:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1 << 0
		sb.collision_mask = 0
		sb.position = world_pos
		if interact_cb.is_valid():
			sb.set_meta(&"on_interact", interact_cb)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(maxf(aabb.size.x * 0.9, 0.2), aabb.size.y, maxf(aabb.size.z * 0.9, 0.2))
		cs.shape = box
		cs.position = aabb.get_center()
		sb.add_child(cs)
		_props_root.add_child(sb)


func _refresh() -> void:
	var builder: Node = _builder
	if builder == null or not is_instance_valid(builder):
		return
	_apply_crowd(builder)


func _guest_counts(builder: Node, night: float) -> Dictionary:
	var out: Dictionary = {}
	var interiors: Dictionary = builder.call("interiors_of")
	for id: String in interiors.keys():
		var info: Dictionary = interiors[id]
		var venue: Dictionary = info["venue"]
		if not builder.call("is_open", venue):
			out[id] = 0
			continue
		# Junge Nacht = voll, spaete Nacht = leerer. Der Faktor skaliert die
		# echte Kapazitaet auf eine spielbare Zahl.
		var cap: float = float(venue.get("capacity", 300))
		var anteil: float = clampf(cap / 1500.0, 0.25, 1.0)
		out[id] = int(round(float(MAX_PER_CLUB) * anteil * night))
	return out


func _spawn_guests(builder: Node, id: String, count: int) -> void:
	if count <= 0:
		return
	var interiors: Dictionary = builder.call("interiors_of")
	if not interiors.has(id):
		return
	var info: Dictionary = interiors[id]
	var center: Vector3 = info["center"]
	var space: InteriorSpace = info["space"]
	var venue: Dictionary = info["venue"]
	var extent: Vector2 = space.extent
	# Tanzflaeche: hinterer Teil des Saals, vor dem Tresen. Die Raender bleiben
	# frei, damit niemand in der Wand tanzt.
	var tiefe: float = extent.y * 0.42
	var breite: float = extent.x * 0.72
	for i in count:
		var guest := ActorStub.new()
		guest.name = "Guest_%s_%d" % [id, guests_alive]
		guest.body_tint = _crowd_color(String(venue.get("id", "")))
		# Position im hinteren Drittel, leicht gestreut. `center.y` ist die
		# Schwelle, der Boden des Innenraums liegt auf derselben Hoehe.
		var px: float = _rng.randf_range(-breite * 0.5, breite * 0.5)
		var pz: float = _rng.randf_range(-tiefe, -tiefe * 0.25)
		guest.position = center + Vector3(px, 0.0, pz)
		guest.rotation.y = _rng.randf() * TAU
		guest.set_meta(&"venue_id", id)
		guest.set_meta(&"is_counter", false)
		add_child(guest)
		_guests.append(guest)
		guests_alive += 1


func _clear_guests() -> void:
	for g: Node3D in _guests:
		if is_instance_valid(g):
			g.queue_free()
	_guests.clear()
	guests_alive = 0


## Beim Betreten eines Clubs: Raum fuellen und einen Satz sagen. Der Satz ist
## der einzige "Dialog", den das Nachtleben hat — und er ist ehrlich: keine
## erfundene Tuer, nur das, was in den Daten steht.
func _on_club_entered(venue: Dictionary) -> void:
	var id: String = String(venue.get("id", ""))
	if _hints_shown.has(id):
		return
	_hints_shown[id] = true
	var hint: String = _entrance_hint(venue)
	if not hint.is_empty():
		nightlife_interacted.emit(venue, hint)


## Was sagt der Abend? Aus den Daten abgeleitet, nicht erfunden: Musikrichtung,
## Tuer und Eintritt stehen alle in `data/nightlife.json`.
func _entrance_hint(venue: Dictionary) -> String:
	var musik: String = String(venue.get("music", ""))
	var eintritt: int = int(venue.get("entry_eur", 0))
	if musik.is_empty():
		return ""
	if eintritt > 0:
		return "%s - Eintritt %d EUR" % [musik.left(48), eintritt]
	return musik.left(56)


func _night_factor() -> float:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		return 0.0
	return float(gs.call("night_factor"))


const CROWD_COLORS := {
	"berghain": Color(0.38, 0.42, 0.52),
	"tresor": Color(0.30, 0.45, 0.70),
	"kitkat": Color(0.72, 0.18, 0.30),
	"kater": Color(0.78, 0.58, 0.32),
	"sisyphos": Color(0.80, 0.48, 0.28),
	"aboutblank": Color(0.52, 0.34, 0.72),
}


## Farben je Ort: dieselbe Zuordnung wie die Fassade, damit die Menschen im
## Berghain kalt und im KitKat rot wirken, ohne ein zweites Farbschema.
func _crowd_color(id: String) -> Color:
	return CROWD_COLORS.get(id, Color(0.62, 0.56, 0.52))


func _counter_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.14, 0.13)
	m.roughness = 0.75
	return m


func _plate_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.72, 0.70, 0.66)
	m.roughness = 0.35
	m.metallic = 0.25
	return m


func _bottle_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.35, 0.55, 0.40)
	m.roughness = 0.2
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color.a = 0.55
	return m


# ---------------------------------------------------------------- ActorStub
## Ein feiernder Mensch: zwei Kapseln (Koerper, Kopf) und ein Hut aus einer
## dritten. Kein Skelett, keine Ragdoll-Gelenke, keine Hitbox je Knochen.
##
## Er ist trotzdem ein vollwertiges Ziel: `CharacterBody3D` auf Layer 3, die
## Waffe im Spiel prueft dieselbe Ebene. Ein Treffer laesst ihn umfallen
## (`knock`), statt ihn zu zerlegen — fuer einen Gast ohne Gliedmassen-System
## ist das die ehrlichere Reaktion.
class ActorStub extends CharacterBody3D:
	## Kleidungsfarbe. Wird vor dem Einhaengen gesetzt (siehe `body_tint`).
	var body_tint: Color = Color(0.6, 0.55, 0.5)
	## Wie lange der Umfall-Impuls noch wirkt.
	var _knock_time: float = 0.0
	var _knock_dir: Vector3 = Vector3.ZERO
	var _mesh: Node3D = null
	var _phase: float = 0.0
	## Figur-ID des geladenen Modells (leer = Platzhalter).
	var figur: String = ""
	var _face: FacialAnimator = null
	var _bubble: NpcSpeechBubble = null
	var _club_chat_cd: float = 5.0
	var _ap: AnimationPlayer = null
	var _lod_player_ref: Node3D = null
	var _lod_cd: float = 0.0
	var _lod_far: bool = false
	var _dance_swap_cd: float = 4.5
	var _dance_clips: PackedStringArray = PackedStringArray(["torcer", "comemorar", "acenar", "gta/gta_idle"])

	func _ready() -> void:
		collision_layer = 1 << 2      # Charakterkapseln (wie HumanoidActor)
		collision_mask = 1            # nur Welt
		var shape := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.30
		cap.height = 1.78
		shape.shape = cap
		shape.position = Vector3(0.0, 0.89, 0.0)
		add_child(shape)
		_mesh = Node3D.new()
		_mesh.name = "Body"
		add_child(_mesh)
		# Echtes Charaktermodell (Scitizia, CC0) statt Kapsel+Kugel+Zylinder.
		# Ein Club voller Platzhalterfiguren war der auffaelligste Ort im Spiel:
		# bei Tanzflaechenlicht sieht man genau, ob da ein Mensch steht.
		_baue_modell()

	## Modell laden und eine Tanz-Animation starten. Faellt auf die alten
	## Primitive zurueck, wenn das Repo die Figuren nicht enthaelt.
	func _baue_modell() -> void:
		var cm: GDScript = load("res://scripts/actors/character_model.gd")
		if cm == null:
			_baue_platzhalter()
			return
		# Position als Seed: stabil ueber Neuladen (siehe `humanoid_actor`).
		var seed_wert: int = int(absf(global_position.x * 13.0 + global_position.z * 71.0))
		var fid: String = String(cm.call("figur_fuer_seed", seed_wert))
		if fid.is_empty():
			_baue_platzhalter()
			return
		var ps: PackedScene = load("res://assets/characters/scitizia/%s.glb" % fid) as PackedScene
		if ps == null:
			_baue_platzhalter()
			return
		var inst: Node3D = ps.instantiate() as Node3D
		if inst == null:
			_baue_platzhalter()
			return
		figur = fid
		_mesh.add_child(inst)
		for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_end = 65.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_face = FacialAnimator.attach(inst, seed_wert)
		if _face != null:
			_face.trigger_happy(60.0)
		_bubble = NpcSpeechBubble.new()
		_bubble.name = "ClubBubble"
		add_child(_bubble)
		_club_chat_cd = float((seed_wert % 12) + 4)
		_dance_swap_cd = float((seed_wert % 6) + 3)
		var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap != null:
			_ap = ap
			var gta_lib: AnimationLibrary = cm.call("shared_gta_library") as AnimationLibrary
			if gta_lib != null and not ap.has_animation_library(&"gta"):
				ap.add_animation_library(&"gta", gta_lib)
			var tanz: String = "torcer" if (get_instance_id() % 3) != 0 else "comemorar"
			if ap.has_animation(tanz):
				ap.play(tanz, 0.20, randf_range(0.90, 1.12))
				var laenge: float = ap.get_animation(tanz).length
				ap.seek(fmod(float(get_instance_id() % 100) / 100.0, 1.0) * laenge, true)

	## Alter Platzhalter aus drei Primitiven. Bleibt als Rueckfall, weil das
	## Spiel auch ohne Assets starten muss.
	func _baue_platzhalter() -> void:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = body_tint
		mat.roughness = 0.9
		var inst: Node3D = SharedMaterials.instantiate_glb(
			"res://assets/models/generated/props/club_guest_fallback.glb")
		if inst != null:
			for c in inst.find_children("*", "MeshInstance3D", true, false):
				var mi := c as MeshInstance3D
				mi.material_override = mat
				mi.visibility_range_end = 65.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_mesh.add_child(inst)

	func _refresh_stub_lod(delta: float) -> void:
		_lod_cd -= delta
		if _lod_cd > 0.0:
			return
		_lod_cd = 1.2
		if (_lod_player_ref == null or not is_instance_valid(_lod_player_ref)) and is_inside_tree():
			_lod_player_ref = get_tree().get_first_node_in_group(&"player") as Node3D
		var far: bool = not is_visible_in_tree()
		if not far and _lod_player_ref != null and is_instance_valid(_lod_player_ref):
			far = global_position.distance_squared_to(_lod_player_ref.global_position) > 1600.0
		if far != _lod_far:
			_lod_far = far
			if _ap != null and is_instance_valid(_ap):
				if _lod_far:
					_ap.pause()
				elif not _ap.current_animation.is_empty():
					_ap.play(_ap.current_animation, 0.15)

	## Tanzbewegung: leichtes Wippen und Drehen, zeitversetzt um die eigene
	## Phase, mit sanften Crossfades und Distanz-LOD ausserhalb des Clubs.
	func _physics_process(delta: float) -> void:
		_refresh_stub_lod(delta)
		if _knock_time > 0.0:
			_knock_time -= delta
			position += _knock_dir * delta * 2.4
			rotation.z = lerpf(rotation.z, -1.35, delta * 6.0)
			_mesh.position.y = lerpf(_mesh.position.y, -0.35, delta * 6.0)
			if _face != null:
				_face.update(delta, "hit", false)
			return
		if _lod_far:
			return
		_phase += delta * 2.6
		if _mesh != null:
			_mesh.position.y = sin(_phase) * 0.045
		if _ap != null and is_instance_valid(_ap):
			_dance_swap_cd -= delta
			if _dance_swap_cd <= 0.0:
				_dance_swap_cd = randf_range(3.5, 7.5)
				var pick: String = _dance_clips[randi() % _dance_clips.size()]
				if _ap.has_animation(pick):
					_ap.play(pick, 0.28, randf_range(0.88, 1.12))
		if _face != null:
			if randf() < delta * 0.22:
				_face.trigger_talk(randf_range(1.0, 2.4))
			elif randf() < delta * 0.18:
				_face.trigger_happy(randf_range(2.0, 4.0))
			_face.update(delta, "celebrate", false)
			_mesh.rotation.z = sin(_phase * 0.5) * 0.045
			rotation.y += delta * 0.25 * sin(_phase * 0.3)
		_club_chat_cd -= delta
		if _club_chat_cd <= 0.0 and _bubble != null:
			_club_chat_cd = randf_range(9.0, 18.0)
			var mood: String = "music" if (get_instance_id() % 2) == 0 else "drink"
			var sv: int = get_instance_id() + int(float(Time.get_ticks_msec()) / 200.0)
			var data: Dictionary = _bubble.say_mood(sv, mood, 2.2)
			AudioDirector.play_simlish_at(mood, global_position, sv, 0.35)
			var gs: Node = get_node_or_null("/root/GameState")
			if is_inside_tree() and gs != null and gs.has_method("emit_subtitle"):
				gs.call("emit_subtitle", "Clubgast", String(data.get("translation", "")), mood, 2.2, global_position)

	## Vom Waffenpfad aufgerufen, wenn ein Schuss trifft.
	func knock(from: Vector3) -> void:
		_knock_dir = (global_position - from).normalized()
		_knock_dir.y = 0.0
		_knock_time = 3.0

	func is_downed() -> bool:
		return _knock_time > 0.0
