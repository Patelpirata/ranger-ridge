extends Node2D
## Rory's room at the Sanctuary (D12). A small walkable room with her bed.
##
## When a bedtime logbook entry is due (GameState.bedtime_entry(), from data/logbook.json),
## tapping the bed asks "Rest for the night?" with Save and sleep / Sleep / Not yet. Then:
## fade to night, the camera settles on Rory in bed, the intro narration plays in the
## dialogue box, and her Field Logbook page slides up and she writes the entry line by line
## (pencil sounds). Crossed-out numbers are written as ~old~ in logbook.json, e.g.
##   "Snow leopards in the sanctuary: ~0~ 1."
## Then the page slides away, the outro narration plays, lights out, and morning in the same
## room with Rory beside the bed. Nothing due: "Not sleepy yet."
##
## Another scene can also send Rory straight to bed for one entry, skipping the room:
##   GameState.logbook_night = {"entry": "day10", "next": "res://scenes/epilogue.tscn"}
##   ScreenManager.go("res://scenes/sanctuary_dorm.tscn")
## (or GameState.send_to_bed(["day10"], "res://scenes/epilogue.tscn")).
## "entries": ["day8_night", "day8_late"] writes several pages in one night, each with its own
## intro and outro; lights out after the last. Leave out "next" to wake up here in the room,
## with the "morning" toast (from the request, or the last entry).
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

# Sabitri's prayer flags over the window: hung on Night 5 (Day 6), taken to the north gate
# for the release. Added over the Room sprite by code, in the Room's own pixels.
const WINDOW_FLAGS := "res://assets/tiles/dorm_window_flags.png"
const WINDOW_FLAGS_POS := Vector2(-452, -348) # from the centre of sanctuary_dorm.png
const WRITE_SFX := "res://audio/sfx/pencil_write.ogg"
const ERASE_SFX := "res://audio/sfx/pencil_erase.ogg"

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

@export_group("Logbook page")
## Letters written per second.
@export var write_speed := 26.0
## Pause after a crossed-out number, while the eraser sound plays.
@export var strike_pause := 0.5
@export var pencil_volume_db := -8.0
## Seconds for the camera to settle on the bed.
@export var camera_ease_time := 1.2
## Space on screen between Rory's bed and her logbook page while she writes.
@export var page_gap := 4.0

@export_group("Lantern")
## A soft warm glow beside the bed while she writes. It goes out at lights out.
@export var lantern_glow := true
@export var lantern_offset := Vector2(-16, -10) # from the bed
@export var lantern_radius := 30.0
@export var lantern_color := Color(1.0, 0.78, 0.45, 0.32)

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
var _window_flags: Sprite2D
var _queue: Array[Dictionary] = [] # pages still to write tonight, after _entry
var _direct: Dictionary = {}   # GameState.logbook_night request (straight to bed)
var _sleeping := false
var _exiting := false
var _phase := ""               # "intro", "page", "outro" while the night plays
var _bed_cam: Camera2D
var _lantern: Sprite2D
var _page_layer: CanvasLayer


func _ready() -> void:
	_build_fade()
	_tint = CanvasModulate.new()
	_tint.color = Color.WHITE
	add_child(_tint)
	if rory_in_bed:
		rory_in_bed.visible = false
	_add_window_flags()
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
		var ids: Array = _direct.get("entries", [_direct.get("entry", "")])
		var pages: Array[Dictionary] = []
		for entry_id in ids:
			var found := _find_entry(str(entry_id))
			if not found.is_empty() and not GameState.nights_written.has(str(entry_id)):
				pages.append(found)
		if not pages.is_empty():
			_queue = pages.slice(1)
			_sleep(pages[0], true)
			return
		if _direct.has("next"): # all written already (a replayed save): just go on
			ScreenManager.go(str(_direct.next))
			return
		_direct = {}
	create_tween().tween_property(_fade, "color:a", 0.0, 0.5)
	# A night is due (the logbook says "Rest for the night"): coming in starts it.
	var due := GameState.bedtime_entry()
	if not due.is_empty():
		await get_tree().create_timer(0.8).timeout
		if is_inside_tree() and not _sleeping:
			_sleep(due, false)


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
		_toast(DialogueLoader.toast("dorm_not_sleepy"))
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
	_toast((DialogueLoader.toast("save_slot_saved") % slot) if ok else DialogueLoader.toast("save_failed"))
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
	_light_lantern()
	_settle_camera_on_bed()
	await create_tween().tween_property(_fade, "color:a", 0.0, fade_time).finished
	if str(entry.get("id", "")) == "day6" and _window_flags and not _window_flags.visible \
			and GameState.has_item("prayer_flags"):
		_window_flags.modulate.a = 0.0 # she hangs them up before she writes
		_window_flags.visible = true
		await create_tween().tween_property(_window_flags, "modulate:a", 1.0, 0.8).finished
	await get_tree().create_timer(0.6).timeout
	if not is_inside_tree():
		return
	var intro := str(entry.get("intro", ""))
	if intro != "" and dialogue_box:
		_phase = "intro"
		dialogue_box.start_dialogue([{"speaker": "", "text": DialogueLoader.fill_tokens(intro)}])
	else:
		_show_page()


