extends Node2D

@onready var dialogue_box = get_node_or_null("DialogueBox")
@onready var item_toast = get_node_or_null("ItemToast")
@onready var player: CharacterBody2D = get_node_or_null("WorldObjects/Player")
@onready var pemba_npc: Area2D = get_node_or_null("WorldObjects/PembaNPC")
@onready var nima_npc: Area2D = get_node_or_null("WorldObjects/NimaNPC")
@onready var dorje_npc: Area2D = get_node_or_null("WorldObjects/DorjeNPC")
@onready var trail_sign: StaticBody2D = get_node_or_null("WorldObjects/TrailSign")
@onready var clinic_door: Area2D = get_node_or_null("WorldObjects/ClinicDoor")
@onready var ranger_door: Area2D = get_node_or_null("WorldObjects/RangerDoor")
@onready var shed_door: Area2D = get_node_or_null("WorldObjects/ShedDoor")
## D12: the door to Rory's room (sanctuary_dorm.tscn).
@onready var dorm_door: Area2D = get_node_or_null("WorldObjects/DormDoor")
@onready var north_gate_exit: Area2D = get_node_or_null("WorldObjects/NorthGateExit")
@onready var snowdrop_enclosure: Node2D = get_node_or_null("WorldObjects/SnowdropEnclosure")
## 4.5: walking up to Snowdrop's pen on the morning of Day 3.
@onready var snowdrop_pen_trigger: Area2D = get_node_or_null("WorldObjects/SnowdropPenTrigger")
## 13.5: where Pemba and Dr. Maya stand at the pens after Sora is healed.
@onready var pens_pemba_spot: Node2D = get_node_or_null("WorldObjects/PensPembaSpot")
@onready var pens_maya_spot: Node2D = get_node_or_null("WorldObjects/PensMayaSpot")
@onready var kanchen_enclosure: Node2D = get_node_or_null("WorldObjects/KanchenEnclosure")
@onready var sora_enclosure: Node2D = get_node_or_null("WorldObjects/SoraEnclosure")
@onready var chomolung_enclosure: Node2D = get_node_or_null("WorldObjects/ChomolungEnclosure")

# --- Act III: the night visit to Chomolung's pen (between the rescue and the debate) ---
## Area2D (with a CollisionShape2D) in front of Chomolung's pen. Walking into it plays the visit.
@onready var pen_trigger: Area2D = get_node_or_null("WorldObjects/ChomolungPenTrigger")
@export var pen_night_tint: Color = Color(0.42, 0.48, 0.74)
var _pen_night: bool = false
var _pen_scene_active: bool = false
var _night_tint: CanvasModulate
static var _night_intro_played: bool = false
var _night_welcome_active: bool = false
var _night_welcome_lights: Array[Node] = []
var _nima_snack_active: bool = false
var _nima_home: Vector2 = Vector2.ZERO
## Prayer flags tied across the north gate at the release (D10); stay there afterwards.
const PRAYER_FLAGS_STRING := "res://assets/sprites/prayer_flags_string.png"
# The gate is a StaticBody2D with a Sprite2D child in sanctuary.tscn; either shape works.
@onready var north_gate_sprite: Sprite2D = _sprite_of(get_node_or_null("WorldObjects/NorthGate"))

# --- Release finale (Act III) ---
## Marker2D just inside the north gate where the team gathers. Optional.
@onready var release_gather: Node2D = get_node_or_null("WorldObjects/ReleaseGather")
## Marker2D up the trail past the gate, where the leopards run off to. Optional.
@onready var release_point: Node2D = get_node_or_null("WorldObjects/ReleasePoint")
## Dr. Maya for the release (Area2D or Sprite2D, NPC sheet row 2). Optional, hidden at other times.
@onready var maya_release: Node2D = get_node_or_null("WorldObjects/MayaNPC")
## Bakhra for the final gag (Sprite2D, goat row 12). Optional, hidden until he trots in.
@onready var bakhra_release: Node2D = get_node_or_null("WorldObjects/BakhraRelease")
@export var epilogue_scene_path: String = "res://scenes/epilogue.tscn"
@export var release_maya_offset: Vector2 = Vector2(-26, 10)
@export var release_pemba_offset: Vector2 = Vector2(26, 10)
@export var release_dorje_offset: Vector2 = Vector2(-44, 18)
@export var release_nima_offset: Vector2 = Vector2(44, 18)
## Where the four leopards wait, relative to the gather point (a row, facing the gate).
@export var release_leopards_offset: Vector2 = Vector2(0, -12)
@export var release_leopard_spacing: float = 18.0
var _release_active: bool = false
var _release_leopards: Dictionary = {} # "snowdrop" -> Sprite2D
var _release_fade: ColorRect
@export var interact_distance: float = 48.0
@export var transition_delay: float = 0.08
@onready var jeep: CollisionObject2D = get_node_or_null("WorldObjects/Jeep")
## Gap between the front row (Snowdrop, Sora) and the back row (Kanchen, Chomolung).
@export var release_row_gap: float = 10.0
## The release starts when Rory walks this close to the group.
@export var release_trigger_distance: float = 40.0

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

	# Leopards stay in their enclosures from their rescue until the release finale.
	apply_story_visibility(self)
	if chomolung_enclosure == null:
		chomolung_enclosure = get_node_or_null("WorldObjects/Chomolung")
	_update_chomolung_enclosure()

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
	if dorm_door:
		dorm_door.body_entered.connect(_on_door_entered.bind("res://scenes/sanctuary_dorm.tscn"))
	if jeep:
		jeep.input_pickable = true # Static bodies ignore taps unless this is on
		jeep.input_event.connect(_on_jeep_input_event)

	if _should_give_road_snack():
		_start_road_snack.call_deferred()
	if bool(GameState.leopards_released):
		_tie_prayer_flags(false) # still fluttering on the gate after the release
	if GameState.arrival_pending:
		_start_arrival.call_deferred()
	if snowdrop_pen_trigger:
		snowdrop_pen_trigger.body_entered.connect(_on_snowdrop_pen_entered)
	if _pens_talk_due():
		_stage_pens()

	if _is_release_time():
		_stage_release()
	elif _is_radio_morning():
		_start_radio_morning()
	elif _is_day9_evening():
		_start_day9_evening()
	elif _is_pen_night():
		_start_pen_night() # last, so nothing above shows the sleeping crew again
	_set_gate_open(not _gate_should_be_shut())
	_check_bedtime.call_deferred(1.2)


# --- Chomolung in the Sanctuary (rescued in the blizzard, until the release finale) ---

func _update_chomolung_enclosure() -> void:
	if chomolung_enclosure == null:
		return
	var rescued: bool = "chomolung_rescued" in GameState and bool(GameState.chomolung_rescued)
	var released: bool = "leopards_released" in GameState and bool(GameState.leopards_released)
	var here := rescued and not released
	chomolung_enclosure.visible = here
	chomolung_enclosure.modulate = Color.WHITE # Clears any blizzard glow or fade copied from the pass
	if chomolung_enclosure is Area2D:
		var area := chomolung_enclosure as Area2D
		area.input_pickable = here
		if here and not area.input_event.is_connected(_on_chomolung_tapped):
			area.input_event.connect(_on_chomolung_tapped)


