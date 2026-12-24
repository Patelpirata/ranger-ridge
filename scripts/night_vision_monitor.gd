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
var _cam_label: Label

# --- 9.5: CAM 5, the night of the purple bait ---
# Driven step by step from act2_hq_camera_cam5 (events cam5_start, cam5_bait, cam5_leave,
# cam5_sora, cam5_wobble). Uses the Ridge's PlantingCutscene sprites (Vex, Lina, Bakhra,
# BaitSpot, ExitPos, CameraPos) and SoraLeopard.
@export var vex_row: int = 6
@export var lina_row: int = 7
@export var bakhra_row: int = 0
@export var sora_row: int = 10
var _cam5 := false
var _actors := {}       # Sprite2D -> sheet row
var _walking := {}      # Sprite2D -> facing column while moving
var _vex: Sprite2D
var _lina: Sprite2D
var _bakhra: Sprite2D
var _sora: Node2D
var _sora_sprite: Sprite2D
var _bait: Polygon2D
var _bait_pos := Vector2.ZERO
var _exit_pos := Vector2.ZERO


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
	_cam_label = cam_label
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
	_cam5 = false
	if _cam_label:
		_cam_label.text = "NIGHT-VISION CAM #3  REC"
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
	_actors.clear()
	_walking.clear()
	_vex = null
	_lina = null
	_bakhra = null
	_sora = null
	_sora_sprite = null
	_bait = null


func _process(delta: float) -> void:
	if not _active:
		return
	if _cam5:
		_step_timer += delta
		if _step_timer >= 0.2:
			_step_timer = 0.0
			_step_offset = 1 - _step_offset
		for spr: Sprite2D in _walking.keys():
			if is_instance_valid(spr):
				_set_actor_frame(spr, int(_walking[spr]), _step_offset)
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

# --- 9.5: CAM 5 ---

func cam5_step(step: String) -> void:
	match step:
		"cam5_start":
			_start_cam5()
		"cam5_bait":
			_cam5_bait()
		"cam5_leave":
			_cam5_leave()
		"cam5_sora":
			_cam5_sora()
		"cam5_wobble":
			_cam5_wobble()


func _start_cam5() -> void:
	if _active:
		return
	_active = true
	_cam5 = true
	if _cam_label:
		_cam_label.text = "NIGHT-VISION CAM #5  REC"
	for c in sub_viewport.get_children():
		c.queue_free()
	var ridge: Node2D = RIDGE_SCENE.instantiate()
	ridge.set_script(null)
	for node_name: String in ["WorldObjects/Player", "WorldObjects/SouthFoothillsExit",
			"WorldObjects/KanchenLeopard", "WorldObjects/KanchenBaitSpot", "WorldObjects/TaintedBaitCanister",
			"WorldObjects/NorthPass", "ThermalOverlay", "DialogueBox", "ItemToast", "FieldLogbookUI"]:
		var n := ridge.get_node_or_null(node_name)
		if n:
			n.free()
	for layer_name: String in ["GroundLayer", "PropsLayer"]:
		var tile_layer := ridge.get_node_or_null(layer_name) as TileMapLayer
		if tile_layer:
			tile_layer.collision_enabled = false
	var tint := CanvasModulate.new()
	tint.color = Color(0.45, 1.0, 0.55, 1.0)
	ridge.add_child(tint)
	sub_viewport.add_child(ridge)

	var props := ridge.get_node_or_null("WorldObjects/PlantingCutscene") as Node2D
	cam = Camera2D.new()
	cam.enabled = true
	sub_viewport.add_child(cam)
	cam.make_current()
	if props == null:
		push_warning("CAM 5: ridge.tscn is missing WorldObjects/PlantingCutscene")
	else:
		props.visible = true
		_vex = props.get_node_or_null("Vex") as Sprite2D
		_lina = props.get_node_or_null("Lina") as Sprite2D
		_bakhra = props.get_node_or_null("Bakhra") as Sprite2D
		_bait_pos = _marker(props, "BaitSpot", Vector2(85, 227))
		_exit_pos = _marker(props, "ExitPos", Vector2(64, 128))
		cam.position = props.to_global(_marker(props, "CameraPos", _bait_pos))
		for pair in [[_vex, vex_row], [_lina, lina_row], [_bakhra, bakhra_row]]:
			if pair[0]:
				_actors[pair[0]] = pair[1]
				_set_actor_frame(pair[0], 4, 0)
	_sora = ridge.get_node_or_null("WorldObjects/SoraLeopard") as Node2D
	if _sora:
		_sora_sprite = _sora.get_node_or_null("Sprite2D") as Sprite2D
		_sora.visible = false
		if _sora_sprite:
			_actors[_sora_sprite] = sora_row
	visible = true
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	create_tween().tween_property(frame, "modulate:a", 1.0, 0.35)
	# Vex, Lina and the goat walk in to the bait rock.
	var stop := _bait_pos + Vector2(14, -6)
	_walk_actor(_vex, stop, 1.6)
	_walk_actor(_lina, stop + Vector2(10, 4), 1.8)
	_walk_actor(_bakhra, stop + Vector2(24, 2), 2.0)