## The page with her entry. When she's done, it slides away and the outro plays.
func _show_page() -> void:
	_phase = "page"
	var lines: Array[String] = []
	for line in _entry.get("lines", []):
		lines.append(DialogueLoader.fill_tokens(str(line)))
	var title := DialogueLoader.fill_tokens(str(_entry.get("title", "")))
	if title != "" and not title.ends_with("."):
		title += "."
	_page_layer = CanvasLayer.new()
	_page_layer.layer = 25 # under the fade
	add_child(_page_layer)
	var page := LogbookPage.new()
	page.write_speed = write_speed
	page.strike_pause = strike_pause
	page.write_sound = _load_sound(WRITE_SFX)
	page.erase_sound = _load_sound(ERASE_SFX)
	page.volume_db = pencil_volume_db
	_page_layer.add_child(page)
	page.placed.connect(_bring_bed_to_page)
	await page.play(title, lines)
	_page_layer.queue_free()
	_page_layer = null
	if not is_inside_tree():
		return
	var outro := str(_entry.get("outro", ""))
	if outro != "" and dialogue_box:
		_phase = "outro"
		var line := {"speaker": "", "text": DialogueLoader.fill_tokens(outro)}
		if _queue.is_empty():
			line["event"] = "lights_out"
		dialogue_box.start_dialogue([line])
	elif not _queue.is_empty():
		_next_page()
	else:
		_lights_out()
		await get_tree().create_timer(1.0).timeout
		_finish_night()


## The next page of the same night (Day 8: the night page, then the short "late" one).
func _next_page() -> void:
	GameState.mark_night_written(str(_entry.get("id", "")))
	_entry = _queue.pop_front()
	await get_tree().create_timer(0.6).timeout
	if not is_inside_tree():
		return
	var intro := str(_entry.get("intro", ""))
	if intro != "" and dialogue_box:
		_phase = "intro"
		dialogue_box.start_dialogue([{"speaker": "", "text": DialogueLoader.fill_tokens(intro)}])
	else:
		_show_page()


func _on_dialogue_event(event_name: String) -> void:
	if event_name == "lights_out":
		_lights_out()


func _lights_out() -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_tint, "color", lights_out_tint, 1.4)
	if _lantern:
		tw.tween_property(_lantern, "modulate:a", 0.0, 1.0)


func _on_dialogue_finished() -> void:
	if not _sleeping:
		return
	match _phase:
		"intro":
			_show_page()
		"outro":
			if _queue.is_empty():
				_finish_night()
			else:
				_next_page()


func _finish_night() -> void:
	_phase = ""
	GameState.mark_night_written(str(_entry.get("id", "")))
	await get_tree().create_timer(0.6).timeout
	await create_tween().tween_property(_fade, "color:a", 1.0, fade_time).finished

	if _direct.is_empty() and str(_entry.get("next", "")) != "" and ResourceLoader.exists(str(_entry.next)):
		# This night ends in a caption (Night 5: the Act II caption, then morning outside).
		for flag in _entry.get("sets", []):
			if str(flag) in GameState:
				GameState.set(str(flag), true)
		ScreenManager.go(str(_entry.next))
		return
	if _direct.has("next"):
		# Sent here for the night: go on to the next scene.
		if _direct.has("spawn"):
			GameState.next_spawn_pos = _direct.spawn
		if _direct.has("facing"):
			GameState.next_facing_offset = int(_direct.facing)
		ScreenManager.go(str(_direct.next))
		return

	# Morning, in the same room.
	if rory_in_bed:
		rory_in_bed.visible = false
	_set_bed_sprite_visible(true)
	_tint.color = Color.WHITE
	if _lantern:
		_lantern.queue_free()
		_lantern = null
	_release_camera()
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
	_toast(str(_direct.get("morning", _entry.get("morning", DialogueLoader.toast("morning_default")))))
	_direct = {}
	GameState.autosave()


