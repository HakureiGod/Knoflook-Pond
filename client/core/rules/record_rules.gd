class_name RecordRules
extends RefCounted
## The record board: who holds the record for each kind of fish, and the top players for kinds found,
## best stone skip and fish caught. The same as the server's recordRules.ts (checked by the shared
## rule vectors). Offline the board holds just this player.

## Players shown per list.
const TOP := 10

## The board for `entries` (one per player: {name, best_skips, journal}, journal as in
## FishJournal.to_dict()). `fish_order`: the fish ids in the order the board lists them. `me`: the
## index of the player who asked, or -1. Ties go to the name that sorts first.
## Returns {fish: [{fish, kg, name, mine}], kinds/skips/caught: [{name, value, mine}],
##          players: int, me: {kinds/skips/caught: {rank, value}, fish_records: int}}
## A rank of 0 means "not on the board yet" (nothing found, skipped or caught).
static func board(entries: Array, fish_order: Array, me: int) -> Dictionary:
	var kinds: Array = []
	var skips: Array = []
	var caught: Array = []
	for i: int in entries.size():
		var entry: Dictionary = entries[i]
		var journal := _journal_of(entry)
		var total := 0
		for id: Variant in journal:
			total += int(journal[id].get("count", 0))
		var player_name := str(entry.get("name", ""))
		kinds.append({"name": player_name, "value": journal.size(), "index": i})
		skips.append({"name": player_name, "value": maxi(int(entry.get("best_skips", 0)), 0), "index": i})
		caught.append({"name": player_name, "value": total, "index": i})
	var fish: Array = []
	var my_records := 0
	for fish_id: Variant in fish_order:
		var id := str(fish_id)
		var best := -1
		var best_kg := 0.0
		var best_name := ""
		for i: int in entries.size():
			var journal := _journal_of(entries[i])
			if not journal.has(id):
				continue
			var kg := float(journal[id].get("heaviest_kg", 0.0))
			var player_name := str(entries[i].get("name", ""))
			if kg <= 0.0:
				continue
			if best == -1 or kg > best_kg or (kg == best_kg and player_name < best_name):
				best = i
				best_kg = kg
				best_name = player_name
		if best != -1:
			fish.append({"fish": id, "kg": best_kg, "name": best_name, "mine": best == me})
			if best == me:
				my_records += 1
	var result := {"fish": fish, "kinds": _top(kinds, me), "skips": _top(skips, me), "caught": _top(caught, me),
		"players": entries.size(), "me": {}}
	if me >= 0 and me < entries.size():
		result.me = {"kinds": _rank(kinds, me), "skips": _rank(skips, me), "caught": _rank(caught, me),
			"fish_records": my_records}
	return result


static func _journal_of(entry: Variant) -> Dictionary:
	if entry is Dictionary and entry.get("journal") is Dictionary:
		return entry.journal
	return {}


## Highest value first; equal values by name, then by who came first in the list.
static func _before(a: Dictionary, b: Dictionary) -> bool:
	if int(a.value) != int(b.value):
		return int(a.value) > int(b.value)
	if str(a.name) != str(b.name):
		return str(a.name) < str(b.name)
	return int(a.index) < int(b.index)


static func _top(rows: Array, me: int) -> Array:
	var shown: Array = rows.filter(func(row: Dictionary) -> bool: return int(row.value) > 0)
	shown.sort_custom(_before)
	var result: Array = []
	for row: Dictionary in shown.slice(0, TOP):
		result.append({"name": row.name, "value": row.value, "mine": int(row.index) == me})
	return result


## Place on the board: 1 + how many have more (equal values share a place); 0 with nothing yet.
static func _rank(rows: Array, me: int) -> Dictionary:
	var value := int(rows[me].value)
	if value <= 0:
		return {"rank": 0, "value": 0}
	var ahead := 0
	for row: Dictionary in rows:
		if int(row.value) > value:
			ahead += 1
	return {"rank": ahead + 1, "value": value}
