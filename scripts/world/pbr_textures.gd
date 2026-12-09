class_name PbrTextures
extends RefCounted
## Laedt die CC0-PBR-Sets aus `assets/textures` (ambientCG, 512 px) und haelt
## sie zwischen — ein Ladevorgang je Karte und Sitzung, nicht je Chunk.
##
## Warum diese Texturen: bis hierher war die ganze Stadt mit prozedural
## gezeichneten 256-px-Kacheln belegt (`ProceduralTextures.asphalt/cobblestone/
## plaster`). Die waren billig und farblich passend, aber sie haben **kein
## Normal und keine Rauheit** — Asphalt sah aus wie graue Pappe, weil das Licht
## keine Fuge und kein Korn brechen konnte.
##
## Die Dateien sind 2K-Originale von ambientCG, auf 512 px heruntergerechnet
## (`assets/textures/*.jpg`, zusammen 1,37 MB statt 114 MB). 512 ist auf einer
## Onboard-GPU der Punkt, an dem die Kachel in Strassengroesse noch Korn zeigt,
## ohne dass der Speicherband bremst.
##
## Lizenz: CC0 1.0 (ambientCG), Bezug ueber
## `codeload.github.com/petroulacl/fps-buildings-env-kit` — Einzelherkunft steht
## in `ASSETS_LICENSE_MANIFEST.md`.
##
## Fehlt eine Datei (Thin-Repo ohne heruntergeladene Assets), liefert
## `albedo()` null. Die Aufrufer fallen dann auf die prozedurale Textur zurueck
## — das Spiel bleibt spielbar, es sieht nur flacher aus.

const DIR: String = "res://assets/textures"

## Zwischenspeicher je Dateiname.
static var _cache: Dictionary = {}


## Laedt `assets/textures/<name>_<map>.jpg`. Gibt null zurueck, wenn die Datei
## fehlt oder das Thin-Repo sie nicht hat.
static func texture(set_name: String, map: String) -> Texture2D:
	var key: String = "%s_%s" % [set_name, map]
	if _cache.has(key):
		return _cache[key]
	var path: String = "%s/%s_%s.jpg" % [DIR, set_name, map]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_cache[key] = tex
	return tex


## Kantenlaenge der Texturkachel in Metern aus `manifest.json`.
##
## Das Manifest wurde in Runde I geschrieben und geprueft (Klinker deckt 2.4 m,
## Beton 3.6 m, Asphalt 9.6 m usw.), aber **kein Skript hat es je gelesen** —
## die Fassade kodierte ihren UV-Faktor stattdessen fest mit 3.0. Ergebnis:
## die Klinkertextur lief mit 6.0 m pro Kachel, also 2.5x zu grob; die
## 24-cm-Ziegelfuge war 20 px breit statt 51 und das Relief verschwand.
##
## Rueckgabe 0.0 heisst "unbekannt" — dann darf der Aufrufer keinen
## metrischen UV setzen.
static func tile_meters(set_name: String) -> float:
	if _tile_meters.is_empty():
		_load_manifest()
	return float(_tile_meters.get(set_name, 0.0))


static var _tile_meters: Dictionary = {}


static func _load_manifest() -> void:
	var f: FileAccess = FileAccess.open("res://assets/textures/manifest.json",
		FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not parsed is Dictionary:
		return
	var mats: Variant = (parsed as Dictionary).get("materials", {})
	if not mats is Dictionary:
		return
	for key: String in (mats as Dictionary):
		var entry: Variant = (mats as Dictionary)[key]
		if entry is Dictionary and (entry as Dictionary).has("tile_meters"):
			_tile_meters[key] = float((entry as Dictionary)["tile_meters"])


static func albedo(set_name: String) -> Texture2D:
	return texture(set_name, "color")


static func normal(set_name: String) -> Texture2D:
	return texture(set_name, "normalgl")


static func roughness(set_name: String) -> Texture2D:
	return texture(set_name, "roughness")


## Setzt die drei Karten auf ein StandardMaterial3D sowie optionale HL2-Mikro-Details.
## Karten, die fehlen, bleiben unveraendert — so bleibt ein halb vorhandenes Set brauchbar.
static func apply(mat: StandardMaterial3D, set_name: String,
		scale: float = 1.0) -> bool:
	var a: Texture2D = albedo(set_name)
	if a == null:
		return false
	mat.albedo_texture = a
	var n: Texture2D = normal(set_name)
	if n != null:
		mat.normal_enabled = true
		mat.normal_texture = n
		# Krausigere HL2-/Source-Reliefstaerke, damit Ziegel, Putz und Asphalt
		# bei streifendem Sonnen- und Laternenlicht deutlich Struktur werfen.
		mat.normal_scale = 1.48
	var r: Texture2D = roughness(set_name)
	if r != null:
		# Godot liest Rauheit aus dem Kanal, den `roughness_texture_channel`
		# nennt. ambientCG liefert eine Graustufenkarte -> Rot reicht.
		mat.roughness_texture = r
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	if scale != 1.0:
		mat.uv1_scale = Vector3(mat.uv1_scale.x * scale, mat.uv1_scale.y * scale,
			mat.uv1_scale.z)
	apply_detail(mat)
	return true


## Laedt die prozeduralen HL2-Mikrodetail-Karten (`detail_micro_albedo/normal.png`)
## und koppelt sie ueber Godot-Detail-Layer auf Naeherungsdistanz.
static func apply_detail(mat: StandardMaterial3D) -> void:
	if mat == null:
		return
	var da: Texture2D = _png_texture("detail_micro_albedo")
	var dn: Texture2D = _png_texture("detail_micro_normal")
	if da == null and dn == null:
		return
	mat.detail_enabled = true
	mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
	mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	if da != null:
		mat.detail_albedo = da
	if dn != null:
		mat.detail_normal = dn


static func _png_texture(base_name: String) -> Texture2D:
	var key: String = "png_%s" % base_name
	if _cache.has(key):
		return _cache[key]
	var path: String = "%s/%s.png" % [DIR, base_name]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_cache[key] = tex
	return tex


## Nur fuer Tests: Zwischenspeicher leeren.
static func clear_cache() -> void:
	_cache.clear()
	_tile_meters.clear()
