extends GutTest
## Berliner Atmosphäre: Himmel, Nebel, Nass-Look, Laternenfarbe je Zone.
##
## Die Werte sind der eigentliche Inhalt dieser Runde — geprüft wird, dass sie
## bei Tag und Nacht unterschiedlich sind, dass die Zonen unterschiedliche
## Lichtfarben liefern und dass der Nass-Asphalt **messbar** dunkler und
## glänzender wird. Alles, was hier steht, ist auf dem Mobile-Renderer erlaubt
## (kein volumetrischer Nebel, kein SSR).


func _neue_env() -> Environment:
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	return env


func test_himmel_ist_berliner_grau() -> void:
	var env: Environment = _neue_env()
	var psm: ProceduralSkyMaterial = env.sky.sky_material as ProceduralSkyMaterial
	Atmosphere.apply_sky(env)
	# Kühles Blaugrau oben: Blau > Rot, aber weit von Postkartenblau entfernt.
	assert_gt(psm.sky_top_color.b, psm.sky_top_color.r, "Himmel ist kühl (Blau > Rot)")
	assert_lt(psm.sky_top_color.b - psm.sky_top_color.r, 0.20,
		"kein Postkartenblau, sondern bedeckt-grau")
	assert_lt(psm.sky_top_color.b, 0.60, "Himmel bleibt gedeckt")
	assert_gt(psm.sky_horizon_color.r, psm.sky_top_color.r,
		"Horizont ist heller als der Zenit (Dunst)")


func test_himmel_ohne_sky_ist_kein_absturz() -> void:
	var env := Environment.new()
	Atmosphere.apply_sky(env)
	Atmosphere.apply_fog(env, 0.5, Atmosphere.Zone.ALTBAU)
	assert_true(env.fog_enabled, "Nebel wird auch ohne Himmel gesetzt")


func test_nebel_ist_nachts_dichter_und_kuemmer() -> void:
	var tag: Environment = _neue_env()
	var nacht: Environment = _neue_env()
	Atmosphere.apply_fog(tag, 0.0, Atmosphere.Zone.ALTBAU)
	Atmosphere.apply_fog(nacht, 1.0, Atmosphere.Zone.ALTBAU)
	assert_true(tag.fog_enabled and nacht.fog_enabled, "Nebel an")
	assert_gt(nacht.fog_density, tag.fog_density,
		"Nachtnebel dichter (%.5f > %.5f)" % [nacht.fog_density, tag.fog_density])
	assert_lt(nacht.fog_light_color.get_luminance(), tag.fog_light_color.get_luminance(),
		"Nachtnebel dunkler")
	assert_gt(nacht.fog_aerial_perspective, tag.fog_aerial_perspective,
		"Ferne verschwimmt nachts staerker")


func test_spree_nebel_ist_blauer() -> void:
	var altbau: Environment = _neue_env()
	var spree: Environment = _neue_env()
	Atmosphere.apply_fog(altbau, 0.8, Atmosphere.Zone.ALTBAU)
	Atmosphere.apply_fog(spree, 0.8, Atmosphere.Zone.SPREE)
	# Am Wasser liegt mehr Blau in der Luft.
	var blau_altbau: float = altbau.fog_light_color.b - altbau.fog_light_color.r
	var blau_spree: float = spree.fog_light_color.b - spree.fog_light_color.r
	assert_gt(blau_spree, blau_altbau, "Spree-Nebel ist blaustichiger")


func test_nasser_asphalt_ist_dunkler_und_glaenzer() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.63, 0.66)
	mat.roughness = 0.94
	mat.metallic = 0.0
	mat.metallic_specular = 0.35
	Atmosphere.wet_asphalt_material(mat, 1.0)
	assert_lt(mat.albedo_color.get_luminance(), 0.5, "nass = dunkler")
	assert_lt(mat.roughness, 0.6, "nass = glatter (Rauheit %.2f)" % mat.roughness)
	assert_gt(mat.metallic, 0.1, "nass = metallischer Reflex")
	assert_gt(mat.metallic_specular, 0.35, "Reflexionsstaerke steigt")
	# Und wieder zurueck: bei Tag ist die Fahrbahn trocken.
	Atmosphere.wet_asphalt_material(mat, 0.0)
	assert_almost_eq(mat.roughness, 0.94, 0.01, "bei Tag wieder trocken")
	assert_almost_eq(mat.albedo_color.r, 0.62, 0.01, "bei Tag wieder hell")


func test_nasser_asphalt_ignoriert_null() -> void:
	# Kein Crash, wenn der Chunk noch kein Material gebaut hat.
	Atmosphere.wet_asphalt_material(null, 1.0)
	assert_true(true, "null-Material ist ein No-op")


