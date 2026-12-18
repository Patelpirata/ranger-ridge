extends Node2D
const PLANTING_CUTSCENE := preload("res://scripts/ridge_planting_cutscene.gd")

@export var sanctuary_exit_pos: Vector2 = Vector2(138, 276) # Just below/in front of the Clinic door
@export var night_transition_scene: String = "res://scenes/act_transition_night.tscn"

@onready var exit_door: Area2D = get_node_or_null("WorldObjects/ExitDoor")
@onready var dialogue_box = get_node_or_null("DialogueBox")
@onready var item_toast = get_node_or_null("ItemToast")
@onready var player: CharacterBody2D = get_node_or_null("WorldObjects/Player")
@onready var maya_npc: Area2D = get_node_or_null("WorldObjects/MayaNPC")
@onready var maya_sprite: Sprite2D = get_node_or_null("WorldObjects/MayaNPC/Sprite2D")
@onready var dorje_npc: Area2D = get_node_or_null("WorldObjects/DorjeNPC")
@onready var dorje_sprite: Sprite2D = get_node_or_null("WorldObjects/DorjeNPC/Sprite2D")
@onready var pemba_npc: Area2D = get_node_or_null("WorldObjects/PembaNPC")
@onready var pemba_sprite: Sprite2D = get_node_or_null("WorldObjects/PembaNPC/Sprite2D")

var is_exiting: bool = false
var active_conversation_id: String = ""
var pending_act1_night_transition: bool = false
var pending_act2_transition: bool = false
@export var act2_transition_scene: String = "res://scenes/act2_transition.tscn"
var cutscene: CanvasLayer = null

func _ready() -> void:
	if exit_door == null:
		exit_door = get_node_or_null("ExitDoor")

	if maya_sprite:
		maya_sprite.frame = 16 # Dr. Maya idle facing down (Row 2 * 8)
	if dorje_sprite:
		dorje_sprite.frame = 24 # Elder Dorje idle facing down (Row 3 * 8)
	if pemba_sprite:
		pemba_sprite.frame = 32 # Pemba idle facing down (Row 4 * 8)

	if player and "rory_row" in GameState:
		if "facing_col" in player:
			player.facing_col = 2 # Face Up into the clinic
		if "facing_offset" in player:
			player.facing_offset = 2 # Face Up into the clinic
		var p_sprite: Sprite2D = player.get_node_or_null("Sprite2D")
		if p_sprite == null:
			p_sprite = player.get_node_or_null("PlayerSprite")
		if p_sprite:
			p_sprite.frame = (GameState.rory_row * 8) + 2

	_update_clinic_crew_state()

	if exit_door:
		exit_door.body_entered.connect(_on_exit_door_body_entered)

	if maya_npc:
		maya_npc.input_event.connect(_on_maya_input_event)
	if dorje_npc:
		dorje_npc.input_event.connect(_on_dorje_input_event)
	if pemba_npc:
		pemba_npc.input_event.connect(_on_pemba_input_event)

	if dialogue_box:
		if dialogue_box.has_signal("event_triggered"):
			dialogue_box.event_triggered.connect(_on_dialogue_event)
		if dialogue_box.has_signal("dialogue_finished"):
			dialogue_box.dialogue_finished.connect(_on_dialogue_finished)

	if _should_play_planting_cutscene():
		call_deferred("_start_planting_cutscene")


func _update_clinic_crew_state() -> void:
	var show_crew := _is_crew_in_clinic()
	_set_npc_present(dorje_npc, show_crew)
	_set_npc_present(pemba_npc, show_crew or _is_pemba_in_clinic())


func _set_npc_present(npc: Area2D, present: bool) -> void:
	if npc == null:
		return
	npc.visible = present
	npc.input_pickable = present
	var col := npc.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col:
		col.disabled = not present


