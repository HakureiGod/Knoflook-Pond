extends Node
## What the "Test map" button in the Pond Maps editor runs: the normal game, but starting in the map
## being made (even if the game doesn't know it yet). Nothing you do here is saved.

const NOTE_PATH := "user://test_map.json"
const TEST_ID := &"test_map"


func _ready() -> void:
	var note: Variant = JSON.parse_string(FileAccess.get_file_as_string(NOTE_PATH)) if FileAccess.file_exists(NOTE_PATH) else null
	var scene := str(note.get("scene", "")) if note is Dictionary else ""
	if not ResourceLoader.exists(scene):
		push_error("Test map: there's no map to test. Use the Test map button in the Pond Maps panel.")
		get_tree().quit(1)
		return
	GameSession.saving = false
	ContentDB.add_test_location(TEST_ID, str(note.get("name", "Test map")), scene)
	var player := GameSession.authority.player
	player.location_id = TEST_ID
	if player.appearance == null:
		player.appearance = ContentDB.character_options().suggested(&"fox")
	get_tree().change_scene_to_file.call_deferred("res://features/world/game_world.tscn")