func _on_chomolung_tapped(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_transitioning or (dialogue_box and dialogue_box.is_active):
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if player == null or player.global_position.distance_to(chomolung_enclosure.global_position) > interact_distance:
		return
	get_viewport().set_input_as_handled()
	if item_toast:
		item_toast.show_item(DialogueLoader.toast("sanctuary_chomolung_resting"), 5, 3.0)


func _update_act2_npc_visibility() -> void:
	apply_story_visibility(self)


## Shows only the leopards and characters the story puts in the sanctuary right now:
## leopards in their pens from rescue until the release, and people by GameState.where_is().
## Static, so scenes that draw the sanctuary as a backdrop (the night transitions)
## get the same picture: SANCTUARY_HUB.apply_story_visibility(their_copy).
static func apply_story_visibility(root: Node) -> void:
	var released: bool = GameState.leopards_released
	var pens := [
		["SnowdropEnclosure", GameState.snowdrop_rescued],
		["KanchenEnclosure", GameState.kanchen_rescued],
		["SoraEnclosure", GameState.sora_healed],
		["ChomolungEnclosure", GameState.chomolung_rescued],
	]
	for pen_info in pens:
		var pen := root.get_node_or_null("WorldObjects/" + str(pen_info[0])) as CanvasItem
		if pen:
			pen.visible = bool(pen_info[1]) and not released
	var snowdrop := root.get_node_or_null("WorldObjects/SnowdropEnclosure") as Node2D
	if snowdrop:
		snowdrop.global_position = Vector2(400, 208)

	# People, by the shared where_is() rule.
	for npc_info in [["PembaNPC", "pemba"], ["DorjeNPC", "dorje"], ["NimaNPC", "nima"], ["MayaNPC", "maya"]]:
		var npc := root.get_node_or_null("WorldObjects/" + str(npc_info[0])) as Node2D
		if npc == null:
			continue
		var here := GameState.is_here(str(npc_info[1]), "sanctuary")
		npc.visible = here
		if npc is CollisionObject2D:
			(npc as CollisionObject2D).input_pickable = here
		var col := npc.get_node_or_null("CollisionShape2D") as CollisionShape2D
		if col:
			col.disabled = not here
	var goat := root.get_node_or_null("WorldObjects/BakhraRelease") as CanvasItem
	if goat:
		goat.visible = GameState.is_here("bakhra", "sanctuary")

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


## The line that turns Rory back at the north gate before Act I is under way.
## Both lines live in dialogue.json; {names} is filled with the crew she hasn't met yet.
func _get_north_gate_blocker_line() -> Dictionary:
	var intro_done: bool = "maya_clinic_intro_done" in GameState and bool(GameState.maya_clinic_intro_done)
	if not intro_done:
		return DialogueLoader.get_conversation("sanctuary_gate_need_intro")[0]

	var missing: Array[String] = []
	if not ("met_pemba_greeting" in GameState and bool(GameState.met_pemba_greeting)):
		missing.append("Pemba")
	if not ("met_nima_greeting" in GameState and bool(GameState.met_nima_greeting)):
		missing.append("Nima")
	if not ("met_dorje_greeting" in GameState and bool(GameState.met_dorje_greeting)):
		missing.append("Elder Dorje")

	var line: Dictionary = DialogueLoader.get_conversation("sanctuary_gate_need_crew")[0]
	line["text"] = str(line["text"]).replace("{names}", _join_names(missing))
	return line


## "Pemba", "Pemba and Nima", "Pemba, Nima and Elder Dorje"
func _join_names(names: Array[String]) -> String:
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, names.size() - 1)) + " and " + names[-1]


func _on_north_gate_entered(body: Node) -> void:
	if is_transitioning or gate_reminder_cooldown or (dialogue_box and dialogue_box.is_active):
		return
	if body != player and body.name != "Player":
		return

	if _pen_night:
		_night_turn_back(DialogueLoader.toast("sanctuary_too_dark_trail"))
		return

	# D12: a bedtime logbook entry is due, so the day is over. Rest first.
	if GameState.is_bedtime() and not _is_release_time():
		_night_turn_back(DialogueLoader.toast("sanctuary_rest_first"))
		return

	# Act III finale: the gate becomes the release instead of the way to the Foothills.
	if _is_release_time():
		_start_release()
		return

	if not _is_first_assignment_satisfied():
		_block_north_gate()
		return

	if _gear_up_due():
		_night_turn_back(DialogueLoader.toast("sanctuary_pemba_waving"))
		return
	if _pemba_talk_due():
		_night_turn_back(DialogueLoader.toast("sanctuary_pemba_waiting"))
		return
	if _glacier_prep_due():
		_night_turn_back(DialogueLoader.toast("sanctuary_get_ready_first"))
		return

	is_transitioning = true
	if not _gate_is_open():
		# Act I: Rory swings the gate open herself the first time through.
		_freeze_player(true)
		await _swing_gate_open()
		GameState.north_gate_opened = true
		if not is_inside_tree():
			return
	await get_tree().create_timer(transition_delay).timeout
	if not is_inside_tree():
		return
	ScreenManager.go("res://scenes/foothills.tscn")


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
			item_toast.show_item(DialogueLoader.toast("sanctuary_serum_to_maya"), 3, 2.6)
		return
	if not unlocked or healed:
		if item_toast:
			item_toast.show_item(DialogueLoader.toast("sanctuary_jeep_idle"), 3, 2.4)
		return

	is_transitioning = true
	ScreenManager.go("res://scenes/jeep_drive.tscn")

## 2.5 Gear up!: the morning after Night 1, Pemba (in his usual spot by Ranger HQ) hands
## over the wire cutters and two spare trail cameras before Rory heads up the north trail.
func _gear_up_due() -> bool:
	return GameState.nights_written.has("day1_night") and not bool(GameState.pemba_gear_collected) \
		and not bool(GameState.foothills_camera_checked) and not bool(GameState.snowdrop_rescued)


func _on_pemba_interacted() -> void:
	if _gear_up_due():
		_start_formatted_dialogue("act1_pemba_gear")
		return
	if _pemba_talk_due():
		_start_formatted_dialogue("act2_pemba_ready")
		return
	if _pens_talk_due():
		if maya_release is Area2D:
			_face_npc_toward_player(maya_release as Area2D, MAYA_ROW)
		_start_formatted_dialogue("act3_pens_talk")
		return
	if _is_act3_sendoff():
		_start_formatted_dialogue("act3_sendoff_pemba")
		return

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
	if _is_radio_morning() and not _radio_active:
		_start_radio_news()
		return
	if _is_act3_sendoff():
		_start_formatted_dialogue("act3_sendoff_nima")
		return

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
	if _is_act3_sendoff():
		_start_formatted_dialogue("act3_sendoff_dorje")
		return

	if _is_act1_locked():
		_start_formatted_dialogue("act2_sanctuary_dorje")
		return

	_talk_to_npc_with_greeting(
		"met_dorje_greeting",
		"greet_dorje_maya_looking",
		"act1_intro_dorje",
		"act1_intro_dorje"
	)


