class_name GameWorld
extends Control
## The play screen: loads a location into the low-resolution viewport, places the player at the
## location's SpawnPoint and sets up the camera. It also runs the world clock and passes the time
## to the location's DayNightCycle. UI (HUD, menus) sits on top at full resolution.
##
## Locations change when the authority says so (travel_completed, e.g. after using a Signpost):
## the old location is removed and the new one built, behind a short fade to black.

const BOOT_SCENE := "res://features/menus/boot.tscn"
const PLAYER_SCENE: PackedScene = preload("res://features/player/player.tscn")
const CAMERA_SCENE: PackedScene = preload("res://features/camera/follow_camera.tscn")

## The location shown right now (an id from data/locations.json).
var location_id: StringName = &""
## Where a new player starts, and the fallback if the saved location can't be used.
const START_LOCATION := &"forest_pond"
const FADE_SECONDS := 0.35
## In development builds, holding T runs the clock this many times faster.
const DEBUG_FAST_TIME := 120.0
## How the weather is named next to the clock and in messages ("" for clear: nothing shown).
const WEATHER_NAMES := {&"cloudy": "Cloudy", &"rain": "Rain", &"fog": "Fog"}

@onready var _pixels: PixelViewport = %PixelViewport
@onready var _location_label: Label = %LocationLabel
@onready var _clock_label: Label = %ClockLabel
@onready var _back_button: Button = %BackButton
@onready var _bag_button: Button = %BagButton
@onready var _character_button: Button = %CharacterButton
@onready var _settings_button: Button = %SettingsButton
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
var skip_minigame: SkipMinigame
var catch_card: CatchCard
var bag_screen: BagScreen
var chat_box: ChatBox
var character_creator: CharacterCreator
var sell_screen: SellScreen
var clothes_shop: ClothesShop
var tackle_shop: TackleShop
var prop_shop: PropShop
var props_panel: PropsPanel
var _prop_layer: PropLayer
var note_bar: NoteBar
var settings_screen: SettingsScreen
var journal_screen: JournalScreen
var records_screen: RecordsScreen
var achievements_screen: AchievementsScreen
var achievement_banner: AchievementBanner
var contest_panel: ContestPanel
var _contest_phase := ""
var emote_bar: EmoteBar
var _fullscreen_button: Button
## Opens chat on touchscreens (there is no Enter key there). Online only.
var _chat_button: Button
var interaction: InteractionController
var presence: OnlinePresence
var _status_timer := 0.0
## The day whose requests the player has been told about (0: not known yet).
var _request_news := ""
var _shown_request_day := 0
var _location_name := ""
var _fishing_prompt := ""
## Which way the stone goes once the skipping minigame finishes.
var _skip_direction := Vector3.FORWARD
var _interaction_prompt := ""
var _day_night: DayNightCycle
var _rain: RainEffect
var _wildlife: Wildlife
var _location: Node3D
var _fade: ColorRect
var _fade_tween: Tween


