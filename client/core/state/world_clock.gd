class_name WorldClock
extends RefCounted
## The in-game time of day. Offline it runs on this device; online, the server will set it so
## everyone in a location sees the same sky.

## Real seconds in one full in-game day (24 minutes).
const DEFAULT_DAY_LENGTH := 24.0 * 60.0

## Hours since midnight, 0.0 to < 24.0 (e.g. 13.5 is 13:30).
var time_of_day := 9.0
var day_length_seconds := DEFAULT_DAY_LENGTH
## In-game hours since this clock started, counting on past midnight (weather uses it offline).
var total_hours := 0.0


## Moves time forward by `real_seconds` (multiplied by `speed`, e.g. for fast-forward).
func advance(real_seconds: float, speed: float = 1.0) -> void:
	var hours := real_seconds * speed * 24.0 / day_length_seconds
	time_of_day = fposmod(time_of_day + hours, 24.0)
	total_hours += hours


## The time as "HH:MM".
func formatted() -> String:
	var minutes_total := int(time_of_day * 60.0)
	return "%02d:%02d" % [minutes_total / 60, minutes_total % 60]


func is_night() -> bool:
	return time_of_day < 5.5 or time_of_day >= 20.5
