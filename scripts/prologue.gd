extends Node2D

@export var maya_start_pos: Vector2 = Vector2(144, 152) # Adjust in Inspector to match Clinic door
@export var maya_end_pos: Vector2 = Vector2(104, 176)   # Adjust in Inspector to stop beside Rory

@onready var dialogue_box = $DialogueBox
@onready var character_select: VBoxContainer = $CharacterSelect
@onready var boy_button: Button = $CharacterSelect/BoyButton
@onready var girl_button: Button = $CharacterSelect/GirlButton
@onready var name_entry_ui = get_node_or_null("NameEntryUI")
@onready var ground_layer: TileMapLayer = $GroundLayer
@onready var props_layer: TileMapLayer = get_node_or_null("PropsLayer")
@onready var himalayan_backdrop: TextureRect = $HimalayanBackdrop
@onready var clinic_sprite: Sprite2D = get_node_or_null("ClinicSprite")
@onready var gate_back_sprite: Sprite2D = get_node_or_null("GateBackSprite")
@onready var gate_front_sprite: Sprite2D = get_node_or_null("GateFrontSprite")
@onready var letter_sprite: Sprite2D = $LetterSprite
@onready var plane_sprite: Sprite2D = $PlaneSprite
@onready var jeep_sprite: Sprite2D = $JeepSprite
@onready var horn_label: Label = get_node_or_null("JeepSprite/HornLabel")
@onready var horn_sfx: AudioStreamPlayer = get_node_or_null("HornSFX")
@onready var rory_sprite: Sprite2D = $RorySprite
@onready var maya_sprite: Sprite2D = $MayaSprite
@onready var item_toast = get_node_or_null("ItemToast")

var has_field_logbook: bool = false
var pending_logbook_toast: bool = false
var selected_rory_row: int = 0 # 0 = Boy, 1 = Girl
var current_stage: String = ""
var jeep_tween: Tween
var maya_is_walking: bool = false
var maya_has_entered: bool = false
var rory_is_looking_around: bool = false
var walk_timer: float = 0.0
var walk_step: int = 0


func _ready() -> void:
	ground_layer.visible = false
	if props_layer:
		props_layer.visible = false
	himalayan_backdrop.visible = false
	if clinic_sprite:
		clinic_sprite.visible = false
	if gate_back_sprite:
		gate_back_sprite.visible = false
	if gate_front_sprite:
		gate_front_sprite.visible = false
	letter_sprite.visible = false
	plane_sprite.visible = false
	jeep_sprite.visible = false
	if horn_label:
		horn_label.visible = false
	rory_sprite.visible = false
	maya_sprite.visible = false

	boy_button.pressed.connect(func(): _on_gender_selected(0))
	girl_button.pressed.connect(func(): _on_gender_selected(1))

	if name_entry_ui and name_entry_ui.has_signal("name_confirmed"):
		name_entry_ui.name_confirmed.connect(_on_name_confirmed)

	dialogue_box.event_triggered.connect(_on_event)
	dialogue_box.dialogue_finished.connect(_on_stage_finished)


func _process(delta: float) -> void:
	if maya_is_walking:
		walk_timer += delta
		if walk_timer >= 0.16:
			walk_timer = 0.0
			walk_step = 1 - walk_step
			# Frames 20 and 21 are Dr. Maya's Left-facing walk cycle
			maya_sprite.frame = 20 + walk_step


func _on_gender_selected(rory_row: int) -> void:
	selected_rory_row = rory_row
	if "rory_row" in GameState:
		GameState.rory_row = rory_row
	rory_sprite.frame = selected_rory_row * 8
	character_select.visible = false

	if name_entry_ui and name_entry_ui.has_method("open_name_entry"):
		var default_name := "Rory"
		if "player_name" in GameState and not str(GameState.player_name).is_empty():
			default_name = str(GameState.player_name)
		name_entry_ui.call("open_name_entry", default_name)
	else:
		_play_stage("prologue_letter")


func _on_name_confirmed(chosen_name: String) -> void:
	var final_name := chosen_name.strip_edges()
	if final_name.is_empty():
		final_name = "Rory"
	if "player_name" in GameState:
		GameState.player_name = final_name
	_play_stage("prologue_letter")


func _play_stage(stage_id: String) -> void:
	current_stage = stage_id
	var active_name := "Rory"
	if "player_name" in GameState and not str(GameState.player_name).is_empty():
		active_name = str(GameState.player_name)

	var lines := DialogueLoader.get_conversation(stage_id)
	for line in lines:
		if line.has("speaker") and str(line["speaker"]).begins_with("Rory"):
			line["speaker"] = str(line["speaker"]).replace("Rory", active_name)
		if line.has("text"):
			line["text"] = str(line["text"]).replace("{player_name}", active_name).replace("Rory", active_name)

	dialogue_box.start_dialogue(lines)


