extends Node3D
## Berlin Underground — Szenen-Root. Baut die Welt komplett zur Laufzeit auf,
## damit es keine zerbrechlichen .tscn-Verkettungen gibt und Headless-Tests
## exakt dieselbe Welt erzeugen wie der Spieler sieht.

@export var headless_smoke: bool = false
@export var spawn_props: bool = true
@export var spawn_npcs: bool = true
## U-Bahn-Netz aus echten Berliner Zugangsdaten (Roadmap 3.1).
## Abschaltbar: ohne Daten bleibt die Stadt exakt wie vorher.
@export var build_transit: bool = true
## Tag/Nacht-Zyklus (Sky3D, MIT). Ohne das Addon bleibt der statische Himmel —
## `WorldEnvironmentSetup.build_into()` faellt dann automatisch zurueck.
@export var build_day_cycle: bool = true
## Wetter (Regen/Schnee/Sturm/Nebel). Eigener Code, keine Abhaengigkeit.
@export var build_weather: bool = true

var player: PlayerController = null
var chunk_root: Node3D = null
var actor_root: Node3D = null
var prop_root: Node3D = null
var traffic: TrafficManager = null
var prop_culler: PropCuller = null
var prop_batcher: PropBatcher = null
var police: PoliceDirector = null
var missions: MissionSystem = null
var workbench: Workbench = null
var mission_scenes: MissionScene = null
var world_env: Environment = null
var light_zones: LightZones = null
var _atmosphere_timer: float = 0.0
## Nachbau-Takt fuer die U-Bahn-Zugaenge (s. `_process`).
var _transit_timer: float = 0.0
var workbench_station: Node3D = null
var hud: GameHUD = null
var transit: TransitNetwork = null
## Benutzbarer OePNV: der Zug, in den man einsteigt (Kind von `transit`).
var transit_ride: TransitRide = null
## Gang: bis zu drei rekrutierte Mitglieder, die folgen und mitkaempfen.
var gang: GangSystem = null
## Berlins echtes Nachtleben: Clubs als begehbare Gebaeude, Partymeilen als
## Strassenzuege. Daten aus `data/nightlife.json` (echte Adressen, 1:6 verdichtet).
var nightlife: NightlifeBuilder = null
## Tresen und tanzende Menschen in den Clubs (`NightlifeCrowd`). Getrennt vom
## Builder, weil die Menschen mit der Tageszeit kommen und gehen, die
## Grundrisse aber nur einmal entstehen.
var crowd: NightlifeCrowd = null
## Berlins echte Parks (`ParkBuilder`): 12 Flaechen mit Terrain, Vegetation,
## Wegen und Kriminalitaetszonen aus `data/parks.json`.
var parks: ParkBuilder = null
## Preis fuer ein Getraenk an der Theke (EUR). Ortsunabhaengig, weil die Daten
## keine Getraenkepreise enthalten — eine Zahl, die ueberall gilt, ist ehrlicher
## als zehn erfundene.
const BAR_DRINK_PRICE: int = 6
## Tag/Nacht-Zyklus (Sky3D) oder null, wenn das Addon fehlt/abgeschaltet ist.
var sky: Node = null
var weather: WeatherSystem = null
## Gab es seit dem letzten Abklingen Fahndung? Fuer `survive_wanted`-Auftraege.
var _was_wanted: bool = false
var _pawns_spawned: bool = false
var _spawned_prop_chunks: Dictionary = {}
## Ampel-Linsen je Chunk: {coord: {orte: Array[Vector3], gruen: Array[bool], takt: float}}
var _ampel_licht: Dictionary = {}
## Stadtgrundbett (synthetisiertes Fernverkehrs-Rauschen), laeuft als Loop.
var _ambience: AudioStreamPlayer = null
var _ambience_started: bool = false
var prop_count: int = 0

## Strassenobjekte: Muelltonnen, Kisten, Faesser, Fahrraeder, Stuehle, Schilder.
## Verteilt deterministisch pro Chunk (fester Seed aus der Chunk-Koordinate) und
## als Kind des Chunk-Knotens. Dadurch:
##   * keine Props im Nichts, waehrend ein Chunk noch laedt,
##   * Props werden mit ihrem Chunk freigegeben (RAM-Deckel),
##   * beim Zurueckkommen in einen Chunk entsteht exakt dieselbe Szene.
const PROP_KINDS: Array[Dictionary] = [
	{"id": &"crate", "size": Vector3(0.7, 0.7, 0.7), "mass": 18.0, "material": &"wood", "color": Color(0.45, 0.32, 0.18), "model": "res://assets/props/quaternius/Crate.glb"},
	{"id": &"bin", "size": Vector3(0.62, 1.0, 0.62), "mass": 26.0, "material": &"metal", "color": Color(0.16, 0.22, 0.20), "model": "res://assets/props/city/lixeira.glb"},
	{"id": &"barrel", "size": Vector3(0.55, 0.95, 0.55), "mass": 34.0, "material": &"metal", "color": Color(0.55, 0.42, 0.10), "explosive": true, "model": "res://assets/props/quaternius/Barrel.glb"},
	{"id": &"chair", "size": Vector3(0.5, 0.9, 0.5), "mass": 6.0, "material": &"plastic", "color": Color(0.30, 0.10, 0.10), "model": "res://assets/props/quaternius/Chair_1.glb"},
	{"id": &"bike", "size": Vector3(0.4, 1.0, 1.7), "mass": 12.0, "material": &"metal", "color": Color(0.12, 0.12, 0.16), "model": "res://assets/props/city/bicicleta.glb"},
	{"id": &"sign", "size": Vector3(0.9, 1.6, 0.1), "mass": 9.0, "material": &"metal", "color": Color(0.75, 0.72, 0.35), "model": "res://assets/props/street/Sign_Stop.glb", "rot_y": -PI * 0.5},
	# Benzinkanister: nicht nur Deko, sondern Nachschub fuer die brennbare Spur
	# (`PlayerController.pickup_canister()`), aufgehoben mit E wie jeder Prop.
	{"id": &"canister", "size": Vector3(0.34, 0.46, 0.22), "mass": 5.0, "material": &"metal", "color": Color(0.72, 0.22, 0.10), "model": "res://assets/props/survival/GasCan.glb"},
]



