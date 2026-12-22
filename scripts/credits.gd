extends Node2D
## Ending credits: plays after the release at the north gate, then goes on to the "Spring" epilogue.
## Make credits.tscn with a single Node2D root and attach this script. Everything else is built in code.
##
## Credits text comes from dialogue.json under "credits_roll". Each entry:
##   speaker  heading line (gold), e.g. "Created by"
##   text     body line(s) under it ("<player>" is replaced with the player's name)
##   style    optional: "title" (big game title), "fact" (soft blue), "end" (big closing line)
##
## While the credits scroll, the four leopards (and Bakhra, trailing behind) walk across the bottom.
## Tap once to skip to the end of the roll; tap again to move on.

@export var next_scene_path: String = "res://scenes/epilogue.tscn"
@export var title_scene_path: String = "res://scenes/title_screen.tscn"
@export var scroll_speed: float = 18.0 # Pixels per second
@export var end_hold_seconds: float = 3.5
@export var music: AudioStream

@export_group("Look")
@export var top_color: Color = Color("#0b1626")
@export var bottom_color: Color = Color("#03060c")
@export var heading_color: Color = Color("#ffd166")
@export var body_color: Color = Color("#f1f5f9")
@export var fact_color: Color = Color("#a5f3fc")
@export var title_font_size: int = 16
@export var heading_font_size: int = 10
@export var body_font_size: int = 9
@export var snow_amount: int = 60

@export_group("Leopard parade")
## The shared leopard sheet (8 frames per row). Leave empty to skip the parade.
@export var leopard_sheet: Texture2D
@export var leopard_hframes: int = 8
@export var leopard_vframes: int = 16
@export var leopard_rows: PackedInt32Array = PackedInt32Array([8, 9, 10, 11]) # Snowdrop, Kanchen, Sora, Chomolung
## Bakhra's sheet. Leave empty to leave him out.
@export var bakhra_sheet: Texture2D
@export var bakhra_hframes: int = 8
@export var bakhra_vframes: int = 16
@export var bakhra_row: int = 12
@export var parade_y_from_bottom: float = 22.0
@export var parade_spacing: float = 22.0
@export var parade_scale: float = 0.08
@export var bakhra_scale: float = 0.08

var _vp: Vector2
var _roll: VBoxContainer
var _fade: ColorRect
var _music_player: AudioStreamPlayer
var _scroll_tween: Tween
var _roll_target_y: float = 0.0
var _phase: int = 0 # 0 = scrolling, 1 = holding at the end, 2 = leaving
var _skip_hold: bool = false
var _parade: Array[Dictionary] = [] # { "sprite", "row", "speed" }
var _parade_time: float = 0.0


func _ready() -> void:
	_vp = get_viewport_rect().size
	_build_background()
	_build_snow()
	_build_roll()
	_build_parade()
	_build_fade()
	if music:
		_music_player = AudioStreamPlayer.new()
		_music_player.stream = music
		_music_player.bus = "Music" # follows Settings > Music
		add_child(_music_player)
		_music_player.play()
	_run()


# --- Building ---

func _layer(order: int) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = order
	add_child(layer)
	return layer


func _build_background() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, top_color)
	gradient.set_color(1, bottom_color)
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	var bg := TextureRect.new()
	bg.texture = tex
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer(0).add_child(bg)


func _build_snow() -> void:
	var snow := CPUParticles2D.new()
	snow.amount = snow_amount
	snow.lifetime = 14.0
	snow.preprocess = 14.0 # Screen starts already full of snow
	snow.position = Vector2(_vp.x * 0.5, -6)
	snow.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	snow.emission_rect_extents = Vector2(_vp.x * 0.6, 2)
	snow.direction = Vector2(0.15, 1)
	snow.spread = 12.0
	snow.gravity = Vector2(0, 4)
	snow.initial_velocity_min = 10.0
	snow.initial_velocity_max = 18.0
	snow.scale_amount_min = 1.0
	snow.scale_amount_max = 2.0
	snow.color = Color(1, 1, 1, 0.65)
	_layer(1).add_child(snow)


## Width of the text column: the screen minus a margin, but no wider than
## MAX_COLUMN_WIDTH, so lines stay readable on wide (landscape) screens.
const MAX_COLUMN_WIDTH := 260.0

func _column_width() -> float:
	return minf(_vp.x - 24.0, MAX_COLUMN_WIDTH)


