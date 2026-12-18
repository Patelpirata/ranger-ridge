class_name DialogueLoader
extends RefCounted

const DIALOGUE_PATH := "res://data/dialogue.json"


static func get_conversation(conversation_id: String) -> Array[Dictionary]:
	if not FileAccess.file_exists(DIALOGUE_PATH):
		push_error("Missing dialogue file at: " + DIALOGUE_PATH)
		return []

	var raw_text := FileAccess.get_file_as_string(DIALOGUE_PATH)
	var parsed = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has(conversation_id):
		push_warning("Conversation ID not found: " + conversation_id)
		return []

	var active_name := "Rory"
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root.has_node("GameState"):
		var gs := tree.root.get_node("GameState")
		if "player_name" in gs and not str(gs.player_name).strip_edges().is_empty():
			active_name = str(gs.player_name).strip_edges()

	var result: Array[Dictionary] = []
	for entry in parsed[conversation_id]:
		var line: Dictionary = entry.duplicate(true)
		if line.has("speaker"):
			line["speaker"] = str(line["speaker"]).replace("<player>", active_name)
		if line.has("text"):
			line["text"] = str(line["text"]).replace("<player>", active_name)
		result.append(line)

	return result