func _ready() -> void:
	sky = WorldEnvironmentSetup.build_into(self, build_day_cycle)
	_build_containers()
	_build_player()
	_build_systems()
	_build_workbench()
	_build_mission_scenes()
	_build_atmosphere()
	_build_light_zones()
	_build_ambience()
	# Werkbank-Zustand an das Speichersystem haengen: das SaveSystem kennt die
	# Werkbank nicht (keine Szenenabhaengigkeit), bekommt sie aber ueber diese
	# beiden Callables beim Speichern gereicht.
	SaveSystem.bind_workbench_source(
		Callable(self, "_workbench_attachments_for_save"),
		Callable(self, "_workbench_parts_for_save"))
	ChunkStreamer.bind_player(player)
	ChunkStreamer.set_target_root(chunk_root)
	GorePool.bind_world(chunk_root)
	# Street-Props haengen an ihrem Chunk: sie entstehen, sobald der Chunk da ist,
	# und verschwinden mit ihm. Damit bleibt die Prop-Zahl pro Chunk konstant und
	# der Speicher gedeckelt (auch wenn Chunks asynchron nachgeladen werden).
	# Laternenbuchhaltung unabhaengig von `spawn_props`: das Nachtlicht braucht
	# die Positionen auch dann, wenn keine Props gestreamt werden (Tests,
	# Sparmodus).
	if not ChunkStreamer.chunk_loaded.is_connected(_on_chunk_loaded):
		ChunkStreamer.chunk_loaded.connect(_on_chunk_loaded)
	if not ChunkStreamer.chunk_unloaded.is_connected(_on_chunk_unloaded):
		ChunkStreamer.chunk_unloaded.connect(_on_chunk_unloaded)
	if spawn_props:
		_spawned_prop_chunks.clear()
		# Chunks aus einer vorherigen Szene koennen in der Autoload-Buchhaltung
		# stehen, obwohl ihre Nodes mit dem alten Szenenbaum gestorben sind.
		ChunkStreamer.prune_invalid()
	ChunkStreamer.force_load_at(player.global_position)
	if spawn_props:
		# Bereits synchron geladene Chunks (prozeduraler Pfad) sofort befuellen.
		for coord: Vector2i in ChunkStreamer.loaded_coords():
			_on_chunk_loaded(coord)
	if spawn_npcs:
		_spawn_npcs()
	_pawns_spawned = true
	if not headless_smoke:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Meldet die Laternen eines geladenen Chunks an `LightZones`. Ohne das
## wuesste der Licht-Pool nicht, wo seine Lichtquellen hingehoeren, und das
## Altbauviertel bliebe bei Nacht dunkel.
##
## Gelesen wird `ChunkGenerator.lamp_positions` — NICHT das `Lamps`-MultiMesh:
## `MultiMesh.get_instance_transform()` liefert im Headless-/Dummy-Renderer nur
## Nullwerte (am Minimalbeispiel gemessen: 3 Instanzen, alle `(0,0,0)`), die
## Instanzpuffer liegen im RenderingServer. Der Chunk-Generator schreibt die
## Weltpositionen deshalb beim Bauen selbst mit.
func _collect_lamps(chunk_node: Node3D) -> void:
	if light_zones == null:
		light_zones = get_node_or_null(NodePath("LightZones")) as LightZones
	if light_zones == null:
		return
	# `lamp_positions` ist ein Feld, keine Methode — `has_method()` greift hier
	# nicht (gemessen: Kandidaten blieben 0).
	if "lamp_positions" in chunk_node:
		var liste: Array = chunk_node.get("lamp_positions")
		light_zones.set_chunk_lamps(coord_from_chunk_name(chunk_node.name), liste)
		return
	var furniture: Node = chunk_node.find_child("StreetFurniture*", true, false)
	if furniture == null:
		return
	# Der Chunk hat keine Lampenbuchhaltung (fremder/gebackener Pfad): dann
	# bleiben seine Laternen dunkel, statt den Pool mit falschen Punkten zu
	# fuellen. Die Ampel-Masten tragen ohnehin kein Laternenlicht.


## Ampel-Linsen eines geladenen Chunks an den AudioDirector melden. Ohne das
## tickt beim Umschalten nichts — und das Ticken der Ost-Ampeln ist eines der
## wenigen Geraeusche, die eine Berliner Strasse unverwechselbar machen.
func _collect_ampels(chunk_node: Node3D) -> void:
	var coord: Vector2i = coord_from_chunk_name(chunk_node.name)
	if not "ampel_lenses" in chunk_node:
		return
	var orte: Array = chunk_node.get("ampel_lenses")
	var farben: Array = chunk_node.get("ampel_lens_green")
	_ampel_licht[coord] = {"orte": orte, "gruen": farben, "takt": 0.0}


## Ampeln ticken: alle paar Sekunden schaltet eine um. Der Zustand ist
## zufaellig, aber deterministisch aus der Chunk-Koordinate — beim Zurueckkommen
## tickt dieselbe Ampel im selben Rhythmus.
func _tick_ampeln(delta: float) -> void:
	if _ampel_licht.is_empty():
		return
	for coord: Vector2i in _ampel_licht:
		var eintrag: Dictionary = _ampel_licht[coord]
		eintrag["takt"] = float(eintrag.get("takt", 0.0)) + delta
		if float(eintrag["takt"]) < 6.0:
			continue
		eintrag["takt"] = 0.0
		var orte: Array = eintrag.get("orte", [])
		if orte.is_empty():
			continue
		# EINE Ampel dieses Chunks tickt, die naechste beim naechsten Mal —
		# alle gleichzeitig waere ein Metronom.
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(coord) ^ int(Time.get_ticks_msec() / 6000)
		var idx: int = rng.randi_range(0, orte.size() - 1)
		var gruen: Array = eintrag.get("gruen", [])
		var ist_gruen: bool = bool(gruen[idx]) if idx < gruen.size() else true
		AudioDirector.play_at(&"ampel_gruen" if ist_gruen else &"ampel_rot",
			orte[idx], 0.55, rng.randf_range(0.96, 1.05))


## Chunk entladen: seine Laternen aus dem Licht-Pool nehmen.
func _on_chunk_unloaded(coord: Vector2i) -> void:
	_spawned_prop_chunks.erase(coord)
	if light_zones != null:
		light_zones.clear_chunk_lamps(coord)
	_ampel_licht.erase(coord)


## "Chunk_4_5" -> Vector2i(4, 5). Fuer die Chunk-Buchhaltung der Laternen.
func coord_from_chunk_name(node_name: String) -> Vector2i:
	var teile: PackedStringArray = node_name.split("_")
	if teile.size() < 3:
		return Vector2i.ZERO
	return Vector2i(int(teile[1]), int(teile[2]))


func _build_containers() -> void:
	chunk_root = Node3D.new()
	chunk_root.name = "Chunks"
	add_child(chunk_root)
	actor_root = Node3D.new()
	actor_root.name = "Actors"
	add_child(actor_root)
	prop_root = Node3D.new()
	prop_root.name = "Props"
	add_child(prop_root)
	# Distanz-Culling fuer Props: gemessen lagen 83 von 101 Props weiter als
	# 120 m vom Spieler und kosteten trotzdem Draw Call + Solver-Zeit.
	prop_culler = PropCuller.new()
	prop_culler.name = "PropCuller"
	add_child(prop_culler)
	# Ruhende Props werden als MultiMesh gezeichnet: 6 Arten = 6 Draw Calls
	# statt 101. Der Batcher kennt nur die Darstellung, die Physik bleibt am
	# RigidBody. Reihenfolge: Culler zuerst (er entscheidet sichtbar), dann
	# Batcher (er zieht die Transforms nach) — im Baum ist es umgekehrt, weil
	# `_process` in Baumreihenfolge laeuft, deshalb `process_priority`.
	prop_batcher = PropBatcher.new()
	prop_batcher.name = "PropBatcher"
	prop_batcher.process_priority = 1
	add_child(prop_batcher)
	prop_culler.attach_batcher(prop_batcher)
	prop_batcher.attach_culler(prop_culler)