func _is_pemba_reporting() -> bool:
	var kanchen_saved := "kanchen_rescued" in GameState and bool(GameState.kanchen_rescued)
	var tainted_found := "tainted_bait_collected" in GameState and bool(GameState.tainted_bait_collected)
	return kanchen_saved and not tainted_found

func _is_pemba_in_clinic() -> bool:
	var kanchen_saved := "kanchen_rescued" in GameState and bool(GameState.kanchen_rescued)
	var sora_done := "sora_healed" in GameState and bool(GameState.sora_healed)
	return kanchen_saved and not sora_done

func _should_play_planting_cutscene() -> bool:
	var cutscene_done := "act2_planting_cutscene_done" in GameState and bool(GameState.act2_planting_cutscene_done)
	return _is_pemba_reporting() and not cutscene_done


func _start_planting_cutscene() -> void:
	_set_player_frozen(true)
	cutscene = PLANTING_CUTSCENE.new()
	add_child(cutscene)
	if dialogue_box:
		dialogue_box.layer = 10 # Dialogue draws over the cutscene
	if item_toast:
		item_toast.layer = 11
	await cutscene.play()
	if not is_inside_tree():
		return
	_play_formatted_dialogue("act2_ridge_planting_cutscene")


func _finish_planting_cutscene() -> void:
	if "act2_planting_cutscene_done" in GameState:
		GameState.act2_planting_cutscene_done = true
	_update_clinic_crew_state()
	if cutscene:
		await cutscene.finish()
		cutscene.queue_free()
		cutscene = null
	if not is_inside_tree():
		return
	_play_formatted_dialogue("act2_clinic_pemba_bait_report")
	
func _is_crew_in_clinic() -> bool:
	var act1_done := "act1_complete" in GameState and bool(GameState.act1_complete)
	var syndicate_seen := "act2_foothills_cutscene_done" in GameState and bool(GameState.act2_foothills_cutscene_done)
	var debrief_done := "act2_clinic_debrief_done" in GameState and bool(GameState.act2_clinic_debrief_done)
	var kanchen_saved := "kanchen_rescued" in GameState and bool(GameState.kanchen_rescued)
	return act1_done and syndicate_seen and not debrief_done and not kanchen_saved

func _set_player_frozen(frozen: bool) -> void:
	if player == null:
		return
	if "is_frozen" in player:
		player.is_frozen = frozen
	if frozen:
		if "has_tap_target" in player:
			player.has_tap_target = false
		if "is_moving_to_tap" in player:
			player.is_moving_to_tap = false
		player.velocity = Vector2.ZERO



func _resolve_night_transition_scene() -> String:
	if ResourceLoader.exists(night_transition_scene):
		return night_transition_scene
	if ResourceLoader.exists("res://scenes/act_transistion_night.tscn"):
		return "res://scenes/act_transistion_night.tscn"
	return "res://scenes/sanctuary.tscn"


func _on_exit_door_body_entered(body: Node) -> void:
	if is_exiting or (dialogue_box and dialogue_box.is_active):
		return
	if body != player and body.name != "Player":
		return
	is_exiting = true
	if "next_spawn_pos" in GameState:
		GameState.next_spawn_pos = sanctuary_exit_pos
	if "next_facing_offset" in GameState:
		GameState.next_facing_offset = 0 # Face Down away from the Clinic door
	if not is_inside_tree():
		return

	var sora_done: bool = "sora_healed" in GameState and bool(GameState.sora_healed)
	var act3_seen: bool = "act3_intro_seen" in GameState and bool(GameState.act3_intro_seen)
	print("Clinic exit | sora_healed: ", sora_done, " | act3_intro_seen: ", act3_seen, " | scene exists: ", ResourceLoader.exists(act2_transition_scene))

	if pending_act1_night_transition:
		pending_act1_night_transition = false
		get_tree().call_deferred("change_scene_to_file", _resolve_night_transition_scene())
	elif sora_done and not act3_seen:
		if ResourceLoader.exists(act2_transition_scene):
			GameState.act3_intro_seen = true
			get_tree().call_deferred("change_scene_to_file", act2_transition_scene)
		else:
			push_warning("Act II transition scene not found at " + act2_transition_scene)
			get_tree().call_deferred("change_scene_to_file", "res://scenes/sanctuary.tscn")
	else:
		get_tree().call_deferred("change_scene_to_file", "res://scenes/sanctuary.tscn")

