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
var save_store := SaveStore.new()

var _save_pending := false


func _ready() -> void:
	_load_progress()
	authority.inventory_changed.connect(request_save)
	authority.wallet_changed.connect(func(_money: int) -> void: request_save())
	authority.xp_changed.connect(func(_xp: int) -> void: request_save())
	authority.travel_completed.connect(func(_id: StringName) -> void: request_save())


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_GO_BACK_REQUEST:
			save_now()


## True while playing online (a NetworkAuthority is active). Always false until Milestone 4.
func is_online() -> bool:
	return false


## Saves at the end of this frame (several changes in one frame give one save).
func request_save() -> void:
	if not _save_pending:
		_save_pending = true
		save_now.call_deferred()


func save_now() -> void:
	_save_pending = false
	if is_online():
		return
	var error := save_store.save(authority.player.to_dict())
	if error != OK:
		push_warning("GameSession: saving failed (%s)." % error_string(error))


func _load_progress() -> void:
	var local := authority as LocalAuthority
	if local == null:
		return
	var data := save_store.load_player()
	print("GameSession: %s." % save_store.last_load_note)
	if not data.is_empty():
		local.restore_player(PlayerState.from_dict(data))
