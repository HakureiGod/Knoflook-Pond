class_name DayNightCycle
extends Node3D
## Owns a location's sky, sun and lighting, and changes them with the time of day.
##
## Set `time_of_day` (hours, 0 to 24) and everything follows: sun position and colour, sky,
## ambient light and fog blend between the keyframes below. At night the same light becomes a
## dim, bluish moon. Lighting rules for the Compatibility renderer: docs/decisions/0004.
## Set `weather` and the sky greys, the light dims and the haze thickens over a few seconds.

## Keyframes: [hour, value]. Values blend smoothly between neighbouring hours and wrap at midnight.
const SUN_COLOR := [
	[0.0, Color("8fa6d8")], [5.0, Color("8fa6d8")], [6.0, Color("ff9b6b")], [7.5, Color("ffd2a6")],
	[10.0, Color("fff1dc")], [16.5, Color("ffe7c4")], [18.5, Color("ff9a5c")], [19.6, Color("ff7a52")],
	[20.5, Color("8fa6d8")],
]
const SUN_ENERGY := [
	[0.0, 0.22], [5.2, 0.22], [5.8, 0.05], [6.4, 0.5], [8.0, 0.8], [10.0, 0.9], [16.5, 0.9],
	[18.5, 0.65], [19.6, 0.4], [20.2, 0.05], [20.8, 0.22],
]
const AMBIENT_COLOR := [
	[0.0, Color("34477a")], [5.0, Color("3d4b7c")], [6.2, Color("a08a9e")], [8.0, Color("a8bccc")],
	[17.0, Color("a8bccc")], [19.0, Color("c08e7e")], [20.5, Color("4a4f86")],
]
const AMBIENT_ENERGY := [
	[0.0, 0.3], [5.0, 0.3], [6.5, 0.38], [8.0, 0.25], [17.0, 0.25], [19.3, 0.38], [20.5, 0.3],
]
const SKY_TOP := [
	[0.0, Color("0b1430")], [5.0, Color("172350")], [6.5, Color("4b5a8c")], [8.5, Color("5b84c2")],
	[17.0, Color("5b84c2")], [19.0, Color("44508a")], [20.5, Color("16204a")],
]
const SKY_HORIZON := [
	[0.0, Color("1b2a4e")], [5.0, Color("2e3a66")], [6.2, Color("f2a070")], [8.0, Color("cfe0e6")],
	[17.0, Color("cfe0e6")], [18.8, Color("f0a462")], [19.6, Color("e87a50")], [20.5, Color("2a3560")],
]
const GROUND_COLOR := [
	[0.0, Color("141a2a")], [6.5, Color("6a6a5a")], [8.0, Color("b8c7a4")], [17.0, Color("b8c7a4")],
	[19.2, Color("a07858")], [20.5, Color("1e2438")],
]
const FOG_DENSITY := [
	[0.0, 0.006], [5.5, 0.008], [7.5, 0.004], [18.0, 0.004], [20.5, 0.006],
]

## How far the flat sky colour sits from the top colour towards the horizon colour.
const FLAT_SKY_HORIZON_SHARE := 0.25

## Toon lighting, tuned so a sunlit surface shows its own colour (the Knoflook Idle tiles come out
## as drawn) and the shade is a cool tone of about 70%. The shade is the ambient light alone. In
## the Compatibility renderer the sun adds on top in screen colours, not light values, so a little
## sun goes a long way: hence the small sun share.
const AMBIENT_SCALE := 3.6
const SUN_SCALE := 0.12

## How each weather looks: [cloud cover 0-1 (grey sky, dimmer sun), haze 0-1 (thicker fog)].
const WEATHER_LOOK := {
	&"clear": [0.0, 0.0], &"cloudy": [0.55, 0.1], &"rain": [0.9, 0.35], &"fog": [0.35, 1.0],
}
## Seconds a change of weather takes to blend in.
const WEATHER_BLEND_SECONDS := 8.0

## The weather to show (clear, cloudy, rain or fog). Changes blend in; see snap_weather().
var weather: StringName = &"clear"
var _cloud := 0.0
var _haze := 0.0

## Hours since midnight. Usually set by the game world's clock every frame.
@export_range(0.0, 24.0) var time_of_day := 9.0:
	set(value):
		time_of_day = fposmod(value, 24.0)
		if is_node_ready():
			_apply()

@onready var _world_environment: WorldEnvironment = $WorldEnvironment
@onready var _sun: DirectionalLight3D = $Sun

var _environment := Environment.new()
var _sky_material := ProceduralSkyMaterial.new()


func _ready() -> void:
	var sky := Sky.new()
	sky.sky_material = _sky_material
	_sky_material.sun_angle_max = 20.0
	# For now the sky is one flat colour (it still follows the time of day and the weather).
	_environment.background_mode = Environment.BG_COLOR
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_sky_contribution = 0.0  # the shade tone is the ambient colour alone
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	# Linear: flat colours come out as they are set (and the outline pass, which reads the finished
	# picture, passes them through unchanged).
	_environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_environment.fog_enabled = true
	_environment.fog_sky_affect = 0.3
	_world_environment.environment = _environment
	_apply()


