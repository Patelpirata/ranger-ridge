extends Control

const PROLOGUE_SCENE := "res://scenes/prologue.tscn"

@export var bg_sheet: Texture2D = preload("res://assets/tiles/title_bg_sheet.png")
@export var bg_hframes: int = 8
@export var bg_vframes: int = 1
@export var bg_total_frames: int = 8
@export var bg_fps: float = 8.0

## Wide-screen background (16:9), used when the screen is landscape. Leave empty to keep
## the portrait sheet centred, with its left edge stretched to fill the sides.
## Draw it 568 x 320 per frame and keep the logo inside the middle 180 px, so a 4:3 screen
## (about 427 px wide) can crop the sides without cutting the logo.
@export var bg_sheet_wide: Texture2D
@export var bg_wide_hframes: int = 1
@export var bg_wide_vframes: int = 1
@export var bg_wide_total_frames: int = 1
## Falling snow drawn by the game over a single-frame wide image. An animated wide sheet
## (more than 1 frame) carries its own snow, so this is skipped for it.
@export var wide_snow: bool = true

const PORTRAIT_SIZE := Vector2(180, 320)
const WIDE_SHEET_PATH := "res://assets/tiles/title_bg_wide.png"

@onready var background: TextureRect = get_node_or_null("Background")
@onready var new_game_button: Button = find_child("NewGameButton", true, false) as Button
@onready var load_game_button: Button = find_child("LoadGameButton", true, false) as Button
@onready var settings_button: Button = find_child("SettingsButton", true, false) as Button

# Settings overlay, built in code (the old SettingsPanel in the scene is removed at start).
var settings_panel: Control        # full-screen overlay: dimmed backdrop + the panel
var _settings_box: PanelContainer
var confirm_label: Label            # one line under the slots: "Slot 2 erased." etc.
var _slot_buttons: Array[Button] = []
var _slot_clear_buttons: Array[Button] = []
var _armed_clear_slot: int = 0      # slot whose X was tapped once (0 = none)
var _new_game_armed: bool = false
var close_settings_button: Button
var _music_value: Label
var _sounds_value: Label
var _speed_label: Label

const UI_INK := Color(1.0, 0.96, 0.86)      # cream, like the title lettering
const UI_DIM := Color(0.72, 0.8, 0.92)
const UI_BG := Color(0.07, 0.1, 0.19, 0.97) # deep navy
const UI_EDGE := Color(0.72, 0.86, 1.0)     # icy blue
const UI_RED := Color(0.75, 0.22, 0.2)

var _bg_atlas: AtlasTexture
var _bg_frame: int = 0
var _bg_timer: float = 0.0

var _sheet: Texture2D          # the sheet now showing (portrait or wide)
var _hframes: int = 8
var _vframes: int = 1
var _total_frames: int = 8
var _is_wide: bool = false
var _side_fill: TextureRect    # dimmed copy behind the portrait art on wide screens
var _snow: CPUParticles2D
var _menu_base_x: float = 0.0


func _ready() -> void:
	if bg_sheet_wide == null and ResourceLoader.exists(WIDE_SHEET_PATH):
		bg_sheet_wide = load(WIDE_SHEET_PATH) as Texture2D
	_detect_wide_frames()
	var menu := find_child("MenuContainer", true, false) as Control
	if menu:
		_menu_base_x = menu.position.x
	var old_panel := find_child("SettingsPanel", true, false)
	if old_panel:
		old_panel.queue_free()
	GameSettings.load_settings()
	_build_settings()
	_setup_animated_background()
	_apply_layout()
	get_viewport().size_changed.connect(_apply_layout)

	if settings_panel:
		settings_panel.visible = false
	if confirm_label:
		confirm_label.text = ""

	_style_compact_button(new_game_button, "New Game")
	_style_compact_button(load_game_button, "Load Game")
	_style_compact_button(settings_button, "Settings")

	if new_game_button:
		new_game_button.pressed.connect(_on_new_game_pressed)
	if load_game_button:
		load_game_button.pressed.connect(_on_load_game_pressed)
	if settings_button:
		settings_button.pressed.connect(_on_settings_pressed)

	_refresh_load_button()


