extends Node2D

@onready var dialogue_box = get_node_or_null("DialogueBox")
@onready var item_toast = get_node_or_null("ItemToast")
@onready var player: CharacterBody2D = get_node_or_null("WorldObjects/Player")
@onready var pemba_npc: Area2D = get_node_or_null("WorldObjects/PembaNPC")
@onready var nima_npc: Area2D = get_node_or_null("WorldObjects/NimaNPC")
@onready var dorje_npc: Area2D = get_node_or_null("WorldObjects/DorjeNPC")
@onready var trail_sign: Area2D = get_node_or_null("WorldObjects/TrailSign")
@onready var clinic_door: Area2D = get_node_or_null("WorldObjects/ClinicDoor")
@onready var ranger_door: Area2D = get_node_or_null("WorldObjects/RangerDoor")
@onready var shed_door: Area2D = get_node_or_null("WorldObjects/ShedDoor")
@onready var north_gate_exit: Area2D = get_node_or_null("WorldObjects/NorthGateExit")
@onready var snowdrop_enclosure: Node2D = get_node_or_null("WorldObjects/SnowdropEnclosure")
@onready var kanchen_enclosure: Node2D = get_node_or_null("WorldObjects/KanchenEnclosure")
@onready var sora_enclosure: Node2D = get_node_or_null("WorldObjects/SoraEnclosure")
@export var interact_distance: float = 48.0
@export var transition_delay: float = 0.08
@onready var jeep: CollisionObject2D = get_node_or_null("WorldObjects/Jeep")

var is_transitioning: bool = false
var gate_reminder_cooldown: bool = false
var pending_toast_text: String = ""
var pending_toast_frame: int = 5
var active_npc: Area2D = null
var active_npc_row: int = 0


func _ready() -> void:
	if player and "next_spawn_pos" in GameState and "next_facing_offset" in GameState:
		if GameState.next_facing_offset != -1:
			player.global_position = GameState.next_spawn_pos
			if "has_tap_target" in player:
				player.has_tap_target = false
			if "is_moving_to_tap" in player:
				player.is_moving_to_tap = false
			if "target_position" in player:
				player.target_position = player.global_position
			if "facing_offset" in player:
				player.facing_offset = GameState.next_facing_offset
			if "facing_col" in player:
				player.facing_col = GameState.next_facing_offset
			if "step_timer" in player:
				player.step_timer = 0.0
			if "step_offset" in player:
				player.step_offset = 0
			var p_sprite: Sprite2D = player.get_node_or_null("Sprite2D")
			if p_sprite == null:
				p_sprite = player.get_node_or_null("PlayerSprite")
			if p_sprite and "rory_row" in GameState:
				p_sprite.frame = (GameState.rory_row * 8) + GameState.next_facing_offset
			GameState.next_facing_offset = -1
			GameState.next_spawn_pos = Vector2.ZERO

	if snowdrop_enclosure:
		snowdrop_enclosure.global_position = Vector2(400, 208)
		var is_captured: bool = "snowdrop_rescued" in GameState and bool(GameState.snowdrop_rescued)
		snowdrop_enclosure.visible = is_captured
	if kanchen_enclosure:
		kanchen_enclosure.visible = "kanchen_rescued" in GameState and bool(GameState.kanchen_rescued)
	if sora_enclosure:
		sora_enclosure.visible = "sora_healed" in GameState and bool(GameState.sora_healed)

	if dialogue_box:
		if dialogue_box.has_signal("event_triggered") and not dialogue_box.event_triggered.is_connected(_on_dialogue_event):
			dialogue_box.event_triggered.connect(_on_dialogue_event)
		if dialogue_box.has_signal("dialogue_finished") and not dialogue_box.dialogue_finished.is_connected(_on_dialogue_finished):
			dialogue_box.dialogue_finished.connect(_on_dialogue_finished)

		_setup_npc(pemba_npc, Vector2(189, 154), 4, _on_pemba_interacted)
	_setup_npc(nima_npc, Vector2(364, 121), 5, _on_nima_interacted)
	_setup_npc(dorje_npc, Vector2(76, 44), 3, _on_dorje_interacted)
	_update_act2_npc_visibility()

	if north_gate_exit:
		north_gate_exit.body_entered.connect(_on_north_gate_entered)

	if clinic_door:
		clinic_door.body_entered.connect(_on_door_entered.bind("res://scenes/clinic_inside.tscn"))
	if ranger_door:
		ranger_door.body_entered.connect(_on_door_entered.bind("res://scenes/ranger_inside.tscn"))
	if shed_door:
		shed_door.body_entered.connect(_on_door_entered.bind("res://scenes/shed_inside.tscn"))
	if jeep:
		jeep.input_pickable = true # Static bodies ignore taps unless this is on
		jeep.input_event.connect(_on_jeep_input_event)