func _on_maya_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_exiting or (dialogue_box and dialogue_box.is_active):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if player and maya_npc and player.global_position.distance_to(maya_npc.global_position) <= 48.0:
			_face_npc_toward_player(maya_npc, maya_sprite, 2)
			_play_formatted_dialogue(_get_current_maya_assignment_id())


func _on_dorje_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_exiting or not _is_crew_in_clinic() or (dialogue_box and dialogue_box.is_active):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if player and dorje_npc and player.global_position.distance_to(dorje_npc.global_position) <= 48.0:
			_face_npc_toward_player(dorje_npc, dorje_sprite, 3)
			_play_formatted_dialogue(_get_clinic_crew_debrief_id())


func _on_pemba_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_exiting or not (pemba_npc and pemba_npc.visible) or (dialogue_box and dialogue_box.is_active):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if player and pemba_npc and player.global_position.distance_to(pemba_npc.global_position) <= 48.0:
			_face_npc_toward_player(pemba_npc, pemba_sprite, 4)
			if _is_pemba_reporting():
				_play_formatted_dialogue("act2_pemba_find_sora")
			elif _is_pemba_in_clinic():
				_play_formatted_dialogue("act2_pemba_kathmandu")
			else:
				_play_formatted_dialogue(_get_clinic_crew_debrief_id())


func _play_formatted_dialogue(quest_id: String) -> void:
	if not dialogue_box:
		return
	var raw_lines: Array = DialogueLoader.get_conversation(quest_id)
	if raw_lines.is_empty():
		return

	active_conversation_id = quest_id
	var active_name := "Rory"
	if "player_name" in GameState and not str(GameState.player_name).strip_edges().is_empty():
		active_name = str(GameState.player_name).strip_edges()

	var formatted_lines: Array[Dictionary] = []
	for entry in raw_lines:
		var line: Dictionary = entry.duplicate(true)
		if line.has("speaker"):
			line["speaker"] = str(line["speaker"]).replace("<player>", active_name).replace("{player_name}", active_name)
			if str(line["speaker"]).begins_with("Rory"):
				line["speaker"] = str(line["speaker"]).replace("Rory", active_name)
		if line.has("text"):
			line["text"] = str(line["text"]).replace("<player>", active_name).replace("{player_name}", active_name)
		formatted_lines.append(line)

	_set_player_frozen(true)
	dialogue_box.start_dialogue(formatted_lines)


func _on_dialogue_event(event_name: String) -> void:
	print("clinic got: ", event_name, " | active: ", active_conversation_id, " | cutscene: ", cutscene)
	if cutscene and active_conversation_id == "act2_ridge_planting_cutscene":
		cutscene.handle_event(event_name)
		return
	match event_name:
		"start_assignment_1":
			if "maya_clinic_intro_done" in GameState:
				GameState.maya_clinic_intro_done = true
		"complete_act1":
			if "act1_complete" in GameState:
				GameState.act1_complete = true
			pending_act1_night_transition = true
			_update_clinic_crew_state()
		"give_thermal_goggles":
			if "act2_clinic_debrief_done" in GameState:
				GameState.act2_clinic_debrief_done = true
			if "has_thermal_goggles" in GameState and not bool(GameState.has_thermal_goggles):
				if GameState.has_method("add_item"):
					GameState.add_item("thermal_goggles", 1)
				else:
					GameState.has_thermal_goggles = true
				if item_toast:
					item_toast.show_item("Got Thermal Goggles!", 7, 2.6)
		"unlock_kathmandu_jeep":
			if "kathmandu_unlocked" in GameState:
				GameState.kathmandu_unlocked = true
		"heal_sora":
			var newly_healed: bool = not ("sora_healed" in GameState and bool(GameState.sora_healed))
			if "sora_rescued" in GameState:
				GameState.sora_rescued = true
			if "sora_healed" in GameState:
				GameState.sora_healed = true
			if GameState.has_item("sora_antidote"):
				GameState.remove_item("sora_antidote", 1)
			if newly_healed:
				pending_act2_transition = true
				if item_toast:
					item_toast.show_item("Sora is healed!", 3, 2.6)