func _process(delta: float) -> void:
	if _bg_atlas == null or _total_frames <= 1:
		return

	_bg_timer += delta
	var frame_duration: float = 1.0 / maxf(bg_fps, 0.1)
	if _bg_timer >= frame_duration:
		_bg_timer = fmod(_bg_timer, frame_duration)
		_bg_frame = (_bg_frame + 1) % _total_frames
		_update_bg_frame(_bg_frame)


func _setup_animated_background() -> void:
	if background == null or bg_sheet == null:
		return

	_bg_atlas = AtlasTexture.new()
	background.texture = _bg_atlas
	_use_sheet(bg_sheet, bg_hframes, bg_vframes, bg_total_frames)


## A wide sheet laid out as frames side by side (e.g. 8 x 568 = 4544 x 320) is detected
## from its shape, so no inspector settings are needed. A single 568 x 320 image gets 1 frame.
func _detect_wide_frames() -> void:
	if bg_sheet_wide == null or bg_wide_hframes != 1 or bg_wide_vframes != 1:
		return
	var w: float = float(bg_sheet_wide.get_width())
	var h: float = float(bg_sheet_wide.get_height())
	var frames: int = maxi(roundi(w / (h * 568.0 / 320.0)), 1)
	bg_wide_hframes = frames
	bg_wide_total_frames = frames


func _use_sheet(sheet: Texture2D, h: int, v: int, total: int) -> void:
	if _sheet == sheet:
		return
	_sheet = sheet
	_hframes = maxi(h, 1)
	_vframes = maxi(v, 1)
	_total_frames = clampi(total, 1, _hframes * _vframes)
	_bg_atlas.atlas = sheet
	_bg_frame = 0
	_bg_timer = 0.0
	_update_bg_frame(0)


func _update_bg_frame(frame_idx: int) -> void:
	if _bg_atlas == null or _sheet == null:
		return
	var cols: int = _hframes
	var rows: int = _vframes
	var cell_w: float = float(_sheet.get_width()) / float(cols)
	var cell_h: float = float(_sheet.get_height()) / float(rows)
	var col: int = frame_idx % cols
	var row: int = floori(float(frame_idx) / cols)
	_bg_atlas.region = Rect2(col * cell_w, row * cell_h, cell_w, cell_h)


# --- Wide screens ---

## Fits the title screen to the visible area. Portrait phones look exactly as before.
## On a landscape screen (title_screen is in ScreenManager.WIDE_SCENES) the view widens,
## e.g. to about 569 x 320 in a 1280 x 720 window, and everything is centred.
func _apply_layout() -> void:
	if background == null:
		return
	var vp: Vector2 = get_viewport_rect().size
	position = Vector2.ZERO
	size = vp
	_is_wide = vp.x > PORTRAIT_SIZE.x + 1.0
	var shift: float = (vp.x - PORTRAIT_SIZE.x) * 0.5 if _is_wide else 0.0

	if _is_wide and bg_sheet_wide != null:
		# Wide art fills the whole screen, cropping its sides on narrower screens (4:3).
		_use_sheet(bg_sheet_wide, bg_wide_hframes, bg_wide_vframes, bg_wide_total_frames)
		_set_rect(background, Vector2.ZERO, vp)
		_show_side_fill(false, vp)
		_show_snow(wide_snow and _total_frames <= 1, vp)
	else:
		# Portrait art in the middle; on a wide screen a dimmed copy fills the sides.
		_use_sheet(bg_sheet, bg_hframes, bg_vframes, bg_total_frames)
		_set_rect(background, Vector2(shift, 0.0), PORTRAIT_SIZE)
		_show_side_fill(_is_wide, vp)
		_show_snow(_is_wide and wide_snow, vp)

	var menu := find_child("MenuContainer", true, false) as Control
	if menu:
		menu.position.x = _menu_base_x + shift
	if settings_panel:
		settings_panel.position = Vector2.ZERO
		settings_panel.size = vp
		_center_settings_box()


func _set_rect(c: Control, pos: Vector2, sz: Vector2) -> void:
	c.custom_minimum_size = Vector2.ZERO
	c.position = pos
	c.size = sz
	c.custom_minimum_size = sz


