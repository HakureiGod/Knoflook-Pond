class_name PropRules
extends RefCounted
## Buying and placing props, in pure functions shared with the server
## (server/src/rules/propRules.ts, checked by the shared rule vectors). Both answer "" for yes, or
## the reason for no. Where the prop goes (not in water, not on a stall) is checked separately.

## Props one player can have out at once.
const MAX_PLACED := 3
## How far from the player a prop can be put down.
const REACH := 3.0
## How close two props can be.
const SPACING := 1.2


static func buy_refusal(item: Dictionary, money: int, owned: Array) -> String:
	if item.is_empty() or item.get("reward", false):
		return "That isn't for sale."
	if _has(owned, item.id):
		return "You already have one."
	if money < int(item.price):
		return "You need %d coins." % int(item.price)
	return ""


## `mine_out`: the ids of this player's props already out; `distance`: from the player to the spot;
## `nearest`: from the spot to the nearest prop (anyone's), or a large number.
static func place_refusal(prop_id: String, owned: Array, mine_out: Array, distance: float, nearest: float) -> String:
	if not _has(owned, prop_id):
		return "You don't have that."
	if _has(mine_out, prop_id):
		return "That's already out."
	if mine_out.size() >= MAX_PLACED:
		return "You can have %d props out at once." % MAX_PLACED
	if distance > REACH:
		return "That's too far away."
	if nearest < SPACING:
		return "Too close to another prop."
	return ""


static func _has(list: Array, id: Variant) -> bool:
	for entry: Variant in list:
		if str(entry) == str(id):
			return true
	return false
