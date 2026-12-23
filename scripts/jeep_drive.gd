extends Node2D
## Jeep drive cutscene between the Sanctuary and Kathmandu. The whole scene is built in code:
## make jeep_drive.tscn with a single Node2D root and attach this script.
## Direction is automatic: no antitoxin yet = drive to Kathmandu, carrying it = drive home.
## Art can be any resolution: every layer is scaled to the on-screen sizes set below.

const ART_DIR := "res://assets/drive/"

@export var city_scene: String = "res://scenes/kathmandu_plaza.tscn"
@export var home_scene: String = "res://scenes/clinic_inside.tscn" # Straight back to Dr. Maya
@export var drive_time: float = 6.0
@export var road_speed: float = 120.0 # Screen pixels per second at the road layer

# On-screen heights of each layer, in game pixels (the screen is about 180 x 320)
@export var front_height: float = 100.0
@export var road_height: float = 40.0
@export var mid_height: float = 90.0
@export var far_height: float = 110.0

# Jeep size on screen, and where the wheels sit as a fraction of the body's size
@export var jeep_width: float = 48.0
@export var wheel_size: float = 12.0
@export var wheel_offset: Vector2 = Vector2(0.25, 0.29) # x = from center (each side), y = down from center

# Solid snow behind the foreground layer, so its transparent areas never show the grey clear color
@export var ground_color: Color = Color("#e9f1f5")
# Drive home only: sunset that deepens into night over the drive (she drives all night)
@export var dusk_start: Color = Color(1.0, 0.80, 0.64)
@export var dusk_end: Color = Color(0.42, 0.48, 0.74)

var going_home: bool = false
var layers: Array[Dictionary] = [] # { "sprite", "factor", "offset", "scale" }
var jeep: Node2D
var body: Sprite2D
var wheels: Array[Sprite2D] = []
var fade_rect: ColorRect
var caption: Label
var elapsed: float = 0.0
var skip_requested: bool = false
var can_skip: bool = false


func _ready() -> void:
	going_home = GameState.has_item("sora_antidote")
	var vp := get_viewport_rect().size

	# Stack the layers up from the bottom of the screen, far ones overlapping behind near ones
	var front_top: float = vp.y - front_height
	var road_top: float = front_top - road_height + 4.0
	var mid_top: float = road_top - mid_height + 20.0
	var far_top: float = mid_top - far_height + 40.0

	_add_layer(_load_tex("drive_sky.png"), 0.03, 0.0, far_top + far_height, vp)
	_add_layer(_load_tex("drive_far.png"), 0.08, far_top, far_height, vp)
	_add_layer(_load_tex("drive_mid.png"), 0.3, mid_top, mid_height, vp)

	var ground := ColorRect.new()
	ground.color = ground_color
	ground.position = Vector2(0, road_top + road_height - 2.0)
	ground.size = Vector2(vp.x, vp.y - ground.position.y)
	add_child(ground)

	_add_layer(_load_tex("drive_road.png"), 1.0, road_top, road_height, vp)
	_build_jeep(Vector2(vp.x * 0.5, road_top + road_height * 0.35))
	_add_layer(_load_tex("drive_front.png"), 1.35, front_top, front_height, vp)

	if going_home:
		var dusk := CanvasModulate.new()
		dusk.color = dusk_start
		add_child(dusk)
		var fall := create_tween()
		fall.tween_property(dusk, "color", dusk_end, drive_time + 2.6)

	_build_overlay()
	_run()


func _load_tex(file_name: String) -> Texture2D:
	var path := ART_DIR + file_name
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	push_warning("Jeep drive: missing art " + path)
	return null


func _add_layer(tex: Texture2D, factor: float, top_y: float, display_height: float, vp: Vector2) -> void:
	if tex == null:
		return
	var s: float = display_height / float(tex.get_height())
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	sprite.scale = Vector2(s, s)
	sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	sprite.region_enabled = true
	# Region is in texture pixels, so cover the screen width divided by the scale
	sprite.region_rect = Rect2(0, 0, vp.x / s + 2.0, tex.get_height())
	sprite.position = Vector2(0, top_y)
	add_child(sprite)
	layers.append({"sprite": sprite, "factor": factor, "offset": 0.0, "scale": s})


