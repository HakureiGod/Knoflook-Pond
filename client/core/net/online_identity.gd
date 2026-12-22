class_name OnlineIdentity
extends RefCounted
## Who this player is online, kept in user://online.json: their name, the last server address, and
## a guest key. The guest key is a random secret made once on this device; the server knows the
## player by it, so keep it private (it works like a password, without an account).

const PATH := "user://online.json"
const DEFAULT_SERVER := "ws://localhost:2567"
const DEFAULT_PORT := 2567
const ONLINE_CONFIG := "res://data/online.json"

var player_name := ""
var server := default_server()
var guest_key := ""
## The location the player was last in online (where "Play online" joins next time).
var last_location := "forest_pond"
## The character this device played before it took over another one with a code, to go back to:
## {name, guest_key, last_location}, or {}.
var previous := {}


## Plays as another character from now on (from a move code). The one this device had is kept in
## `previous`.
func take_over(new_name: String, new_key: String, location: String) -> void:
	if new_key == guest_key:
		return  # already this one
	if not player_name.is_empty():  # never played online here: nothing worth keeping
		previous = {"name": player_name, "guest_key": guest_key, "last_location": last_location}
	player_name = new_name
	guest_key = new_key
	last_location = location


## Swaps back to the character from before; the current one takes its place in `previous`.
func swap_back() -> void:
	if not previous.is_empty():
		take_over(str(previous.name), str(previous.guest_key), str(previous.last_location))


## The secure public address of the shared server, from res://data/online.json (written by
## "Host online.bat"). Empty until someone hosts one.
static func public_server() -> String:
	if not FileAccess.file_exists(ONLINE_CONFIG):
		return ""
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(ONLINE_CONFIG))
	if data is Dictionary:
		return normalize_address(str(data.get("public_server", "")))
	return ""


## True in the web version when the page itself came over https (GitHub Pages). Browsers then
## only allow secure (wss://) servers.
static func page_is_secure() -> bool:
	if not OS.has_feature("web"):
		return false
	return str(JavaScriptBridge.eval("location.protocol", true)) == "https:"


## Where to look for the server the first time: on GitHub Pages the public server; in the web
## version opened through "Play on phone.bat" the PC the page came from; otherwise this PC.
static func default_server() -> String:
	if page_is_secure():
		return public_server()
	if OS.has_feature("web"):
		var host := str(JavaScriptBridge.eval("location.hostname", true))
		if not host.is_empty() and host != "null":
			return "ws://%s:%d" % [host, DEFAULT_PORT]
	return DEFAULT_SERVER


## Turns what a player typed into a full server address. A full address (ws://, wss://) stays as
## it is; http(s):// becomes ws(s)://. Without a scheme, a name like "pond.example.ts.net" is a
## public server (wss://), while an IP address or "localhost" is a home server (ws://, port 2567).
static func normalize_address(text: String) -> String:
	var address := text.strip_edges()
	while address.ends_with("/"):
		address = address.left(-1)
	if address.is_empty():
		return ""
	if address.begins_with("ws://") or address.begins_with("wss://"):
		return address
	if address.begins_with("https://"):
		return "wss://" + address.substr(8)
	if address.begins_with("http://"):
		return "ws://" + address.substr(7)
	var host := address.get_slice("/", 0)
	var has_port := host.contains(":")
	var bare_host := host.get_slice(":", 0)
	var is_home := bare_host == "localhost" or bare_host.is_valid_ip_address() or not bare_host.contains(".")
	if is_home:
		return "ws://" + address if has_port else "ws://%s:%d" % [address, DEFAULT_PORT]
	return "wss://" + address


## Why this address can't work here, or "" if it can.
static func address_problem(address: String, secure_page: bool) -> String:
	if address.is_empty():
		return "Type the server address (for example knoflook.example.ts.net, or localhost on this PC)."
	if secure_page and address.begins_with("ws://"):
		return "This web page is secure, so it can only reach a secure server (wss://...)."
	return ""


static func load_or_create() -> OnlineIdentity:
	var identity := OnlineIdentity.new()
	if FileAccess.file_exists(PATH):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if data is Dictionary:
			identity.player_name = str(data.get("name", ""))
			identity.server = str(data.get("server", default_server()))
			identity.guest_key = str(data.get("guest_key", ""))
			identity.last_location = str(data.get("last_location", "forest_pond"))
			var before: Variant = data.get("previous")
			if before is Dictionary and str(before.get("guest_key", "")).length() >= 16:
				identity.previous = {"name": str(before.get("name", "")), "guest_key": str(before.guest_key),
					"last_location": str(before.get("last_location", "forest_pond"))}
	# A home address saved earlier can't work from the secure web page: start from the public one.
	if address_problem(identity.server, page_is_secure()) != "":
		identity.server = default_server()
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
		"last_location": last_location, "previous": previous}, "\t"))


## Remembers where the player is online, for the next "Play online".
static func remember_location(location_id: StringName) -> void:
	var identity := load_or_create()
	identity.last_location = String(location_id)
	identity.save()
