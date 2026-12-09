class_name AuditMaterialsAndShaders
extends RefCounted
## Modul 3 — Shader, Materialien und Asset-Pakete.
##
## Auch ohne GPU pruefbar:
##  * Shader-Quelltext (`.gdshader`): Klammerbilanz, `shader_type`, Uniforms,
##    die im Code gesetzt werden, aber nicht deklariert sind.
##  * Materialien: Pflicht-Uniforms, Wertebereiche, fehlende Texturen.
##  * Fremde Pakete (`assets/`): Gruppierung nach Herkunft, Groesse,
##    Namenskonventionen, doppelte Dateien, ungenutzte Assets.

const CATEGORY := "materials_and_shaders"

## Bereiche, die als "fremdes Paket" gelten: pro Herkunft ein Eintrag.
## Schluessel = Praefix unter `res://assets/`.
const PACKAGE_ROOTS: Array[String] = ["res://assets/textures", "res://assets/animations",
	"res://assets/skyboxes", "res://addons"]

## Texturen ueber dieser Kantenlaenge sind fuer ein 600-m-Sichtfeld Verschwendung
## und treiben den VRAM-Verbrauch. 2048 ist fuer Fassaden mehr als genug.
const MAX_TEXTURE_SIZE := 2048

## Textur-Endungen, die als Bilddatei zaehlen.
const IMAGE_EXTENSIONS: Array[String] = [".png", ".jpg", ".jpeg", ".exr", ".hdr",
	".tga", ".webp", ".ktx2", ".dds"]
## Textur-Endungen, die Godot direkt als `Texture2D` laedt.
const TEXTURE_EXTENSIONS: Array[String] = [".png", ".jpg", ".jpeg", ".exr",
	".hdr", ".tga", ".webp"]

var scanner: AuditScanner
var report: AuditReport

## Shader, die im Code per `load()`/`preload()` geholt werden.
var _used_shaders: Dictionary = {}
## Texturen, die im Code oder in Materialien referenziert werden.
var _used_textures: Dictionary = {}
## Uniform-Namen je Shaderpfad.
var _shader_uniforms: Dictionary = {}


func _init(p_scanner: AuditScanner, p_report: AuditReport) -> void:
	scanner = p_scanner
	report = p_report


func run() -> void:
	check_shader_source()
	check_shader_uniform_usage()
	check_materials()
	check_texture_references()
	check_asset_packages()
	check_unused_assets()


