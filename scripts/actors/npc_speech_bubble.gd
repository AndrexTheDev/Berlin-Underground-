class_name NpcSpeechBubble
extends Node3D
## 3D-Sprechblase direkt neben dem Kopf eines NPCs fuer prozedurales Simlish.
##
## Haengt seitlich versetzt (`BUBBLE_OFFSET = Vector3(0.58, 1.88, 0)`), damit
## sie neben dem Charakter schwebt und das Gesicht frei bleibt. Arbeitet mit
## einer einzigen geteilten Sprite3D-Textur + Label3D (0 extra MeshInstance3D,
## 0 pro-NPC-Materialien, iGPU- & Compatibility-freundlich).

const BUBBLE_OFFSET := Vector3(0.58, 1.88, 0.0)
const MAX_VISIBLE_DIST: float = 28.0

static var _bubble_tex: ImageTexture = null

var _sprite: Sprite3D = null
var _label: Label3D = null
var _base_bg := Color(0.97, 0.96, 0.92, 0.96)

var _timer: float = 0.0
var _duration: float = 0.0
var _last_text: String = ""
var _last_translation: String = ""
var _last_shown_text: String = ""
var _last_mood: String = "neutral"
var _last_icon: String = "💬"


func _ready() -> void:
	position = BUBBLE_OFFSET
	visible = false


static func _shared_bubble_texture() -> ImageTexture:
	if _bubble_tex != null:
		return _bubble_tex
	var w: int = 128
	var h: int = 56
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var bw: float = float(w)
	var bh: float = float(h) - 10.0
	var rad: float = 11.0
	for y: int in range(h):
		for x: int in range(w):
			var px: float = float(x) + 0.5
			var py: float = float(y) + 0.5
			# Abgerundetes Blasen-Rechteck (y in 0..bh)
			var cx: float = clampf(px, rad + 2.0, bw - rad - 2.0)
			var cy: float = clampf(py, rad + 2.0, bh - rad - 2.0)
			var d_rect: float = Vector2(px - cx, py - cy).length() - rad
			# Sprechblasen-Spitze unten links
			var tail_d: float = 999.0
			if py >= bh - 4.0 and py <= float(h) - 1.0:
				var tk: float = clampf((py - (bh - 4.0)) / 12.0, 0.0, 1.0)
				var tx_l: float = lerpf(20.0, 12.0, tk)
				var tx_r: float = lerpf(36.0, 14.0, tk)
				if px >= tx_l - 2.0 and px <= tx_r + 2.0:
					tail_d = maxf(tx_l - px, px - tx_r)
			var d: float = minf(d_rect, tail_d)
			if d <= 0.0:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.96))
			elif d <= 2.2:
				var a: float = clampf(1.0 - (d - 1.2), 0.0, 1.0)
				img.set_pixel(x, y, Color(0.18, 0.22, 0.28, 0.92 * a))
	_bubble_tex = ImageTexture.create_from_image(img)
	return _bubble_tex


func _ensure_visuals() -> void:
	if _sprite != null and _label != null:
		return
	_sprite = Sprite3D.new()
	_sprite.name = "BubbleSprite"
	_sprite.texture = _shared_bubble_texture()
	_sprite.pixel_size = 0.0095
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.transparent = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_sprite.render_priority = 4
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite.visibility_range_end = MAX_VISIBLE_DIST
	_sprite.position = Vector3(0.0, -0.04, -0.004)
	add_child(_sprite)

	_label = Label3D.new()
	_label.name = "BubbleText"
	_label.text = ""
	_label.font_size = 20
	_label.outline_size = 4
	_label.pixel_size = 0.0036
	_label.modulate = Color(0.10, 0.12, 0.16, 1.0)
	_label.outline_modulate = Color(1.0, 1.0, 1.0, 0.85)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = false
	_label.render_priority = 5
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.width = 320.0
	_label.position = Vector3(0.0, 0.0, 0.01)
	_label.visibility_range_end = MAX_VISIBLE_DIST
	add_child(_label)


func say(simlish_data: Dictionary, duration_override: float = -1.0) -> void:
	_ensure_visuals()
	var line: String = String(simlish_data.get("text", "Sul-sul!"))
	var icon: String = String(simlish_data.get("icon", "💬"))
	var mood: String = String(simlish_data.get("mood", "neutral"))
	var trans: String = String(simlish_data.get("translation", ""))
	if trans.is_empty():
		trans = SimlishVoice.translate_mood(line.hash(), mood)
	var dur: float = duration_override if duration_override > 0.0 else float(simlish_data.get("duration", 2.6))
	var bg: Color = simlish_data.get("color", Color(0.97, 0.96, 0.92)) as Color

	_last_text = line
	_last_translation = trans
	_last_mood = mood
	_last_icon = icon
	_duration = maxf(dur, 0.6)
	_timer = _duration

	var shown: String = "%s  „%s“\n[%s]" % [icon, trans, line]
	_last_shown_text = shown
	_label.text = shown
	var longest: int = maxi(trans.length() + 4, line.length() + 2)
	var est_w: float = clampf(0.65 + float(mini(longest, 36)) * 0.036, 1.15, 2.25)
	var est_h: float = 0.62 if trans.length() <= 32 else 0.78
	_sprite.scale = Vector3(est_w / 1.216, est_h / 0.44, 1.0)

	_base_bg = Color(bg.r, bg.g, bg.b, 0.96)
	_sprite.modulate = _base_bg
	_label.modulate = Color(0.08, 0.10, 0.14, 1.0)

	visible = true
	scale = Vector3.ONE * 0.2


func say_mood(seed_val: int, mood: String = "chat", duration_override: float = -1.0) -> Dictionary:
	var data: Dictionary = SimlishVoice.generate_utterance(seed_val, mood)
	say(data, duration_override)
	return data


func hide_bubble() -> void:
	_timer = 0.0
	visible = false


func is_speaking() -> bool:
	return visible and _timer > 0.0


func last_text() -> String:
	return _last_text


func last_translation() -> String:
	return _last_translation


func shown_text() -> String:
	return _last_shown_text


func last_mood() -> String:
	return _last_mood


func last_icon() -> String:
	return _last_icon


func _process(delta: float) -> void:
	if not visible or _sprite == null or _label == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		visible = false
		return
	var elapsed: float = _duration - _timer
	var pop: float = 1.0
	if elapsed < 0.14:
		var k: float = elapsed / 0.14
		pop = lerpf(0.25, 1.08, k)
	elif elapsed < 0.24:
		pop = lerpf(1.08, 1.0, (elapsed - 0.14) / 0.10)
	var fade: float = clampf(_timer / 0.35, 0.0, 1.0) if _timer < 0.35 else 1.0
	scale = Vector3.ONE * pop
	position = BUBBLE_OFFSET + Vector3(0.0, sin(elapsed * 2.8) * 0.025, 0.0)
	_sprite.modulate = Color(_base_bg.r, _base_bg.g, _base_bg.b, 0.96 * fade)
	_label.modulate.a = fade
	_label.outline_modulate.a = 0.85 * fade