## Die Werkbank im Unterschlupf. Sie steht am Startpunkt, weil es im Spiel
## bisher keinen eigenen Innenraum gibt: "Unterschlupf" = die Ecke am Alex,
## in der der Spieler spawnt. Ein Gebaeude-Interior waere ein eigenes Thema.
##
## `WeaponBuilder.build_workbench_station()` liefert ein `StaticBody3D` mit
## `Area3D`; `player_controller._try_interact()` findet sie ueber den
## Interaktions-Ray (Layer 1 = StaticBody) und ruft `on_interact()`.
## Missionsszenen: baut beim Start die Figuren/Requisiten am Zielort und
## raeumt sie beim Abschluss ab. Ohne das war der Zielort einer Mission eine
## leere Koordinate — man lief hin, das Spiel zaehlte Ereignisse.
## Atmosphaere: Himmel, Nebel und Glow aus `Atmosphere`. Wird bei jedem
## Tageszeitwechsel neu angewendet (`_process`), weil Nebeldichte, Lichtfarbe
## und Glow von der Uhrzeit und der Zone abhaengen.
func _build_atmosphere() -> void:
	# Das Environment kann an einem Sky3D-Node oder am WorldEnvironment haengen
	# (build_into gibt je nach Pfad ein anderes zurueck).
	world_env = _find_environment()
	if world_env == null:
		return
	# Echter HDRI-Himmel zuerst. Gelingt das, faerbt `Atmosphere` nur noch
	# Nebel und Glow ein und laesst den Himmel stehen (siehe `apply_sky`).
	# Fehlt die HDRI, bleibt der prozedurale Verlauf — kein Fehler.
	HdriSky.apply_to(world_env)
	Atmosphere.apply(world_env, GameState.sun_elevation(),
		player.global_position.x if player != null else 0.0,
		player.global_position.z if player != null else 0.0)
	_atmosphere_timer = 0.0


## Stadtgrundbett: ein leiser, geloopter Rauschanteil, damit die Stadt nicht
## still steht, wenn niemand in der Naehe ist. 2D-Player (kein 3D-Positional),
## weil es von ueberall kommt — ein 3D-Player waere an einen Ort gebunden.
##
## Bewusst OHNE `play()` im Start: in der Headless-Pruefung hinterliess ein
## laufender 2D-Player bei `--quit-after` den Stream samt Playback als
## "2 ObjectDB instances were leaked" (gemessen). Ohne echte Audioausgabe
## (Sandbox) ist der Loop ohnehin nicht hoerbar; `_process` startet ihn erst,
## wenn die Audioausgabe Treiber meldet.
func _build_ambience() -> void:
	var stream: AudioStream = AudioDirector.get_stream(&"city_ambience")
	if stream == null:
		return
	_ambience = AudioStreamPlayer.new()
	_ambience.name = "CityAmbience"
	_ambience.stream = stream
	_ambience.volume_db = -14.0
	add_child(_ambience)


## Beim Verlassen der Szene den Loop stoppen: ein laufender
## `AudioStreamPlaybackWAV` haelt Stream und Playback am Leben und erscheint im
## Shutdown als "2 ObjectDB instances were leaked" (gemessen). Stoppen gibt
## beide frei.
func _exit_tree() -> void:
	if _ambience != null and _ambience.playing:
		_ambience.stop()


## Startet das Stadtbett, sobald es eine echte Audioausgabe gibt. Im
## Headless-Lauf bleibt es aus (kein Treiber, kein Ton).
func _ensure_ambience_playing() -> void:
	if _ambience == null or _ambience.playing or _ambience_started:
		return
	# Der Dummy-Treiber (headless/CI) hat zwar ein Geraet in der Liste, gibt aber
	# keinen Ton aus — dort startet der Loop nicht, sonst haengt er beim Beenden
	# als Objekt-Leck im Shutdown (gemessen).
	if AudioServer.get_driver_name() == "Dummy":
		return
	_ambience.play()
	_ambience_started = true


func _find_environment() -> Environment:
	if sky != null and sky is WorldEnvironment:
		return (sky as WorldEnvironment).environment
	if sky != null and sky.has_method("get_environment"):
		var env: Variant = sky.call("get_environment")
		return env as Environment
	for child: Node in get_children():
		if child is WorldEnvironment:
			return (child as WorldEnvironment).environment
	return null


## Laternenlicht: ein Pool echter OmniLights, der den naechsten Laternen folgt.
func _build_light_zones() -> void:
	light_zones = LightZones.new()
	light_zones.name = "LightZones"
	add_child(light_zones)
	light_zones.bind_player(player)


func _build_mission_scenes() -> void:
	mission_scenes = MissionScene.new()
	mission_scenes.name = "MissionScenes"
	add_child(mission_scenes)
	mission_scenes.setup(actor_root)
	mission_scenes.scene_built.connect(_on_mission_scene_built)
	if missions != null:
		missions.mission_started.connect(_on_mission_started_scene)
		missions.mission_completed.connect(_on_mission_completed_scene)


func _on_mission_started_scene(mission: Dictionary) -> void:
	if mission_scenes == null:
		return
	mission_scenes.build_for(mission)


func _on_mission_scene_built(mission_id: String, _root: Node3D) -> void:
	_update_mission_scene_progress(mission_id)


## Fortschritt der Markierung aus der Missionslogik nachziehen.
func _update_mission_scene_progress(mission_id: String) -> void:
	if mission_scenes == null or missions == null:
		return
	var mission: Dictionary = missions.active_mission
	if String(mission.get("id", "")) != mission_id:
		return
	var ziel: int = int(mission.get("objective_value", 1))
	var stand: int = missions.objective_progress()
	mission_scenes.set_progress(mission_id, float(stand) / maxf(float(ziel), 1.0))


func _on_mission_completed_scene(mission: Dictionary) -> void:
	if mission_scenes == null:
		return
	# Szene stehen lassen, bis der Spieler weg ist? Nein: die Figuren sind
	# Teil des Auftrags. Ein abgeschlossener Auftrag hinterlaesst keine
	# Wachen — gemessen standen sonst 13 Kotti-Figuren dauerhaft am Alex,
	# wenn man die Mission dort abgeschlossen hatte.
	mission_scenes.clear(String(mission.get("id", "")))


func _build_workbench() -> void:
	workbench = Workbench.new()
	workbench.name = "Workbench"
	add_child(workbench)
	var station: Node3D = WeaponBuilder.build_workbench_station()
	station.name = "SafehouseWorkbench"
	# Direkt neben dem Spawn (1,7 m schraeg links), nicht im Weg, aber im
	# Blick. Erste Fassung stand bei (-3.4, -2.6) = 4,28 m Abstand — weiter
	# als der Interaktions-Ray reicht (3,4 m), die Werkbank war damit im Spiel
	# unerreichbar. Das hat `test_werkbank_steht_im_unterschlupf_und_ist_erreichbar`
	# gemessen, bevor der Spieler es merken konnte.
	station.position = WorldBuilder.player_spawn() + Vector3(-1.30, -1.2, 1.60)
	station.rotation.y = 0.6
	# `on_interact()` liegt auf dem Wurzelknoten; der Ray trifft aber den
	# StaticBody darunter. Ein Meta-Verweis auf den Handler ist der Weg, den
	# `_try_interact()` fuer Props schon kennt.
	station.set_meta(&"on_interact", Callable(self, "_on_workbench_used"))
	# Das Meta muss auch am StaticBody haengen: der Interaktions-Ray trifft
	# den Koerper, nicht die Wurzel (siehe `_call_meta_interact`).
	for kind: String in ["Body", "UseArea"]:
		var teil: Node = station.get_node_or_null(NodePath(kind))
		if teil != null:
			teil.set_meta(&"on_interact", Callable(self, "_on_workbench_used"))
	add_child(station)
	workbench_station = station
	if player != null:
		player.workbench = workbench