func _ready() -> void:
	_back_button.pressed.connect(_back_to_menu)
	EventBus.toast_requested.connect(_show_message)
	clock = GameSession.authority.clock
	var authority := GameSession.authority
	authority.wallet_changed.connect(_show_coins)
	authority.fish_sold.connect(func(count: int, coins: int) -> void:
		Sound.play(&"coins", 1.0, 0.0)
		EventBus.toast_requested.emit("Sold %d fish for %d coins" % [count, coins]))
	authority.item_bought.connect(func(_id: StringName) -> void: Sound.play(&"buy", 1.0, 0.0))
	authority.request_filled.connect(_on_request_filled)
	authority.deliver_refused.connect(func(reason: String) -> void: EventBus.toast_requested.emit(reason))
	authority.catch_resolved.connect(_on_catch_for_request)
	_shown_request_day = authority.request_day
	authority.requests_changed.connect(_on_requests_changed)
	_show_coins(authority.player.money)
	_style_xp_bar()
	authority.xp_changed.connect(_show_level)
	_show_level(authority.player.xp)
	EventBus.level_reached.connect(func(level: int) -> void:
		Sound.play(&"level_up", 1.0, 0.0)
		EventBus.toast_requested.emit("Level up! You're now level %d" % level))
	reel_minigame = ReelMinigame.new()
	reel_minigame.name = "ReelMinigame"
	add_child(reel_minigame)
	move_child(reel_minigame, _touch_controls.get_index())  # under the touch buttons
	skip_minigame = SkipMinigame.new()
	skip_minigame.name = "SkipMinigame"
	add_child(skip_minigame)
	move_child(skip_minigame, _touch_controls.get_index())
	skip_minigame.finished.connect(_on_skip_pressed)
	skip_minigame.cancelled.connect(_end_skipping)
	catch_card = CatchCard.new()
	catch_card.name = "CatchCard"
	add_child(catch_card)
	chat_box = ChatBox.new()
	chat_box.name = "ChatBox"
	add_child(chat_box)
	chat_box.can_open = func() -> bool:
		return not bag_screen.visible and not journal_screen.visible and not records_screen.visible and not achievements_screen.visible and not sell_screen.visible and not clothes_shop.visible \
			and not tackle_shop.visible and not prop_shop.visible and not character_creator.visible and not settings_screen.visible
	chat_box.typing_changed.connect(_on_typing_changed)
	chat_box.emote_typed.connect(_emote)
	emote_bar = EmoteBar.new()
	emote_bar.name = "EmoteBar"
	emote_bar.position = Vector2(24, 76)
	add_child(emote_bar)
	if Fullscreen.wants_button():
		_fullscreen_button = Button.new()
		_fullscreen_button.name = "FullscreenButton"
		_fullscreen_button.text = Fullscreen.button_text()
		_fullscreen_button.focus_mode = Control.FOCUS_NONE
		_fullscreen_button.add_theme_font_size_override("font_size", 16)
		_fullscreen_button.anchor_left = 1.0
		_fullscreen_button.anchor_right = 1.0
		_fullscreen_button.offset_left = -170.0
		_fullscreen_button.offset_right = -24.0
		_fullscreen_button.offset_top = 76.0
		_fullscreen_button.offset_bottom = 116.0
		_fullscreen_button.modulate = Color(1, 1, 1, 0.85)
		_fullscreen_button.pressed.connect(_toggle_fullscreen)
		# Leaving full screen with the phone's back gesture doesn't press our button: keep the text right.
		get_viewport().size_changed.connect(func() -> void: _fullscreen_button.text = Fullscreen.button_text())
		add_child(_fullscreen_button)
		move_child(_fullscreen_button, _touch_controls.get_index())  # under the menus
	if chat_box.visible and DisplayServer.is_touchscreen_available():
		_chat_button = Button.new()
		_chat_button.name = "ChatButton"
		_chat_button.text = "Chat"
		_chat_button.focus_mode = Control.FOCUS_NONE
		_chat_button.add_theme_font_size_override("font_size", 16)
		_chat_button.anchor_left = 1.0
		_chat_button.anchor_right = 1.0
		# Left of the Full screen button, inside the top bar strip the touch controls leave alone.
		_chat_button.offset_left = -290.0
		_chat_button.offset_right = -182.0
		_chat_button.offset_top = 76.0
		_chat_button.offset_bottom = 116.0
		_chat_button.modulate = Color(1, 1, 1, 0.85)
		_chat_button.pressed.connect(chat_box.open)
		add_child(_chat_button)
		move_child(_chat_button, _touch_controls.get_index())  # under the menus
	emote_bar.emote_chosen.connect(_emote)
	emote_bar.bread_chosen.connect(_throw_bread)
	props_panel = PropsPanel.new()
	props_panel.name = "PropsPanel"
	props_panel.position = Vector2(24, 124)
	add_child(props_panel)
	move_child(props_panel, _touch_controls.get_index())
	emote_bar.props_chosen.connect(props_panel.toggle)
	props_panel.instrument_chosen.connect(_start_playing)
	note_bar = NoteBar.new()
	note_bar.name = "NoteBar"
	note_bar.anchor_left = 0.5
	note_bar.anchor_right = 0.5
	note_bar.anchor_top = 1.0
	note_bar.anchor_bottom = 1.0
	note_bar.offset_left = -330.0
	note_bar.offset_right = 330.0
	note_bar.offset_top = -190.0
	note_bar.offset_bottom = -90.0
	add_child(note_bar)
	move_child(note_bar, _touch_controls.get_index() + 1)  # above the touch buttons: they're tapped
	note_bar.note_pressed.connect(_play_note)
	note_bar.stop_pressed.connect(func() -> void:
		if player != null:
			player.set_pose(&""))
	authority.note_played.connect(_on_note_played)
	if authority.is_online():
		contest_panel = ContestPanel.new()
		contest_panel.name = "ContestPanel"
		add_child(contest_panel)
		authority.contest_changed.connect(_on_contest_changed)
	bag_screen = BagScreen.new()
	bag_screen.name = "BagScreen"
	add_child(bag_screen)
	sell_screen = SellScreen.new()
	sell_screen.name = "SellScreen"
	add_child(sell_screen)
	clothes_shop = ClothesShop.new()
	clothes_shop.name = "ClothesShop"
	add_child(clothes_shop)
	tackle_shop = TackleShop.new()
	tackle_shop.name = "TackleShop"
	add_child(tackle_shop)
	prop_shop = PropShop.new()
	prop_shop.name = "PropShop"
	add_child(prop_shop)
	journal_screen = JournalScreen.new()
	journal_screen.name = "JournalScreen"
	add_child(journal_screen)
	journal_screen.open_changed.connect(_on_menu_open_changed)
	records_screen = RecordsScreen.new()
	records_screen.name = "RecordsScreen"
	add_child(records_screen)
	records_screen.open_changed.connect(_on_menu_open_changed)
	achievements_screen = AchievementsScreen.new()
	achievements_screen.name = "AchievementsScreen"
	add_child(achievements_screen)
	achievements_screen.open_changed.connect(_on_menu_open_changed)
	settings_screen = SettingsScreen.new()
	settings_screen.name = "SettingsScreen"
	add_child(settings_screen)
	character_creator = CharacterCreator.new()
	character_creator.name = "CharacterCreator"
	add_child(character_creator)  # menus last, so they cover everything while open
	_character_button.pressed.connect(func() -> void:
		if not character_creator.visible:
			character_creator.open(GameSession.authority.player.appearance))
	character_creator.open_changed.connect(_on_menu_open_changed)
	achievement_banner = AchievementBanner.new()
	achievement_banner.name = "AchievementBanner"
	achievement_banner.can_show = func() -> bool:  # after showing off the catch, and not over menus
		return player != null and not fishing.is_busy() and not character_creator.visible \
			and not bag_screen.visible and not achievements_screen.visible and not _fade.visible \
			and _message_label.modulate.a < 0.05  # a message is in the same spot
	add_child(achievement_banner)
	move_child(achievement_banner, bag_screen.get_index())  # menus go over it
	authority.stone_skipped.connect(_on_stone_skipped)
	authority.skip_refused.connect(func(reason: String) -> void: EventBus.toast_requested.emit(reason))
	authority.appearance_changed.connect(func() -> void:
		if player != null:
			player.apply_appearance(GameSession.authority.player.appearance))
	_bag_button.pressed.connect(bag_screen.toggle)
	bag_screen.journal_requested.connect(func() -> void:
		bag_screen.close()
		journal_screen.open())
	bag_screen.achievements_requested.connect(func() -> void:
		bag_screen.close()
		achievements_screen.open())
	# Menus pause fishing and walking while open (they look up the current location's nodes).
	bag_screen.visibility_changed.connect(func() -> void:
		if fishing != null:
			fishing.input_blocked = bag_screen.visible)
	sell_screen.open_changed.connect(_on_menu_open_changed)
	clothes_shop.open_changed.connect(_on_menu_open_changed)
	tackle_shop.open_changed.connect(_on_menu_open_changed)
	prop_shop.open_changed.connect(_on_menu_open_changed)
	settings_screen.open_changed.connect(_on_menu_open_changed)
	_settings_button.pressed.connect(func() -> void:
		if not settings_screen.visible:
			settings_screen.open())
	bag_screen.visibility_changed.connect(func() -> void:
		if bag_screen.visible:
			Sound.play(&"ui_open", 0.8))
	authority.buy_refused.connect(func(reason: String) -> void:
		if not clothes_shop.visible and not tackle_shop.visible and not prop_shop.visible:
			EventBus.toast_requested.emit(reason))
	reel_minigame.finished.connect(func(summary: ReelSummary) -> void:
		if fishing != null:
			fishing.finish_reel(summary))
	_fade = ColorRect.new()
	_fade.name = "Fade"
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.visible = false
	add_child(_fade)

	var online := authority as NetworkAuthority
	if online != null:
		online.left.connect(_on_connection_lost)
		online.connection_lost.connect(func() -> void:
			EventBus.toast_requested.emit("Connection lost, reconnecting..."))
		online.reconnected.connect(func() -> void:
			EventBus.toast_requested.emit("Reconnected"))
	authority.travel_completed.connect(_on_travel_completed)
	authority.travel_refused.connect(_on_travel_refused)
	authority.weather_changed.connect(_on_weather_changed)
	# Start where the player was last (saved), or at the first location.
	var start := authority.player.location_id
	authority.request_travel(start if not String(start).is_empty() else START_LOCATION)


