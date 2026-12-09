class_name LootGridItem
extends CtrlInventoryItemBase
## Benutzerdefiniertes Grid-Item-Widget fuer GLoot `CtrlInventoryGrid`:
## Zeigt prozedurales Item-Icon, Seltenheitsrahmen, Kurzname, Stack-Zaehler
## und Rotationsmarkierung direkt auf jeder belegten Zellflaeche.

var _bg: Panel = null
var _icon: TextureRect = null
var _short_lbl: Label = null
var _stack_lbl: Label = null
var _rot_lbl: Label = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_nodes()
	item_changed.connect(_on_item_changed)
	resized.connect(_refresh)
	_on_item_changed()


func _build_nodes() -> void:
	_bg = Panel.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	_icon = TextureRect.new()
	_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon.offset_left = 4
	_icon.offset_top = 4
	_icon.offset_right = -4
	_icon.offset_bottom = -4
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)

	_short_lbl = Label.new()
	_short_lbl.position = Vector2(3, 1)
	_short_lbl.add_theme_font_size_override("font_size", 10)
	_short_lbl.modulate = Color(0.94, 0.96, 0.98)
	_short_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_short_lbl)

	_rot_lbl = Label.new()
	_rot_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_rot_lbl.offset_left = -16
	_rot_lbl.offset_top = 1
	_rot_lbl.offset_right = -2
	_rot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rot_lbl.add_theme_font_size_override("font_size", 10)
	_rot_lbl.modulate = Color(0.75, 0.85, 0.98)
	_rot_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rot_lbl)

	_stack_lbl = Label.new()
	_stack_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_stack_lbl.offset_left = -28
	_stack_lbl.offset_top = -16
	_stack_lbl.offset_right = -3
	_stack_lbl.offset_bottom = -1
	_stack_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stack_lbl.add_theme_font_size_override("font_size", 11)
	_stack_lbl.modulate = Color(0.98, 0.84, 0.34)
	_stack_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stack_lbl)


func _on_item_changed() -> void:
	if item != null and not item.property_changed.is_connected(_on_item_prop):
		item.property_changed.connect(_on_item_prop)
	_refresh()


func _on_item_prop(_prop: String) -> void:
	_refresh()


func _refresh() -> void:
	if _bg == null:
		return
	if item == null or item.get_prototype() == null:
		_icon.texture = null
		_short_lbl.text = ""
		_stack_lbl.text = ""
		_rot_lbl.text = ""
		return
	var proto_id: String = item.get_prototype().get_prototype_id()
	var def: Dictionary = LootDatabase.item_def(proto_id)
	var rarity: String = String(def.get("rarity", "common"))
	var border_col: Color = LootDatabase.item_rarity_color(rarity)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(border_col.r * 0.22, border_col.g * 0.22, border_col.b * 0.22, 0.88)
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	_bg.add_theme_stylebox_override("panel", sb)

	_icon.texture = LootIconFactory.icon_for(proto_id)
	_short_lbl.text = LootDatabase.item_short(proto_id)
	var stack: int = item.get_stack_size()
	_stack_lbl.text = "x%d" % stack if stack > 1 else ""
	_rot_lbl.text = "R" if GridConstraint.is_item_rotated(item) else ""