## E auf die Werkbank: Menue oeffnen (bzw. schliessen) und die Waffe neu bauen.
func _workbench_attachments_for_save() -> Dictionary:
	if workbench == null:
		return {}
	return workbench.mounted.duplicate(true)


func _workbench_parts_for_save() -> Dictionary:
	if workbench == null:
		return {}
	return workbench.parts_in_stock.duplicate(true)


func _refresh_player_view_model() -> void:
	if player != null and player.has_method("refresh_view_model"):
		player.call("refresh_view_model")


func _on_workbench_used(_by: Node3D) -> void:
	if workbench == null:
		return
	if workbench.is_open:
		workbench.close()
		if hud != null and hud.has_method("toggle_workbench_menu"):
			hud.call("toggle_workbench_menu", workbench)
		return
	workbench.open_for(player)
	if hud != null and hud.has_method("toggle_workbench_menu"):
		hud.call("toggle_workbench_menu", workbench)
	else:
		# Ohne HUD (Headless-Test) bleibt die Werkbank bedienbar ueber Signale.
		pass


## E am Tresen: ein Getraenk kaufen. Der Preis kommt aus den Daten des Ortes
## (`entry_eur` ist der Eintritt, ein Getraenk ist bewusst billiger und
## ortsunabhaengig) — erfunden waere eine Preisliste je Club, die es in den
## Daten nicht gibt.
##
## Was der Kauf bewirkt: Geld weg, HUD-Meldung, und der Spieler wird leicht
## angeheitert (`PlayerController.add_buzz`). Kein erfundenes Betrunken-System:
## die Gangart "drunk" gibt es im Animationskatalog, aber einen
## Promille-Wert mit Sichtverzerrung hat das Projekt nicht.
func _on_bar_used(by: Node3D) -> void:
	if by == null or not is_instance_valid(by):
		return
	var venue: Dictionary = by.get_meta(&"venue", {})
	var name_str: String = String(venue.get("name", "Bar"))
	if GameState.money < BAR_DRINK_PRICE:
		if hud != null:
			hud.show_toast("Kein Geld fuer ein Getraenk (%d EUR)" % BAR_DRINK_PRICE)
		return
	GameState.add_money(-BAR_DRINK_PRICE)
	if player != null and player.has_method("add_buzz"):
		player.call("add_buzz", 0.25)
	if hud != null:
		hud.show_toast("%s - Prost (%d EUR)" % [name_str.left(40), BAR_DRINK_PRICE])


## Der Club meldet beim ersten Betreten, was dort laeuft. Kein Dialogbaum,
## nur eine Zeile — die Musikrichtung steht in den Daten.
func _on_nightlife_interacted(_venue: Dictionary, kind: String) -> void:
	if hud != null and not kind.is_empty():
		hud.show_toast(kind)


func _build_player() -> void:
	player = PlayerController.new()
	player.name = "Player"
	add_child(player)
	player.global_position = WorldBuilder.player_spawn()
	player.died.connect(_on_player_died)
	# Die Mission "taxi_wars" hat das Objective `steal_vehicle` — und es gab
	# bisher KEINEN Aufruf von `report_event("steal_vehicle", ...)`. Die
	# Mission liess sich starten und nie abschliessen; das Missionsrad bot
	# danach dauerhaft denselben offenen Auftrag an.
	player.entered_vehicle.connect(_on_player_entered_vehicle)
	# OePNV benutzbar machen: der Spieler braucht die Referenz auf den Zug.
	# `_build_player()` laeuft, bevor `_build_systems()` das Netz baut — die
	# Referenz wird deshalb in `_build_systems()` nachgezogen.


func _on_player_entered_vehicle(vehicle: Node3D) -> void:
	if missions == null or vehicle == null:
		return
	# Nur fremde Fahrzeuge zaehlen: ein Taxi, das schon von einem NPC gelenkt
	# wurde, ist ein Diebstahl; ein leeres Auto am Bordstein ist es auch.
	# Beides ist hier derselbe Fall — der Spieler sitzt drin, vorher niemand.
	missions.report_event("steal_vehicle", 1)


## Polizei abraeumen (Benchmark/Reset). Die Streitkraefte sind eine Reaktion auf
## Fahndung, kein Weltinhalt: ein Benchmark mit vier Beamten misst die Strafe
## eines vorherigen Testlaufs statt die Stadt.
func _clear_police() -> void:
	if police != null and police.has_method("reset"):
		police.call("reset")
	GameState.set_wanted(0)


