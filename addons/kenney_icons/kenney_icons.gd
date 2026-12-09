class_name KenneyIcons
extends RefCounted
## CC0-1.0 Icon-Font Wrapper (nicodinh/kenney-icon-font, res://addons/kenney_icons/kenney-icon-font.ttf).
## Stellt Vektor-Spielicons fuer GTA-5-HUD, Waffenrad, Fluchrad, Karte & Pausemenue bereit.

const FONT_PATH := "res://addons/kenney_icons/kenney-icon-font.ttf"

const HOME := "\ue900"
const WRENCH := "\ue902"
const COG := "\ue903"
const OFF := "\ue904"
const BAG := "\ue90a"
const CHECK := "\ue90d"
const TIMES := "\ue90e"
const INFO := "\ue915"
const QUESTION := "\ue917"
const WARN := "\ue91a"
const SIGNAL_HIGH := "\ue929"
const RELOAD := "\ue92d"
const SEARCH := "\ue935"
const LOCK := "\ue939"
const USER := "\ue93b"
const USERS := "\ue93c"
const SAVE := "\ue954"
const PAUSE := "\ue957"
const CURSOR := "\ue95c"
const CAR := "\ue960"
const COIN := "\ue961"
const BADGE := "\ue965"
const FLAG := "\ue969"
const FIST := "\ue96a"
const FIST_CIRCLE := "\ue96b"
const HEART := "\ue96c"
const STAR := "\ue970"
const STAR_EMPTY := "\ue973"
const MUSIC := "\ue975"
const SOUND := "\ue977"
const PHONE := "\ue97d"
const GAMEPAD := "\ue981"

static var _font_cache: Font = null


static func get_font() -> Font:
	if _font_cache != null:
		return _font_cache
	if ResourceLoader.exists(FONT_PATH):
		var loaded: Resource = load(FONT_PATH)
		if loaded is Font:
			_font_cache = loaded as Font
			return _font_cache
	return ThemeDB.fallback_font


static func glyph(code: String, fallback: String = "*") -> String:
	var f: Font = get_font()
	if f != null and f != ThemeDB.fallback_font:
		return code
	return fallback


static func apply_to_label(lbl: Label, icon_code: String, px_size: int = 18,
		col: Color = Color.WHITE, fallback: String = "*") -> void:
	if lbl == null:
		return
	var f: Font = get_font()
	if f != null and f != ThemeDB.fallback_font:
		lbl.add_theme_font_override("font", f)
		lbl.text = icon_code
	else:
		lbl.text = fallback
	lbl.add_theme_font_size_override("font_size", px_size)
	lbl.modulate = col
