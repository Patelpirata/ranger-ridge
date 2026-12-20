extends Node2D
## Act III: Frost Syndicate summit camp
##
## Tasks to clear the camp (any order, except cages need the keys):
##   LedgerCrate     tap -> Poacher Ledger + Cage Keys
##   RadioTable      tap -> Radio Log
##   Generator       tap -> switched off
##   Cages/*         tap with the keys -> unlocked and left open
##   Snares/*        tap -> disarmed
##   SyndicateBanner tap -> taken down (optional, not required)
## When every required task is done: summit_camp_cleared = true, Pemba radios about the blizzard.
##
## Progress is kept in GameState.summit_camp_progress so leaving and coming back keeps it.

@onready var ground_layer: TileMapLayer = get_node_or_null("GroundLayer")
@onready var player: CharacterBody2D = get_node_or_null("WorldObjects/Player")
@onready var player_cam: Camera2D = get_node_or_null("WorldObjects/Player/Camera2D")

@onready var pass_entrance: Area2D = get_node_or_null("WorldObjects/PassEntrance")
@onready var cages_root: Node = get_node_or_null("WorldObjects/Cages")
@onready var snares_root: Node = get_node_or_null("WorldObjects/Snares")
@onready var generator: Area2D = get_node_or_null("WorldObjects/Generator")
@onready var radio_table: Area2D = get_node_or_null("WorldObjects/RadioTable")
@onready var ledger_crate: Area2D = get_node_or_null("WorldObjects/LedgerCrate")
@onready var banner: Area2D = get_node_or_null("WorldObjects/SyndicateBanner")

@onready var dialogue_box = get_node_or_null("DialogueBox")
@onready var item_toast = get_node_or_null("ItemToast")

@export var pass_scene_path: String = "res://scenes/glacier_pass.tscn"
## Where Rory appears in the Glacier Pass when walking back down (just below its NorthExit).
@export var pass_return_pos: Vector2 = Vector2(70, 80)
@export var interact_distance: float = 56.0
@export var spawn_grace_seconds: float = 0.5

## "After" frames for each prop's Sprite2D (from the before/after sheet).
## Leave at -1 to dim the prop instead, until the art is hooked up.
@export var cage_open_frame: int = -1
@export var snare_cut_frame: int = -1
@export var generator_off_frame: int = -1
@export var radio_off_frame: int = -1
@export var crate_empty_frame: int = -1
@export var banner_down_frame: int = -1

const DONE_TINT := Color(0.72, 0.74, 0.82, 1.0)

var is_transitioning: bool = false
var _spawn_grace: float = 0.0
var _progress: Dictionary = {}
var _clear_pending: bool = false
var _playing_cleared_scene: bool = false


func _ready() -> void:
	_setup_camera_limits()
	_apply_spawn()
	_load_progress()
	_init_visuals()
	_connect_signals()
	_stop_player_walk()

	if not _progress.get("arrived", false) and not _flag("summit_camp_cleared"):
		_mark("arrived")
		_play_dialogue("act3_camp_arrival")


func _process(delta: float) -> void:
	if _spawn_grace > 0.0:
		_spawn_grace -= delta


# --- Setup ---

func _flag(flag_name: String) -> bool:
	return flag_name in GameState and bool(GameState.get(flag_name))


func _load_progress() -> void:
	if "summit_camp_progress" in GameState and typeof(GameState.summit_camp_progress) == TYPE_DICTIONARY:
		_progress = GameState.summit_camp_progress
	else:
		_progress = {}


func _mark(key: String) -> void:
	_progress[key] = true
	if "summit_camp_progress" in GameState:
		GameState.summit_camp_progress = _progress


func _done(key: String) -> bool:
	return bool(_progress.get(key, false))


func _apply_spawn() -> void:
	_spawn_grace = spawn_grace_seconds
	if not player or not ("next_spawn_pos" in GameState):
		return
	if GameState.next_spawn_pos != Vector2.ZERO:
		player.global_position = GameState.next_spawn_pos
		var facing: int = int(GameState.next_facing_offset)
		if facing >= 0 and "facing_col" in player:
			player.facing_col = facing
			var spr := player.get_node_or_null("Sprite2D") as Sprite2D
			if spr:
				spr.frame = (int(GameState.rory_row) * 8) + facing
	GameState.next_spawn_pos = Vector2.ZERO
	GameState.next_facing_offset = -1


