extends GutTest
## Lichtpool: 24 echte OmniLights, recycelt auf die naechsten Laternen.
##
## Zwei Dinge muessen stimmen, sonst ist der Pool entweder nutzlos oder teuer:
##  1. Er beleuchtet die **naechsten** Laternen (nicht irgendwelche), und
##  2. er sortiert nicht jeden Frame 200+ Kandidaten neu (das kostete gemessen
##     25 us bei 4 Aufrufen/s).

const KANDIDATEN := 203


## `at` = Standort der Spielfigur. Der Startpunkt (12, 26) liegt im
## Alexanderplatz-Radius und ist damit Zone PLAZA — fuer den Altbau-Test muss
## der Standort bewusst woanders hin (300, 300 ist Wohngebiet).
func _pool(at: Vector3 = Vector3(12.0, 0.0, 26.0)) -> LightZones:
	var lz := LightZones.new()
	add_child_autofree(lz)
	var player := Node3D.new()
	add_child_autofree(player)
	player.global_position = at
	lz.bind_player(player)
	var pos: Array[Vector3] = []
	for i in KANDIDATEN:
		pos.append(Vector3(at.x + float(i % 15) * 24.0, at.y + 4.6,
			at.z + float(i / 15) * 24.0))
	lz.set_chunk_lamps(Vector2i(5, 5), pos)
	return lz


func test_pool_hat_feste_groesse() -> void:
	var lz: LightZones = _pool()
	assert_eq(lz.stats()["pool"], LightZones.POOL_SIZE, "Pool bleibt bei 24 Lichtern")
	assert_lte(LightZones.POOL_SIZE, 32, "Pool bleibt klein genug fuer eine iGPU")


func test_lichter_stehen_an_den_naechsten_laternen() -> void:
	var lz: LightZones = _pool()
	lz.update_lights(1.0)
	assert_gt(int(lz.stats()["active"]), 0, "es brennt mindestens ein Licht")
	assert_lte(int(lz.stats()["active"]), LightZones.POOL_SIZE, "nie mehr als der Pool")
	# Jedes Licht muss naeher als MAX_DISTANCE an der Spielfigur stehen.
	var player: Node3D = lz._player
	for kind: Node in lz.get_children():
		var light := kind as OmniLight3D
		if light == null or light.light_energy <= 0.0:
			continue
		var d: float = light.global_position.distance_to(player.global_position)
		assert_lte(d, LightZones.MAX_DISTANCE + 0.5, "Licht %.1f m entfernt (max %.0f)"
			% [d, LightZones.MAX_DISTANCE])


func test_tagsueber_ist_alles_aus() -> void:
	var lz: LightZones = _pool()
	lz.update_lights(0.0)
	assert_eq(int(lz.stats()["active"]), 0, "bei Tag kein Laternenlicht")
	for kind: Node in lz.get_children():
		var light := kind as OmniLight3D
		if light != null:
			assert_almost_eq(light.light_energy, 0.0, 0.0001, "keine Restenergie")


func test_kein_neu_sortieren_ohne_bewegung() -> void:
	# Der eigentliche Zweck des Caches: 100 Aufrufe an derselben Stelle duerfen
	# genau EINE Sortierung kosten.
	var lz: LightZones = _pool()
	var vorher: int = lz.selections
	for i in 100:
		lz.update_lights(1.0)
	assert_eq(lz.selections - vorher, 1, "nur eine Sortierung bei stehender Figur")
	assert_gt(int(lz.stats()["active"]), 0, "Lichter bleiben an")


