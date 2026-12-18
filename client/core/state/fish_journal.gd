class_name FishJournal
extends RefCounted
## Every kind of fish the player has caught: how many, the heaviest, and when the first one was
## caught. The authority records catches (online the server keeps it; see the `journal` field of
## `progress`). Fish let go because the bag was full still count: they were caught.

## Flags returned by record().
const NEW_SPECIES := 1
const NEW_RECORD := 2

## fish id -> {count: int, heaviest_kg: float, first_at: int (unix seconds)}
var entries: Dictionary = {}


## Records one catch; returns NEW_SPECIES for the first of its kind, NEW_RECORD for a heavier one
## than before (never both).
func record(fish_id: StringName, weight_kg: float, at: int) -> int:
	if not entries.has(fish_id):
		entries[fish_id] = {"count": 1, "heaviest_kg": weight_kg, "first_at": at}
		return NEW_SPECIES
	var entry: Dictionary = entries[fish_id]
	entry.count = int(entry.count) + 1
	if weight_kg > float(entry.heaviest_kg):
		entry.heaviest_kg = weight_kg
		return NEW_RECORD
	return 0


func has_caught(fish_id: StringName) -> bool:
	return entries.has(fish_id)


## The entry for a fish, or {} if never caught.
func entry(fish_id: StringName) -> Dictionary:
	return entries.get(fish_id, {})


## How many kinds have been caught.
func found_count() -> int:
	return entries.size()


## Starts a journal from the fish in a bag (for saves from before the journal existed).
func fill_from(inventory: Inventory) -> void:
	for fish: CaughtFish in inventory.all_fish():
		record(fish.fish_id, fish.weight_kg, fish.caught_at)


func to_dict() -> Dictionary:
	var result := {}
	for id: StringName in entries:
		var entry: Dictionary = entries[id]
		result[String(id)] = {"count": entry.count, "heaviest_kg": entry.heaviest_kg, "first_at": entry.first_at}
	return result


## Reads a journal back; broken entries are skipped.
static func from_dict(data: Variant) -> FishJournal:
	var journal := FishJournal.new()
	if not data is Dictionary:
		return journal
	for id: Variant in data:
		var value: Variant = data[id]
		if not value is Dictionary or int(value.get("count", 0)) < 1 or float(value.get("heaviest_kg", 0)) <= 0.0:
			continue
		journal.entries[StringName(str(id))] = {"count": int(value.count), "heaviest_kg": float(value.heaviest_kg),
			"first_at": maxi(int(value.get("first_at", 0)), 0)}
	return journal
