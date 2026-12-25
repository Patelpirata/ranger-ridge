extends Node2D

const NIGHT_VISION_MONITOR := preload("res://scripts/night_vision_monitor.gd")

# Adjust in the Inspector to sit just below/in front of Ranger HQ's door in sanctuary.tscn
@export var ranger_exit_pos: Vector2 = Vector2(202, 145)

@onready var dialogue_box = get_node_or_null("DialogueBox")
@onready var item_toast = get_node_or_null("ItemToast")
@onready var player: CharacterBody2D = get_node_or_null("WorldObjects/Player")
@onready var exit_door: Area2D = get_node_or_null("ExitDoor")
@onready var computer: Area2D = get_node_or_null("WorldObjects/ComputerMonitor")
## The old fax machine (18.4): a StaticBody2D (Input Pickable) with Sprite2D + CollisionShape2D.
@onready var fax_machine: CollisionObject2D = get_node_or_null("WorldObjects/FaxMachine")
## 13.6: the big paper map on the wall.
@onready var trail_map: CollisionObject2D = get_node_or_null("WorldObjects/TrailMap")
## Pemba at the monitor while Rory looks for Kanchen: the PembaNPC node in this scene.
@onready var pemba_npc: Area2D = (get_node_or_null("WorldObjects/PembaNPC") if has_node("WorldObjects/PembaNPC") else find_child("PembaNPC", true, false)) as Area2D

const PHARMACY_SCENE := "res://scenes/pharmacy_inside.tscn"

var is_exiting: bool = false
var monitor: CanvasLayer = null
var _faxing := false
var _cam5_playing := false
var _pending_toast := ""
var _pending_icon: Texture2D


func _ready() -> void:
	if player and "rory_row" in GameState:
		if "facing_col" in player:
			player.facing_col = 2 # Face Up into Ranger HQ away from the exit door
		if "facing_offset" in player:
			player.facing_offset = 2 # Face Up into Ranger HQ away from the exit door
		var p_sprite: Sprite2D = player.get_node_or_null("Sprite2D")
		if p_sprite == null:
			p_sprite = player.get_node_or_null("PlayerSprite")
		if p_sprite:
			p_sprite.frame = (GameState.rory_row * 8) + 2

	if exit_door:
		exit_door.body_entered.connect(_on_exit_door_body_entered)

	monitor = NIGHT_VISION_MONITOR.new()
	add_child(monitor)
	if dialogue_box:
		move_child(monitor, dialogue_box.get_index()) # draw below the dialogue box
		dialogue_box.event_triggered.connect(_on_dialogue_event)
		dialogue_box.dialogue_finished.connect(_on_dialogue_finished)

	if computer:
		computer.input_event.connect(_on_computer_input_event)
	if trail_map:
		trail_map.input_pickable = true
		trail_map.input_event.connect(_on_trail_map_input_event)
	if fax_machine:
		fax_machine.input_pickable = true # a StaticBody2D ignores taps unless this is on
		fax_machine.input_event.connect(_on_fax_input_event)

	# Pemba runs the monitor during the search for Kanchen (GameState.where_is).
	if pemba_npc:
		var pemba_here := GameState.is_here("pemba", "ranger_hq")
		pemba_npc.visible = pemba_here
		pemba_npc.input_pickable = pemba_here
		var pemba_col := pemba_npc.get_node_or_null("CollisionShape2D") as CollisionShape2D
		if pemba_col:
			pemba_col.disabled = not pemba_here
		var pemba_spr := pemba_npc.get_node_or_null("Sprite2D") as Sprite2D
		if pemba_spr:
			pemba_spr.frame = 4 * 8 # Pemba's row, facing down
		pemba_npc.input_event.connect(_on_pemba_input_event)


func _on_exit_door_body_entered(body: Node) -> void:
	if is_exiting or (dialogue_box and dialogue_box.is_active):
		return
	if body == player or body.name == "Player":
		is_exiting = true
		if "next_spawn_pos" in GameState:
			GameState.next_spawn_pos = ranger_exit_pos
		if "next_facing_offset" in GameState:
			GameState.next_facing_offset = 0 # Face Down away from Ranger HQ door
		if not is_inside_tree():
			return
		ScreenManager.go("res://scenes/sanctuary.tscn")


func _on_computer_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_exiting or (dialogue_box and dialogue_box.is_active):
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if player == null or computer == null or player.global_position.distance_to(computer.global_position) > 56.0:
		return
	_check_monitor()


## Tapping Pemba starts the same camera check as tapping the monitor.
func _on_pemba_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_exiting or (dialogue_box and dialogue_box.is_active):
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if player == null or pemba_npc == null or not pemba_npc.visible or player.global_position.distance_to(pemba_npc.global_position) > 56.0:
		return
	_check_monitor()


