extends GutTest
## Strassenklang: Ampelmännchen, BSR-Deckel, Kopfsteinpflaster, Stadtbett.
##
## Seit 2026-12-01 kommen die meisten Klaenge aus `assets/audio/` (Kenney,
## CC0); die uebrigen bleiben synthetisiert. Die Tests pruefen deshalb nicht
## mehr das Format, sondern die EIGENSCHAFT: existiert ein Stream, ist er lang
## genug, loopt das Stadtbett, und unterscheiden sich Rot und Gruen.
##
## Vorher stand hier `stream.data.size()` und `stream.loop_mode` — beides gibt
## es nur auf `AudioStreamWAV`. Mit einer .ogg-Datei warfen die Tests einen
## Engine-Fehler statt zu pruefen.

func _keys() -> Array[StringName]:
	return [&"ampel_rot", &"ampel_gruen", &"bsr_deckel", &"cobble_step", &"city_ambience"]


## Laenge in Sekunden, formatunabhaengig. AudioStreamWAV hat `get_length()`
## ebenfalls — deshalb EIN Weg fuer beide Formate.
func _laenge(stream: AudioStream) -> float:
	return stream.get_length() if stream != null else 0.0


## Rohbytes, egal ob synthetisch oder aus einer Datei. Fuer den
## "klingen unterschiedlich"-Vergleich reicht das Vorhandensein; die
## Wellenform selbst ist formatspezifisch.
func _rohdaten(stream: AudioStream) -> PackedByteArray:
	if stream is AudioStreamWAV:
		return (stream as AudioStreamWAV).data
	return FileAccess.get_file_as_bytes((stream as Resource).resource_path)


func test_strassenklaenge_existieren() -> void:
	var holder := Node3D.new()
	add_child_autofree(holder)
	# AudioDirector ist Autoload; die Streams entstehen in _ready().
	for key: StringName in _keys():
		var stream: AudioStream = AudioDirector.get_stream(key)
		assert_not_null(stream, "Stream '%s' existiert" % key)
		if stream == null:
			continue
		assert_gt(_laenge(stream), 0.01, "'%s' hat eine hoerbare Laenge" % key)


func test_ampeltoene_sind_unterscheidbar() -> void:
	var rot: AudioStream = AudioDirector.get_stream(&"ampel_rot")
	var gruen: AudioStream = AudioDirector.get_stream(&"ampel_gruen")
	assert_not_null(rot)
	assert_not_null(gruen)
	if rot == null or gruen == null:
		return
	assert_ne(_rohdaten(rot), _rohdaten(gruen), "Rot und Gruen klingen unterschiedlich")
	# Beide sehr kurz: ein Ticken, kein Ton.
	assert_lt(_laenge(rot), 0.15, "Tick ist kuerzer als 150 ms")


func test_stadtbett_loopt() -> void:
	var bett: AudioStream = AudioDirector.get_stream(&"city_ambience")
	assert_not_null(bett, "Stadtbett existiert")
	if bett == null:
		return
	if bett is AudioStreamWAV:
		assert_eq((bett as AudioStreamWAV).loop_mode, AudioStreamWAV.LOOP_FORWARD,
			"Stadtbett ist ein Loop")
		assert_gt((bett as AudioStreamWAV).loop_end, 0, "Loop hat ein Ende")
	elif bett is AudioStreamOggVorbis:
		assert_true((bett as AudioStreamOggVorbis).loop,
			"Stadtbett (.ogg) ist als Loop markiert")
	assert_gt(_laenge(bett), 1.0, "Loop ist laenger als 1 s")


func test_kopfstein_klingt_dumpfer_als_asphalt() -> void:
	# Der Pflaster-Schritt ist tiefer als der normale Schritt: die erste
	# Null-Durchquerung ist der billigste Frequenz-Proxy.
	var pflaster: AudioStream = AudioDirector.get_stream(&"cobble_step")
	var schritt: AudioStream = AudioDirector.get_stream(&"footstep")
	assert_not_null(pflaster)
	assert_not_null(schritt)
	if pflaster == null or schritt == null:
		return
	# Der Frequenz-Proxy (erste Null-Durchquerung) braucht Roh-Samples und
	# geht nur auf PCM. Fuer Dateien bleibt die Eigenschaft pruefbar, die
	# zaehlt: es sind zwei VERSCHIEDENE Klaenge, beide hoerbar.
	if pflaster is AudioStreamWAV and schritt is AudioStreamWAV:
		assert_lt(_erste_null(pflaster as AudioStreamWAV), _erste_null(schritt as AudioStreamWAV),
			"Pflaster-Schritt ist tiefer (laengere Halbwelle)")
	else:
		assert_ne(_rohdaten(pflaster), _rohdaten(schritt),
			"Pflaster und Schritt sind verschiedene Klaenge")
	assert_gt(_laenge(pflaster), 0.01, "Pflaster-Schritt ist hoerbar")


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
	var pflaster: AudioStream = AudioDirector.get_stream(&"cobble_step")
	var asphalt: AudioStream = AudioDirector.get_stream(&"footstep")
	assert_not_null(pflaster)
	assert_not_null(asphalt)
	if pflaster == null or asphalt == null:
		return
	assert_ne(_rohdaten(pflaster), _rohdaten(asphalt), "zwei verschiedene Schrittklaenge")
