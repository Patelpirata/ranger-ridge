class_name SettingsMenu
extends MenuOverlay
## Settings: music, sounds and text speed. Opened from the title screen and from the
## Field Logbook. Changes apply straight away and are saved when the menu closes.

var _music_value: Label
var _sounds_value: Label
var _speed_label: Label


func build() -> void:
	GameSettings.load_settings()
	title("Settings")

	_music_value = _slider_row("Music", GameSettings.music, func(v: float):
		GameSettings.music = v
		GameSettings.apply_audio()
		_music_value.text = "%d%%" % roundi(v * 100.0))
	_sounds_value = _slider_row("Sounds", GameSettings.sounds, func(v: float):
		GameSettings.sounds = v
		GameSettings.apply_audio()
		_sounds_value.text = "%d%%" % roundi(v * 100.0))

	body.add_child(label("Text speed", 8, theme_colors.dim))
	var speed_row := HBoxContainer.new()
	speed_row.add_theme_constant_override("separation", 4)
	body.add_child(speed_row)
	var slower := button("<", theme_colors.row)
	slower.custom_minimum_size = Vector2(22, 18)
	slower.pressed.connect(func(): _step_text_speed(-1))
	speed_row.add_child(slower)
	_speed_label = label(GameSettings.text_speed_name(), 9, theme_colors.ink)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speed_row.add_child(_speed_label)
	var faster := button(">", theme_colors.row)
	faster.custom_minimum_size = Vector2(22, 18)
	faster.pressed.connect(func(): _step_text_speed(1))
	speed_row.add_child(faster)

	body.add_child(rule())
	back_button()


func close() -> void:
	GameSettings.save_settings()
	super.close()


func _step_text_speed(dir: int) -> void:
	GameSettings.text_speed = clampi(GameSettings.text_speed + dir, 0, GameSettings.TEXT_SPEEDS.size() - 1)
	_speed_label.text = GameSettings.text_speed_name()


## A label, a percentage and a slider (0 to 100% in steps of 10). Returns the percentage label.
func _slider_row(text: String, value: float, on_change: Callable) -> Label:
	var head := HBoxContainer.new()
	body.add_child(head)
	var name_label := label(text, 8, theme_colors.dim)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var value_label := label("%d%%" % roundi(value * 100.0), 8, theme_colors.ink)
	head.add_child(value_label)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.1
	slider.value = value
	slider.focus_mode = Control.FOCUS_NONE
	slider.custom_minimum_size = Vector2(0, 14)
	var clear := Color(0, 0, 0, 0)
	slider.add_theme_stylebox_override("slider", box_style(theme_colors.row, clear, 0, 2, 0, 4))
	slider.add_theme_stylebox_override("grabber_area", box_style(theme_colors.edge, clear, 0, 2, 0, 4))
	slider.add_theme_stylebox_override("grabber_area_highlight", box_style(theme_colors.ink, clear, 0, 2, 0, 4))
	slider.value_changed.connect(on_change)
	body.add_child(slider)
	return value_label
