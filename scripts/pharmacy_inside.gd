extends GameScene
## Dr. Tenzin's pharmacy (Act II): get the antitoxin, then head back out to the plaza.
## Attach to the PharmacyInside root node.
##
## Act III cutaway: after Rory faxes the ledger from Ranger HQ, this scene opens with no
## Rory: "Meanwhile, in Kathmandu...", the fax prints every page, Dr. Tenzin reads them and
## phones the Sanctuary. Then back to the Sanctuary for the night (GameState.fax_return_pos).
## Optional: WorldObjects/Fax (Sprite2D, warehouse_props.png, hframes 4, vframes 2):
## frame 6 idle, frame 7 printing.

const PLAZA_SCENE := "res://scenes/kathmandu_plaza.tscn"
const SANCTUARY_SCENE := "res://scenes/sanctuary.tscn"
const FRAME_FAX := 6
const FRAME_FAX_PRINTING := 7

@export var entry_pos: Vector2 = Vector2(88, 149) # Where Rory stands after walking in
@export var exit_pos: Vector2 = Vector2(88, 168) # Centre of the bottom archway
@export var exit_size: Vector2 = Vector2(16, 8)
@export var plaza_return_pos: Vector2 = Vector2(129, 118) # In the plaza, just BELOW the PharmacyDoor trigger
@export var interact_distance: float = 48.0

@onready var ground_layer: TileMapLayer = get_node_or_null("GroundLayer")
@onready var player: CharacterBody2D = get_node_or_null("WorldObjects/Player")
@onready var camera: Camera2D = get_node_or_null("WorldObjects/Player/Camera2D")
@onready var tenzin: CollisionObject2D = get_node_or_null("WorldObjects/TenzinNPC")
@onready var dialogue_box = get_node_or_null("DialogueBox")
@onready var item_toast = get_node_or_null("ItemToast")
@onready var fax: Sprite2D = get_node_or_null("WorldObjects/Fax")

var is_transitioning: bool = false
var _cutaway := false
var _fax_tween: Tween
var spawn_grace: bool = true
var pending_toast: String = ""


func _ready() -> void:
	_cutaway = bool(GameState.ledger_sent_to_tenzin) and not bool(GameState.tenzin_fax_seen)
	if fax:
		fax.frame = FRAME_FAX
	if not _apply_incoming_spawn() and player:
		player.global_position = entry_pos
		if "facing_col" in player:
			player.facing_col = 2 # Facing up, into the shop
		_stop_player_walk()

	_setup_camera_limits()
	_build_exit()

	if tenzin:
		tenzin.input_pickable = true
		tenzin.input_event.connect(_on_tenzin_input_event)

	if dialogue_box:
		if dialogue_box.has_signal("event_triggered"):
			dialogue_box.event_triggered.connect(_on_dialogue_event)
		if dialogue_box.has_signal("dialogue_finished"):
			dialogue_box.dialogue_finished.connect(_on_dialogue_finished)

	_fade_in(0.6)
	get_tree().create_timer(0.4).timeout.connect(func() -> void: spawn_grace = false)
	if _cutaway:
		_start_cutaway()


# --- Act III: the ledger arrives (cutaway, no Rory) ---

func _start_cutaway() -> void:
	is_transitioning = true # no exit, no menus
	if player:
		player.visible = false
		if "is_frozen" in player:
			player.is_frozen = true
		if camera and tenzin:
			camera.global_position = tenzin.global_position # look at Dr. Tenzin, not the door
	MusicManager.play("indoors")
	await get_tree().create_timer(0.8).timeout
	if is_inside_tree() and dialogue_box:
		dialogue_box.start_dialogue(DialogueLoader.get_conversation("act3_tenzin_fax"))


func _end_cutaway() -> void:
	GameState.tenzin_fax_seen = true
	_set_fax_printing(false)
	if GameState.fax_return_pos != Vector2.ZERO: # outside Ranger HQ
		GameState.next_spawn_pos = GameState.fax_return_pos
		GameState.next_facing_offset = 0
	GameState.fax_return_pos = Vector2.ZERO
	ScreenManager.go(SANCTUARY_SCENE)