func _on_event(event_name: String) -> void:
	match event_name:
		"show_letter_popup":
			letter_sprite.visible = true
		"close_letter_popup":
			letter_sprite.visible = false
		"fly_plane":
			himalayan_backdrop.visible = true
			if props_layer:
				props_layer.visible = false
			plane_sprite.visible = true
			plane_sprite.position = Vector2(-30, 85)
			create_tween().tween_property(plane_sprite, "position:x", 210.0, 3.5)
		"drive_jeep":
			himalayan_backdrop.visible = false
			plane_sprite.visible = false
			ground_layer.visible = true
			if props_layer:
				props_layer.visible = true
			if clinic_sprite:
				clinic_sprite.visible = true
			if gate_back_sprite:
				gate_back_sprite.visible = true
			if gate_front_sprite:
				gate_front_sprite.visible = true
			maya_sprite.visible = false
			maya_has_entered = false
			rory_sprite.visible = false

			if jeep_tween:
				jeep_tween.kill()
			jeep_sprite.visible = true
			jeep_sprite.position = Vector2(-30, 172)
			jeep_tween = create_tween()
			jeep_tween.tween_property(jeep_sprite, "position:x", 64.0, 2.0)
		"rory_exits_jeep":
			_finish_jeep_drive()
			rory_sprite.visible = true
			rory_sprite.position = Vector2(82, 176)
			_rory_look_around()
		"honk_horn":
			_finish_jeep_drive()
			_trigger_horn_and_maya_entrance()
		"maya_approaches":
			if not maya_has_entered:
				_spawn_and_walk_maya()
		"give_logbook":
			has_field_logbook = true
			pending_logbook_toast = true


func _finish_jeep_drive() -> void:
	if jeep_tween and jeep_tween.is_running():
		jeep_tween.kill()
	jeep_sprite.visible = true
	jeep_sprite.position.x = 64.0


func _rory_look_around() -> void:
	rory_is_looking_around = true
	var base_frame: int = selected_rory_row * 8
	rory_sprite.frame = base_frame + 0 # Facing Down

	await get_tree().create_timer(0.45).timeout
	if not rory_is_looking_around:
		return
	rory_sprite.frame = base_frame + 4 # Look Left

	await get_tree().create_timer(0.65).timeout
	if not rory_is_looking_around:
		return
	rory_sprite.frame = base_frame + 6 # Look Right

	await get_tree().create_timer(0.65).timeout
	if not rory_is_looking_around:
		return
	rory_sprite.frame = base_frame + 0 # Settle facing Down
	rory_is_looking_around = false


func _trigger_horn_and_maya_entrance() -> void:
	if horn_sfx and horn_sfx.stream:
		horn_sfx.bus = "SFX" # follows Settings > Sounds
		horn_sfx.play()
	if horn_label:
		horn_label.visible = true

	var bounce := create_tween()
	bounce.tween_property(jeep_sprite, "position:y", 169.0, 0.1)
	bounce.tween_property(jeep_sprite, "position:y", 172.0, 0.1)

	await get_tree().create_timer(1.0).timeout
	if horn_label:
		horn_label.visible = false

	await get_tree().create_timer(1.2).timeout
	if not maya_has_entered:
		_spawn_and_walk_maya()


func _spawn_and_walk_maya() -> void:
	_finish_jeep_drive()
	if not rory_sprite.visible:
		rory_sprite.visible = true
		rory_sprite.position = Vector2(82, 176)

	maya_has_entered = true
	rory_is_looking_around = false
	maya_sprite.visible = true
	maya_sprite.position = maya_start_pos
	maya_sprite.frame = 20 # Facing Left

	# Rory turns Right (+6) to face Dr. Maya as she approaches
	rory_sprite.frame = (selected_rory_row * 8) + 6

	maya_is_walking = true
	var walk_tween := create_tween()
	walk_tween.tween_property(maya_sprite, "position", maya_end_pos, 1.2)
	walk_tween.finished.connect(func():
		maya_is_walking = false
		maya_sprite.frame = 20
	)


func _on_stage_finished() -> void:
	match current_stage:
		"prologue_letter":
			_play_stage("prologue_flight")
		"prologue_flight":
			_play_stage("prologue_jeep_arrival")
		"prologue_jeep_arrival":
			_play_stage("act1_arrival_maya")
		"act1_arrival_maya":
			if "rory_row" in GameState:
				GameState.rory_row = selected_rory_row
			if "has_field_logbook" in GameState:
				GameState.has_field_logbook = has_field_logbook
			if pending_logbook_toast and item_toast:
				pending_logbook_toast = false
				item_toast.show_item("Got Field Logbook!", 3, 3.0)
				await item_toast.toast_finished
			get_tree().change_scene_to_file("res://scenes/sanctuary.tscn")
