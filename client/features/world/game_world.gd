extends Control
## The play screen: loads a location into the low-resolution viewport, places the player at the
## location's SpawnPoint and sets up the camera. It also runs the world clock and passes the time
## to the location's DayNightCycle. UI (HUD, menus) sits on top at full resolution.

const BOOT_SCENE := "res://features/menus/boot.tscn"
const PLAYER_SCENE: PackedScene = preload("res://features/player/player.tscn")
const CAMERA_SCENE: PackedScene = preload("res://features/camera/follow_camera.tscn")

## Which location to load (an id from data/locations.json).
@export var location_id: StringName = &"forest_pond"
## In development builds, holding T runs the clock this many times faster.
const DEBUG_FAST_TIME := 120.0

@onready var _pixels: PixelViewport = %PixelViewport
@onready var _location_label: Label = %LocationLabel
@onready var _clock_label: Label = %ClockLabel
@onready var _back_button: Button = %BackButton
@onready var _bag_button: Button = %BagButton
@onready var _coins_label: Label = %CoinsLabel
@onready var _level_label: Label = %LevelLabel
@onready var _xp_bar: ProgressBar = %XpBar
@onready var _touch_controls: TouchControls = %TouchControls
@onready var _prompt_label: Label = %PromptLabel
@onready var _charge_bar: ProgressBar = %ChargeBar
@onready var _message_label: Label = %MessageLabel

## Seconds a message stays fully visible before fading out.
const MESSAGE_SECONDS := 2.5
var _message_tween: Tween

var player: Player
var camera: FollowCamera
var fishing: FishingController
var clock: WorldClock
var reel_minigame: ReelMinigame
var catch_card: CatchCard
var bag_screen: BagScreen
var sell_screen: SellScreen
var interaction: InteractionController
var _fishing_prompt := ""
var _interaction_prompt := ""
var _day_night: DayNightCycle


func _ready() -> void:
	_back_button.pressed.connect(func() -> void: get_tree().change_scene_to_file(BOOT_SCENE))
	EventBus.toast_requested.connect(_show_message)
	clock = GameSession.authority.clock
	var authority := GameSession.authority
	authority.wallet_changed.connect(_show_coins)
	authority.fish_sold.connect(func(count: int, coins: int) -> void:
		EventBus.toast_requested.emit("Sold %d fish for %d coins" % [count, coins]))
	_show_coins(authority.player.money)
	_style_xp_bar()
	authority.xp_changed.connect(_show_level)
	_show_level(authority.player.xp)
	EventBus.level_reached.connect(func(level: int) -> void:
		EventBus.toast_requested.emit("Level up! You're now level %d" % level))
	reel_minigame = ReelMinigame.new()
	reel_minigame.name = "ReelMinigame"
	add_child(reel_minigame)
	move_child(reel_minigame, _touch_controls.get_index())  # under the touch buttons
	catch_card = CatchCard.new()
	catch_card.name = "CatchCard"
	add_child(catch_card)
	bag_screen = BagScreen.new()
	bag_screen.name = "BagScreen"
	add_child(bag_screen)
	sell_screen = SellScreen.new()
	sell_screen.name = "SellScreen"
	add_child(sell_screen)  # menus last, so they cover everything while open
	_bag_button.pressed.connect(bag_screen.toggle)
	load_location(location_id)


func _process(delta: float) -> void:
	# Development shortcut: hold T to watch a whole day in about 12 seconds.
	var speed := DEBUG_FAST_TIME if OS.is_debug_build() and Input.is_physical_key_pressed(KEY_T) else 1.0
	clock.advance(delta, speed)
	if _day_night != null:
		_day_night.time_of_day = clock.time_of_day
	_clock_label.text = clock.formatted()


func load_location(id: StringName) -> void:
	var location_def := ContentDB.location(id)
	if location_def == null or not location_def.is_built():
		push_error("GameWorld: location '%s' is unknown or has no scene." % id)
		return
	var location: Node3D = (load(location_def.scene_path) as PackedScene).instantiate()
	GameSession.authority.request_travel(id)
	_pixels.add_world(location)
	_location_label.text = location_def.display_name
	_day_night = location.get_node_or_null("DayNightCycle") as DayNightCycle
	if _day_night != null:
		_day_night.time_of_day = clock.time_of_day

	var spawn := location.get_node_or_null("SpawnPoint") as Node3D
	player = PLAYER_SCENE.instantiate()
	player.position = spawn.global_position if spawn != null else Vector3.ZERO
	location.add_child(player)

	camera = CAMERA_SCENE.instantiate()
	camera.target = player
	if spawn != null:
		camera.face(-spawn.global_basis.z)
	location.add_child(camera)
	_touch_controls.camera_dragged.connect(camera.add_touch_drag)

	fishing = FishingController.new()
	location.add_child(fishing)
	fishing.setup(player)
	fishing.prompt_changed.connect(func(text: String) -> void:
		_fishing_prompt = text
		_update_prompt())
	fishing.charge_changed.connect(_on_charge_changed)
	fishing.fishing_changed.connect(camera.set_over_shoulder)
	fishing.reel_began.connect(reel_minigame.start)
	fishing.reel_ended.connect(reel_minigame.stop)
	reel_minigame.finished.connect(fishing.finish_reel)
	bag_screen.visibility_changed.connect(func() -> void: fishing.input_blocked = bag_screen.visible)

	interaction = InteractionController.new()
	interaction.name = "InteractionController"
	location.add_child(interaction)
	interaction.setup(player)
	interaction.prompt_changed.connect(func(text: String) -> void:
		_interaction_prompt = text
		_update_prompt())
	for node: Node in get_tree().get_nodes_in_group(MarketStall.GROUP):
		(node as MarketStall).interaction.interacted.connect(sell_screen.open)
	sell_screen.open_changed.connect(func(is_open: bool) -> void:
		player.movement_locked = is_open
		fishing.input_blocked = is_open)
	fishing.fish_landed.connect(catch_card.show_catch)
	fishing.fishing_changed.connect(func(is_fishing: bool) -> void:
		if is_fishing:
			catch_card.dismiss())


## One hint line at the bottom: a nearby interaction (like the stall) wins over fishing hints.
func _update_prompt() -> void:
	_prompt_label.text = _interaction_prompt if not _interaction_prompt.is_empty() else _fishing_prompt


func _style_xp_bar() -> void:
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.0, 0.0, 0.0, 0.45)
	background.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("9fd8ff")
	fill.set_corner_radius_all(3)
	_xp_bar.add_theme_stylebox_override("background", background)
	_xp_bar.add_theme_stylebox_override("fill", fill)


func _show_level(total_xp: int) -> void:
	var info := ProgressionRules.level_info(total_xp, ContentDB.fishing_settings())
	_level_label.text = "Lv %d" % info.level
	_xp_bar.value = 1.0 if info.needed == 0 else float(info.into) / info.needed
	_xp_bar.tooltip_text = "Max level" if info.needed == 0 else "%d / %d XP" % [info.into, info.needed]


func _show_coins(money: int) -> void:
	_coins_label.text = "%d coins" % money


func _on_charge_changed(amount: float) -> void:
	_charge_bar.visible = amount >= 0.0
	_charge_bar.value = maxf(amount, 0.0)


func _show_message(text: String) -> void:
	_message_label.text = text
	_message_label.modulate.a = 1.0
	if _message_tween != null:
		_message_tween.kill()
	_message_tween = create_tween()
	_message_tween.tween_interval(MESSAGE_SECONDS)
	_message_tween.tween_property(_message_label, "modulate:a", 0.0, 0.6)