## Act III, from Sora's recovery until Chomolung is found: the crew's north-gate
## send-off from the novella (Chapter 11), including Dorje's Chomolung briefing.
func _is_act3_sendoff() -> bool:
	return GameState.sora_healed and not GameState.chomolung_rescued and GameState.nights_written.has("day6")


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
	if _pen_night and target_scene.ends_with("clinic_inside.tscn") and (body == player or body.name == "Player"):
		_night_turn_back(DialogueLoader.toast("sanctuary_everyone_asleep"))
		return
	if (body == player or body.name == "Player") and GameState.is_bedtime() \
			and not target_scene.ends_with("sanctuary_dorm.tscn"):
		_night_turn_back(DialogueLoader.toast("sanctuary_getting_late"))
		return
	if body == player or body.name == "Player":
		is_transitioning = true
		await get_tree().create_timer(transition_delay).timeout
		if not is_inside_tree():
			return
		ScreenManager.go(target_scene)


func _on_dialogue_event(event_name: String) -> void:
	if _release_active:
		_on_release_event(event_name)
		return
	match event_name:
		"give_tea_flatbread":
			if not GameState.has_item("tea_flatbread"):
				GameState.add_item("tea_flatbread", 1)
			GameState.nima_snack_given = true
		"give_logbook":
			GameState.add_item("field_logbook", 1)
			pending_toast_text = DialogueLoader.toast("got_field_logbook")
			pending_toast_frame = 3
		"give_bait", "refill_bait":
			GameState.set_item_count("alpine_bait", 3)
			pending_toast_text = DialogueLoader.toast("got_alpine_bait")
			pending_toast_frame = 5
		"drive_jeep":
			_arrival_drive_in()
		"rory_exits_jeep":
			_arrival_rory_steps_out()
		"honk_horn":
			_arrival_honk()
		"maya_approaches":
			_arrival_maya_walks_over()
		"give_logbook":
			GameState.has_field_logbook = true
		"gear_up_done":
			GameState.pemba_gear_collected = true
		"pemba_ready_done":
			GameState.pemba_foothills_talk = true
		"pens_talk_done":
			GameState.pens_talk_done = true
			_pens_night_pending = true
		"gear_packed":
			GameState.gear_packed_with_maya = true
			GameState.check_glacier_prep()
		"dorje_briefing_done":
			GameState.dorje_chomolung_heard = true
			GameState.check_glacier_prep()
		"give_act1_gear":
			if not GameState.has_item("wire_cutters"):
				GameState.add_item("wire_cutters", 1)
			if not GameState.has_item("solar_camera"):
				GameState.add_item("solar_camera", 2)
			pending_toast_text = DialogueLoader.toast("got_cutters_and_cameras")
			pending_toast_frame = 6


func _on_release_event(event_name: String) -> void:
	match event_name:
		"tie_prayer_flags":
			_tie_prayer_flags(true)
		"open_gate":
			_open_north_gate()
		"release_snowdrop":
			_release_leopard("snowdrop")
		"release_kanchen":
			_release_leopard("kanchen")
		"release_sora":
			_release_leopard("sora")
		"release_chomolung":
			_release_leopard("chomolung")
		"bakhra_arrives":
			_bakhra_arrives()
		"leopards_released":
			if "leopards_released" in GameState:
				GameState.leopards_released = true


func _on_dialogue_finished() -> void:
	if _pens_night_pending:
		# Night 5 (Day 6) is due: the logbook says rest, and the gate and doors wait (is_bedtime).
		_pens_night_pending = false
		_check_bedtime.call_deferred(0.3)
	if _arrival_stage != "":
		_arrival_next()
		return
	if _night_welcome_active:
		_night_welcome_active = false
		_end_night_welcome()
		return
	if _nima_snack_active:
		_nima_snack_active = false
		_finish_road_snack()
		return
	if _pen_scene_active:
		_pen_scene_active = false
		_end_pen_night()
		return
	if _goodnight_active:
		_goodnight_active = false
		_end_goodnight()
		return
	if _snowdrop_visit_active:
		_snowdrop_visit_active = false
		_end_snowdrop_visit()
		return
	if _radio_active:
		_radio_active = false
		_end_radio_news()
		return
	if _release_active:
		_release_active = false
		_finish_release()
		return
	if active_npc:
		var sprite: Sprite2D = active_npc.get_node_or_null("Sprite2D")
		if sprite:
			sprite.frame = active_npc_row * 8
		active_npc = null
	if _pens_staged:
		_face_pens_spots() # back to their marker facing (Maya up, Pemba right)

	if pending_toast_text != "" and item_toast:
		var msg: String = pending_toast_text
		pending_toast_text = ""
		item_toast.show_item(msg, pending_toast_frame, 2.6)
		_check_bedtime(3.0) # after that toast has had its moment
	else:
		_check_bedtime(0.4)


# --- Prologue arrival: the Jeep drives in through the west gate ---
# Set up by prologue.gd (GameState.arrival_pending). The Jeep starts outside the west gate
# and pulls into its parking spot (where it sits in the scene), Rory steps out and looks
# around, the horn beeps, Dr. Maya walks over from the Clinic and hands over the Field
# Logbook (act1_arrival_maya), then walks back inside.

const ARRIVAL_DRIVE_FROM := Vector2(-150, 0) # how far outside the west gate the Jeep starts
const ARRIVAL_RORY_OFFSET := Vector2(17, 4)  # where Rory steps out, beside the Jeep
const ARRIVAL_MAYA_GAP := Vector2(16, 0)     # where Dr. Maya stops, beside Rory
var _arrival_stage := ""
var _arrival_park := Vector2.ZERO
var _arrival_maya_door := Vector2.ZERO
var _arrival_maya_in := false
var _arrival_jeep_tween: Tween


func _start_arrival() -> void:
	GameState.arrival_pending = false
	if jeep == null or player == null:
		return
	_arrival_stage = "drive"
	_arrival_park = jeep.global_position
	jeep.global_position = _arrival_park + ARRIVAL_DRIVE_FROM
	player.global_position = _arrival_park + ARRIVAL_RORY_OFFSET
	player.visible = false
	_stop_and_freeze_player()
	if "facing_col" in player:
		player.facing_col = 0
	var clinic := get_node_or_null("WorldObjects/Clinic") as Node2D
	_arrival_maya_door = (clinic.global_position + Vector2(0, 4)) if clinic else _arrival_park + Vector2(60, -10)
	if maya_release:
		maya_release.visible = false
	await get_tree().create_timer(0.5).timeout
	if is_inside_tree():
		_start_formatted_dialogue("prologue_jeep_arrival")