func _show_side_fill(on: bool, vp: Vector2) -> void:
	if not on:
		if _side_fill:
			_side_fill.visible = false
		return
	if _side_fill == null:
		_side_fill = TextureRect.new()
		_side_fill.name = "SideFill"
		# The art's left edge (sky, mountains, snow, no logo) stretched across the screen.
		var edge := AtlasTexture.new()
		edge.atlas = bg_sheet
		var cell_h: float = float(bg_sheet.get_height()) / float(maxi(bg_vframes, 1))
		var cell_w: float = float(bg_sheet.get_width()) / float(maxi(bg_hframes, 1))
		edge.region = Rect2(0.0, 0.0, cell_w * 12.0 / PORTRAIT_SIZE.x, cell_h)
		_side_fill.texture = edge
		_side_fill.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_side_fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_side_fill.stretch_mode = TextureRect.STRETCH_SCALE
		_side_fill.modulate = Color(0.8, 0.82, 0.88)
		_side_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_side_fill)
		move_child(_side_fill, 0)
	_side_fill.visible = true
	_set_rect(_side_fill, Vector2.ZERO, vp)


func _show_snow(on: bool, vp: Vector2) -> void:
	if not on:
		if _snow:
			_snow.emitting = false
			_snow.visible = false
		return
	if _snow == null:
		_snow = CPUParticles2D.new()
		_snow.name = "Snow"
		_snow.amount = 90
		_snow.lifetime = 16.0
		_snow.preprocess = 16.0
		_snow.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		_snow.direction = Vector2(0.25, 1.0)
		_snow.spread = 12.0
		_snow.gravity = Vector2.ZERO
		_snow.initial_velocity_min = 12.0
		_snow.initial_velocity_max = 26.0
		_snow.scale_amount_min = 1.0
		_snow.scale_amount_max = 2.0
		_snow.color = Color(1, 1, 1, 0.85)
		add_child(_snow)
		move_child(_snow, background.get_index() + 1)
	_snow.position = Vector2(vp.x * 0.5, -4.0)
	_snow.emission_rect_extents = Vector2(vp.x * 0.6, 2.0)
	_snow.visible = true
	_snow.emitting = true


func _style_compact_button(btn: Button, label_text: String) -> void:
	if btn == null:
		return
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0, 20)
	btn.add_theme_font_size_override("font_size", 8)


func _refresh_load_button() -> void:
	if load_game_button == null:
		return
	var has_save: bool = GameState.has_save()
	load_game_button.disabled = not has_save
	load_game_button.text = "Load Game" if has_save else "No Save"
	if new_game_button:
		_new_game_armed = false
		new_game_button.text = "New Game"


func _on_new_game_pressed() -> void:
	# The chosen slot already holds a game: ask once before it gets overwritten.
	if GameState.has_save() and not _new_game_armed:
		_new_game_armed = true
		new_game_button.text = "Overwrite slot %d?" % GameState.current_slot
		get_tree().create_timer(3.0).timeout.connect(func():
			if _new_game_armed and is_instance_valid(new_game_button):
				_new_game_armed = false
				new_game_button.text = "New Game")
		return
	_new_game_armed = false
	if GameState.has_method("reset_to_defaults"):
		GameState.reset_to_defaults()
	get_tree().change_scene_to_file(PROLOGUE_SCENE)


func _on_load_game_pressed() -> void:
	if GameState.has_method("load_game"):
		var ok: bool = GameState.load_game()
		if not ok and load_game_button:
			load_game_button.text = "No Save"
			load_game_button.disabled = true


func _on_settings_pressed() -> void:
	_armed_clear_slot = 0
	confirm_label.text = ""
	_refresh_settings()
	settings_panel.visible = true
	_center_settings_box()


func _on_close_settings_pressed() -> void:
	GameSettings.save_settings()
	settings_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	# Esc on a computer, Back on Android
	if settings_panel and settings_panel.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_close_settings_pressed()


# --- Save slots ---

func _on_slot_pressed(slot: int) -> void:
	GameState.set_current_slot(slot)
	_armed_clear_slot = 0
	confirm_label.text = "Playing in slot %d." % slot
	_refresh_slots()
	_refresh_load_button()