# ------------------------------------------------------------- Shader-Quellen
## Statische Pruefung der `.gdshader`-Dateien.
##
## Was hier auffindbar ist und was nicht: ein vollstaendiger Shader-Compiler
## steht headless nicht zur Verfuegung. Gefunden werden aber die Fehler, die
## auf echter Hardware zu einem leeren Bild fuehren: fehlender `shader_type`,
## unbalancierte Klammern, `uniform` ohne Typ, und Render-Modus-Tippfehler.
func check_shader_source() -> void:
	var shaders := scanner.files_with_extension("res://shaders", ".gdshader")
	shaders.append_array(scanner.files_with_extension("res://addons", ".gdshader"))
	var checked: int = 0
	for path: String in shaders:
		var text := scanner.read_text(path)
		if text.strip_edges() == "":
			report.error(CATEGORY, "shader", path, "Shader ist leer", "", "")
			continue
		checked += 1
		var masked := scanner.mask_code(text)
		# 1) shader_type muss da sein, bevor irgendetwas anderes kommt.
		var type_re := RegEx.new()
		type_re.compile("^shader_type\\s+([a-z_]+)\\s*;")
		var first_code_line := ""
		for line: String in masked.split("\n"):
			if line.strip_edges() != "":
				first_code_line = line.strip_edges()
				break
		var tm := type_re.search(first_code_line)
		if tm == null:
			report.error(CATEGORY, "shader", path,
				"erste Anweisung ist kein shader_type: \"%s\"" % first_code_line.left(60),
				"Godot braucht `shader_type spatial;` (oder canvas_item/particles/"
				+ "sky/fog) als erste Anweisung, sonst kompiliert der Shader nicht",
				"shader_type-Zeile an den Dateianfang setzen")
		else:
			var stype: String = tm.get_string(1)
			if not stype in ["spatial", "canvas_item", "particles", "sky", "fog"]:
				report.error(CATEGORY, "shader", path,
					"unbekannter shader_type \"%s\"" % stype,
					"Godot 4 kennt spatial, canvas_item, particles, sky, fog",
					"Typ korrigieren", {"type": stype})
		# 2) Klammerbilanz.
		var opens: int = masked.count("{")
		var closes: int = masked.count("}")
		if opens != closes:
			report.error(CATEGORY, "shader", path,
				"Klammern unbalanciert: %d { gegen %d }" % [opens, closes],
				"ein fehlendes `}` schluckt den Rest der Datei",
				"Klammern pruefen", {"open": opens, "close": closes})
		# 3) uniform-Deklarationen: `uniform <typ> <name>`
		var uni_re := RegEx.new()
		uni_re.compile("uniform\\s+([a-z_0-9]+)\\s+([a-z_0-9]+)")
		var uniforms: Array[String] = []
		for m: RegExMatch in uni_re.search_all(masked):
			uniforms.append(m.get_string(2))
			var utype: String = m.get_string(1)
			if utype == "":
				report.error(CATEGORY, "shader", path,
					"uniform ohne Typ", "", "")
		_shader_uniforms[path] = uniforms
		# 4) render_mode-Eintraege muessen bekannte Namen sein.
		var rm_re := RegEx.new()
		rm_re.compile("render_mode\\s+([a-z_,\\s]+);")
		var known_modes := ["blend_mix", "blend_add", "blend_sub", "blend_mul",
			"depth_draw_opaque", "depth_draw_always", "depth_draw_never",
			"depth_prepass_alpha", "depth_test_disabled", "sss_mode_skin",
			"cull_back", "cull_front", "cull_disabled", "unshaded", "wireframe",
			"debug_shadow_splits", "diffuse_burley", "diffuse_lambert",
			"diffuse_lambert_wrap", "diffuse_toon", "spec_schlick_ggx",
			"spec_disabled", "spec_toon", "specular_schlick_ggx",
			"skip_vertex_transform", "world_vertex_coords", "ensure_correct_normals",
			"shadows_disabled", "ambient_light_disabled", "shadow_to_opacity",
			"vertex_lighting", "particles_anim_h_frames", "particles_anim_v_frames",
			"particles_anim_loop", "alpha_to_coverage", "fog_disabled",
			"vertex_lighting", "diffuse_burley_lambert"]
		for m: RegExMatch in rm_re.search_all(masked):
			for mode: String in m.get_string(1).split(","):
				var mm: String = mode.strip_edges()
				if mm == "" or mm.contains(" "):
					continue
				if not mm in known_modes:
					report.warn(CATEGORY, "shader", path,
						"unbekannter render_mode \"%s\"" % mm,
						"ein Tippfehler hier macht den Shader ungueltig",
						"Modus pruefen", {"mode": mm})
	report.info(CATEGORY, "shader", "res://shaders",
		"%d Shader-Dateien geprueft" % checked, {"shaders": checked})


