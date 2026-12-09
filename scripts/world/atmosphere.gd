class_name Atmosphere
extends RefCounted
## Berliner Atmosphäre: bedeckter kühler Himmel, Dunst in der Ferne, nasser
## Asphalt bei Nacht, warmes Laternenlicht im Altbauviertel, kühles
## Neonlicht an der Spree.
##
## **Warum das getrennt von `WorldEnvironmentSetup` steht:** dort werden die
## Basiswerte gesetzt (Tonemapping, Grundnebel, SSAO-Fähigkeit). Hier kommen die
## *stimmungsabhängigen* Werte — und die hängen davon ab, wo der Spieler ist und
## wie spät es ist. Das muss jederzeit umschaltbar sein, ohne die Environment-
## Ressource neu zu bauen.
##
## **Was die Zielhardware (8 GB, Onboard-GPU) NICHT hergibt**, und was deshalb
## nicht eingebaut ist:
##   * **Volumetrischer Nebel** (`volumetric_fog_enabled`) — verlangt
##     Forward+/Vulkan, also nicht auf dem Mobile-Renderer, dem Standardpfad
##     dieses Projekts. Was stattdessen wirkt: Tiefennebel + Aerial Perspective
##     + Höhennebel, die den Dunst über der Spree genauso in die Ferne ziehen.
##   * **SSR (Bildschirmspiegelungen)** — im Mobile-Renderer nicht verfügbar
##     (`ssr_enabled` meldet dort „nicht unterstützt"). Nasser Asphalt wird
##     stattdessen über Rauheit/Metall und einen Reflexions-Sky gelöst.
##   * **Glow/Neon-Bloom** — im Mobile-Renderer verfügbar, aber teuer. Wird nur
##     bei Nacht und auf Wunsch (`neon_glow`) eingeschaltet, nicht dauerhaft.

## Zonen der Stadt. Jede hat eigene Lichtfarbe und Dunstwerte.
enum Zone { ALTBAU, SPREE, PLAZA, OUTSKIRT }

## Nacht ab diesem Sonnenstand (Grad unter dem Horizont).
const NIGHT_SUN_ELEVATION := -4.0


# ------------------------------------------------------------------ Himmel
## Der typische Berliner Himmel: bedeckt, kühl, mit hellerem Horizont.
## Kein Postkartenblau — Berlin ist an den meisten Tagen grau, und das Grau
## macht die warmen Laternen später umso stärker.
static func apply_sky(env: Environment) -> void:
	if env == null or env.sky == null:
		return
	# Vorrang fuer den echten HDRI-Himmel (Poly Haven, CC0): er hat Wolken-
	# kanten und einen hellen Horizontstreifen, die ein Verlauf nicht hat.
	# Ist keine HDRI da (Thin-Repo), bleibt es beim prozeduralen Himmel —
	# deshalb steht der HDRI-Versuch VOR dem Typ-Test unten.
	# `null` von `build()` heisst "keine Datei", nicht "kaputt".
	if env.sky.sky_material is PanoramaSkyMaterial:
		# Schon ein HDRI: nichts zu tun (das Material traegt die Karte).
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 1.0
		return
	# `Sky.sky_material` ist ein `Material`; der konkrete Typ ist
	# `ProceduralSkyMaterial`. Die direkte Typannotation auf `SkyMaterial`
	# scheitert beim Parsen — diese Klasse existiert in Godot 4 nicht.
	var mat: Material = env.sky.sky_material
	if not (mat is ProceduralSkyMaterial):
		return
	var psm: ProceduralSkyMaterial = mat
	# Kühles Blaugrau oben, milchiger Dunst am Horizont (Berliner Mischung).
	psm.sky_top_color = Color(0.34, 0.40, 0.48)
	psm.sky_horizon_color = Color(0.70, 0.70, 0.67)
	psm.ground_bottom_color = Color(0.10, 0.10, 0.11)
	psm.ground_horizon_color = Color(0.52, 0.52, 0.49)
	# Weiche Sonne: bei bedecktem Himmel gibt es keinen harten Rand.
	psm.sun_angle_max = 22.0
	psm.sun_curve = 0.10
	# Die Wolken-Ebene des Prozedural-Himmels bewusst flach: Berlin ist flach,
	# und ein dramatischer Wolkenhimmel würde das Straßenbild erschlagen.
	psm.sky_energy_multiplier = 1.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.82


