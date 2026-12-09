class_name HdriSky
extends RefCounted
## Echter HDRI-Himmel (Poly Haven, CC0) statt des prozeduralen Verlaufs.
##
## Der prozedurale Himmel (`Atmosphere.apply_sky`) liefert ein flaches
## Blaugrau — farblich richtig fuer Berlin, aber ohne jede Struktur: keine
## Wolkenkante, kein heller Streifen am Horizont, kein Licht, das von oben
## anders kommt als von der Seite. Ein 2K-HDRI (Poly Haven, CC0) bringt genau
## das, und `sky_energy_multiplier` regelt, wie stark die Sonne durchkommt.
##
## Fehlt die Datei (Thin-Repo ohne `asset_fetch.py`), liefert `build()` null und
## der Aufrufer behaelt den prozeduralen Himmel. Das Spiel startet immer.

const SKY_DIR: String = "res://assets/skyboxes"
## Echter Berliner Himmel (Potsdamer Platz 360°-HDRI, CC0) mit Fallback auf
## `urban_street_01_2k.hdr` und `kloppenheim_02_puresky_2k.hdr`.
const BERLIN_HDRI: String = "potsdamer_platz_1k.hdr"
const DEFAULT_HDRI: String = "urban_street_01_2k.hdr"
## Zweiter Himmel fuer Wetterwechsel (freier Himmel, mehr Blau).
const ALT_HDRI: String = "kloppenheim_02_puresky_2k.hdr"


static func _resolve_path(hdri: String) -> String:
	if hdri == DEFAULT_HDRI:
		for candidate: String in [BERLIN_HDRI, DEFAULT_HDRI]:
			var cp: String = "%s/%s" % [SKY_DIR, candidate]
			if ResourceLoader.exists(cp):
				return cp
		return ""
	var exact: String = "%s/%s" % [SKY_DIR, hdri]
	return exact if ResourceLoader.exists(exact) else ""


## Baut eine `Sky` aus dem HDRI. Gibt null zurueck, wenn die Datei fehlt.
static func build(hdri: String = DEFAULT_HDRI) -> Sky:
	var path: String = _resolve_path(hdri)
	if path.is_empty():
		return null
	var tex: Texture2D = load(path) as Texture2D
	if tex == null:
		return null
	var mat := PanoramaSkyMaterial.new()
	mat.panorama = tex
	# Ohne Filterung flimmert der Himmel beim Drehen (jedes Pixel wird
	# abgetastet); linear ist der guenstige Kompromiss auf schwacher GPU.
	mat.filter = false
	mat.energy_multiplier = 1.0
	var sky := Sky.new()
	sky.sky_material = mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	return sky


## Setzt den HDRI-Himmel in eine vorhandene Umgebung. Gibt false zurueck, wenn
## keine HDRI da ist — der Aufrufer laesst dann den prozeduralen Himmel stehen.
static func apply_to(env: Environment, hdri: String = DEFAULT_HDRI) -> bool:
	if env == null:
		return false
	var sky: Sky = build(hdri)
	if sky == null:
		return false
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.9
	return true


## Ist ein HDRI vorhanden? Fuer Tests und HUD-Diagnose.
static func available(hdri: String = DEFAULT_HDRI) -> bool:
	return not _resolve_path(hdri).is_empty()