func _check_monitor() -> void:
	if "has_tap_target" in player:
		player.has_tap_target = false
	if "is_moving_to_tap" in player:
		player.is_moving_to_tap = false

	# 7.5 (older saves): Pemba still has the rope for the carrier sled.
	if _rope_due() and pemba_npc and pemba_npc.visible:
		dialogue_box.start_dialogue(DialogueLoader.get_conversation("act2_pemba_rope"))
		return
	# 9.5: Pemba's CAM 5 footage from the night of the bait.
	if _cam5_due():
		_cam5_playing = true
		dialogue_box.start_dialogue(DialogueLoader.get_conversation("act2_hq_camera_cam5"))
		return

	var has_goggles: bool = "has_thermal_goggles" in GameState and bool(GameState.has_thermal_goggles)
	var kanchen_saved: bool = "kanchen_rescued" in GameState and bool(GameState.kanchen_rescued)
	if not has_goggles or kanchen_saved:
		if item_toast:
			item_toast.show_item(DialogueLoader.toast("hq_monitor_quiet"), 6, 2.2)
		return

	if dialogue_box:
		dialogue_box.start_dialogue(DialogueLoader.get_conversation("act2_hq_camera_kanchen"))


# --- 18.4: fax the ledger to Dr. Tenzin ---
# After the Clinic debate, tapping the fax sends every page. Then the cutaway to Kathmandu:
# Dr. Tenzin's pharmacy (pharmacy_inside.gd), and back to the Sanctuary for the night.

func _on_fax_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_exiting or (dialogue_box and dialogue_box.is_active):
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if player == null or player.global_position.distance_to(fax_machine.global_position) > 56.0:
		return
	get_viewport().set_input_as_handled()
	if "has_tap_target" in player:
		player.has_tap_target = false
	if "is_moving_to_tap" in player:
		player.is_moving_to_tap = false
	var ready_to_send := bool(GameState.act3_debate_done) and not bool(GameState.ledger_sent_to_tenzin)
	if not ready_to_send:
		if item_toast:
			item_toast.show_item(DialogueLoader.toast("hq_fax_machine"), 6, 2.2)
		return
	_faxing = true
	if "is_frozen" in player:
		player.is_frozen = true
	dialogue_box.start_dialogue(DialogueLoader.get_conversation("act3_fax_ledger"))


func _finish_fax() -> void:
	_faxing = false
	GameState.ledger_sent_to_tenzin = true
	is_exiting = true
	# Back outside HQ after the cutaway.
	GameState.fax_return_pos = ranger_exit_pos
	ScreenManager.go(PHARMACY_SCENE)


func _rope_due() -> bool:
	return bool(GameState.act2_clinic_debrief_done) and not bool(GameState.kanchen_rescued) \
		and not GameState.has_item("rope") and not bool(GameState.has_carrier_sled)


func _cam5_due() -> bool:
	return bool(GameState.act2_planting_cutscene_done) and not bool(GameState.hq_cam5_checked) \
		and not bool(GameState.tainted_bait_collected)


# --- 13.6: the trail map on the wall ---

func _on_trail_map_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_exiting or (dialogue_box and dialogue_box.is_active):
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if player == null or player.global_position.distance_to(trail_map.global_position) > 48.0:
		return
	get_viewport().set_input_as_handled()
	if "has_tap_target" in player:
		player.has_tap_target = false
	if "is_moving_to_tap" in player:
		player.is_moving_to_tap = false
	var preparing := bool(GameState.sora_healed) and not bool(GameState.act3_bakhra_cutscene_done) \
		and GameState.nights_written.has("day6")
	if preparing and not bool(GameState.trail_map_studied):
		dialogue_box.start_dialogue(DialogueLoader.get_conversation("act3_trail_map"))
	elif item_toast:
		item_toast.show_item(DialogueLoader.toast("hq_trail_map"), 3, 2.6)


func _on_dialogue_event(event_name: String) -> void:
	if event_name == "show_kanchen_footage":
		monitor.play()
	elif event_name.begins_with("cam5_"):
		monitor.cam5_step(event_name)
	elif event_name == "trail_map_done":
		GameState.trail_map_studied = true
		GameState.check_glacier_prep()
	elif event_name == "give_rope":
		if not GameState.has_item("rope"):
			GameState.add_item("rope", 1)
		_pending_toast = DialogueLoader.toast("got_rope")
		_pending_icon = GameState.get_item_icon("rope")


func _on_dialogue_finished() -> void:
	if _faxing:
		_finish_fax()
		return
	if _pending_toast != "" and item_toast:
		item_toast.show_item(_pending_toast, 4, 2.4, _pending_icon)
		_pending_toast = ""
	if _cam5_playing:
		_cam5_playing = false
		GameState.hq_cam5_checked = true
		if monitor:
			monitor.close()
		return
	if monitor and monitor.visible:
		monitor.close()
		if "hq_footage_checked" in GameState:
			GameState.hq_footage_checked = true
