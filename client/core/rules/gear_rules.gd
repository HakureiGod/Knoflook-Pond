class_name GearRules
extends RefCounted
## Buying and using fishing gear, and what gear does to fishing, in pure functions. LocalAuthority
## uses these offline; the server mirrors them in server/src/rules/gearRules.ts (checked by the
## shared rule vectors). Without gear (starter rod and bobber, no bait) every value equals the
## plain one from data/fishing.json.

## The biggest reel zone any rod can make (share of the bar).
const MAX_ZONE := 0.6


## Why this item can't be bought, or "" if it can.
static func buy_refusal(item: Dictionary, money: int, gear: GearState, options: GearOptions) -> String:
	if item.is_empty() or item.starter:
		return "That item isn't sold here."
	if item.kind == &"bait":
		if gear.bait.get(item.id, 0) + int(item.pack) > options.max_bait:
			return "Your bait box is full."
	elif item.id in gear.owned:
		return "You already own that."
	elif item.kind == &"bag":
		var previous := options.previous_bag(item)
		if not previous.is_empty() and not previous.id in gear.owned:
			return "Buy the %s first." % String(previous.name).to_lower()
	if money < int(item.price):
		return "You need %d more coins." % (int(item.price) - money)
	return ""


## True if `item_id` may be used as the `kind` (rod, bobber or bait): an owned rod or bobber, a
## bait the player has some of, or "" for no bait.
static func can_use(gear: GearState, kind: StringName, item_id: StringName, options: GearOptions) -> bool:
	if item_id.is_empty():
		return kind == &"bait"
	var item := options.item(item_id)
	if item.is_empty() or item.kind != kind:
		return false
	return gear.bait.get(item_id, 0) > 0 if kind == &"bait" else item_id in gear.owned


## The reel fight for a fish, made easier by the rod.
static func reel_challenge(base: ReelChallenge, rod: Dictionary) -> ReelChallenge:
	var challenge := base.with_seed(base.seed)
	challenge.zone_size = minf(base.zone_size + float(rod.get("zone_bonus", 0.0)), MAX_ZONE)
	challenge.fill_per_second = base.fill_per_second * float(rod.get("reel_power", 1.0))
	return challenge


## How long the player has to hook a bite, with the bobber's bonus.
static func hook_window_ms(settings: FishingSettings, bobber: Dictionary) -> int:
	return settings.reaction_window_ms + int(bobber.get("hook_bonus_ms", 0))


## The shortest and longest wait for a bite, in seconds, with the bait's speed. (An array, not a
## Vector2: Vector2 has less precision than the server's numbers.)
static func bite_delay_range(settings: FishingSettings, bait: Dictionary) -> Array[float]:
	var speed := float(bait.get("bite_speed", 1.0))
	return [settings.bite_delay_min * speed, settings.bite_delay_max * speed]


## Chance weights per rarity (common, uncommon, rare, legendary), with the bait's bonus on all
## but common.
static func rarity_weights(settings: FishingSettings, bait: Dictionary) -> Array[float]:
	var bonus := float(bait.get("rarity_bonus", 1.0))
	var weights: Array[float] = []
	for rarity: int in settings.rarity_weights.size():
		weights.append(settings.rarity_weights[rarity] * (1.0 if rarity == 0 else bonus))
	return weights


## The bag size: the data's starting size or the biggest owned bag upgrade.
static func bag_capacity(settings: FishingSettings, gear: GearState, options: GearOptions) -> int:
	var capacity := settings.bag_capacity
	for id: StringName in gear.owned:
		capacity = maxi(capacity, int(options.item(id).get("capacity", 0)))
	return capacity