## X erases a slot: the first tap asks, a second tap within 3 seconds erases.
func _on_slot_clear_pressed(slot: int) -> void:
	if not GameState.has_save(slot):
		confirm_label.text = "Slot %d is already empty." % slot
		return
	if _armed_clear_slot != slot:
		_armed_clear_slot = slot
		confirm_label.text = "Tap X again to erase slot %d." % slot
		_refresh_slots()
		get_tree().create_timer(3.0).timeout.connect(func():
			if _armed_clear_slot == slot and is_instance_valid(confirm_label):
				_armed_clear_slot = 0
				confirm_label.text = ""
				_refresh_slots())
		return
	_armed_clear_slot = 0
	var ok: bool = GameState.clear_save(slot)
	confirm_label.text = ("Slot %d erased." % slot) if ok else "Could not erase that slot."
	_refresh_slots()
	_refresh_load_button()


func _join_parts(parts: Array) -> String:
	var kept := PackedStringArray()
	for p in parts:
		if str(p) != "":
			kept.append(str(p))
	return " · ".join(kept)


func _refresh_slots() -> void:
	for i in _slot_buttons.size():
		var slot := i + 1
		var info: Dictionary = GameState.slot_info(slot)
		var text := "%d   Empty" % slot
		if not bool(info.get("empty", true)):
			var line1 := _join_parts([str(info.name), str(info.place)])
			var line2 := _join_parts([str(info.chapter), str(info.when)])
			text = "%d   %s\n     %s" % [slot, line1, line2]
		var btn := _slot_buttons[i]
		btn.text = text
		var chosen := slot == GameState.current_slot
		var base := Color(0.2, 0.3, 0.48) if chosen else Color(0.12, 0.16, 0.27)
		var edge := UI_INK if chosen else Color(0.3, 0.38, 0.55)
		btn.add_theme_stylebox_override("normal", _box_style(base, edge, 1, 3, 3))
		btn.add_theme_stylebox_override("hover", _box_style(base.lightened(0.1), edge, 1, 3, 3))
		btn.add_theme_stylebox_override("pressed", _box_style(base.darkened(0.15), edge, 1, 3, 3))
		var clear_btn := _slot_clear_buttons[i]
		clear_btn.disabled = bool(info.get("empty", true))
		var red := UI_RED.lightened(0.2) if _armed_clear_slot == slot else UI_RED
		clear_btn.add_theme_stylebox_override("normal", _box_style(red, red.lightened(0.35), 1, 3, 3))


# --- Settings panel ---