func _process(delta: float) -> void:
	if note_bar != null:  # the note buttons show while an instrument is out
		var instrument := playing_instrument()
		if instrument.is_empty() and note_bar.visible:
			note_bar.visible = false
		elif not instrument.is_empty() and not note_bar.visible:
			note_bar.show_for(str(ContentDB.prop_catalog().item(instrument).get("name", "instrument")))
	# Development shortcut: hold T to watch a whole day in about 12 seconds.
	var fast := OS.is_debug_build() and Input.is_physical_key_pressed(KEY_T) and not chat_box.is_typing()
	var speed := DEBUG_FAST_TIME if fast else 1.0
	clock.advance(delta, speed)
	if _day_night != null:
		_day_night.time_of_day = clock.time_of_day
	var weather := GameSession.authority.weather
	_touch_controls.crouched = player != null and player.is_crouching()
	_update_ambience(weather)
	_update_prompt()
	_clock_label.text = clock.formatted() if weather == &"clear" else "%s · %s" % [clock.formatted(), WEATHER_NAMES.get(weather, "")]
	_status_timer -= delta
	if _status_timer <= 0.0:
		_status_timer = 0.5
		var status := GameSession.authority.online_status()
		_location_label.text = _location_name if status.is_empty() else "%s · %s" % [_location_name, status]


