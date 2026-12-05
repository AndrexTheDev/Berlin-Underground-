extends GutTest
## Strassenklang: Ampelmännchen, BSR-Deckel, Kopfsteinpflaster, Stadtbett.
##
## Alles synthetisiert (`AudioStreamWAV`, Sinus + Rauschen) — keine Audiodatei
## im Repo. Geprueft wird, dass die Streams existieren, eine brauchbare Laenge
## haben und das Stadtbett wirklich loopt.

func _keys() -> Array[StringName]:
	return [&"ampel_rot", &"ampel_gruen", &"bsr_deckel", &"cobble_step", &"city_ambience"]


func test_strassenklaenge_existieren() -> void:
	var holder := Node3D.new()
	add_child_autofree(holder)
	# AudioDirector ist Autoload; die Streams entstehen in _ready().
	for key: StringName in _keys():
		var stream: AudioStreamWAV = AudioDirector.get_stream(key)
		assert_not_null(stream, "Stream '%s' existiert" % key)
		if stream == null:
			continue
		assert_gt(stream.data.size(), 1000, "'%s' hat Daten (%d Byte)" % [key, stream.data.size()])


func test_ampeltoene_sind_unterscheidbar() -> void:
	var rot: AudioStreamWAV = AudioDirector.get_stream(&"ampel_rot")
	var gruen: AudioStreamWAV = AudioDirector.get_stream(&"ampel_gruen")
	assert_not_null(rot)
	assert_not_null(gruen)
	if rot == null or gruen == null:
		return
	assert_ne(rot.data, gruen.data, "Rot und Gruen klingen unterschiedlich")
	# Beide sehr kurz: ein Ticken, kein Ton.
	assert_lt(float(rot.data.size()) / 2.0 / float(AudioDirector.STREAM_RATE), 0.15,
		"Tick ist kuerzer als 150 ms")


func test_stadtbett_loopt() -> void:
	var bett: AudioStreamWAV = AudioDirector.get_stream(&"city_ambience")
	assert_not_null(bett, "Stadtbett existiert")
	if bett == null:
		return
	assert_eq(bett.loop_mode, AudioStreamWAV.LOOP_FORWARD, "Stadtbett ist ein Loop")
	assert_gt(bett.loop_end, 0, "Loop hat ein Ende")
	assert_gt(bett.data.size(), AudioDirector.STREAM_RATE, "Loop ist laenger als 1 s")


func test_kopfstein_klingt_dumpfer_als_asphalt() -> void:
	# Der Pflaster-Schritt ist tiefer als der normale Schritt: die erste
	# Null-Durchquerung ist der billigste Frequenz-Proxy.
	var pflaster: AudioStreamWAV = AudioDirector.get_stream(&"cobble_step")
	var schritt: AudioStreamWAV = AudioDirector.get_stream(&"footstep")
	assert_not_null(pflaster)
	assert_not_null(schritt)
	if pflaster == null or schritt == null:
		return
	assert_lt(_erste_null(pflaster), _erste_null(schritt),
		"Pflaster-Schritt ist tiefer (laengere Halbwelle)")


## Index des ersten Vorzeichenwechsels — bei tieferen Toenen spaeter.
func _erste_null(stream: AudioStreamWAV) -> int:
	var vorher: float = 0.0
	var rate: int = stream.mix_rate
	for i in range(0, mini(stream.data.size(), rate * 2) - 1, 2):
		var v: float = float(stream.data.decode_s16(i))
		if vorher != 0.0 and signf(v) != signf(vorher):
			return i
		vorher = v
	return 999999


func test_pool_bleibt_begrenzt() -> void:
	# 24 Player, nicht einer pro Klang: sonst waechst die Node-Zahl mit jedem
	# Strassenobjekt.
	assert_lte(AudioDirector.pool_size(), 32, "Audio-Pool bleibt klein")
	assert_gt(AudioDirector.stream_count(), 18, "Stream-Katalog ist gewachsen (%d)"
		% AudioDirector.stream_count())


# --- Verdrahtung im Spiel ---------------------------------------------------
func test_ampel_positionsliste_hat_die_linsen() -> void:
	# Der AudioDirector braucht die Linsenpositionen. MultiMesh-Instanzen sind
	# headless nicht lesbar, deshalb fuehrt `StreetFurniture` die Liste selbst.
	var f := StreetFurniture.new()
	add_child_autofree(f)
	f.build(Vector2i(5, 5), WorldBuilder.chunk_to_world(5, 5), WorldBuilder)
	assert_eq(f.ampel_lens_positions.size(), int(f.counts.get("ampeln", 0)),
		"je Ampel eine Linsenposition")
	assert_eq(f.ampel_lens_green.size(), f.ampel_lens_positions.size(),
		"je Linse eine Farbe")
	# Die Linse sitzt auf Kopfhoehe der Ampel, nicht auf dem Boden.
	for p: Vector3 in f.ampel_lens_positions:
		assert_gt(p.y, 3.0, "Linse ueber 3 m (Ampelhoehe), ist %.2f" % p.y)


func test_pflaster_hat_einen_eigenen_schrittklang() -> void:
	# Asphalt und Pflaster klingen unterschiedlich — sonst hoert man den
	# Untergrund nicht, und das Kopfsteinpflaster bliebe reine Optik.
	var pflaster: AudioStreamWAV = AudioDirector.get_stream(&"cobble_step")
	var asphalt: AudioStreamWAV = AudioDirector.get_stream(&"footstep")
	assert_not_null(pflaster)
	assert_not_null(asphalt)
	if pflaster == null or asphalt == null:
		return
	assert_ne(pflaster.data, asphalt.data, "zwei verschiedene Schrittklaenge")
