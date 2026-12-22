class_name CosmeticRules
extends RefCounted
## Buying and wearing clothes, in pure functions. LocalAuthority uses these offline; the server
## mirrors them in server/src/rules/cosmeticRules.ts (checked by the shared rule vectors).

## Why this item can't be bought, or "" if it can.
static func buy_refusal(item: Dictionary, money: int, owned: Array[StringName]) -> String:
	if item.is_empty():
		return "That item isn't sold here."
	if item.id in owned:
		return "You already own that."
	if item.starter or item.reward:
		return "That item isn't sold here."
	if money < int(item.price):
		return "You need %d more coins." % (int(item.price) - money)
	return ""


## True if `item_id` may be worn in `slot`: nothing (""), or an owned item made for that slot.
static func can_wear(item_id: StringName, slot: StringName, owned: Array[StringName], options: CosmeticOptions) -> bool:
	if item_id.is_empty():
		return true
	var item := options.item(item_id)
	return not item.is_empty() and item.slot == slot and item_id in owned