func _build_systems() -> void:
	if build_weather:
		weather = WeatherSystem.new()
		weather.name = "Weather"
		# Eigene Kinder (Emitter) tragen Positionen selbst; `_physics_process`
		# schiebt die Box zur Kamera.
		add_child(weather)
		weather.follow_target = player.get_path() if player != null else NodePath()
	if prop_culler != null and player != null:
		prop_culler.setup(player)
	# Untergrund ZUERST: Bahnsteige und Schaechte liegen unter der Welt, und
	# die Zugangsschaechte sollen VOR den Props stehen (sonst spawnt ein Prop
	# im Schacht). Sie sind statische Meshes ohne `_process`.
	if build_transit:
		transit = TransitNetwork.new()
		transit.name = "Transit"
		# `enabled = false`: sonst baut `_ready()` beim `add_child()` schon
		# einmal und der Aufruf darunter ein zweites Mal (doppelte Meshes,
		# doppelte Bodies fuer einen Frame).
		transit.enabled = false
		add_child(transit)
		transit.build()
		# Der Zug haengt am Netz: er haelt genau an den gebauten Bahnsteigen.
		transit_ride = TransitRide.new()
		transit_ride.name = "TransitRide"
		transit.add_child(transit_ride)
		transit_ride.setup(transit)
		if player != null:
			player.transit_ride = transit_ride
	# Nachtleben VOR dem Verkehr: die Clubs sind Gebaeude, die Fahrzeuge
	# sollen nicht durch ihre Fassaden fahren. `_build_systems` laeuft nach
	# `_build_containers`, `player` und `actor_root` stehen also schon.
	nightlife = NightlifeBuilder.new()
	nightlife.name = "Nightlife"
	# `enabled = false`: sonst baut `_ready()` beim `add_child()` schon einmal
	# und `build()` darunter ein zweites Mal (doppelte Meshes, doppelte Bodies
	# fuer einen Frame) — derselbe Fehler wie beim U-Bahn-Netz.
	nightlife.enabled = false
	add_child(nightlife)
	nightlife.setup(player)
	nightlife.build()

	# Parks VOR dem Nachtleben bauen: sie sind Flaechen, keine Gebaeude, und
	# `WorldBuilder.can_build_at()` kennt sie bereits (PARK_RECTS). Der Builder
	# baut nur die Optik (Terrain, Baeume, Wege).
	parks = ParkBuilder.new()
	parks.name = "Parks"
	parks.enabled = false          # sonst baut `_ready()` schon einmal
	add_child(parks)
	parks.setup(player)
	parks.build()

	# Belebung NACH `build()`: sie braucht die fertigen Innenraeume.
	crowd = NightlifeCrowd.new()
	crowd.name = "NightlifeCrowd"
	add_child(crowd)
	crowd.setup(nightlife)
	crowd.nightlife_interacted.connect(_on_nightlife_interacted)
	# Tresen sind interaktiv (E = bestellen). Das Meta muss am STATICBODY
	# haengen: der Interaktions-Ray trifft den Koerper, nicht die Wurzel.
	for id: String in crowd.counters.keys():
		var counter: Node = crowd.counters[id]
		counter.set_meta(&"on_interact", Callable(self, "_on_bar_used"))

	traffic = TrafficManager.new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.setup(player)

	police = PoliceDirector.new()
	police.name = "Police"
	add_child(police)
	police.setup(player)

	missions = MissionSystem.new()
	missions.name = "Missions"
	add_child(missions)
	missions.setup(player)

	# Gang nach den Missionen: `actor_root` muss stehen, weil die Koerper dort
	# landen (dieselbe Wurzel wie Buerger und Polizei).
	gang = GangSystem.new()
	gang.name = "Gang"
	add_child(gang)
	gang.setup(player, actor_root)
	# Missionsziele, die an Zustand statt an Ereignisse gebunden sind:
	# `recruit_gang` liest die Gang-Groesse, `ride_transit` die gefahrenen
	# Stationen. Vorher gab es dafuer keinen Weg — Missionen konnten nur
	# Ereignisse zaehlen, und Rekrutieren/Fahren erzeugte keine.
	# Fahndung ueberlebt: `GameState` senkt die Sterne selbst per Timer. Der
	# Missionshaken haengt am Signal, nicht an einem zweiten Timer.
	GameState.wanted_level_changed.connect(_on_wanted_level_changed)
	GameState.money_changed.connect(_on_money_changed)
	# Der Startwert fuer `earn_money` MUSS beim Missionsbeginn fallen, nicht
	# beim ersten Geldeingang: sonst zaehlte die erste Gutschrift mit, die
	# schon vor dem Auftrag kam.
	missions.mission_started.connect(func(_m: Dictionary) -> void:
		_money_at_mission_start = GameState.money)
	gang.roster_changed.connect(func(count: int) -> void:
		if missions != null:
			missions.observe_state("recruit_gang", count))
	if transit_ride != null:
		transit_ride.arrived.connect(func(_station: Dictionary) -> void:
			if missions != null:
				missions.report_event("ride_transit", 1))

	hud = GameHUD.new()
	hud.name = "HUD"
	add_child(hud)
	hud.setup(player, missions, police)
	# HUD braucht den Zug und die Gang fuer Anzeige und Tasten.
	hud.transit_ride = transit_ride
	hud.gang = gang
	hud.nightlife = nightlife
	if hud.has_signal("pause_save_requested"):
		hud.connect("pause_save_requested", Callable(self, "_save_game"))
	# Die Werkbank aendert Aufsaetze am Sichtmodell; das HUD kennt den Player
	# nicht, also laeuft der Neuaufbau ueber dieses Signal.
	if hud.has_signal("view_model_refresh_requested"):
		hud.connect("view_model_refresh_requested",
			Callable(self, "_refresh_player_view_model"))


func _process(delta: float) -> void:
	# Missionslogik braucht echte Zeit, nicht Physik-Ticks.
	if missions != null:
		missions.tick(delta)
	if gang != null:
		gang.tick(delta)
	if nightlife != null:
		nightlife.tick(delta)
	if parks != null:
		parks.tick(delta)
	if crowd != null:
		# Menschen nachfuellen, wenn sich die Tageszeit aendert. `tick()` selbst
		# prueft nur alle paar Sekunden — jeden Frame alle Clubs zu zaehlen waere
		# bei 10 Clubs x 16 Gaestenmessbar.
		crowd.tick(delta)
	# U-Bahn-Zugaenge nachbauen, wenn der Spieler weiterlaeuft. Bei 1:1 sind es
	# 8 024 im Stadtgebiet — alle auf einmal sprengt das Jolt-Limit. Der Aufruf
	# ist billig, solange sich der Spieler nicht bewegt (`TransitNetwork`
	# prueft die Distanz selbst).
	_transit_timer -= delta
	if transit != null and _transit_timer <= 0.0:
		_transit_timer = 2.0
		if player != null:
			transit.ensure_around(player.global_position)
	# Atmosphaere: Nebel, Lichtfarbe und Glow folgen der Tageszeit. 2x pro
	# Sekunde reicht — ein langsamer Tageslauf braucht keine Framegenauigkeit,
	# und jede Neuberechnung setzt Materialeigenschaften neu.
	_tick_ampeln(delta)
	_ensure_ambience_playing()
	_atmosphere_timer -= delta
	if _atmosphere_timer <= 0.0:
		_atmosphere_timer = 0.5
		var wo: Vector3 = player.global_position if player != null else Vector3.ZERO
		if world_env != null:
			Atmosphere.apply(world_env, GameState.sun_elevation(), wo.x, wo.z)
		# Nasser Asphalt: EIN Aufruf fuer alle Chunks, weil das Bodenmaterial
		# geteilt ist (`ChunkGenerator._shared_materials`). Ohne den Hook blieb
		# die Fahrbahn auch nachts trocken.
		ChunkGenerator.apply_wetness(GameState.night_factor())


func _unhandled_input(event: InputEvent) -> void:
	# Schnellspeichern/-laden. F5/F9 sind in `project.godot` als Aktionen
	# angelegt, damit sie auch mit Gamepad/Remap nutzbar bleiben.
	if event.is_action_pressed("quick_save"):
		_save_game()
		return
	if event.is_action_pressed("quick_load"):
		_load_game()
		return
	if event.is_action_pressed("recruit"):
		# Gang rekrutieren (Taste G). Die Absage kommt als Toast, damit man
		# nicht raetseln muss, warum nichts passiert.
		if gang != null:
			var blocker: String = gang.recruit_blocker()
			if blocker.is_empty() and gang.recruit():
				if hud != null and hud.has_method("show_toast"):
					hud.call("show_toast", "Mitglied rekrutiert (%d/%d)" % [
						gang.members.size(), GangSystem.MAX_MEMBERS])
			elif hud != null and hud.has_method("show_toast"):
				hud.call("show_toast", blocker)
		return
	if event.is_action_pressed("mission_menu"):
		# Vorher gab es keinen Weg, einen Auftrag zu starten: `start_mission()`
		# wurde nur aus Tests aufgerufen. Die Missionsdaten lagen im Spiel
		# ungenutzt herum.
		if hud != null and hud.has_method("toggle_mission_menu"):
			hud.call("toggle_mission_menu")
		return
	if event.is_action_pressed("escape_menu"):
		# ESC oeffnet das Pausenmenue (Weiterspielen / Speichern / Beenden).
		# Vorher schaltete ESC nur die Maus um — es gab keinen Weg, das Spiel
		# zu beenden. Im Pausenmenue schaltet der Knopf die Maus selbst.
		if hud != null and hud.has_method("toggle_pause"):
			hud.call("toggle_pause")
	elif event.is_action_pressed("enter_vehicle") and player != null and player.current_vehicle != null:
		var v: Node3D = player.current_vehicle
		# Im Zug sitzt der Spieler als Kind von `TransitRide`; `exit_vehicle()`
		# des Autos darf ihn nicht anfassen. Der Zug setzt ihn am Bahnsteig ab.
		if v is TransitRide:
			(v as TransitRide).leave(player)
		else:
			player.exit_vehicle()
			if v is VehicleController:
				traffic.on_vehicle_stolen(v as VehicleController)


