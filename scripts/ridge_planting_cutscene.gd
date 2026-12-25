
extends CanvasLayer
## Full-screen "Meanwhile..." cutscene: Vex, Lina and Bakhra plant tainted bait on Rhododendron Ridge.
## Created by clinic_inside.gd. The Clinic runs the dialogue; this script only draws and animates.
## Actors and markers live in ridge.tscn under WorldObjects/PlantingCutscene (kept hidden in normal play):
##   Vex, Lina, Bakhra (Sprite2D) and VexStop, BaitSpot, LadderPos, ExitPos, CameraPos (Marker2D)

const RIDGE_SCENE := preload("res://scenes/ridge.tscn")

# Sheet rows: Vex and Lina use the walk sheet; Bakhra uses bakhra_sheet.png (one row)
@export var vex_row: int = 6
@export var lina_row: int = 7
@export var bakhra_row: int = 0
@export var walk_in_time: float = 2.4

var fade_rect: ColorRect
var caption: Label
var container: SubViewportContainer
var sub_viewport: SubViewport
var cam: Camera2D
## How close the "Meanwhile on Rhododendron Ridge" view is (1 = the whole viewport's worth).
@export var view_zoom: float = 2.0
var ridge: Node2D
var props: Node2D
var vex: Sprite2D
var lina: Sprite2D
var bakhra: Sprite2D
var rope: Line2D
var bait: Node2D

# Staging, read from the markers (positions are local to PlantingCutscene)
var vex_stop: Vector2
var lina_offset: Vector2
var bakhra_offset: Vector2
var bait_pos: Vector2
var ladder_pos: Vector2
var exit_pos: Vector2

var rows: Dictionary = {} # Sprite2D -> sheet row
var walking: Dictionary = {} # Sprite2D -> facing column while moving
var actor_tweens: Dictionary = {} # Sprite2D -> Tween
var extra_tweens: Array[Tween] = []
var step_timer: float = 0.0
var step_offset: int = 0
var render_scale: float = 1.0

func _ready() -> void:
	layer = 3
	visible = false
	_build_ui()



func _build_ui() -> void:
	container = SubViewportContainer.new()
	container.stretch = false
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.visible = false
	add_child(container)

	sub_viewport = SubViewport.new()
	sub_viewport.gui_disable_input = true
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	container.add_child(sub_viewport)

	caption = Label.new()
	caption.set_anchors_preset(Control.PRESET_TOP_WIDE)
	caption.offset_top = 6
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_size_override("font_size", 9)
	caption.add_theme_color_override("font_color", Color("#ffd166"))
	caption.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	caption.add_theme_constant_override("outline_size", 3)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.modulate.a = 0.0
	add_child(caption)

	fade_rect = ColorRect.new()
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.color = Color(0.03, 0.05, 0.10, 0.0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade_rect)


func _fade(to_alpha: float, duration: float) -> void:
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", to_alpha, duration)
	await tw.finished


# --- Called by clinic_inside.gd ---

func play() -> void:
	visible = true
	await _fade(1.0, 0.5)
	_fit_feed_to_window()
	_build_feed()
	container.visible = true
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	caption.text = DialogueLoader.get_text("caption_ridge_meanwhile", "Meanwhile, high on Rhododendron Ridge...")
	var cap := create_tween()
	cap.tween_property(caption, "modulate:a", 1.0, 0.4)
	await _fade(0.0, 0.6)

func _fit_feed_to_window() -> void:
	# Render the cutscene at the real window resolution, not the low base resolution
	var base: Vector2 = get_viewport().get_visible_rect().size
	var win: Vector2 = Vector2(get_window().size)
	render_scale = maxf(1.0, minf(win.x / base.x, win.y / base.y))
	sub_viewport.size = Vector2i((base * render_scale).ceil())
	sub_viewport.canvas_item_default_texture_filter = get_viewport().canvas_item_default_texture_filter
	container.position = Vector2.ZERO
	container.size = Vector2(sub_viewport.size)
	container.scale = Vector2.ONE / render_scale

func handle_event(event_name: String) -> void:
	print("cutscene event: ", event_name)
	if vex == null or lina == null or bakhra == null:
		return
	match event_name:
		"show_meanwhile_caption":
			_walk(vex, vex_stop, walk_in_time)
			_walk(lina, vex_stop + lina_offset, walk_in_time)
			_walk(bakhra, vex_stop + bakhra_offset, walk_in_time)
		"goat_digs_in":
			_goat_digs_in()
		"lina_plants_bait":
			_lina_plants_bait()
		"goat_eats_map":
			_goat_eats_map()
		"goat_drags_syndicate":
			_goat_drags_syndicate()