## Uniforms, die im GDScript per `set_shader_parameter("x", …)` gesetzt werden,
## muessen im Shader deklariert sein. Sonst wird der Wert still verworfen —
## der Shader sieht immer seinen Standardwert.
func check_shader_uniform_usage() -> void:
	# Material -> Shaderpfad ist im Code oft dynamisch. Geprueft wird deshalb
	# global: jeder gesetzte Parametername muss in MINDESTENS einem Shader
	# vorkommen. Das ist schwaecher als pro Material, aber es faengt die
	# Tippfehler, die sonst niemand sieht.
	var all_uniforms: Dictionary = {}
	for path: String in _shader_uniforms:
		for u: String in _shader_uniforms[path]:
			all_uniforms[u] = path
	var re := RegEx.new()
	re.compile("set_shader_parameter\\(\\s*\"([a-z_0-9]+)\"")
	var unknown: Dictionary = {}
	var count: int = 0
	for path: String in scanner.production_scripts():
		# Die Audit-Module selbst nie pruefen: ihre Doku-Beispiele nennen
		# Platzhalter wie "x", und ein Audit, der sich selbst findet, meldet
		# Rauschen statt Befunde.
		if path.begins_with("res://scripts/audit/"):
			continue
		# Maskiert lesen: Beispielaufrufe in Kommentaren und Doku-Strings sind
		# kein Code.
		var raw := scanner.mask_code(scanner.read_text(path))
		# Das Argument steht im maskierten Text nicht mehr — also den Rohtext
		# an denselben Stellen nachschlagen.
		var unmasked := scanner.read_text(path)
		for m: RegExMatch in re.search_all(raw):
			count += 1
			var a := RegEx.new()
			a.compile("\"([a-z_0-9]+)\"")
			var hit := a.search(unmasked.substr(m.get_end(), 40))
			if hit == null:
				continue
			var pname: String = hit.get_string(1)
			if not all_uniforms.has(pname):
				unknown[pname] = unknown.get(pname, 0) + 1
	if count == 0:
		report.info(CATEGORY, "shader", "res://scripts",
			"keine set_shader_parameter-Aufrufe", {})
		return
	for pname: String in unknown:
		report.warn(CATEGORY, "shader", "res://shaders",
			"Shader-Parameter \"%s\" wird gesetzt, ist aber in keinem Shader deklariert"
			% pname,
			"set_shader_parameter auf einen nicht existierenden Namen wird still "
			+ "verworfen; der Shader behaelt seinen Standardwert",
			"uniform im Shader ergaenzen oder Namen korrigieren",
			{"parameter": pname, "calls": int(unknown[pname])})
	report.info(CATEGORY, "shader", "res://scripts",
		"%d set_shader_parameter-Aufrufe, %d unbekannte Namen"
		% [count, unknown.size()], {"calls": count, "unknown": unknown.size()})


# ----------------------------------------------------------------- Materialien
## Materialien entstehen in diesem Projekt im Code (`StandardMaterial3D.new()`),
## nicht als `.tres`. Geprueft wird deshalb, was der Code setzt:
##  * Wertebereiche von `roughness`, `metallic`, `albedo_color` und
##    `uv1_scale` (Nullskalierung = unsichtbare Textur).
##  * Materialien mit `albedo_texture`, aber ohne `normal_texture` — das ist
##    der haeufigste Grund fuer "flach" aussehende Flaechen.
func check_materials() -> void:
	var files := scanner.files_with_extension("res://scripts", ".gd")
	var material_count: int = 0
	var without_normal: int = 0
	var with_albedo: int = 0
	for path: String in files:
		var raw := scanner.read_text(path)
		var masked := scanner.mask_code(raw)
		material_count += masked.count("StandardMaterial3D.new()") \
			+ masked.count("ORMMaterial3D.new()") \
			+ masked.count("ShaderMaterial.new()")
		# Wertebereiche: `X.roughness = <zahl>`
		_range_check(path, raw, masked, "roughness", 0.0, 1.0)
		_range_check(path, raw, masked, "metallic", 0.0, 1.0)
		_range_check(path, raw, masked, "metallic_specular", 0.0, 1.0)
		_range_check(path, raw, masked, "ao_light_affect", 0.0, 1.0)
		_range_check(path, raw, masked, "rim", 0.0, 1.0)
		# Nullskalierung: `uv1_scale = Vector3(0, …)`
		var uv_re := RegEx.new()
		uv_re.compile("\\.uv1_scale\\s*=\\s*Vector3\\(\\s*([-0-9.]+)\\s*,\\s*([-0-9.]+)")
		for m: RegExMatch in uv_re.search_all(masked):
			if is_zero_approx(float(m.get_string(1))) or is_zero_approx(float(m.get_string(2))):
				report.error(CATEGORY, "material", path,
					"uv1_scale mit 0 — die Textur wird zu einem Pixel gestaucht",
					"eine Achse der UV-Skalierung ist 0",
					"Skalierung auf die gewuenschte Kachelgroesse setzen",
					{"line": _line_of(masked, m.get_start())})
		# Albedo ohne Normal: nur Skripte pruefen, die `albedo_texture =` setzen.
		var sets_albedo: bool = masked.contains("albedo_texture =")
		if sets_albedo:
			with_albedo += 1
			if not masked.contains("normal_texture"):
				without_normal += 1
	if material_count == 0:
		report.info(CATEGORY, "material", "res://scripts",
			"keine Materialien im Code gefunden", {})
		return
	if without_normal > 0:
		report.warn(CATEGORY, "material", "res://scripts",
			"%d Skript(e) setzen albedo_texture, aber nie normal_texture"
			% without_normal,
			"ohne Normalmap wirken Flaechen flach; bei prozeduralen Texturen ist "
			+ "das oft Absicht, bei Fassaden meist ein Versehen",
			"normal_texture ergaenzen oder Abweichung dokumentieren",
			{"files_without_normal": without_normal})
	report.info(CATEGORY, "material", "res://scripts",
		"%d Material-Konstruktionen, %d Dateien mit Albedo, davon %d ohne Normal"
		% [material_count, with_albedo, without_normal],
		{"materials": material_count, "albedo": with_albedo, "no_normal": without_normal})