func _arrival_drive_in() -> void:
	if jeep == null:
		return
	_arrival_jeep_tween = create_tween()
	_arrival_jeep_tween.tween_property(jeep, "global_position", _arrival_park, 2.4) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _arrival_park_now() -> void:
	if _arrival_jeep_tween and _arrival_jeep_tween.is_running():
		_arrival_jeep_tween.kill()
	if jeep:
		jeep.global_position = _arrival_park


func _arrival_rory_steps_out() -> void:
	_arrival_park_now()
	if player == null:
		return
	player.visible = true
	if not ("facing_col" in player):
		return
	for col in [0, 4, 6, 0]: # looks around at the mountains
		player.facing_col = col
		await get_tree().create_timer(0.55).timeout
		if not is_inside_tree() or _arrival_maya_in:
			return


func _arrival_honk() -> void:
	_arrival_park_now()
	if player:
		player.visible = true
	if ResourceLoader.exists("res://audio/sfx/jeep_horn.ogg"):
		var horn := AudioStreamPlayer.new()
		horn.stream = load("res://audio/sfx/jeep_horn.ogg")
		horn.bus = "SFX"
		add_child(horn)
		horn.play()
		horn.finished.connect(horn.queue_free)
	var spr := _sprite_of(jeep)
	if spr:
		var home := spr.position
		var bounce := create_tween()
		bounce.tween_property(spr, "position", home + Vector2(0, -3), 0.1)
		bounce.tween_property(spr, "position", home, 0.1)
	await get_tree().create_timer(1.2).timeout
	if is_inside_tree():
		_arrival_maya_walks_over()


func _arrival_maya_walks_over() -> void:
	if _arrival_maya_in or maya_release == null or player == null:
		return
	_arrival_maya_in = true
	if "facing_col" in player:
		player.facing_col = 6 # turns to Dr. Maya
	maya_release.global_position = _arrival_maya_door
	maya_release.visible = true
	_arrival_walk(maya_release, MAYA_ROW, player.global_position + ARRIVAL_MAYA_GAP, 1.4, 4)


func _arrival_next() -> void:
	match _arrival_stage:
		"drive":
			_arrival_park_now()
			_arrival_maya_walks_over()
			_arrival_stage = "welcome"
			await get_tree().create_timer(0.6).timeout
			if is_inside_tree():
				_start_formatted_dialogue("act1_arrival_maya")
		"welcome":
			_arrival_stage = ""
			if item_toast:
				item_toast.show_item(DialogueLoader.toast("got_field_logbook"), 3, 3.0)
			if maya_release:
				var back := _arrival_walk(maya_release, MAYA_ROW, _arrival_maya_door, 1.4, 6)
				back.tween_callback(_arrival_maya_inside)
			if player and "is_frozen" in player:
				player.is_frozen = false
			GameState.autosave()


func _arrival_maya_inside() -> void:
	if maya_release:
		maya_release.visible = GameState.is_here("maya", "sanctuary")


## Walks an NPC (shared walk sheet, 8 columns per row) to a point, stepping as it goes,
## then stands facing end_col. Returns the tween, so more can be chained on it.
func _arrival_walk(npc: Node2D, row: int, to: Vector2, duration: float, end_col: int) -> Tween:
	var tw := create_tween()
	tw.tween_method(_arrival_walk_step.bind(npc, row, npc.global_position, to, duration), 0.0, 1.0, duration)
	tw.tween_callback(_set_sheet_frame.bind(_sprite_of(npc), row, end_col))
	return tw


func _arrival_walk_step(t: float, npc: Node2D, row: int, from: Vector2, to: Vector2, duration: float) -> void:
	npc.global_position = from.lerp(to, t)
	var col := 6 if to.x >= from.x else 4
	var spr := _sprite_of(npc)
	if spr:
		_set_sheet_frame(spr, row, col + (int(t * duration / 0.2) % 2))


# --- 2.5 / 5A / 4.5: the mornings of Act I and early Act II ---

## 5A Talk with Pemba: after Snowdrop is with Dr. Maya, Pemba waits by Ranger HQ until
## Rory talks to him ("Ready, partner?"); then he heads up the trail for the patrol.
func _pemba_talk_due() -> bool:
	return bool(GameState.act1_complete) and not bool(GameState.pemba_foothills_talk) \
		and not bool(GameState.act2_foothills_cutscene_done)


## 4.5 Visit Snowdrop before breakfast: the morning after Night 2. Optional.
func _snowdrop_visit_due() -> bool:
	return GameState.nights_written.has("day2_night") and not bool(GameState.snowdrop_morning_visit) \
		and not bool(GameState.act2_foothills_cutscene_done)


var _snowdrop_visit_active := false


func _on_snowdrop_pen_entered(body: Node) -> void:
	if body != player or _snowdrop_visit_active or is_transitioning or not _snowdrop_visit_due():
		return
	if dialogue_box and dialogue_box.is_active:
		return
	_snowdrop_visit_active = true
	_stop_and_freeze_player()
	var cam: Camera2D = player.get_node_or_null("Camera2D") if player else null
	if cam and snowdrop_enclosure:
		var look := (snowdrop_enclosure.global_position - player.global_position) * 0.6
		create_tween().tween_property(cam, "offset", look, 1.0).set_trans(Tween.TRANS_SINE)
	await get_tree().create_timer(0.9).timeout
	if is_inside_tree() and dialogue_box:
		dialogue_box.start_dialogue(DialogueLoader.get_conversation("act2_snowdrop_morning"))


func _end_snowdrop_visit() -> void:
	GameState.snowdrop_morning_visit = true
	var cam: Camera2D = player.get_node_or_null("Camera2D") if player else null
	if cam:
		create_tween().tween_property(cam, "offset", Vector2.ZERO, 0.8).set_trans(Tween.TRANS_SINE)
	if player and "is_frozen" in player:
		player.is_frozen = false


# --- 13.5 / 13.6: after Sora is healed, before Glacier Pass ---

const MAYA_ROW := 2
const PEMBA_ROW := 4
var _pens_staged := false


## 13.5 Talk with Pemba at the pens: Pemba (facing right) and Dr. Maya (facing up) stand
## at PensPembaSpot and PensMayaSpot until the talk is done.
func _pens_talk_due() -> bool:
	return bool(GameState.sora_healed) and not bool(GameState.pens_talk_done) \
		and not bool(GameState.act3_bakhra_cutscene_done) and not bool(GameState.chomolung_rescued)


## 13.6 Get ready for Glacier Pass: the north gate waits until all three steps are done.
func _glacier_prep_due() -> bool:
	return bool(GameState.sora_healed) and not bool(GameState.glacier_prep_done) \
		and not bool(GameState.act3_bakhra_cutscene_done) and not bool(GameState.summit_camp_cleared) \
		and not bool(GameState.chomolung_rescued)