# --- Camera and lantern ---

## A camera of its own eases onto the bed, leaving room for the page: the bed sits in the
## top part of a tall screen, or the left part of a wide one.
func _settle_camera_on_bed() -> void:
	if bed == null:
		return
	var vp := get_viewport_rect().size
	var from_cam := get_viewport().get_camera_2d()
	_bed_cam = Camera2D.new()
	_bed_cam.position_smoothing_enabled = false
	add_child(_bed_cam)
	var zoom := from_cam.zoom if from_cam else Vector2.ONE
	_bed_cam.zoom = zoom
	_bed_cam.global_position = from_cam.get_screen_center_position() if from_cam else _bed_point()
	_bed_cam.make_current()
	var shift := Vector2(vp.x * 0.25, 0) if vp.x > vp.y else Vector2(0, vp.y * 0.25)
	var target := _bed_point() + shift / zoom
	create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT) \
		.tween_property(_bed_cam, "global_position", target, camera_ease_time)


## The page knows its size once its lines are measured: ease the camera so the bed sits
## right beside it (above it on a tall screen, to its left on a wide one), page_gap apart.
func _bring_bed_to_page(page_rect: Rect2) -> void:
	if _bed_cam == null:
		return
	var bed_sprite: Sprite2D = rory_in_bed if rory_in_bed and rory_in_bed.visible else null
	var vp := get_viewport_rect().size
	var zoom := _bed_cam.zoom
	var center := _bed_point()
	var bed_size := Vector2(48, 32)
	if bed_sprite:
		var r := bed_sprite.get_rect()
		center = bed_sprite.to_global(r.get_center())
		bed_size = r.size * bed_sprite.global_scale.abs()
	var on_screen := bed_size * zoom
	var want := vp * 0.5
	if vp.x > vp.y: # page on the right: bed just to its left
		want.x = maxf(page_rect.position.x - page_gap - on_screen.x * 0.5, on_screen.x * 0.5 + 4.0)
	else: # page along the bottom: bed just above it
		want.y = maxf(page_rect.position.y - page_gap - on_screen.y * 0.5, on_screen.y * 0.5 + 4.0)
	var target := center - (want - vp * 0.5) / zoom
	create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT) \
		.tween_property(_bed_cam, "global_position", target, 0.6)


func _release_camera() -> void:
	if _bed_cam:
		_bed_cam.queue_free()
		_bed_cam = null
	var cam: Camera2D = null
	if player:
		cam = player.get_node_or_null("Camera2D") as Camera2D
	if cam:
		cam.make_current()


func _light_lantern() -> void:
	if not lantern_glow or bed == null:
		return
	var grad := Gradient.new()
	grad.set_color(0, Color.WHITE)
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	_lantern = Sprite2D.new()
	_lantern.texture = tex
	_lantern.scale = Vector2.ONE * (lantern_radius * 2.0 / 64.0)
	_lantern.self_modulate = lantern_color
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_lantern.material = mat
	_lantern.z_index = 5
	_lantern.global_position = bed.global_position + lantern_offset
	add_child(_lantern)
	var flicker := _lantern.create_tween().set_loops()
	flicker.tween_property(_lantern, "scale", _lantern.scale * 1.06, 0.9).set_trans(Tween.TRANS_SINE)
	flicker.tween_property(_lantern, "scale", _lantern.scale, 0.9).set_trans(Tween.TRANS_SINE)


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
	ScreenManager.go(sanctuary_scene)


# --- Helpers ---

func _add_window_flags() -> void:
	var room := get_node_or_null("Room") as Sprite2D
	if room == null or not ResourceLoader.exists(WINDOW_FLAGS):
		return
	_window_flags = Sprite2D.new()
	_window_flags.name = "WindowFlags"
	_window_flags.texture = load(WINDOW_FLAGS)
	_window_flags.position = WINDOW_FLAGS_POS
	room.add_child(_window_flags)
	_window_flags.visible = GameState.nights_written.has("day6") and GameState.has_item("prayer_flags") \
		and not bool(GameState.leopards_released)


