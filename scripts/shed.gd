extends Node2D

# Adjust in the Inspector to sit just below/in front of the Supply Shed door in sanctuary.tscn
@export var shed_exit_pos: Vector2 = Vector2(347, 113)
@export var interact_distance: float = 56.0

@onready var dialogue_box = get_node_or_null("DialogueBox")
@onready var item_toast = get_node_or_null("ItemToast")
@onready var player: CharacterBody2D = get_node_or_null("WorldObjects/Player")
@onready var pemba_npc: Area2D = get_node_or_null("WorldObjects/PembaNPC")
@onready var pemba_sprite: Sprite2D = get_node_or_null("WorldObjects/PembaNPC/Sprite2D")
@onready var exit_door: Area2D = get_node_or_null("ExitDoor")
## 7.5: the carrier sled. Rory ties Pemba's rope to it and takes it (has_carrier_sled).
@onready var carrier_sled: CollisionObject2D = get_node_or_null("WorldObjects/CarrierSled")
var _tying_sled := false

var is_exiting: bool = false
var pending_toast_text: String = ""
var pending_toast_frame: int = 5


func _ready() -> void:
	if pemba_sprite:
		pemba_sprite.frame = 32 # Pemba idle facing down (Row 4 * 8)

	if player and "rory_row" in GameState:
		if "facing_col" in player:
			player.facing_col = 2 # Face Up into the shed away from the exit door
		if "facing_offset" in player:
			player.facing_offset = 2 # Face Up into the shed away from the exit door
		var p_sprite: Sprite2D = player.get_node_or_null("Sprite2D")
		if p_sprite == null:
			p_sprite = player.get_node_or_null("PlayerSprite")
		if p_sprite:
			p_sprite.frame = (GameState.rory_row * 8) + 2

	if exit_door:
		exit_door.body_entered.connect(_on_exit_door_body_entered)

	if carrier_sled:
		carrier_sled.input_pickable = true
		carrier_sled.input_event.connect(_on_sled_input_event)
		carrier_sled.visible = not bool(GameState.has_carrier_sled) # Rory took it up the Ridge

	if pemba_npc:
		pemba_npc.input_event.connect(_on_pemba_input_event)
		# Pemba stands in the courtyard, not the shed (GameState.where_is).
		var pemba_here := GameState.is_here("pemba", "shed")
		pemba_npc.visible = pemba_here
		pemba_npc.input_pickable = pemba_here
		var pemba_col := pemba_npc.get_node_or_null("CollisionShape2D") as CollisionShape2D
		if pemba_col:
			pemba_col.disabled = not pemba_here

	if dialogue_box:
		if dialogue_box.has_signal("event_triggered") and not dialogue_box.event_triggered.is_connected(_on_dialogue_event):
			dialogue_box.event_triggered.connect(_on_dialogue_event)
		if dialogue_box.has_signal("dialogue_finished") and not dialogue_box.dialogue_finished.is_connected(_on_dialogue_finished):
			dialogue_box.dialogue_finished.connect(_on_dialogue_finished)


func _on_exit_door_body_entered(body: Node) -> void:
	if is_exiting or (dialogue_box and dialogue_box.is_active):
		return
	if body == player or body.name == "Player":
		is_exiting = true
		if "next_spawn_pos" in GameState:
			GameState.next_spawn_pos = shed_exit_pos
		if "next_facing_offset" in GameState:
			GameState.next_facing_offset = 0 # Face Down away from the shed door
		if not is_inside_tree():
			return
		ScreenManager.go("res://scenes/sanctuary.tscn")


func _on_pemba_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_exiting:
		return
	if dialogue_box and dialogue_box.is_active:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if player and pemba_npc and player.global_position.distance_to(pemba_npc.global_position) <= interact_distance:
			if "has_tap_target" in player:
				player.has_tap_target = false
			if "is_moving_to_tap" in player:
				player.is_moving_to_tap = false
			_face_pemba_toward_player()
			var quest_id := _get_current_pemba_assignment_id()
			if dialogue_box:
				dialogue_box.start_dialogue(DialogueLoader.get_conversation(quest_id))


func _face_pemba_toward_player() -> void:
	if not pemba_sprite or not player or not pemba_npc:
		return
	if player.global_position.x < pemba_npc.global_position.x - 4.0:
		pemba_sprite.frame = 36 # Face Left (Row 4 + 4)
	elif player.global_position.x > pemba_npc.global_position.x + 4.0:
		pemba_sprite.frame = 38 # Face Right (Row 4 + 6)
	else:
		pemba_sprite.frame = 32 # Face Down (Row 4 + 0)


func _get_current_pemba_assignment_id() -> String:
	var intro_done := "maya_clinic_intro_done" in GameState and bool(GameState.maya_clinic_intro_done)
	if not intro_done:
		return "greet_pemba_maya_looking"

	if "met_pemba_greeting" in GameState and not GameState.met_pemba_greeting:
		GameState.met_pemba_greeting = true
		return "act1_intro_pemba"

	return "act1_meet_pemba"


func _on_sled_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_exiting or (dialogue_box and dialogue_box.is_active) or not carrier_sled.visible:
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if player == null or player.global_position.distance_to(carrier_sled.global_position) > interact_distance:
		return
	get_viewport().set_input_as_handled()
	if "has_tap_target" in player:
		player.has_tap_target = false
	if "is_moving_to_tap" in player:
		player.is_moving_to_tap = false
	if not bool(GameState.act2_clinic_debrief_done):
		if item_toast:
			item_toast.show_item(DialogueLoader.toast("shed_sled_look"), 3, 2.4)
		return
	if not GameState.has_item("rope"):
		if item_toast:
			item_toast.show_item(DialogueLoader.toast("shed_sled_needs_rope"), 4, 2.6, GameState.get_item_icon("rope"))
		return
	_tying_sled = true
	dialogue_box.start_dialogue(DialogueLoader.get_conversation("act2_sled_ready"))


func _on_dialogue_event(event_name: String) -> void:
	match event_name:
		"give_bait", "refill_bait":
			if "alpine_bait_count" in GameState:
				GameState.alpine_bait_count = 3
			pending_toast_text = DialogueLoader.toast("got_alpine_bait")
			pending_toast_frame = 5


func _on_dialogue_finished() -> void:
	if _tying_sled:
		_tying_sled = false
		GameState.has_carrier_sled = true
		if carrier_sled:
			carrier_sled.visible = false
		if item_toast:
			item_toast.show_item(DialogueLoader.toast("got_carrier_sled"), 3, 2.6)
		return
	if pending_toast_text != "" and item_toast:
		var msg := pending_toast_text
		pending_toast_text = ""
		item_toast.show_item(msg, pending_toast_frame, 2.6)
