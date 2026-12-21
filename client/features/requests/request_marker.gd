class_name RequestMarker
extends Label3D
## The "!" floating above a stall whose request isn't filled today: white while it's open, gold
## when the player has the fish in their bag. Gone once it's done. GameWorld adds one per stall.

const COLOR_OPEN := Color("f2ede0")
const COLOR_READY := Color("ffd166")
const HEIGHT := 2.95

var keeper_id := ""
var _time := 0.0


func _ready() -> void:
	name = "RequestMarker"
	text = "!"
	font_size = 160
	pixel_size = 0.005
	outline_size = 36
	outline_modulate = Color("2a1d0e")
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	shaded = false
	position = Vector3(0.0, HEIGHT, 0.0)
	var authority := GameSession.authority
	authority.inventory_changed.connect(refresh)
	authority.requests_changed.connect(refresh)
	refresh()


func refresh() -> void:
	var authority := GameSession.authority
	visible = not authority.request_of(keeper_id).is_empty() and not authority.is_request_done(keeper_id)
	modulate = COLOR_READY if authority.is_request_ready(keeper_id) else COLOR_OPEN


func _process(delta: float) -> void:
	_time += delta
	position.y = HEIGHT + 0.08 * sin(_time * 2.5)