func _stage_pens() -> void:
	_pens_staged = true
	if pemba_npc and pens_pemba_spot:
		pemba_npc.global_position = pens_pemba_spot.global_position
	if maya_release:
		if pens_maya_spot:
			maya_release.global_position = pens_maya_spot.global_position
		maya_release.visible = true
		var maya_area := maya_release as Area2D
		if maya_area:
			maya_area.input_pickable = true
			if not maya_area.input_event.is_connected(_on_pens_maya_input):
				maya_area.input_event.connect(_on_pens_maya_input)
	_face_pens_spots()


func _face_pens_spots() -> void:
	_set_sheet_frame(_sprite_of(pemba_npc), PEMBA_ROW, 6) # facing right
	_set_sheet_frame(_sprite_of(maya_release), MAYA_ROW, 2) # facing up


func _on_pens_maya_input(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_transitioning or (dialogue_box and dialogue_box.is_active) or not maya_release.visible:
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if player == null or player.global_position.distance_to(maya_release.global_position) > interact_distance:
		return
	get_viewport().set_input_as_handled()
	if "has_tap_target" in player:
		player.has_tap_target = false
	if "is_moving_to_tap" in player:
		player.is_moving_to_tap = false
	active_npc = maya_release as Area2D
	active_npc_row = MAYA_ROW
	_face_npc_toward_player(maya_release as Area2D, MAYA_ROW)
	if not bool(GameState.pens_talk_done):
		_face_npc_toward_player(pemba_npc, PEMBA_ROW)
		_start_formatted_dialogue("act3_pens_talk")
	elif not GameState.nights_written.has("day6"):
		if item_toast:
			item_toast.show_item(DialogueLoader.toast("sanctuary_getting_late"), 3, 2.6)
	elif not bool(GameState.gear_packed_with_maya):
		_start_formatted_dialogue("act3_pack_gear")
	else:
		_start_formatted_dialogue("act3_maya_pass_reminder")


# --- Act III: release finale at the north gate ---

func _is_release_time() -> bool:
	return bool(GameState.act3_debate_done) and bool(GameState.radio_news_heard) \
		and not bool(GameState.leopards_released)


# --- Act III: Day 9 evening (after the Clinic debate) ---
# 18.4 Fax the ledger from Ranger HQ (ranger_inside.gd, then the pharmacy cutaway).
# 18.5 Say goodnight to Chomolung: walk up to his pen. Then Night 7 (Rory writes Day 9 in
#      the dorm), THE LAST NIGHT caption, and dawn.
# 18.6 At dawn, everyone's at the well: talk to Nima for the radio news. Then the release.

const DORM_SCENE := "res://scenes/sanctuary_dorm.tscn"
@export var evening_tint: Color = Color(0.86, 0.74, 0.82)
var _evening := false
var _goodnight_active := false
var _radio_active := false


func _is_day9_evening() -> bool:
	return bool(GameState.act3_debate_done) and not bool(GameState.release_night_shown) \
		and not bool(GameState.leopards_released)


func _start_day9_evening() -> void:
	_evening = true
	_night_tint = CanvasModulate.new()
	_night_tint.color = evening_tint
	add_child(_night_tint)
	if pen_trigger:
		pen_trigger.monitoring = true
		if not pen_trigger.body_entered.is_connected(_on_pen_trigger_entered):
			pen_trigger.body_entered.connect(_on_pen_trigger_entered)
	var msg := "Say goodnight to Chomolung." if bool(GameState.ledger_sent_to_tenzin) \
		else "Send the ledger to Dr. Tenzin. The fax is in Ranger HQ."
	if item_toast:
		item_toast.call_deferred("show_item", msg, 3, 3.0)


func _start_goodnight() -> void:
	_goodnight_active = true
	_stop_and_freeze_player()
	var cam: Camera2D = player.get_node_or_null("Camera2D") if player else null
	if cam and chomolung_enclosure:
		var look := (chomolung_enclosure.global_position - player.global_position) * 0.6
		create_tween().tween_property(cam, "offset", look, 1.2).set_trans(Tween.TRANS_SINE)
	await get_tree().create_timer(1.0).timeout
	if is_inside_tree() and dialogue_box:
		dialogue_box.start_dialogue(DialogueLoader.get_conversation("act3_goodnight"))


## Goodnight said: to bed for Night 7 (Day 9), then THE LAST NIGHT caption, then dawn.
func _end_goodnight() -> void:
	GameState.chomolung_goodnight = true
	GameState.release_night_shown = true
	GameState.night_caption = {
		"title": "THE LAST NIGHT",
		"subtitle": "Snowdrop, Kanchen, Sora and Chomolung sleep in their pens one last time. At sunrise, they go home.",
	}
	is_transitioning = true
	GameState.logbook_night = {"entry": "day9_night", "next": _night_transition_scene()}
	ScreenManager.go(DORM_SCENE)


func _night_transition_scene() -> String:
	for path in ["res://scenes/act_transition_night.tscn", "res://scenes/act_transistion_night.tscn"]:
		if ResourceLoader.exists(path):
			return path
	return "res://scenes/sanctuary.tscn"


func _is_radio_morning() -> bool:
	return bool(GameState.act3_debate_done) and bool(GameState.release_night_shown) \
		and not bool(GameState.radio_news_heard) and not bool(GameState.leopards_released)


func _start_radio_morning() -> void:
	if item_toast:
		item_toast.call_deferred("show_item", "Everyone's gathered at the well. Talk to Nima.", 3, 3.0)


func _start_radio_news() -> void:
	_radio_active = true
	_stop_and_freeze_player()
	_start_formatted_dialogue("act3_radio_news")


func _end_radio_news() -> void:
	GameState.radio_news_heard = true
	GameState.syndicate_arrested = true
	if player and "is_frozen" in player:
		player.is_frozen = false
	_stage_release()
	_set_gate_open(not _gate_should_be_shut())
	GameState.autosave()


func _stop_and_freeze_player() -> void:
	if player == null:
		return
	if "has_tap_target" in player:
		player.has_tap_target = false
	if "is_moving_to_tap" in player:
		player.is_moving_to_tap = false
	if "target_position" in player:
		player.target_position = player.global_position
	if "is_frozen" in player:
		player.is_frozen = true


func _gather_point() -> Vector2:
	if release_gather:
		return release_gather.global_position
	if north_gate_exit:
		return north_gate_exit.global_position + Vector2(0, 36)
	return Vector2.ZERO


func _trail_point() -> Vector2:
	if release_point:
		return release_point.global_position
	if north_gate_exit:
		return north_gate_exit.global_position + Vector2(0, -90)
	return _gather_point() + Vector2(0, -120)


## Sets a sprite's frame on the shared sheet (row * 8 + col), or on its own one-row sheet.
func _set_sheet_frame(spr: Sprite2D, row: int, col: int) -> void:
	if spr == null:
		return
	var f := (row * 8) + col
	spr.frame = f if f < spr.hframes * spr.vframes else col


func _sprite_of(node: Node) -> Sprite2D:
	if node == null:
		return null
	if node is Sprite2D:
		return node as Sprite2D
	var direct := node.get_node_or_null("Sprite2D") as Sprite2D
	if direct:
		return direct
	var found := node.find_children("*", "Sprite2D", true, false)
	return found[0] as Sprite2D if found.size() > 0 else null


func _stage_release() -> void:
	var gather := _gather_point()

	# The team waits by the gate, facing Rory as he walks up.
	for info in [[maya_release, release_maya_offset, 2], [pemba_npc, release_pemba_offset, 4],
			[dorje_npc, release_dorje_offset, 3], [nima_npc, release_nima_offset, 5]]:
		var npc: Node2D = info[0]
		if npc == null:
			continue
		npc.visible = true
		npc.global_position = gather + info[1]
		if npc is Area2D:
			(npc as Area2D).input_pickable = false # No chatting mid-finale
		_set_sheet_frame(_sprite_of(npc), info[2], 0)

	# The pens are empty: all four leopards wait in a row by the gate, facing the trail.
	var lineup := [["snowdrop", snowdrop_enclosure, 8], ["kanchen", kanchen_enclosure, 9],
			["sora", sora_enclosure, 10], ["chomolung", chomolung_enclosure, 11]]
	var world := get_node_or_null("WorldObjects")
	for i in lineup.size():
		var key: String = lineup[i][0]
		var pen: Node2D = lineup[i][1]
		var row: int = lineup[i][2]
		var src := _sprite_of(pen)
		if pen:
			pen.visible = false
		if src == null or world == null:
			continue
		var cat := Sprite2D.new()
		cat.texture = src.texture
		cat.hframes = src.hframes
		cat.vframes = src.vframes
		cat.scale = src.global_scale
				# Two staggered rows: Snowdrop and Sora in front, Kanchen and Chomolung behind.
		var s := release_leopard_spacing
		var spots := [Vector2(-s * 0.5, 0), Vector2(-s, -release_row_gap), Vector2(s * 0.5, 0), Vector2(s, -release_row_gap)]
		cat.global_position = gather + release_leopards_offset + spots[i]
		_set_sheet_frame(cat, row, 2) # Facing up, toward the gate
		cat.set_meta("row", row)
		world.add_child(cat)
		_release_leopards[key] = cat

	if bakhra_release:
		bakhra_release.visible = false
	if item_toast:
		item_toast.call_deferred("show_item", "Everyone's waiting at the north gate. Walk up to say goodbye.", 3, 3.0)

func _start_release() -> void:
	if _release_active:
		return
	_release_active = true
	if player:
		if "has_tap_target" in player:
			player.has_tap_target = false
		if "is_moving_to_tap" in player:
			player.is_moving_to_tap = false
		if "target_position" in player:
			player.target_position = player.global_position
		if "facing_col" in player:
			player.facing_col = 2 # Facing up, toward the gate
		if "is_frozen" in player:
			player.is_frozen = true
	_start_formatted_dialogue("act3_release")
	if dialogue_box and not dialogue_box.is_active:
		# Dialogue missing from dialogue.json: don't leave the player stuck.
		push_warning("act3_release not found in dialogue.json")
		_release_active = false
		if player and "is_frozen" in player:
			player.is_frozen = false


func _release_leopard(key: String) -> void:
	var cat: Sprite2D = _release_leopards.get(key)
	if cat == null:
		return
	var row: int = int(cat.get_meta("row", 8))
	var gate := north_gate_exit.global_position if north_gate_exit else cat.global_position + Vector2(0, -40)
	var trail := _trail_point()
	var t := create_tween()
	# Walk to the gate, then up the trail, using the up-facing walk frames.
	for target in [gate, trail]:
		var from := cat.global_position if target == gate else gate
		var secs := clampf(from.distance_to(target) / 45.0, 0.6, 3.0)
		t.tween_method(func(p: float) -> void:
			cat.global_position = from.lerp(target, p)
			_set_sheet_frame(cat, row, 2 + (int(p * secs / 0.2) % 2)), 0.0, 1.0, secs)
	t.tween_property(cat, "modulate:a", 0.0, 0.5)
	t.tween_callback(func(): cat.visible = false)

func _process(_delta: float) -> void:
	# Start the release as soon as Rory walks up to the group.
	if _release_active or not _is_release_time() or player == null:
		return
	if dialogue_box and dialogue_box.is_active:
		return
	if player.global_position.distance_to(_gather_point()) <= release_trigger_distance:
		_start_release()

func _bakhra_arrives() -> void:
	var spr := _sprite_of(bakhra_release)
	if bakhra_release == null or spr == null:
		return
	var from := _trail_point()
	var to := _gather_point() + Vector2(0, -26)
	bakhra_release.global_position = from
	bakhra_release.visible = true
	var secs := clampf(from.distance_to(to) / 50.0, 1.0, 3.0)
	var t := create_tween()
	t.tween_method(func(p: float) -> void:
		bakhra_release.global_position = from.lerp(to, p)
		_set_sheet_frame(spr, 12, int(p * secs / 0.2) % 2), 0.0, 1.0, secs) # Trotting down (cols 0-1)
	t.tween_callback(_set_sheet_frame.bind(spr, 12, 0))


func _finish_release() -> void:
	if "leopards_released" in GameState:
		GameState.leopards_released = true

	# Fade to black, then the epilogue.
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	_release_fade = ColorRect.new()
	_release_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_release_fade.color = Color(0.03, 0.05, 0.10, 0.0)
	_release_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_release_fade)
	var t := create_tween()
	t.tween_interval(0.6)
	t.tween_property(_release_fade, "color:a", 1.0, 1.6)
	await t.finished
	if not is_inside_tree():
		return

	if ResourceLoader.exists(epilogue_scene_path):
		is_transitioning = true
		# Night 8 (Day 10): the last page in bed, then the epilogue.
		if not GameState.send_to_bed(["day10"], epilogue_scene_path):
			ScreenManager.go(epilogue_scene_path)
		return

	# No epilogue scene yet: fade back in and let the player wander.
	push_warning("Epilogue scene not found at " + epilogue_scene_path)
	var back := create_tween()
	back.tween_property(_release_fade, "color:a", 0.0, 1.0)
	if player and "is_frozen" in player:
		player.is_frozen = false
	if item_toast:
		item_toast.show_item(DialogueLoader.toast("sanctuary_leopards_free"), 3, 3.5)