# -------------------------------------------------------------------- Dunst
## Ferndunst. Wird bei Nacht dichter und kühler — genau der Blick die
## Karl-Marx-Allee hinunter, bei dem die Laternen in der Tiefe verschwimmen.
static func apply_fog(env: Environment, night: float = 0.0, zone: Zone = Zone.ALTBAU) -> void:
	if env == null:
		return
	env.fog_enabled = true
	var k: float = clampf(night, 0.0, 1.0)
	# Tag: helles, kühles Grau. Nacht: dunkles Blaugrau mit mehr Dichte.
	var tag_farbe := Color(0.66, 0.68, 0.71)
	var nacht_farbe := Color(0.14, 0.17, 0.24)
	var farbe: Color = tag_farbe.lerp(nacht_farbe, k)
	if zone == Zone.SPREE:
		# An der Spree liegt mehr Wasser in der Luft: etwas blauer und dichter.
		farbe = farbe.lerp(Color(0.18, 0.22, 0.30), 0.35 * (0.35 + k * 0.65))
	env.fog_light_color = farbe
	env.fog_density = lerpf(0.0026, 0.0075, k)
	# Höhennebel: über der Spree und in Straßenschluchten dichter.
	env.fog_height = lerpf(8.0, 4.0, k)
	env.fog_height_density = lerpf(0.0025, 0.0090, k)
	env.fog_sky_affect = lerpf(0.30, 0.62, k)
	env.fog_aerial_perspective = lerpf(0.35, 0.55, k)
	# Dunstfarbe leicht ins Blau ziehen, damit die Ferne nicht „dreckig“ wird.
	env.fog_sun_scatter = lerpf(0.12, 0.04, k)


# --------------------------------------------------------- Nasser Asphalt
## Nasser Asphalt bei Nacht: höhere Reflexion, geringere Rauheit. Ohne SSR
## (im Mobile-Renderer nicht vorhanden) ist der sichtbare Effekt: die Lichter
## spiegeln sich im Himmelsreflex, und die Fahrbahn wirkt dunkler und glatter —
## das ist der Berliner look "nach dem Regen", nicht eine echte Spiegelung.
static func wet_asphalt_material(mat: StandardMaterial3D, night: float) -> void:
	if mat == null:
		return
	var k: float = clampf(night, 0.0, 1.0)
	# Die Textur ist der Asphalt selbst; bei Naesse wird er dunkler und faengt Pfuetzenlicht.
	mat.albedo_color = Color(0.62, 0.63, 0.66).lerp(Color(0.28, 0.31, 0.38), k)
	mat.roughness = lerpf(0.94, 0.34, k)
	mat.metallic = lerpf(0.0, 0.28, k)
	mat.metallic_specular = lerpf(0.35, 0.72, k)


# -------------------------------------------------------------- Laternenlicht
## Farbe und Stärke des Straßenlaternenlichts je Zone. Die Laternen in
## `chunk_generator` sind Geometrie ohne Licht (Licht kostet Shadow-Maps);
## das Licht kommt hier als Ambient/Environment-Tönung plus einer Handvoll
## echter OmniLights, die `light_zones.gd` an die nächsten Laternen setzt.
static func lamp_light(zone: Zone) -> Dictionary:
	match zone:
		Zone.ALTBAU:
			# Warmes Natriumlicht — das orange-gelbe Berliner Altbauviertel.
			return {"color": Color(1.0, 0.72, 0.32), "energy": 3.2, "range": 16.0}
		Zone.SPREE:
			# Kühles Neon an den Clubs am Wasser.
			return {"color": Color(0.35, 0.70, 1.0), "energy": 2.4, "range": 14.0}
		Zone.PLAZA:
			# Am Alex: hartes weißes Flutlicht, wie die Strahler dort.
			return {"color": Color(0.92, 0.94, 1.0), "energy": 2.8, "range": 20.0}
		_:
			return {"color": Color(0.95, 0.82, 0.60), "energy": 2.0, "range": 12.0}


