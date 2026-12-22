extends TestCase
## Tests for reading server addresses (OnlineIdentity.normalize_address and address_problem).


func test_full_addresses_stay() -> void:
	check_equal(OnlineIdentity.normalize_address("ws://localhost:2567"), "ws://localhost:2567", "ws stays")
	check_equal(OnlineIdentity.normalize_address(" wss://pond.example.ts.net/ "), "wss://pond.example.ts.net", "wss stays, trimmed")


func test_web_schemes_become_socket_schemes() -> void:
	check_equal(OnlineIdentity.normalize_address("https://pond.example.ts.net"), "wss://pond.example.ts.net", "https to wss")
	check_equal(OnlineIdentity.normalize_address("http://192.168.1.5:2567"), "ws://192.168.1.5:2567", "http to ws")


func test_names_without_scheme_are_public() -> void:
	check_equal(OnlineIdentity.normalize_address("pond.example.ts.net"), "wss://pond.example.ts.net", "a domain is secure")


func test_home_addresses_get_the_port() -> void:
	check_equal(OnlineIdentity.normalize_address("192.168.1.5"), "ws://192.168.1.5:2567", "an IP gets ws and the port")
	check_equal(OnlineIdentity.normalize_address("localhost"), "ws://localhost:2567", "localhost too")
	check_equal(OnlineIdentity.normalize_address("192.168.1.5:3000"), "ws://192.168.1.5:3000", "a typed port stays")
	check_equal(OnlineIdentity.normalize_address("shiro-pc"), "ws://shiro-pc:2567", "a PC name is a home server")


func test_problems() -> void:
	check(OnlineIdentity.address_problem("", false) != "", "empty is a problem")
	check(OnlineIdentity.address_problem("ws://192.168.1.5:2567", true) != "", "ws from a secure page")
	check_equal(OnlineIdentity.address_problem("wss://pond.example.ts.net", true), "", "wss from a secure page is fine")
	check_equal(OnlineIdentity.address_problem("ws://localhost:2567", false), "", "ws from the PC is fine")


func test_public_server_file_is_valid() -> void:
	check(FileAccess.file_exists(OnlineIdentity.ONLINE_CONFIG), "data/online.json exists")
	var address := OnlineIdentity.public_server()
	check(address.is_empty() or address.begins_with("wss://"), "the public server is empty or secure")


func test_taking_over_a_character_keeps_the_old_one() -> void:
	var identity := OnlineIdentity.new()
	identity.player_name = "Old Pike"
	identity.guest_key = "old-key-0123456789"
	identity.take_over("New Carp", "new-key-0123456789", "quiet_lake")
	check_equal([identity.player_name, identity.guest_key, identity.last_location], ["New Carp", "new-key-0123456789", "quiet_lake"], "the new one")
	identity.take_over("New Carp", "new-key-0123456789", "quiet_lake")
	check_equal(identity.previous.name, "Old Pike", "the same code twice doesn't lose the old one")
	identity.swap_back()
	check_equal([identity.player_name, identity.guest_key], ["Old Pike", "old-key-0123456789"], "back again")
	check_equal(identity.previous.name, "New Carp", "and the other is kept")
	var fresh := OnlineIdentity.new()
	fresh.take_over("New Carp", "new-key-0123456789", "quiet_lake")
	check(fresh.previous.is_empty(), "a device that never played online has nothing to keep")
