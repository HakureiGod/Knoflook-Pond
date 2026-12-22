extends Node
## Holds the active GameAuthority and keeps the offline save in step with it.
##
## Features send intents through GameSession.authority and listen to its signals.
## Switching between offline and online play means swapping the authority here.
##
## Offline, the player's progress (bag, coins, XP, location) is loaded from SaveStore at start, saved
## whenever it changes (at most once per frame) and saved once more when the game closes.
## Online, the server keeps progress and nothing is saved here.

## Created right away (not in _ready), so it exists before any scene asks for it.
var authority: GameAuthority = LocalAuthority.new()
## The offline authority, kept while playing online so offline progress is untouched.
var offline_authority: LocalAuthority = authority
var save_store := SaveStore.new()
## False while testing a map from the editor: nothing you do then is kept.
var saving := true

var _save_pending := false


func _ready() -> void:
	_load_progress()
	WebKeyGuard.install()
	if Fullscreen.wants_button():  # phones: the game is made for landscape
		add_child.call_deferred(RotateHint.new())
	var local := offline_authority
	local.inventory_changed.connect(request_save)
	local.wallet_changed.connect(func(_money: int) -> void: request_save())
	local.xp_changed.connect(func(_xp: int) -> void: request_save())
	local.travel_completed.connect(func(_id: StringName) -> void: request_save())
	local.appearance_changed.connect(request_save)
	local.item_bought.connect(func(_id: StringName) -> void: request_save())
	local.gear_changed.connect(request_save)
	local.achievements_changed.connect(request_save)
	local.stone_skipped.connect(func(_id: String, _name: String, _skips: int, _from: Vector3, _dir: Vector3, _self: bool, new_best: bool) -> void:
		if new_best:
			request_save())


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_GO_BACK_REQUEST:
			save_now()


func _process(delta: float) -> void:
	authority.tick(delta)


## True while playing online (a NetworkAuthority is active).
func is_online() -> bool:
	return authority.is_online()


## Switches to an online authority that has already joined a room. Call before loading the world.
func go_online(online: GameAuthority) -> void:
	go_offline()
	authority = online


## Leaves the server (if online) and switches back to offline play.
func go_offline() -> void:
	var online := authority as NetworkAuthority
	if online != null:
		online.leave()
	authority = offline_authority


## Saves at the end of this frame (several changes in one frame give one save).
func request_save() -> void:
	if not _save_pending:
		_save_pending = true
		save_now.call_deferred()


func save_now() -> void:
	_save_pending = false
	if not saving:
		return
	# Only offline progress is saved here (online progress lives on the server).
	var error := save_store.save(offline_authority.player.to_dict())
	if error != OK:
		push_warning("GameSession: saving failed (%s)." % error_string(error))


func _load_progress() -> void:
	var local := offline_authority
	var data := save_store.load_player()
	print("GameSession: %s." % save_store.last_load_note)
	if not data.is_empty():
		local.restore_player(PlayerState.from_dict(data))