func _on_dialogue_finished() -> void:
	if active_conversation_id == "act2_ridge_planting_cutscene":
		active_conversation_id = ""
		_finish_planting_cutscene()
		return
	if maya_sprite:
		maya_sprite.frame = 16
	if active_conversation_id == "act1_intro_maya" and "maya_clinic_intro_done" in GameState:
		GameState.maya_clinic_intro_done = true
	elif active_conversation_id == "clinic_maya_act1_complete":
		if "act1_complete" in GameState:
			GameState.act1_complete = true
		pending_act1_night_transition = true
		_update_clinic_crew_state()
	elif active_conversation_id == "act2_maya_kathmandu_brief":
		if item_toast:
			item_toast.show_item("Hurry to the Jeep outside the Clinic!", 3, 2.8)
	active_conversation_id = ""
	_set_player_frozen(false)


func _face_npc_toward_player(npc: Area2D, spr: Sprite2D, sheet_row: int) -> void:
	if not spr or not player or not npc:
		return
	var base := sheet_row * 8
	if player.global_position.x < npc.global_position.x - 4.0:
		spr.frame = base + 4 # Face Left
	elif player.global_position.x > npc.global_position.x + 4.0:
		spr.frame = base + 6 # Face Right
	else:
		spr.frame = base + 0 # Face Down


func _get_current_maya_assignment_id() -> String:
	var intro_done := "maya_clinic_intro_done" in GameState and bool(GameState.maya_clinic_intro_done)
	var snowdrop_saved := "snowdrop_rescued" in GameState and bool(GameState.snowdrop_rescued)
	var act1_done := "act1_complete" in GameState and bool(GameState.act1_complete)
	var syndicate_seen := "act2_foothills_cutscene_done" in GameState and bool(GameState.act2_foothills_cutscene_done)
	var has_goggles := "has_thermal_goggles" in GameState and bool(GameState.has_thermal_goggles)
	var kanchen_saved := "kanchen_rescued" in GameState and bool(GameState.kanchen_rescued)
	var tainted_found := "tainted_bait_collected" in GameState and bool(GameState.tainted_bait_collected)
	var has_antidote := GameState.has_item("sora_antidote") if GameState.has_method("has_item") else false
	var sora_saved := "sora_rescued" in GameState and bool(GameState.sora_rescued)

	if not intro_done:
		return "act1_intro_maya"

	if snowdrop_saved and not act1_done:
		return "clinic_maya_act1_complete"

	if sora_saved and act1_done:
		return "act2_maya_sora_healed"
	if tainted_found and not has_antidote:
		return "act2_maya_kathmandu_brief"
	if kanchen_saved and not tainted_found:
		return "act2_maya_find_sora"
	if tainted_found and has_antidote:
		return "act2_maya_sora_healed"

	if act1_done and syndicate_seen and not kanchen_saved:
		if has_goggles:
			return "act2_check_hq_footage"
		return "act2_clinic_debrief"

	if act1_done:
		return "clinic_maya_act2_brief"

	return "clinic_maya_act1_brief"


func _get_clinic_crew_debrief_id() -> String:
	if "has_thermal_goggles" in GameState and bool(GameState.has_thermal_goggles):
		return "act2_check_hq_footage"
	return "act2_clinic_debrief"
