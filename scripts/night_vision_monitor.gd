extends CanvasLayer

const RIDGE_SCENE := preload("res://scenes/ridge.tscn")

@export var feed_size: Vector2i = Vector2i(150, 104)
# Points are in ridge.tscn world coordinates. Tweak them in the Inspector.
@export var kanchen_path: Array[Vector2] = [
	Vector2(60, 60), Vector2(150, 72), Vector2(250, 95), Vector2(340, 80)
]
@export var kanchen_row: int = 9
@export var seconds_per_leg: float = 1.6

var frame: PanelContainer
var sub_viewport: SubViewport
var cam: Camera2D
var kanchen: Node2D
var kanchen_sprite: Sprite2D
var _active: bool = false
var _facing_col: int = 6
var _step_timer: float = 0.0
var _step_offset: int = 0
var _warned_frames: bool = false
var walk_tween: Tween


func _ready() -> void:
	layer = 1
	visible = false
	_build_ui()


func _build_ui() -> void:
	var vp := get_viewport().get_visible_rect().size
	var w: float = min(float(feed_size.x) + 12.0, vp.x - 8.0)

	frame = PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#10140f")
	box.border_color = Color("#5d6b57")
	box.set_border_width_all(3)
	box.set_corner_radius_all(4)
	box.set_content_margin_all(3)
	frame.add_theme_stylebox_override("panel", box)
	frame.position = Vector2((vp.x - w) * 0.5, 8.0)
	frame.modulate.a = 0.0
	add_child(frame)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	frame.add_child(vbox)

	var cam_label := Label.new()
	cam_label.text = "NIGHT-VISION CAM #3  REC"
	cam_label.add_theme_font_size_override("font_size", 7)
	cam_label.add_theme_color_override("font_color", Color("#9dff9d"))
	vbox.add_child(cam_label)

	var container := SubViewportContainer.new()
	container.stretch = true
	container.custom_minimum_size = Vector2(feed_size)
	vbox.add_child(container)

	sub_viewport = SubViewport.new()
	sub_viewport.size = feed_size
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	container.add_child(sub_viewport)

	# Scanlines drawn over the feed
	var scan := ColorRect.new()
	scan.set_anchors_preset(Control.PRESET_FULL_RECT)
	scan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scan.color = Color(0, 0, 0, 0.0)
	container.add_child(scan)
	scan.draw.connect(func() -> void:
		var y := 0.0
		while y < scan.size.y:
			scan.draw_rect(Rect2(0, y, scan.size.x, 1), Color(0, 0, 0, 0.22))
			y += 3.0
	)


func _build_feed() -> void:
	for c in sub_viewport.get_children():
		c.queue_free()

	var ridge: Node2D = RIDGE_SCENE.instantiate()
	ridge.set_script(null)

	# Remove everything that isn't scenery or leopards
	for node_name: String in ["WorldObjects/Player", "WorldObjects/SouthFoothillsExit",
			"WorldObjects/KanchenBaitSpot", "WorldObjects/TaintedBaitCanister",
			"ThermalOverlay", "DialogueBox", "ItemToast", "FieldLogbookUI"]:
		var n := ridge.get_node_or_null(node_name)
		if n:
			n.free()

	var tint := CanvasModulate.new()
	tint.color = Color(0.45, 1.0, 0.55, 1.0)
	ridge.add_child(tint)

	sub_viewport.add_child(ridge)

	kanchen = ridge.get_node_or_null("WorldObjects/KanchenLeopard")
	if kanchen:
		kanchen_sprite = kanchen.get_node_or_null("Sprite2D")
		kanchen.visible = true
		if not kanchen_path.is_empty():
			kanchen.position = kanchen_path[0]

	cam = Camera2D.new()
	cam.enabled = true
	if kanchen:
		cam.position = kanchen.position
	sub_viewport.add_child(cam)
	cam.make_current()


func play() -> void:
	if _active:
		return
	_active = true
	_warned_frames = false
	_build_feed()
	visible = true
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	var fade := create_tween()
	fade.tween_property(frame, "modulate:a", 1.0, 0.35)

	if kanchen and kanchen_path.size() > 1:
		if walk_tween:
			walk_tween.kill()
		walk_tween = create_tween().set_loops()
		for i in range(1, kanchen_path.size()):
			var from_p := kanchen_path[i - 1]
			var to_p := kanchen_path[i]
			walk_tween.tween_callback(func() -> void: _facing_col = 6 if to_p.x >= from_p.x else 4)
			walk_tween.tween_property(kanchen, "position", to_p, seconds_per_leg)
		# Walk back to the start so the loop is seamless
		walk_tween.tween_callback(func() -> void: _facing_col = 4)
		walk_tween.tween_property(kanchen, "position", kanchen_path[0], seconds_per_leg * float(kanchen_path.size() - 1))


func close() -> void:
	if not _active:
		return
	_active = false
	if walk_tween:
		walk_tween.kill()
	var fade := create_tween()
	fade.tween_property(frame, "modulate:a", 0.0, 0.3)
	await fade.finished
	if _active:
		return
	visible = false
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for c in sub_viewport.get_children():
		c.queue_free()
	kanchen = null
	kanchen_sprite = null


func _process(delta: float) -> void:
	if not _active:
		return
	if cam and kanchen:
		cam.position = kanchen.position
	if kanchen_sprite:
		_step_timer += delta
		if _step_timer >= 0.2:
			_step_timer = 0.0
			_step_offset = 1 - _step_offset
		var target_frame: int = (kanchen_row * 8) + _facing_col + _step_offset
		if target_frame < kanchen_sprite.hframes * kanchen_sprite.vframes:
			kanchen_sprite.frame = target_frame
		elif not _warned_frames:
			_warned_frames = true
			push_warning("Kanchen Sprite2D in ridge.tscn has too few Hframes/Vframes for frame %d." % target_frame)
