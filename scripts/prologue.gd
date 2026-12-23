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

# --- Dorm opening (letter + calls home) ---
const DORM_SCENE := "res://scenes/dorm.tscn"
const DORM_SKY := Color("#0b1626")          # evening navy behind the dorm
const RORY_DORM_POS := Vector2(87, 184)     # same spot as the epilogue's dorm sprite
const RORY_DORM_SCALE := 0.08
const RORY_READING_FRAME := 12              # reading the letter (rory_girl / rory_boy sheets)
const RORY_STANDING_FRAME := 0
var _dorm: Node2D
var _dorm_rory: Sprite2D
var _phone_sheet: Texture2D                 # rory_<girl|boy>_phone.png: one 512 x 512 frame (2 side by side = listen/talk)
var _phone_frames: int = 1
var _sky_color: Color
var _fade: ColorRect

# --- Wide screens ---
# The prologue is drawn in a 180 px wide column. On a wide screen the whole column is
# moved to the middle, the sky fills the sides, and the snow and fence are extended.
const COLUMN_WIDTH := 180.0
## Prologue zoom. There's no camera here: the whole canvas is scaled around zoom_focus.
## 1.0 = as designed (180 x 320). Above 1 = closer (crops the edges).
@export_range(0.5, 3.0, 0.05) var zoom_portrait: float = 1.0
@export_range(0.5, 3.0, 0.05) var zoom_wide: float = 1.0
## The point that stays put when zooming (in the 180 x 320 column). Default: the middle.
@export var zoom_focus: Vector2 = Vector2(90, 160)
var _zoom: float = 1.0
## The flight always shows at 1.0 so the whole panorama and the plane stay in view;
## the dorm and the Jeep arrival use the Inspector zoom.
var _use_zoom: bool = true
const WIDE_BACKDROP_PATH := "res://assets/tiles/himalayan_background_wide.png"
var _shift: float = 0.0
var _tiles_extended: bool = false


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
	if dialogue_box.has_signal("line_shown"):
		dialogue_box.line_shown.connect(_on_line_shown)

	_fit_wide()
	get_viewport().size_changed.connect(_fit_wide)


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
		_start_dorm_opening()


func _on_name_confirmed(chosen_name: String) -> void:
	var final_name := chosen_name.strip_edges()
	if final_name.is_empty():
		final_name = "Rory"
	if "player_name" in GameState:
		GameState.player_name = final_name
	_start_dorm_opening()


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
			# The letter arrives as an item toast (props_sheet frame 2 = letter).
			if item_toast:
				item_toast.show_item("Got Acceptance Letter!", 2, 4.0)
			else:
				letter_sprite.visible = true
		"close_letter_popup":
			letter_sprite.visible = false
		"fly_plane":
			_use_zoom = false
			_fit_wide()
			himalayan_backdrop.visible = true
			if props_layer:
				props_layer.visible = false
			_show_backdrop_wide()
			plane_sprite.visible = true
			plane_sprite.position = Vector2(-_shift - 30.0, 85)
			# Same speed on any screen width: 240 px in 3.5 s on a phone.
			var fly_to := 180.0 + _shift + 30.0
			create_tween().tween_property(plane_sprite, "position:x", fly_to, 3.5 * (fly_to - plane_sprite.position.x) / 240.0)
			# The flyby sound, with the music dipped while it plays (audio/sfx/plane_flyby.ogg).
			MusicManager.play_stinger("plane_flyby", -8.0)
		"drive_jeep":
			_use_zoom = true
			_fit_wide()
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
			jeep_sprite.position = Vector2(-_shift - 30.0, 172)
			jeep_tween = create_tween()
			jeep_tween.tween_property(jeep_sprite, "position:x", 64.0, 2.0 * (64.0 - jeep_sprite.position.x) / 94.0)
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


const HORN_SOUND := "res://audio/sfx/jeep_horn.ogg"