func _make_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = _column_width()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _spacer(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(1, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _build_roll() -> void:
	var entries: Array[Dictionary] = DialogueLoader.get_conversation("credits_roll")
	if entries.is_empty():
		entries = [{"speaker": "RANGER RIDGE", "text": "", "style": "title"}, {"speaker": "", "text": "Thank you for playing!", "style": "end"}]

	_roll = VBoxContainer.new()
	_roll.add_theme_constant_override("separation", 2)
	_roll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer(2).add_child(_roll)

	for entry in entries:
		var style := str(entry.get("style", ""))
		var heading := str(entry.get("speaker", ""))
		var body := str(entry.get("text", ""))
		match style:
			"title":
				_roll.add_child(_make_label(heading, title_font_size, heading_color))
				if not body.is_empty():
					_roll.add_child(_make_label(body, body_font_size, body_color))
			"end":
				_roll.add_child(_spacer(24))
				_roll.add_child(_make_label(body if not body.is_empty() else heading, heading_font_size + 2, heading_color))
			_:
				if not heading.is_empty():
					_roll.add_child(_make_label(heading, heading_font_size, heading_color))
				if not body.is_empty():
					_roll.add_child(_make_label(body, body_font_size, fact_color if style == "fact" else body_color))
		_roll.add_child(_spacer(14))

	_roll.position = Vector2((_vp.x - _column_width()) * 0.5, _vp.y)


func _build_parade() -> void:
	var layer := _layer(3)
	var x := -16.0
	if leopard_sheet:
		for row in leopard_rows:
			_add_walker(layer, leopard_sheet, leopard_hframes, leopard_vframes, row, x)
			x -= parade_spacing
	if bakhra_sheet:
		x -= parade_spacing * 0.6 # Bakhra lags a little behind, as usual
		_add_walker(layer, bakhra_sheet, bakhra_hframes, bakhra_vframes, bakhra_row, x)


func _add_walker(layer: CanvasLayer, tex: Texture2D, hf: int, vf: int, row: int, x: float) -> void:
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.hframes = hf
	spr.vframes = vf
	var s := bakhra_scale if tex == bakhra_sheet else parade_scale
	spr.scale = Vector2(s, s)
	spr.position = Vector2(x, _vp.y - parade_y_from_bottom)
	_set_frame(spr, row, 6)
	layer.add_child(spr)
	_parade.append({"sprite": spr, "row": row})


func _build_fade() -> void:
	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0.03, 0.05, 0.10, 1.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer(10).add_child(_fade)


# --- Running ---

func _run() -> void:
	var fade_in := create_tween()
	fade_in.tween_property(_fade, "color:a", 0.0, 1.5)

	await get_tree().process_frame # Let the roll measure itself
	# Scroll until the closing line rests a little below the middle of the screen.
	_roll_target_y = _vp.y * 0.55 - _roll.size.y
	var duration := (_vp.y - _roll_target_y) / maxf(scroll_speed, 1.0)
	_scroll_tween = create_tween()
	_scroll_tween.tween_property(_roll, "position:y", _roll_target_y, duration)
	await _scroll_tween.finished

	_phase = 1
	var held := 0.0
	while held < end_hold_seconds and not _skip_hold:
		await get_tree().process_frame
		held += get_process_delta_time()

	_phase = 2
	var out := create_tween().set_parallel(true)
	out.tween_property(_fade, "color:a", 1.0, 1.6)
	if _music_player:
		out.tween_property(_music_player, "volume_db", -40.0, 1.6)
	await out.finished
	if not is_inside_tree():
		return
	var target := next_scene_path if ResourceLoader.exists(next_scene_path) else title_scene_path
	get_tree().call_deferred("change_scene_to_file", target)


func _process(delta: float) -> void:
	# The parade crosses the screen once over the length of the roll.
	if _parade.is_empty():
		return
	_parade_time += delta
	var total_width := _vp.x + 32.0 + parade_spacing * float(_parade.size() + 1)
	var crossing_time := maxf((_vp.y + _roll.size.y * 0.5) / maxf(scroll_speed, 1.0), 8.0)
	var speed := total_width / crossing_time
	var step := int(_parade_time / 0.22) % 2
	for walker in _parade:
		var spr: Sprite2D = walker["sprite"]
		spr.position.x += speed * delta
		_set_frame(spr, int(walker["row"]), 6 + step) # Walking right


func _unhandled_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed)
	if not pressed:
		return
	if _phase == 0 and _scroll_tween and _scroll_tween.is_running():
		# First tap: jump to the end of the roll.
		_scroll_tween.kill()
		_roll.position.y = _roll_target_y
		_scroll_tween.finished.emit()
	elif _phase == 1:
		# Second tap: move on.
		_skip_hold = true


func _set_frame(spr: Sprite2D, row: int, col: int) -> void:
	var f := (row * 8) + col
	spr.frame = f if f < spr.hframes * spr.vframes else col