## Welche Zone liegt an (x, z)? Spree und Alex sind aus `WorldBuilder`
## bekannt, alles andere ist Altbau (bzw. Aussenbezirk am Kartenrand).
static func zone_at(x: float, z: float) -> Zone:
	if WorldBuilder.is_river(x, z):
		return Zone.SPREE
	var abstand_plaza: float = Vector2(x - WorldBuilder.PLAZA_CENTER.x,
		z - WorldBuilder.PLAZA_CENTER.z).length()
	if abstand_plaza < WorldBuilder.PLAZA_RADIUS + 30.0:
		return Zone.PLAZA
	if absf(x) > WorldBuilder.WORLD_HALF - 60.0 or absf(z) > WorldBuilder.WORLD_HALF - 60.0:
		return Zone.OUTSKIRT
	return Zone.ALTBAU


# ----------------------------------------------------------- Neon an der Spree
## Glow/Bloom nur bei Nacht und nur dort, wo es etwas zu glühen gibt. Auf dem
## Mobile-Renderer ist Glow erlaubt (anders als SSAO/SSR), aber er kostet
## Füllrate — deshalb ist die Stärke gedeckelt und bei Tag exakt 0.
static func apply_glow(env: Environment, night: float, near_clubs: bool) -> void:
	if env == null:
		return
	var k: float = clampf(night, 0.0, 1.0)
	var ziel: float = 0.0
	if k > 0.35 and near_clubs:
		ziel = lerpf(0.0, 0.55, (k - 0.35) / 0.65)
	env.glow_enabled = ziel > 0.01
	if not env.glow_enabled:
		return
	env.glow_intensity = ziel
	env.glow_strength = 1.0
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 0.92
	# Nur die Blau-/Neonanteile bloom en: warmes Laternenlicht soll nicht
	# überstrahlen, sonst sieht das Altbauviertel bei Nacht aus wie ein Konzert.
	# Die sieben Glow-Stufen einzeln setzen: `glow_levels` ist in Godot 4 keine
	# Eigenschaft mehr, sondern `set_glow_level(index, wert)` (gemessen: die
	# Zuweisung eines Array schlaegt mit "Invalid assignment" fehl). Gestuft, damit
	# nur das mittlere Band bloomt — warmes Laternenlicht soll nicht ueberstrahlen.
	var stufen: Array[float] = [0.0, 0.4, 0.9, 0.6, 0.0, 0.0, 0.0]
	for i in stufen.size():
		env.set_glow_level(i, stufen[i])


# ---------------------------------------------------------------- Tagesgang
## Ein Aufruf für alles: Zone + Sonnenstand -> Himmel, Nebel, Glow.
## `sun_elevation` in Grad (negativ = Sonne unter dem Horizont).
static func apply(env: Environment, sun_elevation: float, x: float, z: float) -> Dictionary:
	if env == null:
		return {}
	var zone: Zone = zone_at(x, z)
	var nacht: float = _night_factor(sun_elevation)
	apply_sky(env)
	apply_fog(env, nacht, zone)
	apply_glow(env, nacht, zone == Zone.SPREE)
	var lampe: Dictionary = lamp_light(zone)
	return {
		"zone": zone,
		"night": nacht,
		"lamp_color": lampe["color"],
		"lamp_energy": lampe["energy"],
		"lamp_range": lampe["range"],
	}


## 0 = Tag, 1 = volle Nacht. Weicher Übergang um die Dämmerung (zwischen
## +6° und -4° Sonnenstand), damit die Beleuchtung nicht umschaltet.
static func _night_factor(sun_elevation: float) -> float:
	if sun_elevation >= 6.0:
		return 0.0
	if sun_elevation <= NIGHT_SUN_ELEVATION:
		return 1.0
	return clampf((6.0 - sun_elevation) / (6.0 - NIGHT_SUN_ELEVATION), 0.0, 1.0)