func _setup_camera_limits() -> void:
	if not ground_layer or not player_cam:
		return
	var map_rect: Rect2i = ground_layer.get_used_rect()
	var tile_size: int = 16
	player_cam.limit_left = map_rect.position.x * tile_size
	player_cam.limit_top = map_rect.position.y * tile_size
	player_cam.limit_right = map_rect.end.x * tile_size
	player_cam.limit_bottom = map_rect.end.y * tile_size


func _cages() -> Array[Area2D]:
	var list: Array[Area2D] = []
	if cages_root:
		for child in cages_root.get_children():
			if child is Area2D:
				list.append(child)
	return list


func _snares() -> Array[Area2D]:
	var list: Array[Area2D] = []
	if snares_root:
		for child in snares_root.get_children():
			if child is Area2D:
				list.append(child)
	return list


func _init_visuals() -> void:
	var cleared := _flag("summit_camp_cleared")
	for cage in _cages():
		if cleared or _done(cage.name):
			_show_done(cage, cage_open_frame)
	for snare in _snares():
		if cleared or _done(snare.name):
			_show_done(snare, snare_cut_frame)
	if generator and (cleared or _done("generator")):
		_show_done(generator, generator_off_frame)
	if radio_table and (cleared or _done("radio")):
		_show_done(radio_table, radio_off_frame)
	if ledger_crate and (cleared or _done("ledger")):
		_show_done(ledger_crate, crate_empty_frame)
	if banner and _done("banner"):
		_show_done(banner, banner_down_frame)


func _show_done(prop: Area2D, done_frame: int) -> void:
	prop.input_pickable = false
	var spr := prop.get_node_or_null("Sprite2D") as Sprite2D
	if spr == null:
		return
	if done_frame >= 0 and done_frame < spr.hframes * spr.vframes:
		spr.frame = done_frame
	else:
		spr.modulate = DONE_TINT


func _connect_signals() -> void:
	if dialogue_box:
		if dialogue_box.has_signal("event_triggered"):
			dialogue_box.event_triggered.connect(_on_dialogue_event)
		if dialogue_box.has_signal("dialogue_finished"):
			dialogue_box.dialogue_finished.connect(_on_dialogue_finished)

	if pass_entrance:
		pass_entrance.body_entered.connect(_on_pass_entrance_entered)
	for cage in _cages():
		cage.input_event.connect(_on_cage_clicked.bind(cage))
	for snare in _snares():
		snare.input_event.connect(_on_snare_clicked.bind(snare))
	if generator:
		generator.input_event.connect(_on_generator_clicked)
	if radio_table:
		radio_table.input_event.connect(_on_radio_clicked)
	if ledger_crate:
		ledger_crate.input_event.connect(_on_ledger_clicked)
	if banner:
		banner.input_event.connect(_on_banner_clicked)


# --- Tasks ---

func _on_ledger_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if _done("ledger") or not _is_left_click_in_range(event, ledger_crate):
		return
	_consume_click()
	_play_dialogue("act3_ledger_found")


func _on_radio_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if _done("radio") or not _is_left_click_in_range(event, radio_table):
		return
	_consume_click()
	_play_dialogue("act3_radio_log")


func _on_generator_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if _done("generator") or not _is_left_click_in_range(event, generator):
		return
	_consume_click()
	_mark("generator")
	_show_done(generator, generator_off_frame)
	_toast("Generator switched off!", 4)
	_check_cleared()


func _on_cage_clicked(_viewport: Node, event: InputEvent, _shape_idx: int, cage: Area2D) -> void:
	if _done(cage.name) or not _is_left_click_in_range(event, cage):
		return
	_consume_click()
	if not GameState.has_item("cage_keys"):
		_play_dialogue("act3_cage_locked")
		return
	_mark(cage.name)
	_show_done(cage, cage_open_frame)
	_toast("Cage unlocked and left open: %d of %d" % [_count_done(_cages()), _cages().size()], 4)
	_check_cleared()


