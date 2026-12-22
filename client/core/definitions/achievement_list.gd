class_name AchievementList
extends RefCounted
## The achievements players can earn (data/achievements.json), in display order.

const GOALS: Array[String] = ["fish_total", "fish_in", "fish_all", "rarity", "heaviest", "stat", "level", "skips", "clothes"]
## The counters a "stat" goal can look at (PlayerState.stats).
const STATS: Array[String] = ["night_fish", "rain_fish", "requests", "sold_coins", "contests", "contest_wins"]

## Each: {"id", "name", "title", "text", "goal", "count": int, "location", "rarity": int, "stat", "reward": StringName}.
var all: Array[Dictionary] = []
var _by_id: Dictionary = {}


static func from_dict(data: Dictionary, errors: PackedStringArray) -> AchievementList:
	var list := AchievementList.new()
	for entry: Variant in data.get("achievements", []):
		if not entry is Dictionary:
			continue
		var id := str(entry.get("id", ""))
		if id.is_empty() or list._by_id.has(id):
			errors.append("achievements.json: an achievement has no id or a duplicate id ('%s')." % id)
			continue
		var rarity := (FishDef.Rarity.keys() as Array).find(str(entry.get("rarity", "")).to_upper())
		var achievement := {
			"id": id, "name": str(entry.get("name", id)), "title": str(entry.get("title", "")),
			"text": str(entry.get("text", "")), "goal": str(entry.get("goal", "")),
			"count": int(entry.get("count", 0)), "location": str(entry.get("location", "")),
			"rarity": rarity, "stat": str(entry.get("stat", "")),
			"reward": StringName(str(entry.get("reward", ""))),
		}
		if not achievement.goal in GOALS:
			errors.append("achievements.json: '%s' has unknown goal '%s'." % [id, achievement.goal])
		if achievement.goal == "stat" and not achievement.stat in STATS:
			errors.append("achievements.json: '%s' has unknown stat '%s'." % [id, achievement.stat])
		if achievement.goal == "rarity" and rarity < 0:
			errors.append("achievements.json: '%s' has an unknown rarity." % id)
		if not achievement.goal in ["fish_in", "fish_all"] and achievement.count < 1:
			errors.append("achievements.json: '%s' needs a count." % id)
		if achievement.title.is_empty():
			errors.append("achievements.json: '%s' has no title." % id)
		list.all.append(achievement)
		list._by_id[id] = achievement
	return list


## The achievement with this id, or {} if there is none.
func get_one(id: String) -> Dictionary:
	return _by_id.get(id, {})


## The title an achievement earns ("" for an unknown id).
func title_of(id: String) -> String:
	return str(get_one(id).get("title", ""))
