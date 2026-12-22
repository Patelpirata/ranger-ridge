extends Control

const PROLOGUE_SCENE := "res://scenes/prologue.tscn"

@export var bg_sheet: Texture2D = preload("res://assets/tiles/title_bg_sheet.png")
@export var bg_hframes: int = 8
@export var bg_vframes: int = 1
@export var bg_total_frames: int = 8
@export var bg_fps: float = 8.0

@onready var background: TextureRect = get_node_or_null("Background")
@onready var new_game_button: Button = find_child("NewGameButton", true, false) as Button
@onready var load_game_button: Button = find_child("LoadGameButton", true, false) as Button
@onready var settings_button: Button = find_child("SettingsButton", true, false) as Button

@onready var settings_panel: Control = find_child("SettingsPanel", true, false) as Control
@onready var clear_save_button: Button = find_child("ClearSaveButton", true, false) as Button
@onready var confirm_label: Label = find_child("ConfirmLabel", true, false) as Label
@onready var close_settings_button: Button = find_child("CloseSettingsButton", true, false) as Button

var _bg_atlas: AtlasTexture
var _bg_frame: int = 0
var _bg_timer: float = 0.0


func _ready() -> void:
	_setup_animated_background()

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
	if clear_save_button:
		clear_save_button.pressed.connect(_on_clear_save_pressed)
	if close_settings_button:
		close_settings_button.pressed.connect(_on_close_settings_pressed)

	_refresh_load_button()


func _process(delta: float) -> void:
	if _bg_atlas == null or bg_total_frames <= 1:
		return

	_bg_timer += delta
	var frame_duration: float = 1.0 / maxf(bg_fps, 0.1)
	if _bg_timer >= frame_duration:
		_bg_timer = fmod(_bg_timer, frame_duration)
		_bg_frame = (_bg_frame + 1) % bg_total_frames
		_update_bg_frame(_bg_frame)


func _setup_animated_background() -> void:
	if background == null or bg_sheet == null:
		return

	_bg_atlas = AtlasTexture.new()
	_bg_atlas.atlas = bg_sheet
	background.texture = _bg_atlas
	_update_bg_frame(0)


func _update_bg_frame(frame_idx: int) -> void:
	if _bg_atlas == null or bg_sheet == null:
		return
	var cols: int = maxi(bg_hframes, 1)
	var rows: int = maxi(bg_vframes, 1)
	var cell_w: float = float(bg_sheet.get_width()) / float(cols)
	var cell_h: float = float(bg_sheet.get_height()) / float(rows)
	var col: int = frame_idx % cols
	var row: int = floori(float(frame_idx) / cols)
	_bg_atlas.region = Rect2(col * cell_w, row * cell_h, cell_w, cell_h)


func _style_compact_button(btn: Button, label_text: String) -> void:
	if btn == null:
		return
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0, 20)
	btn.add_theme_font_size_override("font_size", 8)


func _refresh_load_button() -> void:
	if load_game_button == null:
		return
	var has_save: bool = false
	if "SAVE_PATH" in GameState:
		has_save = FileAccess.file_exists(GameState.SAVE_PATH)
	load_game_button.disabled = not has_save
	load_game_button.text = "Load Game" if has_save else "No Save"


func _on_new_game_pressed() -> void:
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
	if confirm_label:
		confirm_label.text = ""
	if settings_panel:
		settings_panel.visible = true


func _on_close_settings_pressed() -> void:
	if settings_panel:
		settings_panel.visible = false


func _on_clear_save_pressed() -> void:
	var existed: bool = false
	if "SAVE_PATH" in GameState:
		existed = FileAccess.file_exists(GameState.SAVE_PATH)

	var ok: bool = false
	if GameState.has_method("clear_save"):
		ok = GameState.clear_save()
	else:
		ok = (DirAccess.remove_absolute(GameState.SAVE_PATH) == OK) if existed else true
		if GameState.has_method("reset_to_defaults"):
			GameState.reset_to_defaults()

	_refresh_load_button()

	if confirm_label:
		if not ok:
			confirm_label.text = "Could not clear save."
		elif existed:
			confirm_label.text = "Save cleared!"
		else:
			confirm_label.text = "No save file found."