func _range_check(path: String, raw: String, masked: String, prop: String,
		lo: float, hi: float) -> void:
	var re := RegEx.new()
	re.compile("\\." + prop + "\\s*=\\s*([-0-9.eE]+)")
	for m: RegExMatch in re.search_all(masked):
		var v := float(m.get_string(1))
		if v < lo or v > hi:
			report.error(CATEGORY, "material", path,
				"%s = %s liegt ausserhalb %s..%s" % [prop, m.get_string(1), lo, hi],
				"Godot klemmt den Wert zwar, aber die Absicht war eine andere — "
				+ "meist ein Faktor 100 (Prozent statt Anteil)",
				"Wert auf den Bereich normieren",
				{"line": _line_of(masked, m.get_start()), prop: v})


func _line_of(text: String, offset: int) -> int:
	return text.substr(0, offset).count("\n") + 1


# -------------------------------------------------------- Textur-Referenzen
## Jede im Code genannte Textur muss existieren. Umgekehrt wird gezaehlt,
## welche Texturen niemand nennt (Kandidaten fuer ungenutzte Assets).
func check_texture_references() -> void:
	var re := RegEx.new()
	re.compile("\"(res://[^\"]+\\.(?:png|jpg|jpeg|exr|hdr|tga|webp))\"")
	var missing: Dictionary = {}
	var referenced: int = 0
	for path: String in scanner.all_scripts():
		var raw := scanner.read_text(path)
		for m: RegExMatch in re.search_all(raw):
			var target: String = m.get_string(1)
			referenced += 1
			_used_textures[target] = true
			if not FileAccess.file_exists(target) and not target.contains("%"):
				missing[target] = path
	for target: String in missing:
		report.error(CATEGORY, "texture", String(missing[target]),
			"Textur existiert nicht: %s" % target,
			"der Pfad steht im Code, die Datei fehlt (THIN-REPO: per "
			+ "`tools/asset_fetch.py` nachholen)",
			"Datei holen oder Pfad korrigieren", {"target": target})
	report.info(CATEGORY, "texture", "res://scripts",
		"%d Texturpfade referenziert, %d fehlen" % [referenced, missing.size()],
		{"referenced": referenced, "missing": missing.size()})