func _update_act2_npc_visibility() -> void:
	var act1_done: bool = "act1_complete" in GameState and bool(GameState.act1_complete)
	var syndicate_seen: bool = "act2_foothills_cutscene_done" in GameState and bool(GameState.act2_foothills_cutscene_done)
	var debrief_done: bool = "act2_clinic_debrief_done" in GameState and bool(GameState.act2_clinic_debrief_done)
	var kanchen_saved: bool = "kanchen_rescued" in GameState and bool(GameState.kanchen_rescued)
	var tainted_found: bool = "tainted_bait_collected" in GameState and bool(GameState.tainted_bait_collected)
	var sora_done: bool = "sora_healed" in GameState and bool(GameState.sora_healed)
	var crew_in_clinic := act1_done and syndicate_seen and not debrief_done and not kanchen_saved
	var pemba_in_clinic := crew_in_clinic or (kanchen_saved and not sora_done)

	for info in [[dorje_npc, crew_in_clinic], [pemba_npc, pemba_in_clinic]]:
		var npc: Area2D = info[0]
		var away: bool = info[1]
		if npc:
			npc.visible = not away
			npc.input_pickable = not away
			var col := npc.get_node_or_null("CollisionShape2D") as CollisionShape2D
			if col:
				col.disabled = away

func _is_act1_locked() -> bool:
	if "act1_complete" in GameState and bool(GameState.act1_complete):
		return true
	if "snowdrop_rescued" in GameState and bool(GameState.snowdrop_rescued):
		return true
	if "act2_foothills_cutscene_done" in GameState and bool(GameState.act2_foothills_cutscene_done):
		return true
	return false


