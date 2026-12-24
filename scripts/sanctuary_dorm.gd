extends Node2D
## Rory's room at the Sanctuary (D12). A small walkable room with her bed.
##
## When a bedtime logbook entry is due (GameState.bedtime_entry(), from data/logbook.json),
## tapping the bed asks "Rest for the night?" with Save and sleep / Sleep / Not yet. Then:
## fade to night, Rory in bed writing the entry (intro, the entry's lines, outro), lights
## out, and morning in the same room with Rory beside the bed. Nothing due: "Not sleepy yet."
##
## Another scene can also send Rory straight to bed for one entry, skipping the room:
##   GameState.logbook_night = {"entry": "day10", "next": "res://scenes/epilogue.tscn"}
##   get_tree().change_scene_to_file("res://scenes/sanctuary_dorm.tscn")
##
## Scene (build in the editor):
##   SanctuaryDorm (Node2D, this script)
##   ├── Room (Sprite2D)                 sanctuary_dorm.png
##   ├── Walls (StaticBody2D)            CollisionPolygon2D(s) round the floor
##   ├── WorldObjects (Node2D, Y Sort)
##   │   ├── Player (player.tscn) + Camera2D
##   │   ├── Bed (StaticBody2D, Input Pickable)   Sprite2D (empty bed) + CollisionShape2D
##   │   ├── RoryInBed (Sprite2D, hidden)          rory_bed_logbook.png, hframes 2, over the bed
##   │   └── WakeSpot (Marker2D, optional)         where Rory stands in the morning
##   ├── ExitDoor (Area2D)               CollisionShape2D at the door
##   ├── DialogueBox, ItemToast, FieldLogbookUI   (instances, as in the other rooms)

@export var sanctuary_scene := "res://scenes/sanctuary.tscn"
## Where Rory appears in the Sanctuary when she walks out (outside the dorm door).
@export var exit_spawn_pos := Vector2(347, 113)
@export var exit_facing := 0 # down, away from the door
@export var interact_distance := 40.0
@export var fade_time := 1.0
## Colour of the room at night while she writes, then after lights out.
@export var night_tint := Color(0.72, 0.68, 0.82)
@export var lights_out_tint := Color(0.3, 0.3, 0.42)
@export var toast_frame := 3

@onready var player: Node2D = get_node_or_null("WorldObjects/Player")
@onready var bed: CollisionObject2D = get_node_or_null("WorldObjects/Bed")
@onready var rory_in_bed: Sprite2D = get_node_or_null("WorldObjects/RoryInBed")
@onready var wake_spot: Node2D = get_node_or_null("WorldObjects/WakeSpot")
@onready var exit_door: Area2D = get_node_or_null("ExitDoor")
@onready var dialogue_box: Node = get_node_or_null("DialogueBox")
@onready var item_toast: Node = get_node_or_null("ItemToast")

var _fade: ColorRect
var _tint: CanvasModulate
var _entry: Dictionary = {}
var _direct: Dictionary = {}   # GameState.logbook_night request (straight to bed)
var _sleeping := false
var _exiting := false


func _ready() -> void:
	_build_fade()
	_tint = CanvasModulate.new()
	_tint.color = Color.WHITE
	add_child(_tint)
	if rory_in_bed:
		rory_in_bed.visible = false
	if bed:
		bed.input_pickable = true # a StaticBody2D ignores taps unless this is on
		bed.input_event.connect(_on_bed_input_event)
	if exit_door:
		exit_door.body_entered.connect(_on_exit_door_entered)
	if dialogue_box:
		dialogue_box.dialogue_finished.connect(_on_dialogue_finished)
		if dialogue_box.has_signal("event_triggered"):
			dialogue_box.event_triggered.connect(_on_dialogue_event)

	if not GameState.logbook_night.is_empty():
		_direct = GameState.logbook_night.duplicate()
		GameState.logbook_night = {}
		var entry := _find_entry(str(_direct.get("entry", "")))
		if not entry.is_empty():
			_sleep(entry, true)
			return
	create_tween().tween_property(_fade, "color:a", 0.0, 0.5)


