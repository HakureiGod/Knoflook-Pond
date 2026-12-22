class_name AchievementRules
extends RefCounted
## How far a player is with an achievement, in pure functions. The same as the server's
## rules/achievementRules.ts (checked by the shared rule vectors).
##
## `facts` is what counts (PlayerState.achievement_facts):
##   {journal: {fish id: {count, heaviest_kg}}, stats: {name: number}, level, best_skips, clothes}


## How much is needed: the count, or how many kinds of fish there are to find.
static func target(achievement: Dictionary, all_fish: Array[FishDef]) -> int:
	match str(achievement.goal):
		"fish_in":
			return all_fish.filter(func(f: FishDef) -> bool: return StringName(str(achievement.location)) in f.locations).size()
		"fish_all":
			return all_fish.size()
	return int(achievement.count)


## How much of that the player has (can be more than the target).
static func progress(achievement: Dictionary, facts: Dictionary, all_fish: Array[FishDef]) -> int:
	var journal: Dictionary = facts.journal
	match str(achievement.goal):
		"level":
			return int(facts.level)
		"skips":
			return int(facts.best_skips)
		"clothes":
			return int(facts.clothes)
		"stat":
			return int((facts.stats as Dictionary).get(achievement.stat, 0))
	var result := 0
	for fish_def: FishDef in all_fish:
		var entry: Dictionary = journal.get(String(fish_def.id), {})
		if entry.is_empty():
			continue
		match str(achievement.goal):
			"fish_total":
				result += int(entry.count)
			"fish_all":
				result += 1
			"fish_in":
				if StringName(str(achievement.location)) in fish_def.locations:
					result += 1
			"rarity":
				if fish_def.rarity == int(achievement.rarity):
					result += int(entry.count)
			"heaviest":
				result = maxi(result, floori(float(entry.heaviest_kg)))
	return result


## The ids that are reached now but not in `earned` yet, in display order.
static func newly_earned(list: Array[Dictionary], facts: Dictionary, earned: Array[String], all_fish: Array[FishDef]) -> Array[String]:
	var result: Array[String] = []
	for achievement: Dictionary in list:
		if not str(achievement.id) in earned and progress(achievement, facts, all_fish) >= target(achievement, all_fish):
			result.append(str(achievement.id))
	return result