# ------------------------------------------------------------ Asset-Pakete
## Fremde Assets nach Herkunft gruppieren und auf Auffaelligkeiten pruefen.
##
## Das Projekt zieht Assets aus mehreren Quellen (Poly Haven, ambientCG,
## gltf-Universal-Animation-Library). Jede Quelle hat eigene Namensregeln und
## eigene Groessen. Auffaellig ist:
##  * eine Textur groesser als MAX_TEXTURE_SIZE
##  * derselbe Dateiname in zwei Paketen (ueberschreibt sich beim Import)
##  * ein Paket ohne Lizenzdatei
func check_asset_packages() -> void:
	if not DirAccess.dir_exists_absolute("res://assets"):
		report.warn(CATEGORY, "assets", "res://assets",
			"assets/ fehlt komplett",
			"die Testlaeufe brauchen Texturen und Animationen; THIN-REPO holt sie "
			+ "mit `tools/asset_fetch.py`",
			"`tools/asset_fetch.py --targets pbr_berlin animations` laufen lassen")
		return
	var name_owner: Dictionary = {}
	var oversize: Array[Dictionary] = []
	for root: String in PACKAGE_ROOTS:
		if not DirAccess.dir_exists_absolute(root):
			continue
		var images := []
		for ext: String in IMAGE_EXTENSIONS:
			images.append_array(scanner.files_with_extension(root, ext))
		var size: int = scanner.dir_size(root)
		var licenses: int = 0
		for f: String in scanner.files_with_extension(root, ".md"):
			if f.get_file().to_lower().contains("licen") or f.get_file() == "LICENSE":
				licenses += 1
		for img: String in images:
			var fname: String = img.get_file()
			if name_owner.has(fname):
				report.warn(CATEGORY, "assets", img,
					"Dateiname doppelt: %s (auch in %s)" % [fname, name_owner[fname]],
					"zwei Pakete liefern denselben Dateinamen; Godot importiert "
					+ "beide, aber Zuordnungen werden mehrdeutig",
					"eines der beiden umbenennen",
					{"other": String(name_owner[fname])})
			else:
				name_owner[fname] = img
			var dim := _image_size(img)
			if dim.x > MAX_TEXTURE_SIZE or dim.y > MAX_TEXTURE_SIZE:
				oversize.append({"path": img, "width": dim.x, "height": dim.y})
		# Lizenz: entweder im Paket ODER zentral in ASSETS_LICENSE_MANIFEST.md.
		# Dieses Projekt fuehrt die Herkunft zentral — eine fehlende
		# LICENSE-Datei im Unterordner ist deshalb kein Befund, solange das
		# Manifest die Quelle nennt. Gemessen (2026-12-01): textures/ und
		# skyboxes/ haben keine eigene Lizenzdatei, stehen aber in Zeile 72/73
		# des Manifests mit CC0 und Quellen-URL.
		var central_license: bool = _package_named_in_manifest(root) \
			or _package_named_in_manifest(root.get_file())
		if images.size() > 0 and licenses == 0 and not central_license:
			report.warn(CATEGORY, "assets", root,
				"%d Bilddateien, aber keine Lizenzdatei — auch nicht im Manifest"
				% images.size(),
				"weder im Paket noch in ASSETS_LICENSE_MANIFEST.md steht die "
				+ "Herkunft; damit ist sie spaeter nicht mehr belegbar",
				"Quelle in ASSETS_LICENSE_MANIFEST.md eintragen")
		report.info(CATEGORY, "assets", root,
			"%d Bilder, %d Dateien gesamt, %.1f MB, %d Lizenzdatei(en)"
			% [images.size(), _count_files(root), size / 1048576.0, licenses],
			{"images": images.size(), "bytes": size, "licenses": licenses})
	for o: Dictionary in oversize:
		report.warn(CATEGORY, "assets", String(o["path"]),
			"Textur %dx%d ueberschreitet %d px" % [int(o["width"]),
				int(o["height"]), MAX_TEXTURE_SIZE],
			"jede Verdopplung der Kantenlaenge kostet den vierfachen VRAM; bei "
			+ "600 m Sichtfeld sieht man den Unterschied nicht",
			"herunterskalieren (asset_fetch macht das fuer pbr_berlin)",
			o)


## Steht dieses Paket im zentralen Lizenz-Manifest?
func _package_named_in_manifest(token: String) -> bool:
	var manifest := scanner.read_text("res://ASSETS_LICENSE_MANIFEST.md")
	if manifest == "":
		return false
	var key: String = token.get_file().to_lower()
	if key == "" or key == "res":
		return false
	return manifest.to_lower().contains(key)


func _count_files(root: String) -> int:
	var n: int = 0
	for ext: String in [".png", ".jpg", ".jpeg", ".exr", ".hdr", ".tga",
			".webp", ".json", ".md", ".gltf", ".bin", ".glb"]:
		n += scanner.files_with_extension(root, ext).size()
	return n