func _build_settings() -> void:
	settings_panel = Control.new()
	settings_panel.name = "SettingsOverlay"
	settings_panel.visible = false
	settings_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(settings_panel)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.08, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	settings_panel.add_child(dim)

	_settings_box = PanelContainer.new()
	_settings_box.custom_minimum_size = Vector2(150, 0)
	_settings_box.add_theme_stylebox_override("panel", _box_style(UI_BG, UI_EDGE, 2, 6, 8))
	settings_panel.add_child(_settings_box)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	_settings_box.add_child(col)

	var title := _label("Settings", 12, UI_INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	col.add_child(_rule())

	_music_value = _slider_row(col, "Music", GameSettings.music, func(v: float):
		GameSettings.music = v
		GameSettings.apply_audio()
		_music_value.text = "%d%%" % roundi(v * 100.0))
	_sounds_value = _slider_row(col, "Sounds", GameSettings.sounds, func(v: float):
		GameSettings.sounds = v
		GameSettings.apply_audio()
		_sounds_value.text = "%d%%" % roundi(v * 100.0))

	col.add_child(_label("Text speed", 8, UI_DIM))
	var speed_row := HBoxContainer.new()
	speed_row.add_theme_constant_override("separation", 4)
	col.add_child(speed_row)
	var slower := _button("<", Color(0.16, 0.22, 0.36))
	slower.custom_minimum_size = Vector2(22, 18)
	slower.pressed.connect(func(): _step_text_speed(-1))
	speed_row.add_child(slower)
	_speed_label = _label("", 9, UI_INK)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speed_row.add_child(_speed_label)
	var faster := _button(">", Color(0.16, 0.22, 0.36))
	faster.custom_minimum_size = Vector2(22, 18)
	faster.pressed.connect(func(): _step_text_speed(1))
	speed_row.add_child(faster)

	col.add_child(_rule())

	col.add_child(_label("Save slot", 8, UI_DIM))
	_slot_buttons.clear()
	_slot_clear_buttons.clear()
	for slot in range(1, GameState.SLOT_COUNT + 1):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		col.add_child(row)
		var slot_btn := _button("", Color(0.12, 0.16, 0.27))
		slot_btn.custom_minimum_size = Vector2(0, 24)
		slot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		slot_btn.add_theme_font_size_override("font_size", 7)
		slot_btn.pressed.connect(_on_slot_pressed.bind(slot))
		row.add_child(slot_btn)
		_slot_buttons.append(slot_btn)
		var clear_btn := _button("X", UI_RED)
		clear_btn.custom_minimum_size = Vector2(18, 24)
		clear_btn.pressed.connect(_on_slot_clear_pressed.bind(slot))
		row.add_child(clear_btn)
		_slot_clear_buttons.append(clear_btn)

	confirm_label = _label("", 8, UI_DIM)
	confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	confirm_label.custom_minimum_size = Vector2(134, 10)
	col.add_child(confirm_label)

	close_settings_button = _button("Back", Color(0.2, 0.3, 0.48))
	close_settings_button.pressed.connect(_on_close_settings_pressed)
	col.add_child(close_settings_button)

	_refresh_settings()


func _center_settings_box() -> void:
	if _settings_box == null or settings_panel == null:
		return
	_settings_box.reset_size()
	var vp: Vector2 = get_viewport_rect().size
	_settings_box.position = ((vp - _settings_box.size) * 0.5).floor()


func _refresh_settings() -> void:
	_refresh_slots()
	_music_value.text = "%d%%" % roundi(GameSettings.music * 100.0)
	_sounds_value.text = "%d%%" % roundi(GameSettings.sounds * 100.0)
	_speed_label.text = GameSettings.text_speed_name()


func _step_text_speed(dir: int) -> void:
	GameSettings.text_speed = clampi(GameSettings.text_speed + dir, 0, GameSettings.TEXT_SPEEDS.size() - 1)
	_speed_label.text = GameSettings.text_speed_name()


## A label, a percentage and a slider (0 to 100% in steps of 10). Returns the percentage label.
func _slider_row(parent: Container, text: String, value: float, on_change: Callable) -> Label:
	var head := HBoxContainer.new()
	parent.add_child(head)
	var name_label := _label(text, 8, UI_DIM)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var value_label := _label("", 8, UI_INK)
	head.add_child(value_label)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.1
	slider.value = value
	slider.custom_minimum_size = Vector2(0, 14)
	slider.add_theme_stylebox_override("slider", _box_style(Color(0.16, 0.22, 0.36), Color(0, 0, 0, 0), 0, 2, 0, 4))
	slider.add_theme_stylebox_override("grabber_area", _box_style(UI_EDGE, Color(0, 0, 0, 0), 0, 2, 0, 4))
	slider.add_theme_stylebox_override("grabber_area_highlight", _box_style(UI_INK, Color(0, 0, 0, 0), 0, 2, 0, 4))
	slider.value_changed.connect(on_change)
	parent.add_child(slider)
	return value_label


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 18)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 9)
	b.add_theme_color_override("font_color", UI_INK)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _box_style(color, color.lightened(0.35), 1, 3, 3))
	b.add_theme_stylebox_override("hover", _box_style(color.lightened(0.15), color.lightened(0.5), 1, 3, 3))
	b.add_theme_stylebox_override("pressed", _box_style(color.darkened(0.2), color.lightened(0.35), 1, 3, 3))
	return b


func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(UI_EDGE, 0.35)
	r.custom_minimum_size = Vector2(0, 1)
	return r


func _box_style(bg: Color, edge: Color, edge_w: int, radius: int, pad: int, height: int = -1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(edge_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	if height > 0:
		sb.content_margin_top = height * 0.5
		sb.content_margin_bottom = height * 0.5
	return sb
