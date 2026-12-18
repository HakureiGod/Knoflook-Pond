class_name CatchResult
extends RefCounted
## The authority's decision about one catch.

var landed: bool
var fish_id: StringName
var weight_kg: float
var xp_gained: int
## The new level if this catch caused a level-up, otherwise 0.
var new_level := 0
## The fish as it went into the bag (null if not landed or the bag was full).
var caught_fish: CaughtFish
## Landed, but released because the bag was full.
var released_bag_full := false
## The first fish of its kind (it just went into the journal).
var new_species := false
## Heavier than any of its kind caught before.
var new_record := false