# --- Act III: night visit to Chomolung's pen (novella chapter 14) ---
# After the blizzard rescue, Rory comes home after dark. The sanctuary is asleep and every
# pen has a leopard in it. Walking up to Chomolung's pen plays the visit; then it's morning
# and the crew is waiting in the Clinic for the debate.

func _is_pen_night() -> bool:
	return bool(GameState.chomolung_rescued) and not bool(GameState.chomolung_pen_visited) \
		and not bool(GameState.act3_debate_done)


func _start_pen_night() -> void:
	_pen_night = true
	_night_tint = CanvasModulate.new()
	_night_tint.color = pen_night_tint
	add_child(_night_tint)
	# The crew is asleep: nobody in the courtyard tonight.
	for npc in [pemba_npc, nima_npc, dorje_npc, maya_release]:
		if npc:
			npc.visible = false
			if npc is CollisionObject2D:
				(npc as CollisionObject2D).input_pickable = false
	if pen_trigger:
		pen_trigger.monitoring = true
		if not pen_trigger.body_entered.is_connected(_on_pen_trigger_entered):
			pen_trigger.body_entered.connect(_on_pen_trigger_entered)
	else:
		push_warning("Sanctuary: add an Area2D named WorldObjects/ChomolungPenTrigger in front of Chomolung's pen.")
	if not _night_intro_played:
		_night_intro_played = true
		_stage_night_welcome()
		await get_tree().create_timer(0.7).timeout
		if is_inside_tree() and dialogue_box and not dialogue_box.is_active:
			dialogue_box.start_dialogue(DialogueLoader.get_conversation("act3_night_return"))


