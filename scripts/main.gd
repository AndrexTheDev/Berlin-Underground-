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
var faction_director: FactionDirector = null
var cutscene_director: CutsceneDirector = null
var world_spots: WorldSpots = null
var interior_builder: InteriorBuilder = null
var acoustic: AcousticDirector = null
var train_surf: TrainSurfSystem = null
var public_transit: PublicTransitSystem = null
var city_life: CityLifeDirector = null
var _urban_detail: UrbanDetailBuilder = null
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
var coop: KoopNetworkManager = null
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

## Strassenobjekte delegiert an `ChunkPropSpawner` (Vertrags-Aliase fuer Tests).
const PROP_KINDS: Array[Dictionary] = ChunkPropSpawner.PROP_KINDS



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
		rng.seed = hash(coord) ^ int(float(Time.get_ticks_msec()) / 6000.0)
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
	_ambience.bus = AudioDirector.AMBIENCE_BUS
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
	LootCoordinator.clear_refs()
	if GameState.workbench_ref == workbench:
		GameState.workbench_ref = null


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
	GameState.workbench_ref = workbench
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
	if GameState.body_status != null:
		GameState.body_status.use_substance("beer_spaeti")
	if hud != null:
		hud.show_toast("%s - Prost (%d EUR)" % [name_str.left(40), BAR_DRINK_PRICE])


