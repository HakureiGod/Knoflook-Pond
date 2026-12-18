class_name WeatherRules
extends RefCounted
## Which weather it is, in pure functions. The same seed and world time always give the same
## weather, here and on the server (server/src/rules/weatherRules.ts, checked by the shared rule
## vectors). Offline the game picks a seed when it starts; online the server's weather is used.

const UINT32_MASK := 0xFFFFFFFF
const SPELL_MIX := 2654435761  # spreads neighbouring spells apart (Knuth's multiplier)


## The weather at `world_hours` (in-game hours since the clock started, never wrapping at
## midnight) for this seed.
static func weather_at(seed: int, world_hours: float, settings: WeatherSettings) -> StringName:
	var spell := maxi(floori(world_hours / settings.spell_hours), 0)
	return weather_for_spell(seed, spell, settings)


## The weather of spell number `spell` (0, 1, 2, ...) for this seed.
static func weather_for_spell(seed: int, spell: int, settings: WeatherSettings) -> StringName:
	if settings.states.is_empty():
		return &"clear"
	var x := _mix(((seed & UINT32_MASK) ^ _mul32(spell & UINT32_MASK, SPELL_MIX)) & UINT32_MASK)
	var total := 0.0
	for state: Dictionary in settings.states:
		total += state.weight
	var pick := x / 4294967296.0 * total
	for state: Dictionary in settings.states:
		pick -= state.weight
		if pick < 0.0:
			return state.id
	return settings.states[-1].id


## A 32-bit hash that scrambles every bit ("lowbias32"), so neighbouring spells are unrelated.
static func _mix(value: int) -> int:
	var x := value & UINT32_MASK
	x ^= x >> 16
	x = _mul32(x, 0x7feb352d)
	x ^= x >> 15
	x = _mul32(x, 0x846ca68b)
	x ^= x >> 16
	return x


## The low 32 bits of a × b (both 0 to 2^32-1), in two halves so nothing overflows.
static func _mul32(a: int, b: int) -> int:
	var low := a * (b & 0xFFFF)
	var high := ((a * (b >> 16)) & 0xFFFF) << 16
	return (low + high) & UINT32_MASK


static func is_raining(weather: StringName) -> bool:
	return weather == &"rain"