func test_bewegung_loest_neu_sortieren_aus() -> void:
	var lz: LightZones = _pool()
	lz.update_lights(1.0)
	var vorher: int = lz.selections
	# Weiter als RESELECT_DISTANCE laufen -> neue Auswahl.
	lz._player.global_position += Vector3(LightZones.RESELECT_DISTANCE + 1.0, 0, 0)
	lz.update_lights(1.0)
	assert_eq(lz.selections - vorher, 1, "Bewegung sortiert neu")
	# Kleine Bewegung (unter der Schwelle) sortiert NICHT neu.
	vorher = lz.selections
	lz._player.global_position += Vector3(0.5, 0, 0)
	lz.update_lights(1.0)
	assert_eq(lz.selections, vorher, "0,5 m Bewegung reicht nicht")


func test_chunkwechsel_sortiert_neu() -> void:
	var lz: LightZones = _pool()
	lz.update_lights(1.0)
	var vorher: int = lz.selections
	lz.set_chunk_lamps(Vector2i(6, 5), [] as Array[Vector3])
	lz.update_lights(1.0)
	assert_eq(lz.selections - vorher, 1, "neue Laternenliste -> neue Auswahl")


func test_laternen_werden_pro_chunk_gebucht() -> void:
	var lz: LightZones = _pool()
	assert_eq(lz.lamp_positions().size(), KANDIDATEN, "alle Kandidaten bekannt")
	# Denselben Chunk erneut melden darf NICHT verdoppeln.
	lz.set_chunk_lamps(Vector2i(5, 5), lz.lamp_positions())
	assert_eq(lz.lamp_positions().size(), KANDIDATEN, "kein Doppelzaehlen")
	lz.clear_chunk_lamps(Vector2i(5, 5))
	assert_eq(lz.lamp_positions().size(), 0, "entladen = Laternen weg")
	lz.update_lights(1.0)
	assert_eq(int(lz.stats()["active"]), 0, "ohne Laternen kein Licht")


func test_ohne_spieler_kein_absturz() -> void:
	var lz := LightZones.new()
	add_child_autofree(lz)
	lz.update_lights(1.0)
	assert_eq(int(lz.stats()["active"]), 0, "ohne bind_player passiert nichts")


func test_zonenfarbe_folgt_dem_standort() -> void:
	# Altbau (Wohngebiet abseits von Platz und Fluss) -> warmes Natriumlicht.
	var lz: LightZones = _pool(Vector3(300.0, 0.0, 300.0))
	assert_eq(Atmosphere.zone_at(300.0, 300.0), Atmosphere.Zone.ALTBAU,
		"(300, 300) ist Altbauviertel")
	lz.update_lights(1.0)
	var warm: Color = lz._lights[0].light_color
	var quelle_warm: Dictionary = Atmosphere.lamp_light(Atmosphere.Zone.ALTBAU)
	assert_almost_eq(warm.r, (quelle_warm["color"] as Color).r, 0.02,
		"Licht traegt die Zonenfarbe (Rot)")
	assert_gt(warm.r, warm.b + 0.3, "Altbau: Rot deutlich ueber Blau (Natrium)")
	# An die Spree -> kuehles Neon.
	lz._player.global_position = Vector3(300.0, 0.0, WorldBuilder.river_center_z(300.0))
	assert_eq(Atmosphere.zone_at(lz._player.global_position.x, lz._player.global_position.z),
		Atmosphere.Zone.SPREE, "Flussmitte ist Spree")
	# Laternen in der Naehe melden — ohne Kandidaten im Umkreis bleibt das
	# Licht aus (und behaelt seine alte Farbe), das ist gewolltes Verhalten.
	var am_fluss: Array[Vector3] = []
	for i in 30:
		am_fluss.append(lz._player.global_position + Vector3(float(i) * 3.0, 0.0, 6.0))
	lz.set_chunk_lamps(Vector2i(9, 2), am_fluss)
	lz.update_lights(1.0)
	assert_gt(int(lz.stats()["active"]), 0, "an der Spree brennen Laternen")
	var kalt: Color = lz._lights[0].light_color
	assert_gt(kalt.b, kalt.r + 0.3, "Spree: Blau deutlich ueber Rot (Neon)")