# --- The bed ---

func _on_bed_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if _sleeping or _exiting or (dialogue_box and dialogue_box.is_active):
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if get_tree().get_first_node_in_group("menu_overlay"):
		return
	if player and player.global_position.distance_to(_bed_point()) > interact_distance:
		return # too far: the tap just walks Rory over
	get_viewport().set_input_as_handled()
	_stop_player()
	var entry := GameState.bedtime_entry()
	if entry.is_empty():
		_toast("Not sleepy yet. There's still work to do!")
		return
	_ask_to_rest(entry)


func _ask_to_rest(entry: Dictionary) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	var menu := RestMenu.new(MenuOverlay.THEME_LOGBOOK)
	menu.closed.connect(layer.queue_free)
	menu.chose.connect(_on_rest_choice.bind(menu, layer, entry))
	layer.add_child(menu)


func _on_rest_choice(choice: String, menu: MenuOverlay, layer: CanvasLayer, entry: Dictionary) -> void:
	if choice == "save":
		_open_save_menu(layer, entry)
	elif choice == "sleep":
		menu.close()
		_sleep(entry, false)
	else:
		menu.close()


## Same slot picker as the Field Logbook's Save. Saves here, beside the bed, so loading
## the game puts Rory back in her room just before she goes to sleep.
func _open_save_menu(layer: CanvasLayer, entry: Dictionary) -> void:
	for child in layer.get_children():
		child.queue_free()
	var slots := SlotMenu.new(SlotMenu.Mode.SAVE, MenuOverlay.THEME_LOGBOOK)
	slots.closed.connect(layer.queue_free)
	slots.slot_chosen.connect(_on_save_slot_chosen.bind(slots, entry))
	layer.add_child(slots)


func _on_save_slot_chosen(slot: int, slots: SlotMenu, entry: Dictionary) -> void:
	GameState.set_current_slot(slot)
	var ok := GameState.save_game(scene_file_path, player.global_position if player else Vector2.ZERO)
	slots.close()
	_toast(("Slot %d saved" % slot) if ok else "Couldn't save")
	await get_tree().create_timer(0.8).timeout
	_sleep(entry, false)


func _bed_point() -> Vector2:
	var shape := bed.get_node_or_null("CollisionShape2D") as Node2D
	return shape.global_position if shape else bed.global_position


# --- The night ---

func _sleep(entry: Dictionary, direct: bool) -> void:
	_sleeping = true
	_entry = entry
	_stop_player()
	if player and "is_frozen" in player:
		player.is_frozen = true
	if not direct:
		await create_tween().tween_property(_fade, "color:a", 1.0, fade_time).finished
	MusicManager.play("night")
	if player:
		player.visible = false
	_set_bed_sprite_visible(false)
	if rory_in_bed:
		rory_in_bed.frame = 0 if int(GameState.rory_row) == 1 else 1 # 0 girl, 1 boy
		rory_in_bed.visible = true
	_tint.color = night_tint
	await create_tween().tween_property(_fade, "color:a", 0.0, fade_time).finished
	await get_tree().create_timer(0.8).timeout
	if not is_inside_tree():
		return
	if dialogue_box:
		dialogue_box.start_dialogue(_entry_lines(entry))
	else:
		_on_dialogue_finished()


## intro (narration), "Day 1, night." and each line as the Field Logbook, outro (narration).
## The last line turns the lantern down.
func _entry_lines(entry: Dictionary) -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	var intro := str(entry.get("intro", ""))
	if intro != "":
		lines.append({"speaker": "", "text": DialogueLoader.fill_tokens(intro)})
	var title := str(entry.get("title", ""))
	if title != "":
		lines.append({"speaker": "Field Logbook:", "text": DialogueLoader.fill_tokens(title + ".")})
	for line in entry.get("lines", []):
		lines.append({"speaker": "Field Logbook:", "text": DialogueLoader.fill_tokens(str(line))})
	var outro := str(entry.get("outro", ""))
	if outro != "":
		lines.append({"speaker": "", "text": DialogueLoader.fill_tokens(outro)})
	if not lines.is_empty():
		lines[-1]["event"] = "lights_out"
	return lines