## Builds a location and everything that lives in it (player, camera, fishing, interaction).
## The old location, if any, is removed first. One-time UI wiring happens in _ready instead.
func load_location(id: StringName) -> void:
	var location_def := ContentDB.location(id)
	if location_def == null or not location_def.is_built():
		push_error("GameWorld: location '%s' is unknown or has no scene." % id)
		return
	_unload_location()
	location_id = id
	_location = (load(location_def.scene_path) as PackedScene).instantiate()
	_pixels.add_world(_location)
	_location_name = location_def.display_name
	_location_label.text = _location_name
	_status_timer = 0.0
	_day_night = _location.get_node_or_null("DayNightCycle") as DayNightCycle
	if _day_night != null:
		_day_night.time_of_day = clock.time_of_day
		_day_night.weather = GameSession.authority.weather
		_day_night.snap_weather()

	var spawn := _location.get_node_or_null("SpawnPoint") as Node3D
	player = PLAYER_SCENE.instantiate()
	player.position = spawn.global_position if spawn != null else Vector3.ZERO
	if GameSession.authority.is_online():
		# Online, step a little to the side so players arriving together don't stand inside each other
		# (well within the server's movement check).
		player.position += Vector3(randf_range(-0.8, 0.8), 0.0, randf_range(-0.4, 0.4))
	_location.add_child(player)
	player.apply_appearance(GameSession.authority.player.appearance)

	camera = CAMERA_SCENE.instantiate()
	camera.target = player
	if spawn != null:
		camera.face(-spawn.global_basis.z)
	_location.add_child(camera)
	OutlinePass.attach(camera.get_node("Pivot/Camera3D") as Camera3D)
	_touch_controls.camera_dragged.connect(camera.add_touch_drag)

	_rain = RainEffect.new()
	_rain.name = "Rain"
	_rain.follow = player
	_location.add_child(_rain)
	_rain.find_water(_location)
	_rain.target_intensity = 1.0 if WeatherRules.is_raining(GameSession.authority.weather) else 0.0
	_rain.snap()

	_wildlife = Wildlife.new()
	_wildlife.name = "Wildlife"
	_location.add_child(_wildlife)
	_wildlife.setup(id, player)

	_prop_layer = PropLayer.new()
	_prop_layer.name = "Props"
	_location.add_child(_prop_layer)
	_prop_layer.seat_added.connect(func(seat: Seat) -> void:
		seat.interaction.interacted.connect(func() -> void:
			if player != null and not player.movement_locked:
				player.sit(seat)))
	_prop_layer.setup(player)
	props_panel.player = player

	fishing = FishingController.new()
	_location.add_child(fishing)
	fishing.setup(player)
	fishing.prompt_changed.connect(func(text: String) -> void:
		_fishing_prompt = text
		_update_prompt())
	fishing.charge_changed.connect(_on_charge_changed)
	fishing.fishing_changed.connect(camera.set_over_shoulder)
	fishing.fishing_changed.connect(func(is_fishing: bool) -> void:
		if is_fishing:
			catch_card.dismiss())
	fishing.reel_began.connect(reel_minigame.start)
	fishing.reel_ended.connect(reel_minigame.stop)
	fishing.fish_landed.connect(catch_card.show_catch)
	fishing.showing_changed.connect(camera.set_show_off)
	fishing.showing_changed.connect(func(is_showing: bool) -> void:
		if not is_showing and not _request_news.is_empty():
			EventBus.toast_requested.emit(_request_news)
			_request_news = "")

	interaction = InteractionController.new()
	interaction.name = "InteractionController"
	_location.add_child(interaction)
	interaction.setup(player)
	interaction.prompt_changed.connect(func(text: String) -> void:
		_interaction_prompt = text
		_touch_controls.use_available = not text.is_empty()
		_update_prompt())
	if GameSession.authority.is_online():
		presence = OnlinePresence.new()
		presence.name = "OnlinePresence"
		_location.add_child(presence)
		presence.setup(player)
	for node: Node in get_tree().get_nodes_in_group(MarketStall.GROUP):
		if _location.is_ancestor_of(node):
			var stall := node as MarketStall
			var screens: Array[Callable] = [sell_screen.open, clothes_shop.open, tackle_shop.open, prop_shop.open]
			stall.interaction.interacted.connect(screens[stall.goods])
			var marker := RequestMarker.new()
			marker.keeper_id = stall.area_kind()
			stall.add_child(marker)
	for node: Node in get_tree().get_nodes_in_group(Seat.GROUP):
		if _location.is_ancestor_of(node):
			var seat := node as Seat
			seat.interaction.interacted.connect(func() -> void:
				if player != null and not player.movement_locked:
					player.sit(seat))
	for node: Node in get_tree().get_nodes_in_group(StonePile.GROUP):
		if _location.is_ancestor_of(node):
			var pile := node as StonePile
			pile.interaction.interacted.connect(_start_skipping.bind(pile))
	for node: Node in get_tree().get_nodes_in_group(RecordBoard.GROUP):
		if _location.is_ancestor_of(node):
			(node as RecordBoard).interaction.interacted.connect(records_screen.open)
	for node: Node in get_tree().get_nodes_in_group(Signpost.GROUP):
		if _location.is_ancestor_of(node):
			var signpost := node as Signpost
			signpost.interaction.interacted.connect(_travel_from_signpost.bind(signpost.destination_id))


