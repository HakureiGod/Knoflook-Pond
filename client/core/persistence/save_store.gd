class_name SaveStore
extends RefCounted
## Reads and writes the offline save file (player data as readable JSON in user://).
##
## File layout: one header line with a checksum, then the JSON:
##     knoflook-pond-save v1 sha256=<checksum of everything below>
##     { "save_version": 1, "saved_at": ..., "player": { ... } }
## Writing goes to a temporary file first, then replaces the save; the previous save is kept as
## a backup (.bak). Loading falls back to the backup if the save is missing, damaged or edited.
## A damaged save is moved aside (.broken), never silently deleted.

const DEFAULT_PATH := "user://save.json"
const SAVE_VERSION := 1
const MAGIC := "knoflook-pond-save"

var path: String
## What happened during the last load(), for logs and tests (e.g. "loaded backup").
var last_load_note := ""


func _init(save_path: String = DEFAULT_PATH) -> void:
	path = save_path


## Saves the player data. Returns OK or an error code.
func save(player_data: Dictionary) -> Error:
	var payload := {"save_version": SAVE_VERSION, "saved_at": int(Time.get_unix_time_from_system()),
		"player": player_data}
	var text := JSON.stringify(payload, "\t")
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string("%s v%d sha256=%s\n%s" % [MAGIC, SAVE_VERSION, text.sha256_text(), text])
	file.close()
	if FileAccess.file_exists(path):
		_remove(path + ".bak")
		var backup_error := DirAccess.rename_absolute(path, path + ".bak")
		if backup_error != OK:
			return backup_error
	return DirAccess.rename_absolute(temp_path, path)


## Loads the player data: from the save, else from the backup, else {} (a fresh start).
func load_player() -> Dictionary:
	var main: Variant = _read(path)
	if main is Dictionary:
		last_load_note = "loaded save"
		return main
	var backup: Variant = _read(path + ".bak")
	if FileAccess.file_exists(path):
		# The save exists but is unusable: keep it aside for inspection instead of overwriting it.
		_remove(path + ".broken")
		DirAccess.rename_absolute(path, path + ".broken")
	if backup is Dictionary:
		last_load_note = "loaded backup"
		return backup
	last_load_note = "no usable save" if FileAccess.file_exists(path + ".broken") else "no save yet"
	return {}


## Deletes the save and its backup (not a .broken file).
func delete_all() -> void:
	for suffix: String in ["", ".bak", ".tmp"]:
		_remove(path + suffix)


## The player data from one file, or null if it is missing, damaged or from a newer game.
func _read(file_path: String) -> Variant:
	if not FileAccess.file_exists(file_path):
		return null
	var content := FileAccess.get_file_as_string(file_path)
	var newline := content.find("\n")
	if newline < 0:
		return null
	var header := content.substr(0, newline).split(" ")
	var text := content.substr(newline + 1)
	if header.size() != 3 or header[0] != MAGIC or not header[2].begins_with("sha256="):
		return null
	if header[2].trim_prefix("sha256=") != text.sha256_text():
		return null  # damaged or edited
	var payload: Variant = JSON.parse_string(text)
	if not payload is Dictionary:
		return null
	var version := int(payload.get("save_version", 0))
	if version < 1 or version > SAVE_VERSION:
		return null  # unknown, or saved by a newer version of the game
	var player: Variant = _migrate(payload, version).get("player")
	return player if player is Dictionary else null


## Upgrades an older save layout to the current one. Nothing to do yet (only version 1 exists).
func _migrate(payload: Dictionary, _from_version: int) -> Dictionary:
	return payload


func _remove(file_path: String) -> void:
	if FileAccess.file_exists(file_path):
		DirAccess.remove_absolute(file_path)