func _trigger_horn_and_maya_entrance() -> void:
	# The scene needs no HornSFX node: one is made here if the sound file exists.
	if horn_sfx == null and ResourceLoader.exists(HORN_SOUND):
		horn_sfx = AudioStreamPlayer.new()
		horn_sfx.name = "HornSFX"
		horn_sfx.stream = load(HORN_SOUND)
		add_child(horn_sfx)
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
			_start_call_home()
		"prologue_call_home":
			_end_dorm_then_flight()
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


# --- Dorm opening: Rory reads the letter, then calls home ---

func _start_dorm_opening() -> void:
	var sky := get_node_or_null("SkyBackground") as ColorRect
	if sky:
		_sky_color = sky.color
		sky.color = DORM_SKY
	if ResourceLoader.exists(DORM_SCENE):
		_dorm = (load(DORM_SCENE) as PackedScene).instantiate() as Node2D
		var extras := _dorm.get_node_or_null("WorldObjects")
		if extras:
			extras.visible = false # the epilogue's sprites (and a certain dog) stay hidden here
		add_child(_dorm)
		move_child(_dorm, 1 if sky else 0)

	var is_girl := selected_rory_row == 1
	var sheet_path := "res://assets/sprites/%s.png" % ("rory_girl" if is_girl else "rory_boy")
	var phone_path := "res://assets/sprites/%s_phone.png" % ("rory_girl" if is_girl else "rory_boy")
	_phone_sheet = load(phone_path) as Texture2D if ResourceLoader.exists(phone_path) else null
	_dorm_rory = Sprite2D.new()
	_dorm_rory.texture = load(sheet_path) as Texture2D
	_dorm_rory.hframes = 4
	_dorm_rory.vframes = 4
	_dorm_rory.frame = RORY_READING_FRAME
	_dorm_rory.scale = Vector2.ONE * RORY_DORM_SCALE
	_dorm_rory.position = RORY_DORM_POS
	if _dorm:
		_dorm.add_child(_dorm_rory)
	else:
		add_child(_dorm_rory)

	dialogue_box.show_portraits = true
	dialogue_box.portrait_variant = "home"
	_play_stage("prologue_letter")


func _start_call_home() -> void:
	if _dorm_rory:
		if _phone_sheet:
			# Frames are square; keep them the same size as the 4 x 4 sheet's frames.
			var old_cell: float = float(_dorm_rory.texture.get_width()) / 4.0
			_phone_frames = maxi(roundi(float(_phone_sheet.get_width()) / float(_phone_sheet.get_height())), 1)
			_dorm_rory.texture = _phone_sheet
			_dorm_rory.hframes = _phone_frames
			_dorm_rory.vframes = 1
			_dorm_rory.frame = 0
			var new_cell: float = float(_phone_sheet.get_width()) / float(_phone_frames)
			_dorm_rory.scale = Vector2.ONE * RORY_DORM_SCALE * (old_cell / new_cell)
		else:
			_dorm_rory.frame = RORY_STANDING_FRAME
	_play_stage("prologue_call_home")


## During the call, Rory talks on Rory's own lines and listens while family speak.
func _on_line_shown(_index: int, speaker: String) -> void:
	if current_stage != "prologue_call_home" or _dorm_rory == null or _phone_sheet == null or _phone_frames < 2:
		return
	var player := str(GameState.get("player_name"))
	var is_rory := not speaker.is_empty() and (speaker.begins_with(player) or speaker.begins_with("Rory"))
	_dorm_rory.frame = 1 if is_rory else 0


func _end_dorm_then_flight() -> void:
	await _fade_to(1.0, 0.6)
	if _dorm:
		_dorm.queue_free()
		_dorm = null
	elif _dorm_rory:
		_dorm_rory.queue_free()
	_dorm_rory = null
	var sky := get_node_or_null("SkyBackground") as ColorRect
	if sky:
		sky.color = _sky_color
	dialogue_box.portrait_variant = "" # Rory in ranger kit from here on
	_play_stage("prologue_flight")
	await _fade_to(0.0, 0.6)


