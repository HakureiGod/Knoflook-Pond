class_name Fullscreen
extends RefCounted
## Switching full screen on and off (the Full screen buttons and F11). In a phone's browser this
## hides the address bar and system bars; browsers only allow it right after a tap or key press,
## so call toggle() from a button or key handler.


static func is_on() -> bool:
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


static func toggle() -> void:
	if is_on():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		enter()


static func enter() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	lock_landscape()


## Keeps a phone sideways. The Android app is always landscape (project setting); a browser only
## allows the lock in full screen, so the web version asks for it each time full screen starts.
static func lock_landscape() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("""setTimeout(() => { try { screen.orientation.lock('landscape').catch(() => {}); } catch (e) {} }, 300);""", true)


## True when the screen is taller than wide (a phone held upright).
static func is_portrait() -> bool:
	var window := DisplayServer.window_get_size()
	return window.y > window.x


## True where a Full screen button belongs on the game screen: the web version and touch devices
## (on a PC there's F11 and the button in Settings).
static func wants_button() -> bool:
	return OS.has_feature("web") or DisplayServer.is_touchscreen_available()


## The text for a button that toggles it.
static func button_text() -> String:
	return "Exit full screen" if is_on() else "Full screen"