## Speichert den Spielstand. Der Weltzustand (zerstoerte Props, Ragdolls) wird
## NICHT gespeichert: Chunks streamen deterministisch, er entsteht beim Laden
## von selbst neu.
func _save_game() -> void:
	var pos: Vector3 = player.global_position if player != null else Vector3.INF
	if SaveSystem.save_game("slot1", pos):
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "Spiel gespeichert")
	else:
		push_warning("Speichern fehlgeschlagen")


## Laedt den Spielstand. Die Spielerposition wird erst gesetzt, nachdem der
## Chunk unter ihr geladen ist — sonst faellt der Spieler ins Nichts.
func _load_game() -> void:
	if not SaveSystem.has_save("slot1"):
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "Kein Spielstand")
		return
	var ok: bool = SaveSystem.load_game("slot1", _apply_saved_position)
	if ok and workbench != null:
		var wb_state: Dictionary = SaveSystem.read_workbench_state("slot1")
		workbench.restore_mounted(wb_state.get("attachments", {}))
		var parts: Variant = wb_state.get("parts", {})
		if parts is Dictionary and not (parts as Dictionary).is_empty():
			workbench.parts_in_stock = (parts as Dictionary).duplicate()
		_refresh_player_view_model()
	if ok and missions != null:
		# Ohne das blieben abgeschlossene Auftraege nach dem Laden wieder
		# offen (und die Belohnung erneut kassierbar).
		missions.restore_from_game_state()
	if ok and hud != null and hud.has_method("show_toast"):
		hud.call("show_toast", "Spiel geladen")


func _apply_saved_position(pos: Vector3) -> void:
	if pos == Vector3.INF or player == null:
		return
	player.global_position = pos
	player.velocity = Vector3.ZERO
	ChunkStreamer.force_load_at(pos)


# ------------------------------------------------------------------ Inhalte
const PROPS_PER_CHUNK_MIN: int = 10
const PROPS_PER_CHUNK_MAX: int = 16