func _cam5_bait() -> void:
	if _lina:
		_set_actor_frame(_lina, 0, 0) # Lina bends to the rock
	_bait = Polygon2D.new()
	_bait.polygon = PackedVector2Array([Vector2(-2, -1), Vector2(2, -1), Vector2(2, 1), Vector2(-2, 1)])
	_bait.color = Color(0.75, 0.35, 0.95)
	_bait.position = _bait_pos
	var props: Node = _vex.get_parent() if _vex else null
	if props:
		props.add_child(_bait)


func _cam5_leave() -> void:
	_walk_actor(_vex, _exit_pos, 2.0)
	_walk_actor(_lina, _exit_pos + Vector2(8, 4), 2.2)
	_walk_actor(_bakhra, _exit_pos + Vector2(16, 2), 2.4)


func _cam5_sora() -> void:
	for spr in [_vex, _lina, _bakhra]:
		if spr:
			spr.visible = false
	if _sora == null or _sora_sprite == null:
		return
	var props: Node2D = _vex.get_parent() as Node2D if _vex else null
	var bait_global: Vector2 = props.to_global(_bait_pos) if props else _sora.global_position
	_sora.global_position = bait_global + Vector2(70, 6)
	_sora.visible = true
	_walking[_sora_sprite] = 4
	var tw := create_tween()
	tw.tween_property(_sora, "global_position", bait_global + Vector2(10, 4), 2.2)
	tw.tween_callback(_sora_stops)
	tw.tween_interval(0.6)
	tw.tween_callback(_bait_eaten)


func _sora_stops() -> void:
	_walking.erase(_sora_sprite)
	if is_instance_valid(_sora_sprite):
		_set_actor_frame(_sora_sprite, 4, 0)


func _bait_eaten() -> void:
	if is_instance_valid(_bait):
		_bait.visible = false


func _cam5_wobble() -> void:
	if _sora == null or _sora_sprite == null:
		return
	_walking[_sora_sprite] = 6
	var start := _sora.global_position
	var tw := create_tween()
	for i in 6: # a slow, unsteady zigzag off to the right
		var dy := 3.0 if i % 2 == 0 else -2.0
		tw.tween_property(_sora, "global_position", start + Vector2(10.0 * float(i + 1), dy), 0.55).set_trans(Tween.TRANS_SINE)


func _walk_actor(spr: Sprite2D, to: Vector2, duration: float) -> void:
	if spr == null:
		return
	var col := 6 if to.x >= spr.position.x else 4
	_walking[spr] = col
	var tw := create_tween()
	tw.tween_property(spr, "position", to, duration)
	tw.tween_callback(_stop_actor.bind(spr, col))


func _stop_actor(spr: Sprite2D, col: int) -> void:
	_walking.erase(spr)
	if is_instance_valid(spr):
		_set_actor_frame(spr, col, 0)


func _set_actor_frame(spr: Sprite2D, col: int, step: int) -> void:
	var row: int = int(_actors.get(spr, 0))
	var f := row * 8 + col + step
	spr.frame = f if f < spr.hframes * spr.vframes else col + step


func _marker(parent: Node, marker_name: String, fallback: Vector2) -> Vector2:
	var m := parent.get_node_or_null(marker_name) as Node2D
	return m.position if m else fallback
