class_name PlayerState
extends RefCounted
## Everything the player owns and has earned. The authority owns and changes it;
## features only read it. Saving (Milestone 3) stores and restores this.

var inventory := Inventory.new()
var money := 0
## Total XP ever earned. The level is worked out from this (ProgressionRules.level_info).
var xp := 0
## The location the player was last in (where the game starts next time).
var location_id: StringName = &"forest_pond"
## The player's character, or null if they haven't made one yet (the creator opens then).
var appearance: Appearance = null
## Cosmetic item ids the player owns (starter items are added by the authority).
var owned_cosmetics: Array[StringName] = []
## Props bought at the General Store.
var owned_props: Array[StringName] = []
## Fishing gear owned and in use (rods, bobbers, bait, bag upgrades).
var gear := GearState.new()
## Most skips of a skipped stone so far.
var best_skips := 0
## Every kind of fish caught so far (count, heaviest, first catch).
var journal := FishJournal.new()
## Daily requests filled: the day they were for (RequestRules day number) and which stall keepers.
var requests_day := 0
var requests_done: Array[String] = []

## Counters for achievements that nothing else keeps (AchievementList.STATS -> number).
var stats: Dictionary = {}
## Achievements earned (ids), and the one whose title is worn under the name ("" = none).
var achievements: Array[String] = []
var title := ""


func add_stat(stat: String, amount := 1) -> void:
	stats[stat] = int(stats.get(stat, 0)) + amount


## What counts towards achievements (AchievementRules).
func achievement_facts() -> Dictionary:
	var options := ContentDB.cosmetic_options()
	var bought := owned_cosmetics.filter(func(id: StringName) -> bool:
		var item := options.item(id)
		return not item.is_empty() and not item.starter and not item.reward)
	return {"journal": journal.to_dict(), "stats": stats, "best_skips": best_skips, "clothes": bought.size(),
		"level": ProgressionRules.level_for(xp, ContentDB.fishing_settings())}


func to_dict() -> Dictionary:
	return {"inventory": inventory.to_dict(), "money": money, "xp": xp, "location_id": String(location_id),
		"appearance": appearance.to_dict() if appearance != null else null,
		"owned_cosmetics": Array(owned_cosmetics).map(func(id: StringName) -> String: return String(id)),
		"gear": gear.to_dict(), "best_skips": best_skips,
		"journal": journal.to_dict(),
		"requests": {"day": requests_day, "done": requests_done.duplicate()},
		"stats": stats.duplicate(), "achievements": achievements.duplicate(), "title": title,
		"owned_props": Array(owned_props).map(func(id: StringName) -> String: return String(id))}


## Adds the items everyone owns from the start, and forgets owned ids that no longer exist.
func ensure_starters(options: CosmeticOptions) -> void:
	owned_cosmetics = owned_cosmetics.filter(func(id: StringName) -> bool: return not options.item(id).is_empty())
	for id: StringName in options.starter_ids():
		if not id in owned_cosmetics:
			owned_cosmetics.append(id)


static func from_dict(data: Dictionary) -> PlayerState:
	var state := PlayerState.new()
	var inventory_data: Variant = data.get("inventory", {})
	if inventory_data is Dictionary:
		state.inventory = Inventory.from_dict(inventory_data)
	state.money = maxi(int(data.get("money", 0)), 0)
	state.xp = maxi(int(data.get("xp", 0)), 0)
	state.best_skips = maxi(int(data.get("best_skips", 0)), 0)
	state.location_id = StringName(str(data.get("location_id", "forest_pond")))
	state.appearance = Appearance.from_dict(data.get("appearance"))
	state.gear = GearState.from_dict(data.get("gear"))
	if data.has("journal"):
		state.journal = FishJournal.from_dict(data.get("journal"))
	else:  # a save from before the journal: start it from the fish in the bag
		state.journal.fill_from(state.inventory)
	var requests: Variant = data.get("requests")
	if requests is Dictionary:
		state.requests_day = maxi(int(requests.get("day", 0)), 0)
		var done: Variant = requests.get("done", [])
		if done is Array:
			for keeper: Variant in done:
				if not str(keeper) in state.requests_done:
					state.requests_done.append(str(keeper))
	var owned: Variant = data.get("owned_cosmetics", [])
	if owned is Array:
		for id: Variant in owned:
			if not StringName(str(id)) in state.owned_cosmetics:
				state.owned_cosmetics.append(StringName(str(id)))
	var saved_stats: Variant = data.get("stats")
	if saved_stats is Dictionary:
		for stat: String in AchievementList.STATS:
			if int(saved_stats.get(stat, 0)) > 0:
				state.stats[stat] = int(saved_stats[stat])
	var earned: Variant = data.get("achievements", [])
	if earned is Array:
		for id: Variant in earned:
			if not str(id) in state.achievements:
				state.achievements.append(str(id))
	if str(data.get("title", "")) in state.achievements:
		state.title = str(data.title)
	var props: Variant = data.get("owned_props", [])
	if props is Array:
		for id: Variant in props:
			if not StringName(str(id)) in state.owned_props:
				state.owned_props.append(StringName(str(id)))
	return state
