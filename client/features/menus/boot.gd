extends Control
## The start screen: Play (offline) or Play online. Also confirms the game data loaded correctly
## and shows every fish (real sprite or tinted placeholder).

const SPRITE_SCALE := 3
const ERROR_COLOR := Color("ff8a80")
const GAME_WORLD_SCENE := "res://features/world/game_world.tscn"
const ONLINE_MENU_SCENE := "res://features/menus/online_menu.tscn"

@onready var _status: Label = %Status
@onready var _fish_row: HFlowContainer = %FishRow
@onready var _play_button: Button = %PlayButton
@onready var _play_online_button: Button = %PlayOnlineButton
@onready var _settings_button: Button = %SettingsButton

var _settings: SettingsScreen


func _ready() -> void:
	GameSession.go_offline()  # back at the menu means offline until "Play online" is chosen
	_play_button.pressed.connect(
		func() -> void: get_tree().change_scene_to_file(GAME_WORLD_SCENE))
	_play_online_button.pressed.connect(
		func() -> void: get_tree().change_scene_to_file(ONLINE_MENU_SCENE))
	_settings = SettingsScreen.new()
	add_child(_settings)
	_settings_button.pressed.connect(_settings.open)

	var version: String = ProjectSettings.get_setting("application/config/version", "?")
	var lines: PackedStringArray = [
		"Knoflook Pond %s" % version,
		"%d fish in %d locations · authority: %s" % [
			ContentDB.all_fish().size(),
			ContentDB.all_locations().size(),
			GameSession.authority.get_script().get_global_name(),
		],
	]
	if ContentDB.errors.is_empty():
		lines.append("Game data OK (%d notes in the Output panel)" % ContentDB.warnings.size())
	else:
		lines.append("Game data has %d problem(s):" % ContentDB.errors.size())
		lines.append_array(ContentDB.errors)
		_status.add_theme_color_override("font_color", ERROR_COLOR)
	_status.text = "\n".join(lines)

	for warning: String in ContentDB.warnings:
		print("ContentDB note: " + warning)

	_show_fish()


func _show_fish() -> void:
	for fish_def: FishDef in ContentDB.all_fish():
		var icon := TextureRect.new()
		icon.texture = ContentDB.fish_sprite(fish_def)
		icon.custom_minimum_size = icon.texture.get_size() * SPRITE_SCALE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.tooltip_text = fish_def.display_name
		if not fish_def.has_sprite():
			icon.modulate = fish_def.placeholder_color
		_fish_row.add_child(icon)