func _use_quick_substance(candidates: Array, grid_candidates: Array = []) -> void:
	if GameState.loot_inventory != null:
		for g_var: Variant in grid_candidates:
			var g_id: String = String(g_var)
			if GameState.loot_inventory.count_item(g_id) <= 0:
				continue
			var def: Dictionary = LootDatabase.item_def(g_id)
			var heal: float = float(def.get("heal_amount", 0.0))
			var sub_id: String = String(def.get("substance_id", "bandage"))
			if GameState.loot_inventory.remove_item_amount(g_id, 1):
				if heal > 0.0 and player != null and player.has_method("heal"):
					player.call("heal", heal)
					GameState.consume_substance_id(sub_id, player)
					if hud != null:
						hud.show_toast("Benutzt: %s (+%.0f HP)" % [LootDatabase.item_name(g_id), heal], 2.0)
				else:
					var ok_sub: Dictionary = GameState.consume_substance_id(sub_id, player)
					if hud != null:
						hud.show_toast("Benutzt: %s" % String(ok_sub.get("name", LootDatabase.item_name(g_id))), 2.0)
				AudioDirector.play_ui(&"ui_confirm", 0.45)
				return
	for sid: Variant in candidates:
		var s_str: String = String(sid)
		if GameState.inventory != null and GameState.inventory.substance_count(s_str) > 0:
			var res: Dictionary = GameState.consume_substance(s_str, player)
			if bool(res.get("ok", false)) and hud != null:
				hud.show_toast("Benutzt: %s" % String(res.get("name", s_str)), 2.0)
			AudioDirector.play_ui(&"ui_confirm", 0.45)
			return
	AudioDirector.play_ui(&"ui_error", 0.35)
	if hud != null:
		hud.show_toast("Kein passendes Mittel im Rucksack/Beutel", 1.8)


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
	public_transit = PublicTransitSystem.new()
	public_transit.name = "PublicTransitSystem"
	add_child(public_transit)
	public_transit.setup(player)
	if player != null:
		player.public_transit = public_transit
	public_transit.station_arrived.connect(func(_v: TransitVehicle, sname: String, out_bln: bool) -> void:
		if missions != null:
			missions.report_event("ride_transit", 1)
		if hud != null:
			hud.show_toast("%s (%s)" % [sname, "Brandenburg" if out_bln else "Berlin"], 2.4))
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
	var kiez_pg_pos := Vector3(44.0, WorldBuilder.ground_height(44.0, -44.0), -44.0)
	PlaygroundBuilder.build_playground_into(self, kiez_pg_pos, 0.25, "AlexKiez")

	# Belebung NACH `build()`: sie braucht die fertigen Innenraeume.
	crowd = NightlifeCrowd.new()
	crowd.name = "NightlifeCrowd"
	crowd.wardrobe_open_cb = Callable(self, "_on_wardrobe_interact")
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

	world_spots = WorldSpots.new()
	world_spots.name = "WorldSpots"
	add_child(world_spots)
	world_spots.setup()
	world_spots.fence_interact_requested.connect(func(fid: String) -> void:
		if hud != null:
			hud.open_fence_menu(fid))
	world_spots.safehouse_interact_requested.connect(func(sid: String) -> void:
		if hud != null:
			hud.open_safehouse_menu(sid))
	world_spots.loot_picked_up.connect(func(msg: String) -> void:
		if hud != null:
			hud.show_toast(msg, 2.5))

	interior_builder = InteriorBuilder.new()
	interior_builder.name = "InteriorBuilder"
	interior_builder.workbench_interact_cb = Callable(self, "_on_workbench_used")
	interior_builder.safehouse_rest_cb = Callable(self, "_on_safehouse_bed_used")
	interior_builder.wardrobe_open_cb = Callable(self, "_on_wardrobe_interact")
	interior_builder.spaeti_interact_cb = Callable(self, "_on_spaeti_counter_used")
	interior_builder.poi_shop_cb = Callable(self, "_on_poi_shop_used")
	add_child(interior_builder)
	interior_builder.update_streaming(player.global_position)

	acoustic = AcousticDirector.new()
	acoustic.name = "AcousticDirector"
	add_child(acoustic)
	acoustic.setup(player, nightlife, interior_builder, transit, transit_ride)

	train_surf = TrainSurfSystem.new()
	add_child(train_surf)
	train_surf.setup(player)
	if player != null:
		player.train_surf = train_surf

	if spawn_npcs:
		faction_director = FactionDirector.new()
		faction_director.name = "FactionDirector"
		add_child(faction_director)
		faction_director.setup(player, actor_root)
		faction_director.toast_requested.connect(func(msg: String) -> void:
			if hud != null:
				hud.show_toast(msg, 2.5))
		city_life = CityLifeDirector.new()
		add_child(city_life)
		city_life.setup(player)
	cutscene_director = CutsceneDirector.new()
	cutscene_director.name = "CutsceneDirector"
	add_child(cutscene_director)
	cutscene_director.setup(player, actor_root)

	coop = KoopNetworkManager.new()
	coop.name = "KoopNetwork"
	add_child(coop)
	coop.setup(player, actor_root, weather, missions)
	coop.status_message.connect(func(msg: String) -> void:
		if hud != null:
			hud.show_toast(msg, 2.4))
	coop.chat_received.connect(func(sender: String, msg: String) -> void:
		if hud != null:
			hud.show_toast("[Koop] %s: %s" % [sender, msg], 2.8))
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
	LootCoordinator.register_ui(hud.loot_panel, hud, prop_root)
	actor_root.child_entered_tree.connect(func(n: Node) -> void:
		LootCoordinator.connect_actor_drops(n, prop_root))
	for existing_actor: Node in actor_root.get_children():
		LootCoordinator.connect_actor_drops(existing_actor, prop_root)
	# HUD braucht den Zug und die Gang fuer Anzeige und Tasten.
	hud.transit_ride = transit_ride
	hud.public_transit = public_transit
	hud.gang = gang
	hud.nightlife = nightlife
	hud.interior_builder = interior_builder
	hud.train_surf = train_surf
	var style_layer: CanvasLayer = AssetStyleHarmonizer.ensure_overlay(self)
	GraphicsSettings.apply_to_scene(self, style_layer)
	if hud.graphics_menu != null:
		hud.graphics_menu.bind_scene(self, style_layer)
	if hud.coop_panel != null and coop != null:
		hud.coop_panel.setup(coop)
	if hud.city_map != null:
		hud.city_map.setup(player, missions, police, transit_ride, nightlife, interior_builder, public_transit)
		if coop != null:
			hud.city_map.waypoint_changed.connect(func(pos: Vector3) -> void:
				if pos != Vector3.INF and coop != null and coop.is_coop_active():
					coop.send_map_ping(pos))
	if hud.has_signal("pause_save_requested"):
		hud.connect("pause_save_requested", Callable(self, "_save_game"))
	if hud.has_signal("pause_save_slot_requested"):
		hud.connect("pause_save_slot_requested", Callable(self, "_save_game"))
	if hud.has_signal("pause_load_slot_requested"):
		hud.connect("pause_load_slot_requested", Callable(self, "_load_from_pause"))
	_refresh_pause_save_slots()
	# Die Werkbank aendert Aufsaetze am Sichtmodell; das HUD kennt den Player
	# nicht, also laeuft der Neuaufbau ueber dieses Signal.
	if hud.has_signal("view_model_refresh_requested"):
		hud.connect("view_model_refresh_requested",
			Callable(self, "_refresh_player_view_model"))