func _on_chunk_loaded(coord: Vector2i) -> void:
	var chunk_node: Node3D = null
	for child in chunk_root.get_children():
		if child.name == "Chunk_%d_%d" % [coord.x, coord.y] and child is Node3D:
			chunk_node = child as Node3D
			break
	if chunk_node != null:
		_collect_lamps(chunk_node)
		_collect_ampels(chunk_node)
	if not spawn_props or _spawned_prop_chunks.has(coord):
		return
	if chunk_node == null:
		# Chunk-Node noch nicht im Baum -> nicht als "befuellt" markieren, damit
		# ein spaeterer Aufruf (z. B. force_load_at nach dem Laden) nachholt.
		return
	_spawned_prop_chunks[coord] = true
	# EIN Frame warten: `chunk_loaded` wird im Streamer VOR dem naechsten
	# Baumdurchlauf ausgeloest, die Kinder des Chunk-Nodes sind zu diesem
	# Zeitpunkt zwar gesetzt, aber die Kollision wurde in derselben Kette
	# erzeugt. Ein Frame Abstand macht die Reihenfolge eindeutig — der Spawn
	# laeuft dann garantiert gegen eine fertige Kollision.
	await get_tree().process_frame
	if not is_instance_valid(chunk_node):
		_spawned_prop_chunks.erase(coord)
		return
	# `chunk_to_world()` liefert die Ecke des Chunks; der Boden im GLB und die
	# uebrigen Inhalte rechnen ebenfalls von dieser Ecke aus (`_add_ground`
	# nimmt `origin` als Westkante, die Streuung laeuft symmetrisch darum).
	var origin: Vector3 = WorldBuilder.chunk_to_world(coord.x, coord.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(coord) ^ 0x1B0B
	var count: int = rng.randi_range(PROPS_PER_CHUNK_MIN, PROPS_PER_CHUNK_MAX)
	var spawned: int = 0
	# Props duerfen NICHT in Gebaeuden stehen. Geprueft wird gegen die
	# Kollisionsboxen des Chunks (nicht gegen WorldBuilder.get_parcels()): die
	# gebackenen GLBs tragen die Grundrisse aus dem Baker, die Laufzeit-Parzellen
	# sind ein anderer Datensatz. Mit der Parzellen-Pruefung standen gemessen
	# 22 von 25 Props in einer Wand und wurden herausgeschleudert — sichtbar
	# war das nie, weil ohne Gebaeudekollision vorher alles durch den Boden fiel.
	var footprints: Array[AABB] = _chunk_footprints(chunk_node)
	# Diagnose: ohne Grundflaechen kann die Pruefung nicht greifen. Das passiert
	# z. B., wenn Chunks ueber den prozeduralen Pfad kommen (dort heissen die
	# Bodies anders) oder wenn die Kollision fehlt.
	if footprints.is_empty():
		# Nur eine Warnung, wenn der Chunk ueberhaupt bebaubar ist: bei 1:1
		# liegen ganze Chunks in Seen oder Waeldern, dort gibt es korrekt keine
		# Gebaeude. Vorher warnte das Spiel fuer jeden Wasser-Chunk.
		if WorldBuilder.can_build_at(origin.x, origin.z):
			push_warning("Chunk %s: keine Gebaeude-Grundflaechen fuer Prop-Platzierung" % chunk_node.name)
	var attempts: int = 0
	var max_attempts: int = count * 8
	while spawned < count and attempts < max_attempts:
		attempts += 1
		var kind: Dictionary = PROP_KINDS[rng.randi() % PROP_KINDS.size()]
		# Streuung ueber den ganzen Chunk (bei 1:1 sind das 250 m, nicht 150).
		# Vorher waren es +-70 m — bei 150-m-Chunks gerade richtig, bei 250 m
		# bleiben damit die Raender jedes Chunks prop-frei und man sieht die
		# Chunk-Grenzen als leere Streifen.
		var spread: float = WorldBuilder.get_chunk_size() * 0.46
		var pos: Vector3 = origin + Vector3(
			rng.randf_range(-spread, spread), 0.0, rng.randf_range(-spread, spread))
		if WorldBuilder.is_river_only(pos.x, pos.z):
			continue
		# Nicht in einen U-Bahn-Zugang stellen: der Graben ist offen, ein Prop
		# darin wuerde fallen oder den Eingang verdecken. Geprueft wird das
		# ganze Aussparungs-Rechteck (Treppenlauf + Podest), nicht nur der
		# Zugangspunkt — der Lauf ist 29 m lang.
		if transit != null and _inside_transit_carve(pos, _prop_radius(kind)):
			continue
		if _overlaps_footprint(footprints, pos, _prop_radius(kind)):
			continue
		pos.y = WorldBuilder.ground_height(pos.x, pos.z) + float(kind["size"].y) * 0.5 + 0.05
		_spawn_prop(kind, pos, chunk_node)
		spawned += 1
	prop_count += spawned


## Material und Mesh je Prop-Art. Vorher legte JEDER Prop sein eigenes
## StandardMaterial3D und sein eigenes BoxMesh an (101 Materialien, 101 Meshes).
##
## Ehrlich gemessen: das senkt die Draw Call ZAHL NICHT (Benchmark vorher 203,
## nachher 203). Godots automatisches Batching greift bei verschiedenen
## Transforms/Instanzen nicht, und der Node-Zaehler misst ohnehin Instanzen,
## nicht gerenderte Batches. Der Gewinn ist real, aber ein anderer:
## 101 -> 6 Material- und Mesh-Ressourcen (weniger RAM, weniger
## State-Sortieraufwand in der RenderingServer-Queue).
static var _prop_materials: Dictionary = {}
static var _prop_meshes: Dictionary = {}


static func _prop_material(kind: Dictionary) -> StandardMaterial3D:
	var id: StringName = kind["id"]
	if _prop_materials.has(id):
		return _prop_materials[id] as StandardMaterial3D
	var mesh: Mesh = _prop_mesh(kind)
	var mat := StandardMaterial3D.new()
	if mesh is BoxMesh:
		mat.albedo_color = kind["color"]
	else:
		mat.albedo_color = Color.WHITE
		mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.72
	mat.metallic = 0.25 if kind["material"] == &"metal" else 0.0
	_prop_materials[id] = mat
	return mat


static func _prop_mesh(kind: Dictionary) -> Mesh:
	var id: StringName = kind["id"]
	if _prop_meshes.has(id):
		return _prop_meshes[id] as Mesh
	var model_path: String = String(kind.get("model", ""))
	if not model_path.is_empty():
		var rot_y: float = float(kind.get("rot_y", 0.0))
		var baked: Mesh = StreetFurniture.bake_glb(
			model_path, float((kind["size"] as Vector3).y),
			"prop_" + String(id), rot_y, true, true)
		if baked != null:
			_prop_meshes[id] = baked
			return baked
	var box := BoxMesh.new()
	box.size = kind["size"]
	_prop_meshes[id] = box
	return box


## Halbe Diagonale der Prop-Grundflaeche: ein Prop steht erst frei, wenn sein
## ganzes Rechteck neben dem Gebaeude liegt, nicht nur sein Mittelpunkt.
func _prop_radius(kind: Dictionary) -> float:
	var size: Vector3 = kind["size"]
	return Vector2(size.x, size.z).length() * 0.5


## Grundflaechen aller Gebaeude eines Chunks aus den Kollisionsboxen.
## AABB mit y = 0 (unendlich flach) reicht: geprueft wird nur in der
## Bodenebene, Hoehen spielen fuer "steht das im Haus?" keine Rolle.
## Grundflaechen der Gebaeude eines Chunks in WELTkoordinaten.
##
## Der Name `GroundBody` traegt seit dem Mehrfach-Boden des Chunk-Backens einen
## Suffix (`GroundBody_-75_-75`, 78 Stueck je Chunk) — die alte Pruefung
## `name == "GroundBody"` liess deshalb ALLE Bodenbodies durch und erzeugte 78
## Grundrisse von je 10 x 37,5 m. Zusammen mit dem zweiten Fehler (siehe unten)
## war die Prop-Platzierung damit wirkungslos.
##
## Der zweite Fehler: hier stand `body3d.position` — das ist CHUNK-LOKAL, die
## Pruefung in `_overlaps_footprint()` vergleicht aber mit `pos`, und `pos` ist
## eine Weltkoordinate (`origin + Streuung`). Aufgefallen ist das nie, weil
## beide Fehler zusammen genau die Props durchliessen, die im Gebaeude landeten:
## gemessen fielen 4 von 101 Props in Chunk-Wandkollisionen und wurden
## herausgeschleudert (y = -171 m). Erst als die LoD2-Gebaeude an ihren
## richtigen Platz ruesteten (`to_chunk_local()`), lagen Props und Gebaeude
## ueberhaupt uebereinander.
func _chunk_footprints(chunk_node: Node3D) -> Array[AABB]:
	var out: Array[AABB] = []
	if chunk_node == null:
		return out
	for body in chunk_node.find_children("*", "StaticBody3D", true, false):
		var body3d := body as StaticBody3D
		# Boden und Wasser sind keine Hindernisse fuer Props.
		if String(body3d.name).begins_with("GroundBody") \
				or String(body3d.name).begins_with("WaterBody"):
			continue
		for child in body3d.get_children():
			if not (child is CollisionShape3D):
				continue
			var shape := (child as CollisionShape3D).shape
			if not (shape is BoxShape3D):
				continue
			var size: Vector3 = (shape as BoxShape3D).size
			# Nur Gebaeude: eine Bodenplatte hat Hoehe 0.
			if size.y <= 0.01:
				continue
			# `global_position` auf einem Node, der (noch) nicht im Baum haengt,
			# gibt `Transform3D()` zurueck UND schreibt eine Engine-Warnung
			# ("Condition !is_inside_tree() is true") — gemessen 98 Stueck pro
			# Chunk, und GUT zaehlt jede davon als Testfehler. Deshalb der
			# lokale Weg ueber die Chunk-Wurzel.
			var center: Vector3 = body3d.position
			var chunk_pos: Vector3 = chunk_node.global_transform.origin \
				if chunk_node.is_inside_tree() else chunk_node.position
			center += chunk_pos
			out.append(AABB(
				Vector3(center.x - size.x * 0.5, 0.0, center.z - size.z * 0.5),
				Vector3(size.x, 0.0, size.z)))
	return out


func _overlaps_footprint(footprints: Array[AABB], pos: Vector3, margin: float) -> bool:
	for box in footprints:
		if pos.x >= box.position.x - margin and pos.x <= box.position.x + box.size.x + margin \
				and pos.z >= box.position.z - margin and pos.z <= box.position.z + box.size.z + margin:
			return true
	return false


## Kanister sind interaktiv: E auf den Kanister fuellt den Vorrat des Spielers.
##
## Der Interakt-Ray des Spielers laeuft ueber `_interact_rail` -> `on_interact()`
## auf dem Treffer. Statt jedem Prop eine Sonderrolle zu geben, haengt der
## Kanister ein Callable an sein eigenes `on_interact`-Meta.
func _make_interactive(prop: PhysicsProp3D) -> void:
	prop.set_meta(&"interactive", true)
	var picker: Callable = func(_who: Node3D) -> void:
		if player != null and player.has_method("pickup_canister"):
			player.call("pickup_canister")
		prop.queue_free()
	prop.set_meta(&"on_interact", picker)


## Liegt `pos` in einem Zugangsgraben (plus Radius)? Die Rechtecke sind die-
## selben, die der Strassenkollision fehlen — dort gibt es keinen Boden.
func _inside_transit_carve(pos: Vector3, radius: float) -> bool:
	if transit == null:
		return false
	for rect: Rect2 in transit.carve_rects:
		var grown := rect.grow(radius)
		if grown.has_point(Vector2(pos.x, pos.z)):
			return true
	return false


func _spawn_prop(kind: Dictionary, pos: Vector3, parent: Node3D) -> PhysicsProp3D:
	var prop := PhysicsProp3D.new()
	prop.prop_id = kind["id"]
	prop.material_hint = kind["material"]
	prop.mass = kind["mass"]
	prop.explosive = bool(kind.get("explosive", false))
	var size: Vector3 = kind["size"]
	var mi := MeshInstance3D.new()
	mi.mesh = _prop_mesh(kind)
	mi.material_override = _prop_material(kind)
	prop.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	prop.add_child(cs)
	parent.add_child(prop)
	# Nur setzen, wenn der Chunk wirklich im Baum haengt: `global_position` auf
	# einem Knoten ohne Baum wirft "Condition !is_inside_tree() is true. "
	# und liefert eine leere Transform zurueck. Passiert im Test, wenn das
	# Reset des Streamers den Ziel-Root waehrend des Spawns zuruecksetzt.
	if prop.is_inside_tree():
		prop.global_position = pos
	else:
		prop.position = pos
	if kind["id"] == &"canister":
		_make_interactive(prop)
	return prop


const NPC_CULL_DISTANCE: float = 55.0


func _apply_npc_culling(actor: Node) -> void:
	for node in actor.find_children("*", "MeshInstance3D", true, true):
		var mi := node as MeshInstance3D
		mi.visibility_range_end = NPC_CULL_DISTANCE
		mi.visibility_range_end_margin = 8.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


## NPCs bleiben in der Naehe des Spielers: ausserhalb des geladenen 3x3-Grids
## gibt es keinen Boden. 150 m Abstand + 75 m halbe Chunkbreite = 225 m Rand.
const NPC_SPAWN_MAX: float = 110.0
## Sicherheitsnetz gegen den Kartenrand (Welt ist +-750 m, Chunks bis +-675).
const NPC_SPAWN_LIMIT: float = 600.0


func _spawn_npcs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5A1A
	for i in 18:
		var npc := HumanoidActor.new()
		npc.name = "Citizen_%d" % i
		npc.max_health = 100.0
		npc.health = 100.0
		npc.body_tint = Color(0.55, 0.50, 0.46).lerp(Color(0.30, 0.34, 0.40), rng.randf())
		# Berliner Gangart: Rentner, Hektiker, Betrunkene, Jogger laufen
		# unterschiedlich — ueber ANDERE Clip-IDs aus demselben Katalog, nicht
		# ueber eigene Animationsdateien. Ohne das liefen alle 18 Buerger im
		# selben Takt (prozedural: gleiche Frequenz, nur andere Phase).
		var gangart: Dictionary = HumanoidActor.catalog().pick_variant(rng)
		if not gangart.is_empty():
			npc.walk_variant = String(gangart.get("id", "citizen"))
			# Tempo der Gangart: ein Jogger ist schneller als ein Betrunkener.
			npc.walk_speed = 2.2 * float(gangart.get("speed_scale", 1.0))
		# Distanz-Culling: ein NPC-Koerper besteht aus 26 MeshInstance3D (13
		# Koerperteile + 13 Stumpf-Kappen). 26 Draw Calls pro Figur x 18 NPCs
		# = 468 Draw Calls — der groesste Einzelposten im Frame, groesser als
		# die ganze Stadt (83). Ab 55 m sind die Boxen ohnehin < 20 px, deshalb
		# schalten wir sie dort ab (visibility_range_end auf jeder Mesh-Instanz;
		# der Actor selbst ist kein GeometryInstance3D).
		_apply_npc_culling(npc)
		actor_root.add_child(npc)
		var angle: float = rng.randf() * TAU
		# Hoechstens NPC_SPAWN_MAX vom Spieler weg. Das geladene 3x3-Grid reicht
		# rund 225 m weit; ein Buerger bei 160 m stand am Rand und lief beim
		# Wandern aus der geladenen Welt — dort gibt es keine Bodenkollision,
		# und er fiel ins Leere (gemessen: y = -17,5 in 300 Frames, weiter
		# fallend). Beobachtet in 1 von 3 Laeufen.
		var dist: float = rng.randf_range(20.0, NPC_SPAWN_MAX)
		var spawn: Vector3 = player.global_position + Vector3(cos(angle), 0, sin(angle)) * dist
		# Passanten starten auf dem Gehweg, nicht auf der Fahrbahn.
		spawn = WorldBuilder.sidewalk_point_near(spawn, 0, rng)
		spawn = Vector3(
			clampf(spawn.x, -NPC_SPAWN_LIMIT, NPC_SPAWN_LIMIT),
			0.0,
			clampf(spawn.z, -NPC_SPAWN_LIMIT, NPC_SPAWN_LIMIT))
		npc.global_position = spawn + Vector3(0, 1.0, 0)
		npc.died.connect(_on_actor_died)


func _on_actor_died(actor: HumanoidActor) -> void:
	if missions != null:
		missions.report_event("kill_count", 1)
	if actor != null and actor.get_detached_count() > 0 and missions != null:
		missions.report_event("dismember_count", actor.get_detached_count())


## Merkt sich, ob es Fahndung gab, und meldet den Fall auf 0 an die Missionen.
## `GameState.set_wanted(0)` wird auch beim Start und nach einem Ladeprozess
## gerufen — dann war vorher nichts, und es gibt nichts zu belohnen.
func _on_wanted_level_changed(level: int) -> void:
	if level > 0:
		_was_wanted = true
		return
	if _was_wanted:
		_was_wanted = false
		if missions != null:
			missions.on_wanted_cleared()


## `earn_money`-Missionen: zaehlen jeden Euro, der hereinkommt, waehrend der
## Auftrag laeuft. Der Startwert wird beim Missionsbeginn gemerkt, damit ein
## volles Konto den Auftrag nicht sofort erfuellt.
var _money_at_mission_start: int = -1


func _on_money_changed(amount: int) -> void:
	if missions == null:
		return
	var active: Dictionary = missions.active_mission
	if active.is_empty() or String(active.get("objective", "")) != "earn_money":
		_money_at_mission_start = -1
		return
	if _money_at_mission_start < 0:
		# Kein Startwert (Mission wurde vor dem Verbinden gestartet): jetzt
		# merken. Dann zaehlt nur, was ab hier hereinkommt — nie rueckwirkend.
		_money_at_mission_start = amount
		return
	var delta: int = amount - _money_at_mission_start
	if delta <= 0:
		return
	missions.report_event("earn_money", delta)


func _on_player_died() -> void:
	if hud != null:
		hud.set_hp(100.0)


## Headless/CI-Helfer: Welt ohne Input/Zeit simulieren.
func run_headless_frames(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