func _set_fax_printing(on: bool) -> void:
	if fax == null:
		return
	if _fax_tween:
		_fax_tween.kill()
		_fax_tween = null
	fax.frame = FRAME_FAX
	if on:
		_fax_tween = create_tween().set_loops()
		_fax_tween.tween_callback(func() -> void: fax.frame = FRAME_FAX_PRINTING)
		_fax_tween.tween_interval(0.18)
		_fax_tween.tween_callback(func() -> void: fax.frame = FRAME_FAX)
		_fax_tween.tween_interval(0.18)


# --- Spawn, camera, fade ---

func _apply_incoming_spawn() -> bool:
	if player == null:
		return false
	if not ("next_spawn_pos" in GameState and "next_facing_offset" in GameState):
		return false
	if GameState.next_facing_offset == -1 or GameState.next_spawn_pos == Vector2.ZERO:
		return false
	player.global_position = GameState.next_spawn_pos
	if "facing_col" in player:
		player.facing_col = GameState.next_facing_offset
	_stop_player_walk()
	GameState.next_spawn_pos = Vector2.ZERO
	GameState.next_facing_offset = -1
	return true


func _setup_camera_limits() -> void:
	if camera == null or ground_layer == null or ground_layer.tile_set == null:
		return
	var used := ground_layer.get_used_rect()
	var tile := Vector2(ground_layer.tile_set.tile_size) * ground_layer.global_scale.abs()
	var top_left := ground_layer.global_position + Vector2(used.position) * tile
	var bottom_right := top_left + Vector2(used.size) * tile
	camera.limit_left = int(top_left.x)
	camera.limit_top = int(top_left.y)
	camera.limit_right = int(bottom_right.x)
	camera.limit_bottom = int(bottom_right.y)


func _fade_in(duration: float) -> void:
	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 30
	add_child(fade_layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.color = Color(0.03, 0.05, 0.10, 1.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(rect)
	var tw := create_tween()
	tw.tween_property(rect, "color:a", 0.0, duration)
	tw.tween_callback(fade_layer.queue_free)


# --- Exit back to the plaza ---

func _build_exit() -> void:
	var exit_area := get_node_or_null("WorldObjects/PharmacyDoor") as Area2D
	if exit_area == null:
		exit_area = Area2D.new()
		exit_area.position = exit_pos
		var shape := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = exit_size
		shape.shape = box
		exit_area.add_child(shape)
		add_child(exit_area)
	exit_area.body_entered.connect(_on_exit_entered)


func _on_exit_entered(body: Node) -> void:
	if spawn_grace or is_transitioning or body != player:
		return
	if dialogue_box and dialogue_box.is_active:
		return
	is_transitioning = true
	if "next_spawn_pos" in GameState:
		GameState.next_spawn_pos = plaza_return_pos
	if "next_facing_offset" in GameState:
		GameState.next_facing_offset = 0 # Facing down, away from the pharmacy
	ScreenManager.go(PLAZA_SCENE)


# --- Dr. Tenzin ---

func _on_tenzin_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_transitioning or (dialogue_box and dialogue_box.is_active):
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if player == null or player.global_position.distance_to(tenzin.global_position) > interact_distance:
		return
	get_viewport().set_input_as_handled()
	_stop_player_walk()

	if "sora_healed" in GameState and bool(GameState.sora_healed):
		_play_lines(DialogueLoader.get_conversation("tenzin_after_sora"))
	elif GameState.has_item("sora_antidote"):
		_play_lines(DialogueLoader.get_conversation("tenzin_hurry_back"))
	else:
		_play_lines(DialogueLoader.get_conversation("act2_tenzin_pharmacy"))


func _on_dialogue_event(event_name: String) -> void:
	match event_name:
		"fax_printing":
			_set_fax_printing(true)
		"fax_done":
			_set_fax_printing(false)
	if event_name == "give_sora_antidote" and not GameState.has_item("sora_antidote"):
		GameState.add_item("sora_antidote", 1)
		pending_toast = DialogueLoader.toast("got_antitoxin")


func _on_dialogue_finished() -> void:
	if _cutaway:
		_cutaway = false
		_end_cutaway()
		return
	_set_player_frozen(false)
	if pending_toast != "" and item_toast:
		item_toast.show_item(pending_toast, GameState.get_item_icon_frame("sora_antidote"), 2.8)
		pending_toast = ""


# --- Helpers ---

func _play_lines(lines: Array) -> void:
	if dialogue_box == null or lines.is_empty():
		return
	_set_player_frozen(true)
	dialogue_box.start_dialogue(lines)