## A full-screen menu (sell screen, clothes or tackle shop, character creator) opened or closed: pause walking and fishing.
func _on_menu_open_changed(is_open: bool) -> void:
	if is_open:
		Sound.play(&"ui_open", 0.8)
	if player != null:
		player.movement_locked = is_open
	if fishing != null:
		fishing.input_blocked = is_open


func _unload_location() -> void:
	if _location == null:
		return
	reel_minigame.stop()
	skip_minigame.stop()
	catch_card.dismiss()
	bag_screen.close()
	journal_screen.close()
	records_screen.close()
	achievements_screen.close()
	sell_screen.close()
	clothes_shop.close()
	tackle_shop.close()
	prop_shop.close()
	settings_screen.close()
	character_creator.close()
	_fishing_prompt = ""
	_interaction_prompt = ""
	_update_prompt()
	_on_charge_changed(-1.0)
	_location.get_parent().remove_child(_location)
	_location.queue_free()
	_location = null
	player = null
	camera = null
	fishing = null
	interaction = null
	presence = null
	_day_night = null
	_rain = null
	_wildlife = null
	_prop_layer = null


## While typing in chat: no walking, casting or camera keys (letters and arrows are for the text).
func _on_typing_changed(is_typing: bool) -> void:
	var fishing_now := fishing != null and fishing.state != FishingController.State.IDLE
	if player != null:
		player.movement_locked = is_typing or fishing_now
	if fishing != null:
		fishing.input_blocked = is_typing
	if camera != null:
		camera.input_blocked = is_typing