func _setup_npc(npc: Area2D, default_pos: Vector2, sheet_row: int, on_interact: Callable) -> void:
	if npc == null:
		push_warning("NPC node missing for row %d" % sheet_row)
		return

	if npc.global_position == Vector2.ZERO:
		npc.global_position = default_pos

	var sprite: Sprite2D = npc.get_node_or_null("Sprite2D")
	if sprite:
		sprite.frame = sheet_row * 8

	npc.input_event.connect(func(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
		if is_transitioning or not npc.visible:
			return
		if dialogue_box and dialogue_box.is_active:
			return
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if player and player.global_position.distance_to(npc.global_position) <= interact_distance:
				get_viewport().set_input_as_handled()
				if "has_tap_target" in player:
					player.has_tap_target = false
				if "is_moving_to_tap" in player:
					player.is_moving_to_tap = false
				active_npc = npc
				active_npc_row = sheet_row
				_face_npc_toward_player(npc, sheet_row)
				on_interact.call()
	)


func _face_npc_toward_player(npc: Area2D, sheet_row: int) -> void:
	var sprite: Sprite2D = npc.get_node_or_null("Sprite2D")
	if sprite == null or player == null:
		return
	var base: int = sheet_row * 8
	if player.global_position.x < npc.global_position.x - 4.0:
		sprite.frame = base + 4 # Face Left
	elif player.global_position.x > npc.global_position.x + 4.0:
		sprite.frame = base + 6 # Face Right
	else:
		sprite.frame = base + 0 # Face Down


func _is_first_assignment_satisfied() -> bool:
	var intro_done: bool = "maya_clinic_intro_done" in GameState and bool(GameState.maya_clinic_intro_done)
	var met_pemba: bool = "met_pemba_greeting" in GameState and bool(GameState.met_pemba_greeting)
	var met_nima: bool = "met_nima_greeting" in GameState and bool(GameState.met_nima_greeting)
	var met_dorje: bool = "met_dorje_greeting" in GameState and bool(GameState.met_dorje_greeting)
	return intro_done and met_pemba and met_nima and met_dorje


func _get_north_gate_blocker_line() -> Dictionary:
	var active_name: String = "Rory"
	if "player_name" in GameState and not str(GameState.player_name).strip_edges().is_empty():
		active_name = str(GameState.player_name).strip_edges()

	var intro_done: bool = "maya_clinic_intro_done" in GameState and bool(GameState.maya_clinic_intro_done)
	if not intro_done:
		return {
			"speaker": "Dr. Maya:",
			"text": "Hold on, %s! Come see me inside the Clinic first before heading up the north trail." % active_name
		}

	var missing: Array[String] = []
	if not ("met_pemba_greeting" in GameState and bool(GameState.met_pemba_greeting)):
		missing.append("Pemba")
	if not ("met_nima_greeting" in GameState and bool(GameState.met_nima_greeting)):
		missing.append("Nima")
	if not ("met_dorje_greeting" in GameState and bool(GameState.met_dorje_greeting)):
		missing.append("Elder Dorje")

	var names_text: String = ", ".join(missing)
	return {
		"speaker": "Elder Dorje:",
		"text": "Not so fast, %s. Finish Dr. Maya's first assignment—introduce yourself to %s around the Sanctuary first." % [active_name, names_text]
	}


func _on_north_gate_entered(body: Node) -> void:
	if is_transitioning or gate_reminder_cooldown or (dialogue_box and dialogue_box.is_active):
		return
	if body != player and body.name != "Player":
		return

	if not _is_first_assignment_satisfied():
		_block_north_gate()
		return

	is_transitioning = true
	await get_tree().create_timer(transition_delay).timeout
	if not is_inside_tree():
		return
	get_tree().call_deferred("change_scene_to_file", "res://scenes/foothills.tscn")


func _block_north_gate() -> void:
	gate_reminder_cooldown = true
	if player:
		if "has_tap_target" in player:
			player.has_tap_target = false
		if "is_moving_to_tap" in player:
			player.is_moving_to_tap = false
		player.global_position.y += 14.0
		if "target_position" in player:
			player.target_position = player.global_position

	if dialogue_box:
		dialogue_box.start_dialogue([_get_north_gate_blocker_line()])

	await get_tree().create_timer(1.0).timeout
	gate_reminder_cooldown = false

func _on_jeep_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_transitioning or (dialogue_box and dialogue_box.is_active):
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if player == null or player.global_position.distance_to(jeep.global_position) > 56.0:
		return
	get_viewport().set_input_as_handled()
	if "has_tap_target" in player:
		player.has_tap_target = false
	if "is_moving_to_tap" in player:
		player.is_moving_to_tap = false

	var unlocked: bool = "kathmandu_unlocked" in GameState and bool(GameState.kathmandu_unlocked)
	var healed: bool = "sora_healed" in GameState and bool(GameState.sora_healed)
	if GameState.has_item("sora_antidote"):
		if item_toast:
			item_toast.show_item("Bring the serum to Dr. Maya in the Clinic!", 3, 2.6)
		return
	if not unlocked or healed:
		if item_toast:
			item_toast.show_item("The Sanctuary Jeep. No trips planned right now.", 3, 2.4)
		return

	is_transitioning = true
	get_tree().call_deferred("change_scene_to_file", "res://scenes/jeep_drive.tscn")

func _on_pemba_interacted() -> void:
	if "has_thermal_goggles" in GameState and bool(GameState.has_thermal_goggles) \
		and not ("kanchen_rescued" in GameState and bool(GameState.kanchen_rescued)):
		_start_formatted_dialogue("act2_check_hq_footage")
		return

	if "act2_foothills_cutscene_done" in GameState and bool(GameState.act2_foothills_cutscene_done):
		_start_formatted_dialogue_with_fallback("act2_post_cutscene_pemba", "act2_sanctuary_pemba")
		return

	if _is_act1_locked():
		_start_formatted_dialogue("act2_sanctuary_pemba")
		return

	_talk_to_npc_with_greeting(
		"met_pemba_greeting",
		"greet_pemba_maya_looking",
		"act1_intro_pemba",
		"act1_meet_pemba"
	)


func _on_nima_interacted() -> void:
	if _is_act1_locked():
		_start_formatted_dialogue("act2_sanctuary_nima")
		return

	_talk_to_npc_with_greeting(
		"met_nima_greeting",
		"greet_nima_maya_looking",
		"act1_intro_nima",
		"act1_meet_nima"
	)


func _on_dorje_interacted() -> void:
	if _is_act1_locked():
		_start_formatted_dialogue("act2_sanctuary_dorje")
		return

	_talk_to_npc_with_greeting(
		"met_dorje_greeting",
		"greet_dorje_maya_looking",
		"act1_intro_dorje",
		"act1_intro_dorje"
	)


func _talk_to_npc_with_greeting(
	flag_name: String,
	before_maya_id: String,
	first_intro_id: String,
	repeat_id: String
) -> void:
	if dialogue_box == null:
		return

	var intro_done: bool = "maya_clinic_intro_done" in GameState and bool(GameState.maya_clinic_intro_done)
	if not intro_done:
		_start_formatted_dialogue(before_maya_id)
		return

	if flag_name in GameState and not bool(GameState.get(flag_name)):
		GameState.set(flag_name, true)
		_start_formatted_dialogue(first_intro_id)
		return

	_start_formatted_dialogue(repeat_id)


func _start_formatted_dialogue_with_fallback(primary_id: String, fallback_id: String) -> void:
	var lines: Array = DialogueLoader.get_conversation(primary_id)
	if lines.is_empty():
		_start_formatted_dialogue(fallback_id)
	else:
		_start_formatted_dialogue(primary_id)


func _start_formatted_dialogue(conversation_id: String) -> void:
	if dialogue_box == null:
		return
	var active_name: String = "Rory"
	if "player_name" in GameState and not str(GameState.player_name).strip_edges().is_empty():
		active_name = str(GameState.player_name).strip_edges()

	var raw_lines: Array = DialogueLoader.get_conversation(conversation_id)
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

	dialogue_box.start_dialogue(formatted_lines)


func _on_door_entered(body: Node, target_scene: String) -> void:
	if is_transitioning or (dialogue_box and dialogue_box.is_active):
		return
	if body == player or body.name == "Player":
		is_transitioning = true
		await get_tree().create_timer(transition_delay).timeout
		if not is_inside_tree():
			return
		get_tree().call_deferred("change_scene_to_file", target_scene)


func _on_dialogue_event(event_name: String) -> void:
	match event_name:
		"give_logbook":
			GameState.add_item("field_logbook", 1)
			pending_toast_text = "Got Field Logbook!"
			pending_toast_frame = 3
		"give_bait", "refill_bait":
			GameState.set_item_count("alpine_bait", 3)
			pending_toast_text = "Got Alpine Bait (x3)!"
			pending_toast_frame = 5
		"give_act1_gear":
			if not GameState.has_item("wire_cutters"):
				GameState.add_item("wire_cutters", 1)
			if not GameState.has_item("solar_camera"):
				GameState.add_item("solar_camera", 2)
			pending_toast_text = "Got Cutters & Cameras!"
			pending_toast_frame = 6


func _on_dialogue_finished() -> void:
	if active_npc:
		var sprite: Sprite2D = active_npc.get_node_or_null("Sprite2D")
		if sprite:
			sprite.frame = active_npc_row * 8
		active_npc = null

	if pending_toast_text != "" and item_toast:
		var msg: String = pending_toast_text
		pending_toast_text = ""
		item_toast.show_item(msg, pending_toast_frame, 2.6)
