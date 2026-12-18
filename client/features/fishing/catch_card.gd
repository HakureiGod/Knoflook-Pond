class_name CatchCard
extends Control
## The card that pops up when a fish is landed: its sprite, name, rarity and weight, and
## the XP it earned (and a level-up), and whether it went into the bag.
## Shows for a few seconds, or until clicked. Rarer fish get a brighter frame and a bigger pop.
## It only shows a CatchResult; it never decides anything.

## Seconds the card stays before it fades out (rarer fish stay a little longer).
const SHOW_SECONDS := 3.0
const EXTRA_SECONDS_PER_RARITY := 0.6
const LEVEL_UP_EXTRA_SECONDS := 1.5
## The sprite is scaled by a whole number (keeps the pixels crisp) to about this width.
const SPRITE_TARGET_WIDTH := 220.0
const SPRITE_MIN_SCALE := 3
const SPRITE_MAX_SCALE := 6
## Where the card's centre sits, relative to the middle of the screen (right of the player,
## where the reel bar was, clear of the messages at the top).
const SCREEN_OFFSET := Vector2(200.0, 30.0)

const RARITY_COLORS: Array[Color] = [
	Color("d9d4c7"),  # common
	Color("8fd16a"),  # uncommon
	Color("6aaef2"),  # rare
	Color("ffcf4d"),  # legendary
]
const COLOR_PANEL := Color("1f2a30e6")
const COLOR_TEXT := Color("f2ede0")
const COLOR_SHADOW := Color("2a1d0e")

var _panel: PanelContainer
var _style := StyleBoxFlat.new()
var _sprite: TextureRect
var _name_label: Label
var _rarity_label: Label
var _weight_label: Label
var _bag_label: Label
var _xp_label: Label
var _level_label: Label
var _journal_label: Label
var _tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false


## Shows the card for a landed fish.
func show_catch(result: CatchResult) -> void:
	var fish_def := ContentDB.fish(result.fish_id)
	if fish_def == null:
		return
	var color := RARITY_COLORS[fish_def.rarity]
	_style.border_color = color
	_sprite.texture = ContentDB.fish_sprite(fish_def)
	_sprite.modulate = Color.WHITE if fish_def.has_sprite() else fish_def.placeholder_color
	var texture_size := _sprite.texture.get_size()
	var sprite_scale := clampi(int(SPRITE_TARGET_WIDTH / texture_size.x), SPRITE_MIN_SCALE, SPRITE_MAX_SCALE)
	_sprite.custom_minimum_size = texture_size * sprite_scale
	_name_label.text = fish_def.display_name
	_rarity_label.text = String(FishDef.Rarity.keys()[fish_def.rarity]).capitalize()
	_rarity_label.add_theme_color_override("font_color", color)
	_weight_label.text = "%.2f kg" % result.weight_kg
	_xp_label.text = "+%d XP" % result.xp_gained
	_xp_label.visible = result.xp_gained > 0
	_level_label.text = "Level up! You're now level %d" % result.new_level
	_level_label.visible = result.new_level > 0
	_journal_label.text = "New in your journal!" if result.new_species else "New record! Your heaviest yet"
	_journal_label.visible = result.new_species or result.new_record
	var inventory := GameSession.authority.player.inventory
	if result.released_bag_full:
		_bag_label.text = "Bag full! You let it go."
		_bag_label.add_theme_color_override("font_color", Color("e0664f"))
	else:
		_bag_label.text = "Added to your bag (%d/%d)" % [inventory.size(), inventory.capacity]
		_bag_label.add_theme_color_override("font_color", COLOR_TEXT.darkened(0.2))

	visible = true
	_panel.reset_size()
	await get_tree().process_frame  # let the panel work out its size before centring it
	_panel.position = size / 2.0 + SCREEN_OFFSET - _panel.size / 2.0
	_panel.pivot_offset = _panel.size / 2.0
	_play_pop(fish_def.rarity)


## Hides the card straight away.
func dismiss() -> void:
	if _tween != null:
		_tween.kill()
	visible = false


func _play_pop(rarity: FishDef.Rarity) -> void:
	if _tween != null:
		_tween.kill()
	var overshoot := 1.08 + 0.06 * rarity
	_panel.modulate.a = 0.0
	_panel.scale = Vector2.ONE * 0.6
	_tween = create_tween()
	_tween.tween_property(_panel, "modulate:a", 1.0, 0.12)
	_tween.parallel().tween_property(_panel, "scale", Vector2.ONE * overshoot, 0.16) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_panel, "scale", Vector2.ONE, 0.1)
	var level_up_bonus := LEVEL_UP_EXTRA_SECONDS if _level_label.visible else 0.0
	_tween.tween_interval(SHOW_SECONDS + EXTRA_SECONDS_PER_RARITY * rarity + level_up_bonus)
	_tween.tween_property(_panel, "modulate:a", 0.0, 0.4)
	_tween.tween_callback(func() -> void: visible = false)


func _on_panel_input(event: InputEvent) -> void:
	var mouse := event as InputEventMouseButton
	var touch := event as InputEventScreenTouch
	if (mouse != null and mouse.pressed) or (touch != null and touch.pressed):
		dismiss()


func _build() -> void:
	_style.bg_color = COLOR_PANEL
	_style.set_border_width_all(4)
	_style.set_corner_radius_all(6)
	_style.set_content_margin_all(18)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _style)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.gui_input.connect(_on_panel_input)
	add_child(_panel)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 6)
	_panel.add_child(column)

	column.add_child(_make_label("You caught", 18, COLOR_TEXT.darkened(0.2)))
	_sprite = TextureRect.new()
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_sprite)
	_name_label = _make_label("", 32, COLOR_TEXT)
	column.add_child(_name_label)
	_rarity_label = _make_label("", 20, COLOR_TEXT)
	column.add_child(_rarity_label)
	_weight_label = _make_label("", 22, COLOR_TEXT)
	column.add_child(_weight_label)
	_xp_label = _make_label("", 20, Color("9fd8ff"))
	column.add_child(_xp_label)
	_level_label = _make_label("", 20, RARITY_COLORS[FishDef.Rarity.LEGENDARY])
	column.add_child(_level_label)
	_journal_label = _make_label("", 20, Color("b8f08a"))
	column.add_child(_journal_label)
	_bag_label = _make_label("", 16, COLOR_TEXT)
	column.add_child(_bag_label)


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", COLOR_SHADOW)
	label.add_theme_constant_override("outline_size", 6)
	return label