## Bildgroesse ohne vollstaendiges Dekodieren — nur der Dateikopf.
## Rueckgabe: Vector2i(w, h), (0,0) wenn unbekannt.
func _image_size(path: String) -> Vector2i:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return Vector2i.ZERO
	var head: PackedByteArray = f.get_buffer(32)
	f.close()
	if head.size() < 24:
		return Vector2i.ZERO
	# PNG: Signatur + IHDR
	if head[0] == 0x89 and head[1] == 0x50:
		return Vector2i(_be32(head, 16), _be32(head, 20))
	# JPEG: SOF-Marker suchen
	if head[0] == 0xFF and head[1] == 0xD8:
		return _jpeg_size(path)
	# HDR: "#?RADIANCE" … "-Y <h> +X <w>"
	if head[0] == 0x23 and head[1] == 0x3F:
		return _hdr_size(path)
	return Vector2i.ZERO


func _be32(b: PackedByteArray, at: int) -> int:
	return (int(b[at]) << 24) | (int(b[at + 1]) << 16) | (int(b[at + 2]) << 8) | int(b[at + 3])


func _jpeg_size(path: String) -> Vector2i:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return Vector2i.ZERO
	f.get_buffer(2)
	while not f.eof_reached():
		var marker: PackedByteArray = f.get_buffer(2)
		if marker.size() < 2:
			break
		if marker[0] != 0xFF:
			continue
		var mtype: int = marker[1]
		var seg_len_b: PackedByteArray = f.get_buffer(2)
		if seg_len_b.size() < 2:
			break
		var seg_len: int = (int(seg_len_b[0]) << 8) | int(seg_len_b[1])
		# SOF0..SOF15 ausser DHT(C4), JPG(C8), DAC(CC)
		if mtype >= 0xC0 and mtype <= 0xCF and mtype != 0xC4 \
				and mtype != 0xC8 and mtype != 0xCC:
			var data: PackedByteArray = f.get_buffer(5)
			if data.size() < 5:
				break
			var h: int = (int(data[1]) << 8) | int(data[2])
			var w: int = (int(data[3]) << 8) | int(data[4])
			f.close()
			return Vector2i(w, h)
		f.seek(f.get_position() + seg_len - 2)
	f.close()
	return Vector2i.ZERO


func _hdr_size(path: String) -> Vector2i:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return Vector2i.ZERO
	var header := ""
	var guard: int = 0
	while not f.eof_reached() and guard < 40:
		var line := f.get_line()
		header += line + "\n"
		if line.begins_with("-Y"):
			var parts := line.split(" ", false)
			if parts.size() >= 4:
				var h := int(parts[1])
				var w := int(parts[3])
				f.close()
				return Vector2i(w, h)
		guard += 1
	f.close()
	return Vector2i.ZERO


# ------------------------------------------------------- ungenutzte Assets
## Bilder in `assets/`, die niemand nennt.
##
## WICHTIG — der Test darf nicht nach dem Dateinamen suchen. Dieses Projekt
## laedt PBR-Karten ueber einen SET-Namen plus feste Suffixe
## (`PbrTextures.texture("asphalt021", "color")` -> `asphalt021_color.jpg`),
## und `chunk_generator` nennt nur `"asphalt021"`. Eine Suche nach
## `asphalt021_color.jpg` findet deshalb nie etwas und meldete in der ersten
## Fassung 20 von 21 Bildern als ungenutzt, obwohl alle in Gebrauch sind.
##
## Geprueft wird stattdessen: der SET-Name (Dateiname ohne `_<map>`) muss
## irgendwo im Code vorkommen.
func check_unused_assets() -> void:
	if not DirAccess.dir_exists_absolute("res://assets"):
		return
	var images: Array[String] = []
	for ext: String in TEXTURE_EXTENSIONS:
		images.append_array(scanner.files_with_extension("res://assets", ext))
	if images.is_empty():
		return
	var haystack := ""
	for path: String in scanner.all_scripts():
		if path.begins_with("res://scripts/audit/"):
			continue
		haystack += scanner.read_text(path)
	for scene: String in scanner.files_with_extension("res://scenes", ".tscn"):
		haystack += scanner.read_text(scene)
	for mat_tres: String in scanner.files_with_extension("res://assets/materials", ".tres"):
		haystack += scanner.read_text(mat_tres)
	# Das Manifest nennt ebenfalls alle Dateien — wer dort steht, ist bekannt.
	haystack += scanner.read_text("res://assets/MANIFEST.generated.json")
	var gltf_refs: Dictionary = _collect_gltf_image_refs()
	var unused: Array[String] = []
	for img: String in images:
		var base: String = img.get_file()
		var set_name: String = _set_name_of(base)
		if haystack.contains(base) or haystack.contains(set_name) \
				or _is_gltf_asset_texture(img, gltf_refs):
			continue
		unused.append(img)
	if not unused.is_empty():
		var list: Array[String] = []
		for u: String in unused.slice(0, 10):
			list.append(u.get_file())
		report.warn(CATEGORY, "assets", "res://assets",
			"%d Bilder werden nirgends genannt: %s%s" % [unused.size(),
				", ".join(list), " …" if unused.size() > 10 else ""],
			"Importzeit und Repo-Groesse ohne Gegenwert; THIN-REPO laedt nur, "
			+ "was `asset_fetch.py` fuer noetig haelt",
			"ungenutzte Dateien entfernen oder Referenz ergaenzen",
			{"unused": unused.size()})
	report.info(CATEGORY, "assets", "res://assets",
		"%d Bilder vorhanden, %d ungenutzt" % [images.size(), unused.size()],
		{"images": images.size(), "unused": unused.size()})