func _on_snare_clicked(_viewport: Node, event: InputEvent, _shape_idx: int, snare: Area2D) -> void:
	if _done(snare.name) or not _is_left_click_in_range(event, snare):
		return
	_consume_click()
	_mark(snare.name)
	_show_done(snare, snare_cut_frame)
	_toast("Disarmed Wire Snare: %d of %d" % [_count_done(_snares()), _snares().size()], 4)
	_check_cleared()


func _on_banner_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if _done("banner") or not _is_left_click_in_range(event, banner):
		return
	_consume_click()
	_mark("banner")
	_show_done(banner, banner_down_frame)
	_toast("Took down the Frost Syndicate banner!", 3)


func _count_done(props: Array[Area2D]) -> int:
	var n := 0
	for p in props:
		if _done(p.name):
			n += 1
	return n


func _all_required_done() -> bool:
	if not (_done("ledger") and _done("radio") and _done("generator")):
		return false
	for cage in _cages():
		if not _done(cage.name):
			return false
	for snare in _snares():
		if not _done(snare.name):
			return false
	return true


func _check_cleared() -> void:
	if _flag("summit_camp_cleared") or not _all_required_done():
		return
	if "summit_camp_cleared" in GameState:
		GameState.summit_camp_cleared = true
	# Wait for any dialogue or toast that is still showing, then play Pemba's radio call.
	if dialogue_box and dialogue_box.is_active:
		_clear_pending = true
		return
	_play_cleared_scene()


func _play_cleared_scene() -> void:
	_clear_pending = false
	_playing_cleared_scene = true
	_set_player_frozen(true)
	await get_tree().create_timer(1.2).timeout
	if not _play_dialogue("act3_camp_cleared"):
		_playing_cleared_scene = false
		_set_player_frozen(false)


# --- Exit ---

func _on_pass_entrance_entered(body: Node) -> void:
	if body != player or is_transitioning or _spawn_grace > 0.0:
		return
	if dialogue_box and dialogue_box.is_active:
		return
	is_transitioning = true
	GameState.next_spawn_pos = pass_return_pos
	GameState.next_facing_offset = 0 # Face down, heading back down the pass
	get_tree().call_deferred("change_scene_to_file", pass_scene_path)


# --- Dialogue ---

func _play_dialogue(key: String) -> bool:
	var lines: Array[Dictionary] = DialogueLoader.get_conversation(key)
	if lines.is_empty() or not dialogue_box:
		return false
	_set_player_frozen(true)
	dialogue_box.start_dialogue(lines)
	return true


func _on_dialogue_event(event_name: String) -> void:
	match event_name:
		"give_ledger_and_keys":
			GameState.add_item("poacher_ledger")
			GameState.add_item("cage_keys")
			_mark("ledger")
			if ledger_crate:
				_show_done(ledger_crate, crate_empty_frame)
			_toast("Got Poacher Ledger & Cage Keys!", 3)
		"give_radio_log":
			GameState.add_item("radio_log")
			_mark("radio")
			if radio_table:
				_show_done(radio_table, radio_off_frame)
			_toast("Got Radio Log!", 3)


func _on_dialogue_finished() -> void:
	_set_player_frozen(false)
	if _playing_cleared_scene:
		_playing_cleared_scene = false
		_toast("Camp shut down! Head back down to Glacier Pass.", 3)
		return
	if _clear_pending:
		_play_cleared_scene()
		return
	# Deferred so the dialogue box has fully closed before checking.
	_check_cleared.call_deferred()


# --- Helpers (same as foothills.gd) ---

func _toast(text: String, icon_frame: int) -> void:
	if item_toast:
		item_toast.show_item(text, icon_frame, 2.4)


func _is_left_click_in_range(event: InputEvent, target: Node2D) -> bool:
	if dialogue_box and dialogue_box.is_active:
		return false
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	return player != null and target != null and target.visible and player.global_position.distance_to(target.global_position) <= interact_distance


func _set_player_frozen(frozen: bool) -> void:
	if player and "is_frozen" in player:
		player.is_frozen = frozen


func _stop_player_walk() -> void:
	if not player:
		return
	if "target_position" in player:
		player.target_position = player.global_position
	if "has_tap_target" in player:
		player.has_tap_target = false
	if "is_moving_to_tap" in player:
		player.is_moving_to_tap = false


func _consume_click() -> void:
	get_viewport().set_input_as_handled()
	_stop_player_walk()
