class_name InteractionController
extends Node
## Finds the Interactable the player stands in, shows its prompt, and uses it on "interact".
## Does nothing while the player can't move (fishing, or a menu like the sell screen is open).

## Text for the on-screen hint ("" hides it).
signal prompt_changed(text: String)

var _player: Player
var _target: Interactable
var _prompt := ""


func setup(player: Player) -> void:
	_player = player


func _physics_process(_delta: float) -> void:
	if _player == null:
		return
	_target = null if _player.movement_locked else _find_target()
	_set_prompt(_target.prompt if _target != null else "")


func _unhandled_input(event: InputEvent) -> void:
	if _target != null and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		var target := _target
		_target = null
		_set_prompt("")
		target.interacted.emit()


func _find_target() -> Interactable:
	for node: Node in get_tree().get_nodes_in_group(Interactable.GROUP):
		var interactable := node as Interactable
		if interactable != null and interactable.contains(_player):
			return interactable
	return null


func _set_prompt(text: String) -> void:
	if text != _prompt:
		_prompt = text
		prompt_changed.emit(text)
