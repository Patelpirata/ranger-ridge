extends Control
## Studio logo splash: fades in, holds, fades out, then opens the title screen.
## The title screen loads in the background while the logo is showing.

@export var logo: Texture2D
@export var next_scene: String = "res://scenes/title_screen.tscn"
@export var background_color: Color = Color.BLACK
@export var logo_size: Vector2 = Vector2(140, 140) # Largest the logo may be; keeps its aspect ratio
@export var fade_in_time: float = 0.8
@export var hold_time: float = 1.6
@export var fade_out_time: float = 0.8

var logo_rect: TextureRect
var can_skip: bool = false
var skip_requested: bool = false


func _ready() -> void:
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.6)
	var vp := get_viewport_rect().size

	var bg := ColorRect.new()
	bg.color = background_color
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	logo_rect = TextureRect.new()
	logo_rect.texture = logo
	logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo_rect.size = logo_size
	logo_rect.position = (vp - logo_size) * 0.5
	logo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo_rect.modulate.a = 0.0
	add_child(logo_rect)

	ResourceLoader.load_threaded_request(next_scene)
	_run()


func _run() -> void:
	var fade_in := create_tween()
	fade_in.tween_property(logo_rect, "modulate:a", 1.0, fade_in_time)
	await fade_in.finished
	can_skip = true

	var waited: float = 0.0
	while waited < hold_time and not skip_requested:
		await get_tree().process_frame
		waited += get_process_delta_time()

	# Make sure the title screen has finished loading
	while ResourceLoader.load_threaded_get_status(next_scene) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame

	var fade_out := create_tween()
	fade_out.tween_property(logo_rect, "modulate:a", 0.0, fade_out_time)
	await fade_out.finished

	var packed := ResourceLoader.load_threaded_get(next_scene) as PackedScene
	if packed:
		get_tree().change_scene_to_packed(packed)
	else:
		get_tree().change_scene_to_file(next_scene)


func _unhandled_input(event: InputEvent) -> void:
	if not can_skip:
		return
	var tapped: bool = (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed) \
		or event.is_action_pressed("ui_accept")
	if tapped:
		skip_requested = true
