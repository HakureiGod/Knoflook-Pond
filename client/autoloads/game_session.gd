extends Node
## Holds the active GameAuthority and, later, the local player's state.
##
## Features send intents through GameSession.authority and listen to its signals.
## Switching between offline and online play means swapping the authority here.

var authority: GameAuthority


func _ready() -> void:
	authority = LocalAuthority.new()


## True while playing online (a NetworkAuthority is active). Always false until Milestone 4.
func is_online() -> bool:
	return false