func _fade_to(alpha: float, seconds: float) -> void:
	if _fade == null:
		var layer := CanvasLayer.new()
		layer.layer = 10
		add_child(layer)
		_fade = ColorRect.new()
		_fade.color = Color(0, 0, 0, 0)
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
		layer.add_child(_fade)
	var t := create_tween()
	t.tween_property(_fade, "color:a", alpha, seconds)
	await t.finished


# --- Wide screens ---

func _fit_wide() -> void:
	var vp: Vector2 = get_viewport_rect().size
	var is_wide := vp.x > COLUMN_WIDTH + 1.0
	_zoom = (zoom_wide if is_wide else zoom_portrait) if _use_zoom else 1.0
	# Scale the main canvas around zoom_focus and centre the column. Dialogue, toast and
	# name entry are on their own layers, so they keep their size and place.
	var origin := Vector2(vp.x * 0.5 - zoom_focus.x * _zoom, 160.0 - zoom_focus.y * _zoom)
	get_viewport().canvas_transform = Transform2D(Vector2(_zoom, 0.0), Vector2(0.0, _zoom), origin.floor())
	# How far the visible area reaches past the column's left edge, in world pixels.
	_shift = maxf(0.0, origin.x / _zoom)
	var sky := get_node_or_null("SkyBackground") as ColorRect
	if sky:
		sky.position = Vector2(-origin.x, -origin.y) / _zoom
		sky.size = Vector2(vp.x, maxf(vp.y, 320.0)) / _zoom
	if _shift > 0.0 and not _tiles_extended:
		_tiles_extended = true
		_extend_tiles(ground_layer)
		if props_layer:
			_extend_tiles(props_layer)
	if himalayan_backdrop.visible:
		_show_backdrop_wide()


func _exit_tree() -> void:
	# The next scene's camera takes over, but don't leave the column offset behind.
	get_viewport().canvas_transform = Transform2D.IDENTITY


## Fills the extra width on each side by repeating each row's edge tiles
## (two columns deep, so alternating patterns like the fence keep their rhythm).
## Painting the extra columns by hand in the editor works too: painted cells are kept.
func _extend_tiles(layer: TileMapLayer) -> void:
	if layer == null:
		return
	var tile_px: float = 16.0
	var extra: int = ceili(_shift / tile_px) + 1
	var rows := {}
	for cell in layer.get_used_cells():
		rows[cell.y] = true
	for y in rows.keys():
		var row: int = int(y)
		var row_cells: Array[int] = []
		for cell in layer.get_used_cells():
			if cell.y == row:
				row_cells.append(cell.x)
		if row_cells.size() < 2:
			continue
		var left: int = row_cells.min()
		var right: int = row_cells.max()
		if left > 1 or right < 10:
			continue # only rows that already span the column (ground, fence), not lone props
		for i in range(1, extra + 1):
			_copy_cell(layer, Vector2i(left + ((i - 1) % 2), row), Vector2i(left - i, row))
			_copy_cell(layer, Vector2i(right - ((i - 1) % 2), row), Vector2i(right + i, row))


func _copy_cell(layer: TileMapLayer, from: Vector2i, to: Vector2i) -> void:
	if layer.get_cell_source_id(to) != -1:
		return # already painted
	var source := layer.get_cell_source_id(from)
	if source == -1:
		return
	layer.set_cell(to, source, layer.get_cell_atlas_coords(from), layer.get_cell_alternative_tile(from))


## The flight backdrop: wide art fills the screen if it exists; otherwise the portrait
## art stays in the column with the sky colour at the sides.
func _show_backdrop_wide() -> void:
	if _shift <= 0.0 or not ResourceLoader.exists(WIDE_BACKDROP_PATH):
		return
	var vp: Vector2 = get_viewport_rect().size
	himalayan_backdrop.texture = load(WIDE_BACKDROP_PATH) as Texture2D
	himalayan_backdrop.scale = Vector2.ONE
	himalayan_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	himalayan_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	himalayan_backdrop.position = Vector2(-_shift, 0.0)
	himalayan_backdrop.size = Vector2(vp.x / _zoom, 320.0)
