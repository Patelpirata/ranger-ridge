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

# Menus (MenuOverlay pop-ups): only one is open at a time.
var _menu: MenuOverlay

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
	_setup_animated_background()
	_apply_layout()
	get_viewport().size_changed.connect(_apply_layout)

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
	_fit_menu()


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
	var any_save := false
	for slot in range(1, GameState.SLOT_COUNT + 1):
		any_save = any_save or GameState.has_save(slot)
	load_game_button.disabled = not any_save
	load_game_button.text = "Load Game" if any_save else "No Save"


## New Game and Load Game open the slot menu; Settings opens the settings menu.
func _open_menu(menu: MenuOverlay) -> void:
	if is_instance_valid(_menu):
		_menu.queue_free()
	_menu = menu
	menu.closed.connect(_refresh_load_button)
	add_child(menu)
	_fit_menu()


## The title screen's root can be narrower than a wide screen, so the menu is sized to the
## whole window to dim all of it.
func _fit_menu() -> void:
	if is_instance_valid(_menu):
		_menu.set_anchors_preset(Control.PRESET_TOP_LEFT) # fixed size, so Godot doesn't resize it
		_menu.position = Vector2.ZERO
		_menu.size = get_viewport_rect().size


func _on_new_game_pressed() -> void:
	var menu := SlotMenu.new(SlotMenu.Mode.NEW)
	menu.slot_chosen.connect(func(slot: int):
		GameState.set_current_slot(slot)
		if GameState.has_method("reset_to_defaults"):
			GameState.reset_to_defaults()
		get_tree().change_scene_to_file(PROLOGUE_SCENE))
	_open_menu(menu)


func _on_load_game_pressed() -> void:
	var menu := SlotMenu.new(SlotMenu.Mode.LOAD)
	menu.slot_chosen.connect(func(slot: int):
		GameState.set_current_slot(slot)
		if not GameState.load_game():
			menu.set_message("Couldn't load slot %d." % slot)
			menu.refresh())
	_open_menu(menu)


func _on_settings_pressed() -> void:
	_open_menu(SettingsMenu.new(MenuOverlay.THEME_TITLE))
