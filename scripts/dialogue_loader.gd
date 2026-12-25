class_name DialogueLoader
extends RefCounted
## Serves conversations from res://data/dialogue.json.
##
## The file is read and parsed once, the first time anyone speaks, then kept in memory.
## (Before, the whole file was read and parsed again for every conversation.)
##
## Tokens replaced in speaker names and text:
##   <player>          the player's name
##   <g:girl|boy>      first word for a girl, second for a boy (GameState.rory_row),
##                     e.g. "Hello, sweet <g:girl|boy>!"  or  "<g:She|He> walked in."

const DIALOGUE_PATH := "res://data/dialogue.json"
const DEFAULT_NAME := "Rory"

static var _conversations: Dictionary = {}
static var _loaded := false
static var _gender_token: RegEx


## Returns a copy of the conversation's lines, with tokens filled in.
static func get_conversation(conversation_id: String) -> Array[Dictionary]:
	_ensure_loaded()
	var result: Array[Dictionary] = []
	if not _conversations.has(conversation_id):
		push_warning("Conversation ID not found: " + conversation_id)
		return result

	var player_name := _player_name()
	var is_girl := _is_girl()
	for entry in _conversations[conversation_id]:
		var line: Dictionary = entry.duplicate(true)
		if line.has("speaker"):
			line["speaker"] = fill_tokens(str(line["speaker"]), player_name, is_girl)
		if line.has("text"):
			line["text"] = fill_tokens(str(line["text"]), player_name, is_girl)
		result.append(line)
	return result


## The text of a one-line entry (captions and the like), tokens filled in.
## Returns `fallback` if the entry is missing, so a scene never shows a blank.
static func get_text(conversation_id: String, fallback: String = "") -> String:
	_ensure_loaded()
	if not _conversations.has(conversation_id) or _conversations[conversation_id].is_empty():
		return fallback
	return fill_tokens(str(_conversations[conversation_id][0].get("text", fallback)))


## A toast line from dialogue.json "toasts" (D6), tokens filled in. Lines with %d or %s
## are formatted by the caller: DialogueLoader.toast("camp_cage_count") % [done, total].
## A missing key shows the key itself, so it is easy to spot.
static func toast(key: String) -> String:
	_ensure_loaded()
	var all: Variant = _conversations.get("toasts", {})
	if typeof(all) != TYPE_DICTIONARY or not (all as Dictionary).has(key):
		push_warning("dialogue.json has no toast \"%s\"" % key)
		return key
	return fill_tokens(str(all[key]))


static func has_conversation(conversation_id: String) -> bool:
	_ensure_loaded()
	return _conversations.has(conversation_id)


## Fills <player> and <g:girl|boy> in any text (other scripts can use it for their own text).
static func fill_tokens(text: String, player_name: String = "", is_girl: Variant = null) -> String:
	if player_name.is_empty():
		player_name = _player_name()
	var girl: bool = _is_girl() if is_girl == null else bool(is_girl)
	var out := text.replace("<player>", player_name)
	if out.contains("<g:"):
		if _gender_token == null:
			_gender_token = RegEx.create_from_string("<g:([^|>]*)\\|([^>]*)>")
		out = _gender_token.sub(out, "$1" if girl else "$2", true)
	return out


## Reads the file again (only needed if dialogue.json changes while the game is running).
static func reload() -> void:
	_loaded = false
	_ensure_loaded()


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_conversations = {}
	if not FileAccess.file_exists(DIALOGUE_PATH):
		push_error("Missing dialogue file at: " + DIALOGUE_PATH)
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DIALOGUE_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("dialogue.json could not be read. Check it for JSON syntax errors.")
		return
	_conversations = parsed


static func _game_state() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root.has_node("GameState"):
		return tree.root.get_node("GameState")
	return null


static func _player_name() -> String:
	var gs := _game_state()
	if gs and "player_name" in gs:
		var player_name := str(gs.player_name).strip_edges()
		if not player_name.is_empty():
			return player_name
	return DEFAULT_NAME


## GameState.rory_row: 0 = Boy, 1 = Girl.
static func _is_girl() -> bool:
	var gs := _game_state()
	return gs != null and "rory_row" in gs and int(gs.rory_row) == 1
