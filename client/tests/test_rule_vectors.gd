extends TestCase
## Checks that tests/vectors/rule_vectors.json still matches the game's rules. The server tests read
## the same file, so a rule changed on one side only shows up as a failing test.


func test_saved_vectors_match_the_game() -> void:
	check(FileAccess.file_exists(RuleVectors.PATH), "the vectors file exists (run tests/tools/export_rule_vectors.gd)")
	var saved := FileAccess.get_file_as_string(RuleVectors.PATH).replace("\r\n", "\n")
	var fresh := RuleVectors.build_text()
	check(saved == fresh, "rule_vectors.json is out of date: rebuild it with tests/tools/export_rule_vectors.gd, then check the server's rules")