func test_lampenfarbe_je_zone() -> void:
	var altbau: Dictionary = Atmosphere.lamp_light(Atmosphere.Zone.ALTBAU)
	var spree: Dictionary = Atmosphere.lamp_light(Atmosphere.Zone.SPREE)
	var plaza: Dictionary = Atmosphere.lamp_light(Atmosphere.Zone.PLAZA)
	# Altbau: warmes Natriumlicht (Rot/Gelb dominant).
	var warm: Color = altbau["color"]
	assert_gt(warm.r, warm.b + 0.3, "Altbau-Laterne ist warm (Natrium)")
	# Spree: kühles Neon.
	var kalt: Color = spree["color"]
	assert_gt(kalt.b, kalt.r + 0.3, "Spree-Licht ist kuehl (Neon)")
	# Der Alex ist heller als das Altbauviertel: Flutlicht statt Laterne.
	assert_gte(float(plaza["energy"]), float(altbau["energy"]) * 0.8, "Plaza ist hell")
	for d: Dictionary in [altbau, spree, plaza]:
		assert_true(d.has("range") and float(d["range"]) > 5.0, "jede Zone hat eine Reichweite")


func test_zonen_werden_erkannt() -> void:
	assert_eq(Atmosphere.zone_at(WorldBuilder.PLAZA_CENTER.x, WorldBuilder.PLAZA_CENTER.z),
		Atmosphere.Zone.PLAZA, "Alexanderplatz ist Plaza")
	var z: float = WorldBuilder.river_center_z(0.0)
	assert_eq(Atmosphere.zone_at(0.0, z), Atmosphere.Zone.SPREE, "Flussmitte ist Spree")
	assert_eq(Atmosphere.zone_at(400.0, 400.0), Atmosphere.Zone.ALTBAU,
		"normale Wohnstrasse ist Altbau")
	var rand: float = WorldBuilder.WORLD_HALF - 10.0
	assert_eq(Atmosphere.zone_at(rand, 0.0), Atmosphere.Zone.OUTSKIRT,
		"Kartenrand ist Aussenbezirk")


func test_nachtfaktor_ist_stetig() -> void:
	# Kein Umschalten: der Faktor muss zwischen Tag und Nacht monoton fallen.
	var vorher: float = 2.0
	# Die Daemmerungsrampe ist 10 Grad breit (6 .. -4); bei 1-Grad-Schritten
	# darf der Faktor also um hoechstens 0,1 springen.
	for grad in range(80, -30, -1):
		var f: float = Atmosphere._night_factor(float(grad))
		assert_between(f, 0.0, 1.0, "Nachtfaktor bleibt in 0..1 (%d Grad)" % grad)
		assert_lte(f, vorher + 0.101, "monoton fallend bei %d Grad" % grad)
		vorher = f
	assert_almost_eq(Atmosphere._night_factor(40.0), 0.0, 0.001, "Mittag = Tag")
	assert_almost_eq(Atmosphere._night_factor(-20.0), 1.0, 0.001, "Tiefe Nacht = Nacht")


func test_apply_liefert_zonenbericht() -> void:
	var env: Environment = _neue_env()
	var bericht: Dictionary = Atmosphere.apply(env, -20.0, 0.0, 0.0)
	assert_true(bericht.has("zone"), "Bericht nennt die Zone")
	assert_true(bericht.has("night"), "Bericht nennt den Nachtfaktor")
	assert_almost_eq(float(bericht["night"]), 1.0, 0.01, "Sonne bei -20 Grad = Nacht")
	assert_true(bericht.has("lamp_color"), "Bericht nennt die Laternenfarbe")
	assert_true(env.fog_enabled, "Nebel wurde angewendet")


func test_glow_nur_nachts_und_nur_an_der_spree() -> void:
	var tags: Environment = _neue_env()
	Atmosphere.apply_glow(tags, 0.0, true)
	assert_false(tags.glow_enabled, "bei Tag kein Glow (spart Fuellrate)")
	var altbau: Environment = _neue_env()
	Atmosphere.apply_glow(altbau, 1.0, false)
	assert_false(altbau.glow_enabled, "im Altbau kein Neon-Glow")
	var spree: Environment = _neue_env()
	Atmosphere.apply_glow(spree, 1.0, true)
	assert_true(spree.glow_enabled, "an der Spree glüht das Neon")
	assert_between(spree.glow_intensity, 0.0, 0.6, "Glow bleibt gedeckelt")
	Atmosphere.apply_glow(spree, 0.2, true)
	assert_false(spree.glow_enabled, "in der Daemmerung noch kein Glow")


func test_keine_teuren_effekte_auf_mobile() -> void:
	# Die Zielhardware gibt volumetrischen Nebel und SSR nicht her; wenn sie
	# doch eingeschaltet würden, waere das ein Rueckschritt, kein Fortschritt.
	var env: Environment = _neue_env()
	Atmosphere.apply(env, -20.0, 0.0, WorldBuilder.river_center_z(0.0))
	assert_false(env.volumetric_fog_enabled, "kein volumetrischer Nebel (Mobile-Renderer)")
	assert_false(env.ssr_enabled, "kein SSR (Mobile-Renderer)")
	assert_false(env.ssao_enabled, "kein SSAO (Mobile-Renderer)")