func _process(delta: float) -> void:
	StreetFurniture.tick_traffic_lights(Time.get_ticks_msec() * 0.001)
	# Missionslogik braucht echte Zeit, nicht Physik-Ticks.
	if missions != null:
		missions.tick(delta)
	if gang != null:
		gang.tick(delta)
	if nightlife != null:
		nightlife.tick(delta)
	if parks != null:
		parks.tick(delta)
	if interior_builder != null and player != null:
		interior_builder.update_streaming(player.global_position)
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
		# Nasser Asphalt: Tageszeit ODER Niederschlagswetter machen die Fahrbahn glaenzend.
		var w_wet: float = weather.wetness() if weather != null and is_instance_valid(weather) else 0.0
		ChunkGenerator.apply_wetness(maxf(GameState.night_factor(), w_wet))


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
	if _handle_rpg_input(event):
		return
	if event.is_action_pressed("mission_menu"):
		if hud != null and hud.has_method("toggle_mission_menu"):
			hud.call("toggle_mission_menu")
		return
	if event.is_action_pressed("escape_menu"):
		_handle_escape_menu()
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


func _handle_escape_menu() -> void:
	if hud != null and hud.has_method("close_weapon_wheel"):
		hud.call("close_weapon_wheel", false)
		hud.call("close_swear_wheel", false)
	if hud != null and hud.is_city_map_open():
		hud.close_city_map()
		return
	if hud != null and hud.coop_panel != null and hud.coop_panel.visible:
		hud.coop_panel.close_panel()
		return
	if hud != null and hud.is_inventory_open():
		hud.close_inventory_menu()
		return
	if hud != null and hud.is_rpg_open():
		hud.close_rpg_menu()
		return
	if hud != null and hud.has_method("toggle_pause"):
		hud.call("toggle_pause")


func _handle_rpg_input(event: InputEvent) -> bool:
	var handled: bool = false
	if event.is_action_pressed("city_map"):
		if hud != null and hud.has_method("toggle_city_map"):
			hud.call("toggle_city_map")
		handled = true
	elif event.is_action_pressed("open_inventory"):
		if hud != null and hud.has_method("toggle_inventory_menu"):
			hud.call("toggle_inventory_menu")
		handled = true
	elif event.is_action_pressed("rpg_menu"):
		if hud != null and hud.has_method("toggle_rpg_menu"):
			hud.call("toggle_rpg_menu")
		handled = true
	elif event.is_action_pressed("use_medkit"):
		_use_quick_substance(["bandage", "spaeti_water"],
			["med_first_aid", "med_bandage", "drink_water"])
		handled = true
	elif event.is_action_pressed("use_stim"):
		_use_quick_substance(["cocaine_line", "speed_pep", "tobacco_cigarette", "benzo_downer"],
			["sub_cocaine", "sub_pep", "sub_tobacco", "sub_benzo"])
		handled = true
	elif event.is_action_pressed("use_alc"):
		_use_quick_substance(["ecstasy_pill", "party_pill", "cannabis_joint", "vodka_shot", "beer_spaeti", "spaeti_water"],
			["sub_ecstasy", "sub_cannabis", "drink_vodka", "drink_beer", "drink_water"])
		handled = true
	return handled


func _refresh_pause_save_slots() -> void:
	if hud != null and hud.has_method("set_save_slots_status"):
		hud.call("set_save_slots_status", {
			"slot1": SaveSystem.has_save("slot1"),
			"slot2": SaveSystem.has_save("slot2"),
			"slot3": SaveSystem.has_save("slot3"),
		})


func _load_from_pause(slot: String) -> void:
	_load_game(slot)
	if hud != null and bool(hud.get("paused")):
		hud.call("toggle_pause")


## Speichert den Spielstand. Der Weltzustand (zerstoerte Props, Ragdolls) wird
## NICHT gespeichert: Chunks streamen deterministisch, er entsteht beim Laden
## von selbst neu.
func _save_game(slot: String = "slot1") -> void:
	var pos: Vector3 = player.global_position if player != null else Vector3.INF
	if SaveSystem.save_game(slot, pos):
		_refresh_pause_save_slots()
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "Spiel gespeichert (%s)" % slot.to_upper())
	else:
		push_warning("Speichern fehlgeschlagen")