func finish() -> void:
	var cap := create_tween()
	cap.tween_property(caption, "modulate:a", 0.0, 0.3)
	await _fade(1.0, 0.5)
	_clear_feed()
	await _fade(0.0, 0.5)
	visible = false


# --- Building the scene ---

func _build_feed() -> void:
	ridge = RIDGE_SCENE.instantiate()
	ridge.set_script(null)

	for node_name: String in ["WorldObjects/Player", "WorldObjects/SouthFoothillsExit",
			"WorldObjects/KanchenLeopard", "WorldObjects/KanchenBaitSpot", "WorldObjects/SoraLeopard",
			"ThermalOverlay", "DialogueBox", "ItemToast", "FieldLogbookUI"]:
		var n := ridge.get_node_or_null(node_name)
		if n:
			n.free()

	# View-only copy: no physics on the tilemaps
	for layer_name: String in ["GroundLayer", "PropsLayer"]:
		var tile_layer := ridge.get_node_or_null(layer_name) as TileMapLayer
		if tile_layer:
			tile_layer.collision_enabled = false
			tile_layer.navigation_enabled = false

	sub_viewport.add_child(ridge)

	cam = Camera2D.new()
	cam.zoom = Vector2(render_scale, render_scale) * view_zoom
	sub_viewport.add_child(cam)
	cam.make_current()

	props = ridge.get_node_or_null("WorldObjects/PlantingCutscene") as Node2D
	if props == null:
		push_error("ridge.tscn is missing WorldObjects/PlantingCutscene")
		return
	props.visible = true

	vex = props.get_node_or_null("Vex") as Sprite2D
	lina = props.get_node_or_null("Lina") as Sprite2D
	bakhra = props.get_node_or_null("Bakhra") as Sprite2D
	if vex == null or lina == null or bakhra == null:
		push_error("PlantingCutscene needs Sprite2D children named Vex, Lina and Bakhra")
		return

	rows[vex] = vex_row
	rows[lina] = lina_row
	rows[bakhra] = bakhra_row
	for s: Sprite2D in [vex, lina, bakhra]:
		_set_frame(s, 4, 0) # Facing Left

	# Lina and Bakhra keep the spacing you gave them in the editor
	lina_offset = lina.position - vex.position
	bakhra_offset = bakhra.position - vex.position
	vex_stop = _marker_pos("VexStop", vex.position + Vector2(-110, 0))
	bait_pos = _marker_pos("BaitSpot", vex_stop + Vector2(-30, 12))
	ladder_pos = _marker_pos("LadderPos", vex_stop + Vector2(-120, 0))
	exit_pos = _marker_pos("ExitPos", ladder_pos + Vector2(0, -120))

	var cam_marker := props.get_node_or_null("CameraPos") as Node2D
	cam.global_position = cam_marker.global_position if cam_marker else props.to_global(vex_stop)

	bait = ridge.get_node_or_null("WorldObjects/TaintedBaitCanister") as Node2D
	if bait:
		bait.visible = false

	rope = Line2D.new()
	rope.width = 1.0
	rope.default_color = Color("#7a5230")
	rope.z_index = 4
	props.add_child(rope)


func _marker_pos(marker_name: String, fallback: Vector2) -> Vector2:
	var m := props.get_node_or_null(marker_name) as Node2D
	if m:
		return m.position
	push_warning("PlantingCutscene marker missing: " + marker_name)
	return fallback


func _clear_feed() -> void:
	for s in actor_tweens.keys():
		var tw: Tween = actor_tweens[s]
		if tw and tw.is_valid():
			tw.kill()
	actor_tweens.clear()
	for extra in extra_tweens:
		if extra and extra.is_valid():
			extra.kill()
	extra_tweens.clear()
	walking.clear()
	rows.clear()
	container.visible = false
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for c in sub_viewport.get_children():
		c.queue_free()
	ridge = null
	props = null
	vex = null
	lina = null
	bakhra = null
	rope = null
	bait = null
	cam = null


# --- Animation helpers ---

func _set_frame(s: Sprite2D, col: int, step: int) -> void:
	if s == null or not rows.has(s):
		return
	var f: int = int(rows[s]) * 8 + col + step
	if f < s.hframes * s.vframes:
		s.frame = f


func _facing_toward(from: Vector2, to: Vector2) -> int:
	var d := to - from
	if absf(d.x) > absf(d.y):
		return 6 if d.x > 0.0 else 4
	return 0 if d.y > 0.0 else 2


func _kill_tween(s: Sprite2D) -> void:
	if actor_tweens.has(s):
		var old: Tween = actor_tweens[s]
		if old and old.is_valid():
			old.kill()
		actor_tweens.erase(s)
	walking.erase(s)


func _tween_for(s: Sprite2D) -> Tween:
	_kill_tween(s)
	var tw := create_tween()
	actor_tweens[s] = tw
	return tw