func _night_turn_back(message: String) -> void:
	if player:
		if "has_tap_target" in player:
			player.has_tap_target = false
		if "is_moving_to_tap" in player:
			player.is_moving_to_tap = false
		player.global_position.y += 12.0
		if "target_position" in player:
			player.target_position = player.global_position
	if item_toast:
		item_toast.show_item(message, 3, 2.6)


func _on_pen_trigger_entered(body: Node) -> void:
	if body != player and body.name != "Player":
		return
	if _evening and not _goodnight_active and not is_transitioning:
		if dialogue_box and dialogue_box.is_active:
			return
		if bool(GameState.ledger_sent_to_tenzin):
			_start_goodnight()
		else:
			_night_turn_back(DialogueLoader.toast("sanctuary_fax_first"))
		return
	if not _pen_night or _pen_scene_active or is_transitioning:
		return
	if dialogue_box and dialogue_box.is_active:
		return
	_pen_scene_active = true
	if player:
		if "has_tap_target" in player:
			player.has_tap_target = false
		if "is_moving_to_tap" in player:
			player.is_moving_to_tap = false
		if "target_position" in player:
			player.target_position = player.global_position
		if "is_frozen" in player:
			player.is_frozen = true
	# Ease the camera over to Chomolung's pen while Rory looks in.
	var cam: Camera2D = player.get_node_or_null("Camera2D") if player else null
	if cam and chomolung_enclosure:
		var look := (chomolung_enclosure.global_position - player.global_position) * 0.6
		create_tween().tween_property(cam, "offset", look, 1.2).set_trans(Tween.TRANS_SINE)
	await get_tree().create_timer(1.0).timeout
	if is_inside_tree() and dialogue_box:
		dialogue_box.start_dialogue(DialogueLoader.get_conversation("act3_pen_visit"))