func _process(delta: float) -> void:
	var look: Array = WEATHER_LOOK.get(weather, WEATHER_LOOK[&"clear"])
	var step := delta / WEATHER_BLEND_SECONDS
	var cloud := move_toward(_cloud, look[0], step)
	var haze := move_toward(_haze, look[1], step)
	if cloud != _cloud or haze != _haze:
		_cloud = cloud
		_haze = haze
		_apply()


## Shows the current weather at once (when a location loads, there is nothing to blend from).
func snap_weather() -> void:
	var look: Array = WEATHER_LOOK.get(weather, WEATHER_LOOK[&"clear"])
	_cloud = look[0]
	_haze = look[1]
	if is_node_ready():
		_apply()


func _apply() -> void:
	var t := time_of_day
	_sun.light_color = _sample(SUN_COLOR, t)
	_sun.light_energy = _sample(SUN_ENERGY, t) * SUN_SCALE
	_sun.global_basis = Basis.looking_at(-_light_direction_towards_sky(t))

	var horizon: Color = _sample(SKY_HORIZON, t)
	var ground: Color = _sample(GROUND_COLOR, t)
	_sky_material.sky_top_color = _sample(SKY_TOP, t)
	_sky_material.sky_horizon_color = horizon
	_sky_material.ground_horizon_color = ground
	_sky_material.ground_bottom_color = ground.darkened(0.5)
	_environment.ambient_light_color = _sample(AMBIENT_COLOR, t)
	_environment.ambient_light_energy = _sample(AMBIENT_ENERGY, t) * AMBIENT_SCALE
	_environment.fog_light_color = horizon.lerp(ground, 0.25)
	_environment.fog_density = _sample(FOG_DENSITY, t)
	_apply_weather()
	_apply_flat_sky()


## The flat sky: one colour between the sky's top and horizon colours, and the fog fades into
## that same colour so distant hills melt into the sky.
func _apply_flat_sky() -> void:
	var flat := _sky_material.sky_top_color.lerp(_sky_material.sky_horizon_color, FLAT_SKY_HORIZON_SHARE)
	_environment.background_color = flat
	_environment.fog_light_color = flat.lerp(_environment.fog_light_color, _haze)


## Greys the sky, dims the sun and thickens the fog for clouds, rain and fog.
func _apply_weather() -> void:
	if _cloud <= 0.0 and _haze <= 0.0:
		return
	_sun.light_energy *= 1.0 - 0.85 * _cloud
	_sky_material.sky_top_color = _overcast(_sky_material.sky_top_color, _cloud)
	_sky_material.sky_horizon_color = _overcast(_sky_material.sky_horizon_color, _cloud)
	_environment.ambient_light_color = _overcast(_environment.ambient_light_color, _cloud)
	var grey := maxf(_cloud, _haze)
	_environment.fog_light_color = _overcast(_environment.fog_light_color, grey).lightened(0.1 * _haze)
	_environment.fog_density += 0.045 * _haze + 0.004 * _cloud


## A colour turned towards grey of the same brightness, and a little darker, by `amount`.
static func _overcast(color: Color, amount: float) -> Color:
	var light := color.get_luminance()
	return color.lerp(Color(light, light, light * 1.05), amount * 0.75).darkened(amount * 0.25)


## Direction from the ground towards the light in the sky: the sun by day, the moon by night.
## Both rise in the east and set in the west, leaning a little south, and never go fully flat
## (very low light makes long, flickering shadows).
func _light_direction_towards_sky(t: float) -> Vector3:
	var is_day := t >= 6.0 and t < 18.0
	var start_hour := 6.0 if is_day else 18.0
	var arc := fposmod(t - start_hour, 24.0) / 12.0 * PI
	var height: float = maxf(sin(arc), 0.12)
	return Vector3(cos(arc), height, 0.45).normalized()


## Blends between the keyframes around hour `t`, wrapping around midnight.
static func _sample(keys: Array, t: float) -> Variant:
	# The last keyframe at or before t; if there is none, the previous day's last keyframe.
	var index := keys.size() - 1
	for k: int in keys.size():
		if keys[k][0] <= t:
			index = k
	var a: Array = keys[index]
	var b: Array = keys[(index + 1) % keys.size()]
	var start: float = a[0]
	var end: float = b[0]
	var hour := t
	if end <= start:
		end += 24.0  # the blend runs past midnight
	if hour < start:
		hour += 24.0  # t is after midnight, before the first keyframe
	var weight := smoothstep(0.0, 1.0, (hour - start) / maxf(end - start, 0.0001))
	if a[1] is Color:
		return (a[1] as Color).lerp(b[1], weight)
	return lerpf(a[1], b[1], weight)