## The background sounds for this place, time and weather (Sound fades between levels).
func _update_ambience(weather: StringName) -> void:
	if _location == null:
		Sound.set_ambience({})
		return
	var hour := clock.time_of_day
	var day := clampf(minf((hour - 5.0) / 1.5, (20.5 - hour) / 1.5), 0.0, 1.0)  # fades at dawn and dusk
	var rain := _rain.intensity if _rain != null else 0.0
	var wind: float = 0.25 + {&"fog": 0.35, &"cloudy": 0.15, &"rain": 0.25}.get(weather, 0.0)
	Sound.set_ambience({
		&"birds": day * (1.0 - 0.85 * rain) * (0.6 if weather == &"fog" else 1.0),
		&"crickets": (1.0 - day) * (1.0 - 0.7 * rain),
		&"water": 0.6,
		&"wind": wind,
		&"rain": rain,
	})


func _exit_tree() -> void:
	Sound.set_ambience({})  # quiet on the menus


## Plays an emote (from the emote bar, keys 1 to 4, or "/wave" in chat).
func _emote(emote_name: StringName) -> void:
	if player != null and not player.movement_locked and fishing != null and not fishing.is_busy():
		player.emote(emote_name)


## Throws a piece of bread ahead (the ducks come if it lands in the water).
func _throw_bread() -> void:
	if player == null or _wildlife == null or player.movement_locked or (fishing != null and fishing.is_busy()):
		return
	if not Poses.is_sitting(player.pose):
		player.set_pose(&"")
	_wildlife.throw_bread(player.global_position, player.facing())


## At a stone pile: stand there facing the water and start the skipping minigame.
func _start_skipping(pile: StonePile) -> void:
	if player == null or player.movement_locked or skip_minigame.is_running() \
			or (fishing != null and fishing.is_busy()):
		return
	player.set_pose(&"")
	player.velocity = Vector3.ZERO
	player.global_position = pile.global_position
	_skip_direction = pile.throw_direction()
	player.face_direction(_skip_direction)
	player.movement_locked = true
	if fishing != null:
		fishing.input_blocked = true
	skip_minigame.start()
	_update_prompt()


## Both presses are in: throw (the authority counts the skips and answers with stone_skipped).
func _on_skip_pressed(angle: float, power: float) -> void:
	if player != null:
		GameSession.authority.request_skip(angle, power, player.global_position, _skip_direction)
	_end_skipping()


func _end_skipping() -> void:
	if player != null:
		player.movement_locked = false
	_update_prompt()
	# Keep fishing blocked until the press that threw is let go, or it would start a cast.
	while fishing != null and Input.is_action_pressed("cast"):
		await get_tree().process_frame
	if fishing != null:
		fishing.input_blocked = false


## Someone skipped a stone (us too): show it fly, and say how it went.
func _on_stone_skipped(_id: String, player_name: String, skips: int, from: Vector3, direction: Vector3,
		is_self: bool, new_best: bool) -> void:
	if _location == null or _wildlife == null:
		return
	if is_self and player != null:
		from = player.global_position
	var stone := SkippingStone.new()
	stone.name = "SkippingStone"
	_location.add_child(stone)
	stone.throw(from + Vector3(0, 1.0, 0) + direction * 0.4, direction, skips, _wildlife.water, _wildlife)
	if is_self:
		Sound.play(&"cast_whoosh", 0.5)
		var text := "Plunk! No skips." if skips == 0 else ("1 skip!" if skips == 1 else "%d skips!" % skips)
		if new_best and skips > 0:
			text = "New best: %d skips!" % skips
		_show_message(text)
	elif new_best and skips > 0:
		EventBus.toast_requested.emit("%s skipped a stone %d times, a new best!" % [player_name, skips])


func _on_request_filled(keeper: String, coins: int, xp: int) -> void:
	Sound.play(&"coins", 1.0, 0.0)
	EventBus.toast_requested.emit("The %s thanks you! +%d coins, +%d XP" % [
		ContentDB.request_settings().keeper(keeper).get("name", "stall"), coins, xp])


## Midnight: say so (not when the first day comes in, just after starting or joining).
func _on_requests_changed() -> void:
	var day := GameSession.authority.request_day
	if _shown_request_day != 0 and day != _shown_request_day:
		EventBus.toast_requested.emit("A new day! The stalls have new requests.")
	_shown_request_day = day