func _extra_tween() -> Tween:
	var tw := create_tween()
	extra_tweens.append(tw)
	return tw


func _walk(s: Sprite2D, to: Vector2, duration: float) -> void:
	if s == null:
		return
	var col: int = _facing_toward(s.position, to)
	var tw := _tween_for(s)
	walking[s] = col
	tw.tween_property(s, "position", to, duration)
	tw.tween_callback(_stop_walking.bind(s, col))


func _stop_walking(s: Sprite2D, col: int) -> void:
	walking.erase(s)
	_set_frame(s, col, 0)


func _set_walking(s: Sprite2D, col: int) -> void:
	walking[s] = col


func _settle_walk_in() -> void:
	# If the player taps through quickly, snap everyone to their marks
	var marks: Array = [[vex, Vector2.ZERO], [lina, lina_offset], [bakhra, bakhra_offset]]
	for pair in marks:
		var s: Sprite2D = pair[0]
		var off: Vector2 = pair[1]
		if s and walking.has(s):
			_kill_tween(s)
			s.position = vex_stop + off
			_set_frame(s, 4, 0)


# --- Beats ---

func _goat_digs_in() -> void:
	_settle_walk_in()
	_set_frame(bakhra, 0, 0) # Sits down facing the camera, unimpressed
	var base_scale: Vector2 = bakhra.scale
	var tb := _tween_for(bakhra)
	tb.tween_property(bakhra, "scale", base_scale * Vector2(1.2, 0.8), 0.12)
	tb.tween_property(bakhra, "scale", base_scale, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

	# Lina turns, yanks the rope, gets nowhere and stumbles back
	_set_frame(lina, 6, 0)
	var start := lina.position
	var tl := _tween_for(lina)
	tl.tween_property(lina, "position", start + Vector2(-4, 0), 0.12)
	tl.tween_property(lina, "position", start + Vector2(3, 0), 0.12)
	tl.tween_property(lina, "position", start, 0.2).set_trans(Tween.TRANS_BOUNCE)


func _lina_plants_bait() -> void:
	_settle_walk_in()
	var spot := bait_pos + Vector2(10, -2)
	var col := _facing_toward(lina.position, spot)
	var tl := _tween_for(lina)
	walking[lina] = col
	tl.tween_property(lina, "position", spot, 0.9)
	tl.tween_callback(_on_bait_planted)


func _on_bait_planted() -> void:
	walking.erase(lina)
	_set_frame(lina, 4, 0)
	if bait == null:
		return
	bait.visible = true
	bait.global_position = props.to_global(bait_pos)
	bait.modulate = Color(0.85, 0.55, 1.0)


func _goat_eats_map() -> void:
	_settle_walk_in()
	var scrap := ColorRect.new()
	scrap.color = Color(0.96, 0.92, 0.78)
	scrap.size = Vector2(6, 4)
	scrap.position = bakhra.position + Vector2(-9, 0)
	scrap.z_index = 6
	props.add_child(scrap)

	_set_frame(bakhra, 4, 0)
	var start := bakhra.position
	var tb := _tween_for(bakhra)
	for i in 3:
		tb.tween_property(bakhra, "position:y", start.y + 1.5, 0.08)
		tb.tween_property(bakhra, "position:y", start.y, 0.08)

	var ts := _extra_tween()
	ts.tween_property(scrap, "size", Vector2(0, 4), 0.48)
	ts.tween_callback(scrap.queue_free)


func _goat_drags_syndicate() -> void:
	_settle_walk_in()
	var tb := _tween_for(bakhra)
	walking[bakhra] = 4
	tb.tween_property(bakhra, "position", ladder_pos, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tb.tween_callback(_set_walking.bind(bakhra, 2))
	tb.tween_property(bakhra, "position", exit_pos, 0.8)

	var delay: float = 0.15
	var dragged: Array = [lina, vex]
	for item in dragged:
		var s: Sprite2D = item
		var t := _tween_for(s)
		t.tween_interval(delay)
		t.tween_property(s, "rotation", -PI / 2.0, 0.12) # Yanked off their feet, face-first
		t.tween_property(s, "position", ladder_pos, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(s, "position", exit_pos, 0.8)
		delay += 0.15


func _process(delta: float) -> void:
	if vex == null or lina == null or bakhra == null:
		return
	step_timer += delta
	if step_timer >= 0.15:
		step_timer = 0.0
		step_offset = 1 - step_offset
		for s in walking.keys():
			_set_frame(s, int(walking[s]), step_offset)
	if rope:
		rope.points = PackedVector2Array([
			vex.position + Vector2(0, 3),
			lina.position + Vector2(0, 3),
			bakhra.position + Vector2(0, 2)
		])