func _end_pen_night() -> void:
	GameState.chomolung_pen_visited = true
	_pen_night = false
	# Night 6: two pages in bed (Day 8 night, then the short "late" one); wake in the room.
	if not GameState.nights_written.has("day8_late"):
		is_transitioning = true
		GameState.send_to_bed(["day8_night", "day8_late"], "", "Morning. The crew is waiting in the Clinic.")
		return
	var layer := CanvasLayer.new()
	layer.layer = 25
	add_child(layer)
	var fade := ColorRect.new()
	fade.color = Color(0.03, 0.05, 0.10, 0.0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(fade)
	var out := create_tween()
	out.tween_property(fade, "color:a", 1.0, 1.2)
	await out.finished

	# Morning: lights up, camera back on Rory, the crew back where the story puts them.
	if _night_tint:
		_night_tint.queue_free()
		_night_tint = null
	var cam: Camera2D = player.get_node_or_null("Camera2D") if player else null
	if cam:
		cam.offset = Vector2.ZERO
	apply_story_visibility(self)
	_update_act2_npc_visibility()
	await get_tree().create_timer(0.6).timeout

	var back := create_tween()
	back.tween_property(fade, "color:a", 0.0, 1.4)
	await back.finished
	layer.queue_free()
	if player and "is_frozen" in player:
		player.is_frozen = false
	if item_toast:
		item_toast.show_item(DialogueLoader.toast("sanctuary_crew_waiting"), 3, 3.0)
	GameState.autosave()


# --- D8: Nima's tea and flatbread before the Kathmandu drive (novella chapter 9) ---
# After Dr. Maya's briefing, Rory steps out of the Clinic and Nima hurries over from the
# well with a thermos and flatbread, then goes back to her spot. Plays once.

func _should_give_road_snack() -> bool:
	return bool(GameState.kathmandu_unlocked) and not GameState.has_item("sora_antidote") \
		and not bool(GameState.sora_healed) and not bool(GameState.nima_snack_given) \
		and nima_npc != null and nima_npc.visible and player != null


func _start_road_snack() -> void:
	if dialogue_box == null or (dialogue_box.is_active):
		return
	_nima_snack_active = true
	_freeze_player(true)
	_nima_home = nima_npc.global_position
	await _walk_npc(nima_npc, 5, player.global_position + Vector2(18, 4), 1.1)
	_set_sheet_frame(_sprite_of(nima_npc), 5, 4) # facing left, toward Rory
	dialogue_box.start_dialogue(DialogueLoader.get_conversation("act2_nima_road_snack"))


func _finish_road_snack() -> void:
	if item_toast:
		item_toast.show_item(DialogueLoader.toast("got_tea_and_flatbread"), 3, 2.8, GameState.get_item_icon("tea_flatbread"))
	_freeze_player(false)
	await _walk_npc(nima_npc, 5, _nima_home, 1.1)
	_set_sheet_frame(_sprite_of(nima_npc), 5, 0)


# --- D9: the crew waits at the north gate with flashlights (novella chapter 13) ---
# For the arrival line on the night after Chomolung's rescue. Spots can be set with
# optional Marker2Ds WorldObjects/NightWelcomeMaya, NightWelcomeNima, NightWelcomeDorje.

func _stage_night_welcome() -> void:
	var gate := north_gate_exit.global_position if north_gate_exit else Vector2(220, 20)
	var crew := [[maya_release, 2, "NightWelcomeMaya", Vector2(-22, 30)],
		[nima_npc, 5, "NightWelcomeNima", Vector2(0, 38)],
		[dorje_npc, 3, "NightWelcomeDorje", Vector2(22, 30)]]
	_night_welcome_active = true
	for info in crew:
		var npc: Node2D = info[0]
		if npc == null:
			continue
		var marker := get_node_or_null("WorldObjects/" + str(info[2])) as Node2D
		npc.global_position = marker.global_position if marker else gate + info[3]
		npc.visible = true
		npc.modulate.a = 1.0
		if npc is CollisionObject2D:
			(npc as CollisionObject2D).input_pickable = false
		_set_sheet_frame(_sprite_of(npc), info[1], 2) # facing up the trail, toward Rory
		var light := _make_flashlight()
		npc.add_child(light)
		_night_welcome_lights.append(light)


## A flashlight beam: a light shaped like a cone, pointing up from the character.
## Lights shine through the night tint, so the snow in front of them lights up.
func _make_flashlight() -> PointLight2D:
	var w := 48
	var h := 72
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var t := 1.0 - float(y) / float(h - 1) # 0 at the bottom (the torch), 1 at the far end
		var half := 2.0 + t * (w * 0.5 - 2.0)
		for x in w:
			var dx := absf(float(x) - w * 0.5)
			var a := 0.0
			if dx <= half:
				a = (1.0 - t * 0.85) * (1.0 - pow(dx / half, 2.0))
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	var light := PointLight2D.new()
	light.texture = ImageTexture.create_from_image(img)
	light.offset = Vector2(0, -h * 0.5 - 2)
	light.color = Color(1.0, 0.88, 0.55)
	light.energy = 1.1
	return light


func _end_night_welcome() -> void:
	var t := create_tween().set_parallel(true)
	for npc in [maya_release, nima_npc, dorje_npc]:
		if npc:
			t.tween_property(npc, "modulate:a", 0.0, 0.8)
	await t.finished
	for light in _night_welcome_lights:
		if is_instance_valid(light):
			light.queue_free()
	_night_welcome_lights.clear()
	for npc in [maya_release, nima_npc, dorje_npc]:
		if npc:
			npc.visible = false # off to bed
			npc.modulate.a = 1.0


# --- D10: the gate, the key and Sabitri's prayer flags (novella chapter 15) ---
# Pat can add a gate sprite as WorldObjects/NorthGate (2 frames: closed, open).

func _tie_prayer_flags(from_inventory: bool) -> void:
	if get_node_or_null("WorldObjects/GatePrayerFlags") or not ResourceLoader.exists(PRAYER_FLAGS_STRING):
		return
	var flags := Sprite2D.new()
	flags.name = "GatePrayerFlags"
	flags.texture = load(PRAYER_FLAGS_STRING)
	var width := 48.0
	flags.scale = Vector2.ONE * (width / flags.texture.get_width())
	var top := north_gate_exit.global_position + Vector2(0, -6) if north_gate_exit else Vector2(220, 14)
	if north_gate_sprite and north_gate_sprite.texture:
		var gate_h := north_gate_sprite.texture.get_height() / float(maxi(north_gate_sprite.vframes, 1))
		# Tied across the crossbeam, just under the little roof (about 30% down the frame).
		top = north_gate_sprite.global_position + Vector2(0, -gate_h * 0.2 * north_gate_sprite.global_scale.y)
	flags.global_position = top
	flags.z_index = 6
	var world := get_node_or_null("WorldObjects")
	(world if world else self).add_child(flags)
	if from_inventory:
		flags.modulate.a = 0.0
		create_tween().tween_property(flags, "modulate:a", 1.0, 0.6)
		if GameState.has_item("prayer_flags"):
			GameState.remove_item("prayer_flags", 1)
	# A gentle flutter in the wind
	var sway := create_tween().set_loops()
	sway.tween_property(flags, "skew", 0.06, 1.2).set_trans(Tween.TRANS_SINE)
	sway.tween_property(flags, "skew", -0.06, 1.2).set_trans(Tween.TRANS_SINE)


## The gate opens twice in the story: Rory's first trip out in Act I, and the release
## at the end of Act III. It stays shut while Chomolung is in the Sanctuary (from the
## rescue until the release).
func _gate_should_be_shut() -> bool:
	if bool(GameState.leopards_released):
		return false
	if bool(GameState.chomolung_rescued) or _pen_night or _is_release_time():
		return true
	return not bool(GameState.north_gate_opened)


func _gate_is_open() -> bool:
	return north_gate_sprite != null and north_gate_sprite.frame == 1


## Frame 0 = closed, frame 1 = open (north_gate.png, hframes 2).
func _set_gate_open(open: bool) -> void:
	if north_gate_sprite and north_gate_sprite.hframes * north_gate_sprite.vframes > 1:
		north_gate_sprite.frame = 1 if open else 0


## A small shove, then the gate swings open. Used in Act I and at the release.
func _swing_gate_open() -> void:
	if north_gate_sprite == null or _gate_is_open():
		return
	var home := north_gate_sprite.position
	var t := create_tween()
	t.tween_property(north_gate_sprite, "position", home + Vector2(1, 0), 0.06)
	t.tween_property(north_gate_sprite, "position", home + Vector2(-1, 0), 0.06)
	t.tween_property(north_gate_sprite, "position", home, 0.06)
	await t.finished
	_set_gate_open(true)
	await get_tree().create_timer(0.35).timeout


func _open_north_gate() -> void:
	_swing_gate_open()


# --- Helpers for small walks ---

func _freeze_player(on: bool) -> void:
	if player == null:
		return
	if on:
		if "has_tap_target" in player:
			player.has_tap_target = false
		if "is_moving_to_tap" in player:
			player.is_moving_to_tap = false
		if "target_position" in player:
			player.target_position = player.global_position
	if "is_frozen" in player:
		player.is_frozen = on


## Walks a crew member (walk-sheet row) to a spot, stepping through the walk frames.
func _walk_npc(npc: Node2D, row: int, to: Vector2, time: float) -> void:
	if npc == null:
		return
	var d := to - npc.global_position
	var col := (6 if d.x > 0.0 else 4) if absf(d.x) > absf(d.y) else (0 if d.y > 0.0 else 2)
	var spr := _sprite_of(npc)
	var t := create_tween()
	t.tween_property(npc, "global_position", to, time).set_trans(Tween.TRANS_SINE)
	var steps := maxi(int(time / 0.15), 1)
	for s in steps:
		t.parallel().tween_callback(func(): _set_sheet_frame(spr, row, col + (s % 2))).set_delay(0.15 * s)
	await t.finished
	_set_sheet_frame(spr, row, col)


# --- D12: bedtime ---
# When a bedtime logbook entry becomes due (data/logbook.json), say so once per entry.
# Rory writes it in bed in her room (WorldObjects/DormDoor -> sanctuary_dorm.tscn).

var _bedtime_told := ""


var _pens_night_pending := false # the pens talk just ended: Night 5 next


## Night 4: home from the Ridge with Kanchen; Day 4 in bed before the goat footage.
func _night4_due() -> bool:
	return bool(GameState.kanchen_rescued) and not bool(GameState.act2_planting_cutscene_done) \
		and not bool(GameState.tainted_bait_collected) and not GameState.nights_written.has("day4_night")


func _go_to_bed(ids: Array, next_scene: String, morning: String) -> void:
	if not GameState.send_to_bed(ids, next_scene, morning):
		is_transitioning = false


func _check_bedtime(delay: float = 0.4) -> void:
	await get_tree().create_timer(delay).timeout
	if not is_inside_tree() or is_transitioning or _pen_night or _release_active:
		return
	if dialogue_box and dialogue_box.is_active:
		return
	var entry := GameState.bedtime_entry()
	var entry_id := str(entry.get("id", ""))
	if entry_id == "" or entry_id == _bedtime_told:
		return
	_bedtime_told = entry_id
	if item_toast:
		item_toast.show_item(str(entry.get("rest_toast", DialogueLoader.toast("rest_default"))), 3, 3.0)