## A fish someone asked for today: say how far along the player is, once they've shown it off (the
## message would cover the fish).
func _on_catch_for_request(result: CatchResult) -> void:
	if not result.landed or result.caught_fish == null:
		return
	var authority := GameSession.authority
	for request: Dictionary in authority.todays_requests():
		if str(request.fish) != String(result.fish_id) or authority.is_request_done(str(request.keeper)):
			continue
		var have := authority.fish_in_bag(result.fish_id)
		var count := int(request.count)
		if have > count:
			continue
		var stall := str(ContentDB.request_settings().keeper(str(request.keeper)).get("name", "stall"))
		var fish_name := ContentDB.fish(result.fish_id).display_name
		_request_news = ("%d of %d %s for the %s" % [have, count, fish_name, stall] if have < count
			else "That's all the %s for the %s!" % [fish_name, stall])


## Says so when a contest is announced, begins or ends (the panel shows the rest).
func _on_contest_changed() -> void:
	var contest := GameSession.authority.contest
	var phase := str(contest.get("phase", ""))
	if phase == _contest_phase:
		return
	var before := _contest_phase
	_contest_phase = phase
	var kind_name := str(ContestPanel.KIND_NAMES.get(str(contest.get("kind", "")), "")).to_lower()
	match phase:
		"soon":
			Sound.play(&"contest", 0.6, 0.0)
			EventBus.toast_requested.emit("A fishing contest starts here soon: %s!" % kind_name)
		"on":
			if before == "soon":
				Sound.play(&"contest", 1.0, 0.0)
				EventBus.toast_requested.emit("The contest has started: %s wins!" % kind_name)
			else:  # we just walked in
				EventBus.toast_requested.emit("There's a fishing contest going on here!")
		"over":
			Sound.play(&"level_up" if contest.win else &"contest", 1.0, 0.0)
			if contest.win:
				EventBus.toast_requested.emit("You won the contest! +%d coins%s" % [int(contest.coins), " and a golden cup" if contest.cup else ""])


func _toggle_fullscreen() -> void:
	Fullscreen.toggle()
	await get_tree().process_frame
	if _fullscreen_button != null:
		_fullscreen_button.text = Fullscreen.button_text()


## Picks up an instrument and starts playing (the pose shows it; moving or Stop puts it away).
func _start_playing(instrument: StringName) -> void:
	if player == null or player.movement_locked or not instrument in GameSession.authority.player.owned_props:
		return
	player.velocity = Vector3.ZERO
	player.set_pose(Poses.PLAYING.get(instrument, &""))


## The instrument the player is playing now, or &"".
func playing_instrument() -> StringName:
	return Poses.instrument_of(player.pose) if player != null else &""


## Plays note `index` (0 to 7): heard here right away, and by everyone else online.
func _play_note(index: int) -> void:
	var instrument := playing_instrument()
	if instrument.is_empty():
		return
	InstrumentVisuals.play(instrument, index)
	InstrumentVisuals.float_note(_location, player.smooth_position() + Vector3(0.0, 1.5, 0.0), index)
	GameSession.authority.request_note(index)


## Someone else played a note: hear it (quieter further away) and see it float up from them.
func _on_note_played(id: String, instrument: StringName, index: int) -> void:
	if presence == null or player == null or _location == null:
		return
	var at := presence.position_of(id)
	if at == Vector3.INF:
		return
	var distance := at.distance_to(player.global_position)
	if distance < 30.0:
		InstrumentVisuals.play(instrument, index, clampf(1.0 - distance / 30.0, 0.0, 1.0))
	InstrumentVisuals.float_note(_location, at + Vector3(0.0, 1.5, 0.0), index)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_F11:
		_toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if chat_box.is_typing():
		return
	if not playing_instrument().is_empty():  # while playing, 1 to 8 are notes and Esc stops
		var note := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8].find(key.physical_keycode)
		if note >= 0:
			_play_note(note)
			get_viewport().set_input_as_handled()
			return
		if key.physical_keycode == KEY_ESCAPE:
			player.set_pose(&"")
			get_viewport().set_input_as_handled()
			return
	var index := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5].find(key.physical_keycode)
	if index >= 0 and index < Poses.EMOTES.size():
		_emote(Poses.EMOTES[index])
		get_viewport().set_input_as_handled()
	elif index == Poses.EMOTES.size():
		_throw_bread()
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_6:
		props_panel.toggle()
		get_viewport().set_input_as_handled()
	elif key.physical_keycode in [KEY_J, KEY_K] and not character_creator.visible and not records_screen.visible and not settings_screen.visible \
			and not sell_screen.visible and not clothes_shop.visible and not tackle_shop.visible and not prop_shop.visible:
		if key.physical_keycode == KEY_J and not achievements_screen.visible:
			journal_screen.toggle()
		elif key.physical_keycode == KEY_K and not journal_screen.visible:
			achievements_screen.toggle()
		get_viewport().set_input_as_handled()