func _build_jeep(pos: Vector2) -> void:
	jeep = Node2D.new()
	jeep.position = pos
	add_child(jeep)

	var body_tex := _load_tex("jeep_body.png")
	var body_size := Vector2(jeep_width, jeep_width * 0.5)
	body = Sprite2D.new()
	body.texture = body_tex
	body.flip_h = going_home # Art faces right; flip for the drive home
	if body_tex:
		var bs: float = jeep_width / float(body_tex.get_width())
		body.scale = Vector2(bs, bs)
		body_size = Vector2(body_tex.get_size()) * bs
	jeep.add_child(body)

	var wheel_tex := _load_tex("jeep_wheel.png")
	var ws: float = 1.0
	if wheel_tex:
		ws = wheel_size / float(wheel_tex.get_width())
	for side: float in [-1.0, 1.0]:
		var w := Sprite2D.new()
		w.texture = wheel_tex
		w.scale = Vector2(ws, ws)
		w.position = Vector2(side * wheel_offset.x * body_size.x, wheel_offset.y * body_size.y)
		jeep.add_child(w)
		wheels.append(w)


func _build_overlay() -> void:
	var ui := CanvasLayer.new()
	ui.layer = 20
	add_child(ui)

	caption = Label.new()
	caption.set_anchors_preset(Control.PRESET_TOP_WIDE)
	caption.offset_top = 18
	caption.offset_left = 8
	caption.offset_right = -8
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_size_override("font_size", 10)
	caption.add_theme_color_override("font_color", Color("#ffd166"))
	caption.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	caption.add_theme_constant_override("outline_size", 3)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.modulate.a = 0.0
	if going_home:
		caption.text = DialogueLoader.get_text("caption_drive_home", "She drives all night...")
	else:
		caption.text = DialogueLoader.get_text("caption_drive_to_kathmandu", "Down the mountain road to Kathmandu...")
	ui.add_child(caption)

	fade_rect = ColorRect.new()
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.color = Color(0.03, 0.05, 0.10, 1.0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(fade_rect)


func _run() -> void:
	var vp := get_viewport_rect().size
	var center_x: float = jeep.position.x
	var dir: float = -1.0 if going_home else 1.0

	# Jeep rolls in from the side while the screen fades up from black
	jeep.position.x = center_x - dir * (vp.x * 0.5 + jeep_width)
	var intro := create_tween().set_parallel(true)
	intro.tween_property(fade_rect, "color:a", 0.0, 0.8)
	intro.tween_property(jeep, "position:x", center_x, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	intro.tween_property(caption, "modulate:a", 1.0, 0.8).set_delay(0.6)
	await intro.finished
	can_skip = true

	# Cruise while the backdrops scroll past (tap to skip)
	var t: float = 0.0
	while t < drive_time and not skip_requested:
		await get_tree().process_frame
		t += get_process_delta_time()

	# Jeep drives off the far side, then fade out
	var outro := create_tween().set_parallel(true)
	outro.tween_property(jeep, "position:x", center_x + dir * (vp.x * 0.5 + jeep_width), 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	outro.tween_property(caption, "modulate:a", 0.0, 0.6)
	outro.tween_property(fade_rect, "color:a", 1.0, 0.8).set_delay(0.5)
	await outro.finished

	if not is_inside_tree():
		return
	get_tree().call_deferred("change_scene_to_file", _next_scene())


func _next_scene() -> String:
	var target := home_scene if going_home else city_scene
	if ResourceLoader.exists(target):
		return target
	push_warning("Jeep drive: %s doesn't exist yet, returning to the Clinic" % target)
	return "res://scenes/clinic_inside.tscn"


func _process(delta: float) -> void:
	elapsed += delta
	var dir: float = -1.0 if going_home else 1.0

	# Scroll every layer; nearer layers move faster. Offsets are in screen pixels.
	for layer in layers:
		var s: Sprite2D = layer["sprite"]
		var offset: float = float(layer["offset"]) + road_speed * float(layer["factor"]) * delta * dir
		layer["offset"] = offset
		var r: Rect2 = s.region_rect
		r.position.x = offset / float(layer["scale"])
		s.region_rect = r

	# Spin the wheels and give the body a chunky bounce on the rough road
	for w in wheels:
		w.rotation += dir * (road_speed / (wheel_size * 0.5)) * delta
	if body:
		body.position.y = -1.0 if fmod(elapsed, 0.3) < 0.1 else 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not can_skip:
		return
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		skip_requested = true