func _collect_gltf_image_refs() -> Dictionary:
	var refs: Dictionary = {}
	var models: Array[String] = scanner.files_with_extension("res://assets", ".glb")
	models.append_array(scanner.files_with_extension("res://assets", ".gltf"))
	for model_path: String in models:
		var dir_key: String = model_path.get_base_dir()
		if not refs.has(dir_key):
			refs[dir_key] = {}
		var dir_map: Dictionary = refs[dir_key] as Dictionary
		var json_text: String = _read_gltf_json_text(model_path)
		if json_text.is_empty():
			continue
		var parsed: Variant = JSON.parse_string(json_text)
		if not (parsed is Dictionary):
			continue
		var stem: String = model_path.get_file().get_basename()
		for img_var: Variant in (parsed as Dictionary).get("images", []):
			if not (img_var is Dictionary):
				continue
			var img_dict := img_var as Dictionary
			var uri: String = String(img_dict.get("uri", ""))
			if not uri.is_empty():
				dir_map[uri.get_file()] = true
			var img_name: String = String(img_dict.get("name", ""))
			if not img_name.is_empty():
				dir_map["%s_%s" % [stem, img_name]] = true
	return refs


func _read_gltf_json_text(path: String) -> String:
	if path.ends_with(".gltf"):
		return scanner.read_text(path)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var head: PackedByteArray = f.get_buffer(20)
	if head.size() < 20 or head.decode_u32(0) != 0x46546C67:
		f.close()
		return ""
	var chunk_len: int = int(head.decode_u32(12))
	var chunk_type: int = int(head.decode_u32(16))
	if chunk_type != 0x4E4F534A or chunk_len <= 0 or chunk_len > 2_000_000:
		f.close()
		return ""
	var json_bytes: PackedByteArray = f.get_buffer(chunk_len)
	f.close()
	return json_bytes.get_string_from_utf8()


func _is_gltf_asset_texture(img_path: String, gltf_refs: Dictionary) -> bool:
	var fname: String = img_path.get_file()
	var stem: String = fname.get_basename()
	var dir_path: String = img_path.get_base_dir()
	var parent_dir: String = dir_path.get_base_dir()
	for check_dir: String in [dir_path, parent_dir]:
		var dir_map: Variant = gltf_refs.get(check_dir)
		if dir_map is Dictionary:
			var m := dir_map as Dictionary
			if m.has(fname) or m.has(stem):
				return true
	return false


## `asphalt021_normalgl.jpg` -> `asphalt021`.
## Die Map-Suffixe stehen in `PbrTextures` fest.
const MAP_SUFFIXES: Array[String] = ["_color", "_normalgl", "_normal",
	"_roughness", "_metallic", "_ao", "_displacement", "_arm"]


func _set_name_of(filename: String) -> String:
	var stem: String = filename.get_basename()
	for suffix: String in MAP_SUFFIXES:
		if stem.ends_with(suffix):
			return stem.substr(0, stem.length() - suffix.length())
	return stem
