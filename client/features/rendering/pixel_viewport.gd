class_name PixelViewport
extends SubViewportContainer
## Renders a 3D world at a low internal resolution and scales it up with crisp, square pixels.
##
## Put the 3D world inside with add_world(). Keep UI outside this node, so text stays sharp.
## The internal size is the screen size divided by pixel_scale (e.g. 1280x720 / 2 = 640x360).

const MIN_SCALE := 1
const MAX_SCALE := 4

## How many screen pixels one game pixel covers (in the 1280x720 base layout).
@export_range(MIN_SCALE, MAX_SCALE) var pixel_scale: int = 2:
	set(value):
		pixel_scale = clampi(value, MIN_SCALE, MAX_SCALE)
		stretch_shrink = pixel_scale

@onready var _viewport: SubViewport = $SubViewport


func _ready() -> void:
	stretch = true
	stretch_shrink = pixel_scale
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## Adds a 3D world (or any node) to be rendered through the low-resolution viewport.
func add_world(world: Node) -> void:
	_viewport.add_child(world)


## The resolution the 3D world is actually rendered at.
func internal_size() -> Vector2i:
	return _viewport.size


## Steps through pixel scales 1, 2, 3, 4 and back to 1.
func cycle_pixel_scale() -> void:
	pixel_scale = pixel_scale % MAX_SCALE + 1