func _on_dialogue_event(event_name: String) -> void:
	if event_name == "lights_out":
		create_tween().tween_property(_tint, "color", lights_out_tint, 1.4)


func _on_dialogue_finished() -> void:
	if not _sleeping:
		return
	GameState.mark_night_written(str(_entry.get("id", "")))
	await get_tree().create_timer(0.6).timeout
	await create_tween().tween_property(_fade, "color:a", 1.0, fade_time).finished

	if not _direct.is_empty():
		# Sent here for one entry: go on to the next scene.
		if _direct.has("spawn"):
			GameState.next_spawn_pos = _direct.spawn
		if _direct.has("facing"):
			GameState.next_facing_offset = int(_direct.facing)
		get_tree().call_deferred("change_scene_to_file", str(_direct.get("next", sanctuary_scene)))
		return

	# Morning, in the same room.
	if rory_in_bed:
		rory_in_bed.visible = false
	_set_bed_sprite_visible(true)
	_tint.color = Color.WHITE
	if player:
		if wake_spot:
			player.global_position = wake_spot.global_position
		player.visible = true
	MusicManager.play("indoors")
	await get_tree().create_timer(0.4).timeout
	await create_tween().tween_property(_fade, "color:a", 0.0, fade_time).finished
	if player and "is_frozen" in player:
		player.is_frozen = false
	_sleeping = false
	_toast(str(_entry.get("morning", "Morning!")))
	GameState.autosave()


func _set_bed_sprite_visible(on: bool) -> void:
	if bed == null:
		return
	var spr: Sprite2D = bed.get_node_or_null("Sprite2D") as Sprite2D
	if spr:
		spr.visible = on


# --- Leaving ---

func _on_exit_door_entered(body: Node) -> void:
	if _sleeping or _exiting or body != player:
		return
	if dialogue_box and dialogue_box.is_active:
		return
	_exiting = true
	GameState.next_spawn_pos = exit_spawn_pos
	GameState.next_facing_offset = exit_facing
	get_tree().call_deferred("change_scene_to_file", sanctuary_scene)


# --- Helpers ---

func _find_entry(entry_id: String) -> Dictionary:
	for entry: Dictionary in GameState.journal_entries():
		if str(entry.get("id", "")) == entry_id:
			return entry
	push_warning("sanctuary_dorm: no journal entry '%s' in logbook.json" % entry_id)
	return {}


func _stop_player() -> void:
	if player == null:
		return
	for prop in ["has_tap_target", "is_moving_to_tap"]:
		if prop in player:
			player.set(prop, false)
	if "target_position" in player:
		player.target_position = player.global_position


func _toast(text: String) -> void:
	if item_toast and item_toast.has_method("show_item"):
		item_toast.show_item(text, toast_frame, 2.6)


func _build_fade() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30 # above the dialogue box
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.03, 0.06, 1.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)


## "Rest for the night?" with Save and sleep / Sleep / Not yet, in the logbook's colours.
class RestMenu extends MenuOverlay:
	signal chose(choice: String)

	func build() -> void:
		title("Rest for the night?")
		var hint := label("Write today in the Field Logbook and sleep until morning.", 8, theme_colors.dim)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(hint)
		for pair in [["Save and sleep", "save"], ["Sleep", "sleep"], ["Not yet", "back"]]:
			var b := button(pair[0], theme_colors.chosen if pair[1] == "save" else theme_colors.button)
			b.pressed.connect(chose.emit.bind(pair[1]))
			body.add_child(b)