func _back_to_menu() -> void:
	GameSession.go_offline()
	get_tree().change_scene_to_file(BOOT_SCENE)


## The server connection is gone for good: say why and go back to the menu.
func _on_connection_lost(reason: String) -> void:
	EventBus.toast_requested.emit(reason if not reason.is_empty() else "Lost the connection to the server.")
	await get_tree().create_timer(2.0).timeout
	if is_inside_tree():
		_back_to_menu()


## A signpost was used. In development builds, holding Shift skips the level check.
func _travel_from_signpost(destination_id: StringName) -> void:
	if OS.is_debug_build() and Input.is_key_pressed(KEY_SHIFT):
		GameSession.authority.debug_skip_unlocks = true
	GameSession.authority.request_travel(destination_id)


## The authority allowed a trip: fade out, swap the location, fade back in.
func _on_travel_completed(id: StringName) -> void:
	if id == location_id and _location != null:
		return
	if _location == null:
		load_location(id)  # the first location at start: no fade
		_open_creator_if_new()
		return
	if _fade_tween != null:
		_fade_tween.kill()
	_fade.visible = true
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "color:a", 1.0, FADE_SECONDS)
	_fade_tween.tween_callback(load_location.bind(id))
	_fade_tween.tween_callback(func() -> void:
		EventBus.toast_requested.emit(ContentDB.location(id).display_name))
	_fade_tween.tween_interval(0.1)
	_fade_tween.tween_property(_fade, "color:a", 0.0, FADE_SECONDS)
	_fade_tween.tween_callback(func() -> void: _fade.visible = false)


## Opens the character creator for a player without a character (online only once the server
## has sent their progress, so a returning player isn't asked again).
func _open_creator_if_new() -> void:
	var authority := GameSession.authority
	if not authority.has_progress():
		await authority.inventory_changed
	if authority == GameSession.authority and authority.player.appearance == null and not character_creator.visible:
		character_creator.open(null)  # first time: make a character


## The weather turned: blend the sky and the rain towards it, and say so for rain and fog.
func _on_weather_changed(weather: StringName) -> void:
	if _day_night != null:
		_day_night.weather = weather
	var was_raining := _rain != null and _rain.target_intensity > 0.5
	if _rain != null:
		_rain.target_intensity = 1.0 if WeatherRules.is_raining(weather) else 0.0
	if WeatherRules.is_raining(weather):
		EventBus.toast_requested.emit("It's starting to rain.")
	elif was_raining:
		EventBus.toast_requested.emit("The rain has stopped.")
	elif weather == &"fog":
		EventBus.toast_requested.emit("Fog rolls in.")


func _on_travel_refused(id: StringName, reason: String) -> void:
	EventBus.toast_requested.emit(reason)
	if _location == null:
		# The saved location can't be used (e.g. it was locked again); start at the first one.
		push_warning("GameWorld: can't start at '%s' (%s)." % [id, reason])
		if id != START_LOCATION:
			GameSession.authority.request_travel(START_LOCATION)


## One hint line at the bottom: a nearby interaction (like the stall) wins over fishing hints.
## A prompt in touchscreen words: the E key is the USE button and F (or a click) is CAST.
static func touch_words(text: String) -> String:
	return text.replace("Press E", "Tap USE").replace("Hold F or left click", "Hold CAST") \
		.replace("Press F or left click", "Tap CAST").replace("F or left click", "CAST")


func _update_prompt() -> void:
	if skip_minigame != null and skip_minigame.is_running():
		_prompt_label.text = "CAST at the green  ·  move to stop" if _touch_controls.visible else "F or left click at the green  ·  Esc to stop"
		return
	if player != null and Poses.is_sitting(player.pose):
		# Seated: fishing hints still show (the pier edge is a fishing spot), else how to get up.
		_prompt_label.text = _fishing_prompt if not _fishing_prompt.is_empty() else "Move to stand up"
		return
	var text := _interaction_prompt if not _interaction_prompt.is_empty() else _fishing_prompt
	_prompt_label.text = touch_words(text) if _touch_controls.visible else text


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
