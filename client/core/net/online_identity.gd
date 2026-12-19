class_name OnlineIdentity
extends RefCounted
## Who this player is online, kept in user://online.json: their name, the last server address, and
## a guest key. The guest key is a random secret made once on this device; the server knows the
## player by it, so keep it private (it works like a password, without an account).

const PATH := "user://online.json"
const DEFAULT_SERVER := "ws://localhost:2567"

var player_name := ""
var server := default_server()
var guest_key := ""
## The location the player was last in online (where "Play online" joins next time).
var last_location := "forest_pond"


## Where to look for the server the first time: in the web version, the PC the page came from
## (so a phone opened through "Play on phone.bat" finds the server by itself); otherwise this PC.
static func default_server() -> String:
	if OS.has_feature("web"):
		var host := str(JavaScriptBridge.eval("location.hostname", true))
		if not host.is_empty() and host != "null":
			return "ws://%s:2567" % host
	return DEFAULT_SERVER


static func load_or_create() -> OnlineIdentity:
	var identity := OnlineIdentity.new()
	if FileAccess.file_exists(PATH):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if data is Dictionary:
			identity.player_name = str(data.get("name", ""))
			identity.server = str(data.get("server", default_server()))
			identity.guest_key = str(data.get("guest_key", ""))
			identity.last_location = str(data.get("last_location", "forest_pond"))
	if identity.guest_key.length() < 16:
		identity.guest_key = Crypto.new().generate_random_bytes(24).hex_encode()
		identity.save()
	return identity


func save() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		push_warning("OnlineIdentity: can't write %s." % PATH)
		return
	file.store_string(JSON.stringify({"name": player_name, "server": server, "guest_key": guest_key,
		"last_location": last_location}, "\t"))


## Remembers where the player is online, for the next "Play online".
static func remember_location(location_id: StringName) -> void:
	var identity := load_or_create()
	identity.last_location = String(location_id)
	identity.save()
