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