func _find_entry(entry_id: String) -> Dictionary:
	for entry: Dictionary in GameState.journal_entries():
		if str(entry.get("id", "")) == entry_id:
			return entry
	push_warning("sanctuary_dorm: no journal entry '%s' in logbook.json" % entry_id)
	return {}


func _load_sound(path: String) -> AudioStream:
	return load(path) as AudioStream if ResourceLoader.exists(path) else null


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


## Rory's Field Logbook page: slides up (or in from the right on a wide screen), writes the
## title and each line letter by letter with a pencil sound, then slides away.
## A tap finishes the line being written; the next tap writes the next line.
class LogbookPage extends Control:
	## Where the page will sit on screen, sent once its lines are measured (before it slides in).
	signal placed(rect: Rect2)
	signal _tapped

	const LEATHER := Color("#5B3A22")
	const EDGE := Color("#D9B77A")
	const PAPER := Color("#F3E7CC")
	const RULE := Color(0.55, 0.42, 0.28, 0.22)
	const INK := Color("#3A2A1C")
	const ACCENT := Color("#7A4A26")
	const STRIKE := "#a0302a"
	const FONT_TITLE := 9
	const FONT_LINE := 8

	var write_speed := 26.0
	var strike_pause := 0.5
	var write_sound: AudioStream
	var erase_sound: AudioStream
	var volume_db := -8.0

	var _book: PanelContainer
	var _paper: RuledLines
	var _list: VBoxContainer
	var _hint: Label
	var _pencil: AudioStreamPlayer
	var _eraser: AudioStreamPlayer
	var _writing := false
	var _skip := false
	var _wide := false
	var _shown_pos := Vector2.ZERO
	var _hidden_pos := Vector2.ZERO

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP # taps anywhere move the writing on
		_pencil = _player(write_sound)
		_eraser = _player(erase_sound)
		if _pencil.stream:
			_pencil.finished.connect(_on_pencil_finished)

	func _on_pencil_finished() -> void:
		if _writing:
			_pencil.play() # keep scratching until the line is done

	func _player(stream: AudioStream) -> AudioStreamPlayer:
		var p := AudioStreamPlayer.new()
		p.stream = stream
		p.bus = "SFX" # follows Settings > Sounds
		p.volume_db = volume_db
		add_child(p)
		return p

	func play(title: String, lines: Array[String]) -> void:
		var vp := get_viewport_rect().size
		_wide = vp.x > vp.y
		_build(vp)
		var labels: Array[RichTextLabel] = []
		var parsed: Array[Dictionary] = []
		if title != "":
			parsed.append(_parse(title))
			labels.append(_add_line(parsed[-1].bbcode, FONT_TITLE, ACCENT))
		for line in lines:
			parsed.append(_parse(line))
			labels.append(_add_line(parsed[-1].bbcode, FONT_LINE, INK))
		await get_tree().process_frame # let the lines measure themselves
		_fit(vp)
		placed.emit(Rect2(_shown_pos, _book.size))
		_book.position = _hidden_pos
		await create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT) \
			.tween_property(_book, "position", _shown_pos, 0.6).finished
		for i in labels.size():
			await _write(labels[i], parsed[i])
			_hint.visible = true
			await _tapped
			_hint.visible = false
		await create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN) \
			.tween_property(_book, "position", _hidden_pos, 0.5).finished

	## Letter by letter. After a crossed-out part, the eraser sound and a short pause.
	func _write(label: RichTextLabel, line: Dictionary) -> void:
		label.visible = true
		var total: int = line.length
		var pauses: Array = line.pauses
		_skip = false
		_writing = true
		if _pencil.stream:
			_pencil.play(randf() * 0.3)
		var step := 1.0 / maxf(write_speed, 1.0)
		var shown := 0
		while shown < total and not _skip:
			shown += 1
			label.visible_characters = shown
			if pauses.has(shown):
				_pencil.stop()
				if _eraser.stream:
					_eraser.play()
				await _wait(strike_pause)
				if _pencil.stream and not _skip:
					_pencil.play(randf() * 0.3)
			else:
				await _wait(step)
		label.visible_characters = -1
		_writing = false
		_pencil.stop()

	## A timer that a tap can cut short.
	func _wait(seconds: float) -> void:
		var t := 0.0
		while t < seconds and not _skip:
			await get_tree().process_frame
			t += get_process_delta_time()

	func _gui_input(event: InputEvent) -> void:
		var pressed: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
			or (event is InputEventScreenTouch and event.pressed)
		if pressed:
			accept_event()
			_on_tap()

	func _unhandled_input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_accept"):
			get_viewport().set_input_as_handled()
			_on_tap()

	func _on_tap() -> void:
		if _writing:
			_skip = true
		else:
			_tapped.emit()

	## "~0~ 1" → the 0 crossed out in red. Returns bbcode, the letter count and where to pause.
	func _parse(text: String) -> Dictionary:
		var bb := ""
		var count := 0
		var pauses: Array[int] = []
		var parts := text.split("~")
		for i in parts.size():
			var part: String = parts[i]
			var safe := part.replace("[", "[lb]")
			count += part.length()
			if i % 2 == 1 and part != "":
				bb += "[color=%s][s]%s[/s][/color]" % [STRIKE, safe]
				pauses.append(count)
			else:
				bb += safe
		return {"bbcode": bb, "length": count, "pauses": pauses}

	func _build(vp: Vector2) -> void:
		_book = PanelContainer.new()
		_book.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var leather := StyleBoxFlat.new()
		leather.bg_color = LEATHER
		leather.border_color = EDGE
		leather.set_border_width_all(1)
		leather.set_corner_radius_all(4)
		leather.set_content_margin_all(4)
		_book.add_theme_stylebox_override("panel", leather)
		add_child(_book)

		var sheet := PanelContainer.new()
		sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var paper := StyleBoxFlat.new()
		paper.bg_color = PAPER
		paper.set_corner_radius_all(2)
		paper.content_margin_left = 8
		paper.content_margin_right = 8
		paper.content_margin_top = 6
		paper.content_margin_bottom = 12
		sheet.add_theme_stylebox_override("panel", paper)
		_book.add_child(sheet)

		_paper = RuledLines.new()
		_paper.rule_color = RULE
		_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sheet.add_child(_paper)

		_list = VBoxContainer.new()
		_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_list.add_theme_constant_override("separation", 3)
		sheet.add_child(_list)

		_hint = Label.new()
		_hint.text = "tap"
		_hint.add_theme_font_size_override("font_size", 8)
		_hint.add_theme_color_override("font_color", Color(INK, 0.5))
		_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hint.visible = false
		_book.add_child(_hint)
		_hint.size_flags_horizontal = Control.SIZE_SHRINK_END
		_hint.size_flags_vertical = Control.SIZE_SHRINK_END

		var width := minf(vp.x * 0.48, 210.0) if _wide else vp.x - 12.0
		_book.custom_minimum_size.x = width
		_book.size.x = width

	func _add_line(bbcode: String, font_size: int, color: Color) -> RichTextLabel:
		var rtl := RichTextLabel.new()
		rtl.bbcode_enabled = true
		rtl.fit_content = true
		rtl.scroll_active = false
		rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rtl.add_theme_font_size_override("normal_font_size", font_size)
		rtl.add_theme_color_override("default_color", color)
		rtl.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
		rtl.text = bbcode
		rtl.visible_characters = 0
		_list.add_child(rtl)
		return rtl

	## Height to fit every line, kept between 40% and 80% of the screen.
	func _fit(vp: Vector2) -> void:
		var content := _list.get_combined_minimum_size().y + 22.0
		var h := clampf(content, vp.y * 0.4, vp.y * 0.8) if not _wide else vp.y - 12.0
		_book.custom_minimum_size.y = h
		_book.size = Vector2(_book.size.x, h)
		_paper.line_step = float(FONT_LINE) + 4.0
		if _wide:
			_shown_pos = Vector2(vp.x - _book.size.x - 6.0, 6.0)
			_hidden_pos = Vector2(vp.x + 4.0, 6.0)
		else:
			_shown_pos = Vector2(6.0, vp.y - h + 4.0) # the bottom edge tucks off screen
			_hidden_pos = Vector2(6.0, vp.y + 4.0)


## Faint ruled lines across the page.
class RuledLines extends Control:
	var rule_color := Color(0, 0, 0, 0.2)
	var line_step := 12.0

	func _draw() -> void:
		var y := line_step + 4.0
		while y < size.y:
			draw_line(Vector2(0, y), Vector2(size.x, y), rule_color, 1.0)
			y += line_step