## Laedt den Spielstand. Die Spielerposition wird erst gesetzt, nachdem der
## Chunk unter ihr geladen ist — sonst faellt der Spieler ins Nichts.
func _load_game(slot: String = "slot1") -> void:
	if not SaveSystem.has_save(slot):
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "Kein Spielstand (%s)" % slot.to_upper())
		return
	var ok: bool = SaveSystem.load_game(slot, _apply_saved_position)
	if ok and workbench != null:
		var wb_state: Dictionary = SaveSystem.read_workbench_state(slot)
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
		hud.call("show_toast", "Spiel geladen (%s)" % slot.to_upper())


func _apply_saved_position(pos: Vector3) -> void:
	if pos == Vector3.INF or player == null:
		return
	player.global_position = pos
	player.velocity = Vector3.ZERO
	ChunkStreamer.force_load_at(pos)


func _on_chunk_loaded(coord: Vector2i) -> void:
	var chunk_node: Node3D = null
	for child in chunk_root.get_children():
		if child.name == "Chunk_%d_%d" % [coord.x, coord.y] and child is Node3D:
			chunk_node = child as Node3D
			break
	if chunk_node != null:
		if not chunk_node.has_meta(&"_chunk_wired"):
			chunk_node.set_meta(&"_chunk_wired", true)
			_collect_lamps(chunk_node)
			_collect_ampels(chunk_node)
			if _urban_detail == null:
				_urban_detail = UrbanDetailBuilder.new()
			_urban_detail.build_for_chunk(chunk_node, coord)
	if not spawn_props or _spawned_prop_chunks.has(coord):
		return
	if chunk_node == null:
		return
	_spawned_prop_chunks[coord] = true
	await get_tree().process_frame
	if not is_instance_valid(chunk_node):
		_spawned_prop_chunks.erase(coord)
		return
	var fps: Array[AABB] = ChunkPropSpawner.chunk_footprints(chunk_node)
	WorldLandmarksBuilder.build_for_chunk(chunk_node, coord, fps, transit)
	prop_count += ChunkPropSpawner.populate_chunk(chunk_node, coord, transit, player)


static func _prop_material(kind: Dictionary) -> StandardMaterial3D:
	return ChunkPropSpawner.prop_material(kind)


static func _prop_mesh(kind: Dictionary) -> Mesh:
	return ChunkPropSpawner.prop_mesh(kind)


func _spawn_prop(kind: Dictionary, pos: Vector3, parent: Node3D) -> PhysicsProp3D:
	return ChunkPropSpawner.spawn_prop(kind, pos, parent, player)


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


func play_cutscene(cutscene_id: String = "alex_intro") -> bool:
	if cutscene_director == null:
		return false
	return cutscene_director.play_cutscene_id(cutscene_id)


func play_mission_cutscene(mission: Dictionary = {}) -> bool:
	if cutscene_director == null:
		return false
	var target_m: Dictionary = mission
	if target_m.is_empty() and missions != null and not missions.active_mission.is_empty():
		target_m = missions.active_mission
	if target_m.is_empty():
		return cutscene_director.play_cutscene_id("alex_intro")
	return cutscene_director.play_for_mission(target_m)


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


func _on_safehouse_bed_used(_by: Node3D, sh_id: String) -> void:
	var res: Dictionary = GameState.rest_in_safehouse(sh_id, player)
	if hud != null:
		hud.show_toast(String(res.get("reason", "Ausgeruht & verarztet.")), 2.5)
	AudioDirector.play_ui(&"ui_confirm", 0.45)


func _on_wardrobe_interact(_by: Node3D) -> void:
	if hud != null:
		hud.open_wardrobe_menu()


func _on_spaeti_counter_used(_by: Node3D, fence_id: String) -> void:
	if hud != null:
		hud.open_fence_menu(fence_id)


func _on_poi_shop_used(_by: Node3D, title: String, kind: String) -> void:
	if hud != null:
		hud.open_poi_shop(title, kind)


func _on_player_died() -> void:
	if hud != null:
		hud.set_hp(100.0)
		hud.show_toast("Notaufnahme: 35% Strassenware konfisziert (Versteck sicher)", 3.0)


## Headless/CI-Helfer: Welt ohne Input/Zeit simulieren.
func run_headless_frames(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
