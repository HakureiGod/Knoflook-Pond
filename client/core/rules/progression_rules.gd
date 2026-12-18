class_name ProgressionRules
extends RefCounted
## XP and levels, in pure functions with whole numbers only (the server will mirror these, and
## whole-number steps give exactly the same answers in GDScript and TypeScript).
##
## A level is never stored: it is always worked out from the player's total XP.


## XP for landing one fish: its rarity's base XP, plus up to `xp_size_bonus` (a share, e.g. 0.5)
## extra for a fish at the top of its species' weight range.
static func catch_xp(fish_def: FishDef, weight_kg: float, settings: FishingSettings) -> int:
	var span := fish_def.weight_kg_max - fish_def.weight_kg_min
	var size_share := 0.0 if span <= 0.0 else clampf((weight_kg - fish_def.weight_kg_min) / span, 0.0, 1.0)
	var base := settings.xp_per_rarity[fish_def.rarity]
	return base + roundi(base * settings.xp_size_bonus * size_share)


## XP needed to go from `level` to the next one.
static func xp_to_next(level: int, settings: FishingSettings) -> int:
	return settings.level_base_xp + settings.level_step_xp * (level - 1)


## The level, XP into that level, and XP needed for the next, for a total amount of XP.
## At the maximum level, `needed` is 0.
static func level_info(total_xp: int, settings: FishingSettings) -> Dictionary:
	var level := 1
	var remaining := maxi(total_xp, 0)
	while level < settings.max_level:
		var needed := xp_to_next(level, settings)
		if remaining < needed:
			return {"level": level, "into": remaining, "needed": needed}
		remaining -= needed
		level += 1
	return {"level": settings.max_level, "into": 0, "needed": 0}


static func level_for(total_xp: int, settings: FishingSettings) -> int:
	return level_info(total_xp, settings).level
