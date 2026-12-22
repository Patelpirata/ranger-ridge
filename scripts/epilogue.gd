extends Node2D
## Epilogue: "Spring" title card, the "where are they now" slides, and Rory's dorm room,
## then back to the title screen. Plays after credits.tscn.
## Make epilogue.tscn with a single Node2D root and attach this script.
##
## Slide text lives in dialogue.json under "epilogue_slides". Each slide can use:
##   speaker       Slide title ("<player>" is replaced with the player's name)
##   text          Caption under the title
##   style         "title_card" = large centred title on black (used for "Spring")
##   backdrop      A key from `backdrops` below, or "black"
##   cam, zoom     Camera position [x, y] and zoom for a scene backdrop
##   pan_to        Optional [x, y]: the camera drifts here while the slide holds
##   tint          Optional hex colour, e.g. warm spring light "#fff4e0"
##   show, hide    Node names under WorldObjects to force visible / hidden
##   background    "night" = navy gradient with falling snow behind an image backdrop (the dorm)
##   typed_line    A line that types itself out after the caption (the closing line)
##   show_player   true = draw the player's sprite (uses GameState.rory_row)
##   player_pos    [x, y] for that sprite: in the scene's own coordinates for a scene backdrop
##                 (like dorm.tscn), or relative to the centre for an image backdrop
##   focus         Node to centre the camera on (under WorldObjects, or from the scene's root)
##   focus_offset  [x, y] added to the focus position (default [0, 20], lifts the subject above the caption)
##   frames        {"NodeName": frame} sets sprite frames in the backdrop scene
##   place         {"NodeName": [x, y]} moves a node next to the focus node, for this slide only
##   player_facing column on the sheet (0 down, 2 up, 4 left, 6 right)

const SLIDES_KEY := "epilogue_slides"

@export var title_scene_path: String = "res://scenes/title_screen.tscn"
@export var slide_hold_duration: float = 6.0
@export var title_card_hold_duration: float = 2.5
@export var final_slide_extra_hold: float = 2.0 # The dorm slide lingers a little longer
@export var typing_chars_per_second: float = 28.0

## Backdrop keys used by the slides. Scenes are instanced without their scripts
## (same approach as act_transistion_night.gd); images are drawn as a Sprite2D.
@export var backdrops: Dictionary = {
	"sanctuary": "res://scenes/sanctuary.tscn",
	"foothills": "res://scenes/foothills.tscn",
	"ridge": "res://scenes/ridge.tscn",
	"glacier_pass": "res://scenes/glacier_pass.tscn",
	"clinic": "res://scenes/clinic_inside.tscn",
	"ranger_hq": "res://scenes/ranger_inside.tscn",
	"pharmacy": "res://scenes/pharmacy_inside.tscn",
	"dorm": "res://scenes/dorm.tscn",
}
## Image backdrops (like the dorm) are scaled to this fraction of the screen width.
@export var image_fit_width: float = 0.95

@export_group("Night background (dorm slide)")
@export var night_top_color: Color = Color("#0b1626")
@export var night_bottom_color: Color = Color("#03060c")
@export var night_snow_amount: int = 40

@export_group("Player sprite (dorm slide)")
## The shared character sheet (8 frames per row), same one the player uses.
@export var character_sheet: Texture2D
@export var character_sheet_hframes: int = 8
@export var character_sheet_vframes: int = 16
@export var character_scale: float = 0.08

@export_group("Rory dorm sprites")
## Separate boy/girl sheets for the dorm slide (4 x 4 grid). Used instead of the character sheet when set.
@export var rory_boy_texture: Texture2D
@export var rory_girl_texture: Texture2D
@export var rory_sheet_hframes: int = 4
@export var rory_sheet_vframes: int = 4
## Frame while typing: 8 = on the bed with the laptop, facing the camera.
@export var rory_typing_frame: int = 8
## Frame once the closing line has typed out. Set to -1 to skip.
@export var rory_end_frame: int = 11
@export var rory_sheet_scale: float = 0.08

var _backdrop_root: Node2D
var _cam: Camera2D
var _fade_rect: ColorRect
var _caption_box: VBoxContainer
var _title_label: Label
var _caption_label: Label
var _typed_label: Label
var _night_layer: CanvasLayer
var _player_sprite: Sprite2D
var _player_bob: Tween
var _caption_panel: PanelContainer
var _text_visible: bool = false
var _typing_tween: Tween
var _advance_requested: bool = false


## Wide screens: captions stay this wide at most; image slides leave this much room below.
const CAPTION_MAX_WIDTH := 260.0
const IMAGE_CAPTION_ROOM := 70.0


## A slide's zoom is written for the portrait screen. On a wide screen it is scaled like
## the map scenes (ScreenManager's LANDSCAPE_ZOOM / SCENE_ZOOM), so the view isn't too far out.
func _slide_zoom(z: float) -> float:
	var sm := get_node_or_null("/root/ScreenManager")
	if sm and bool(sm.get("is_wide")):
		return z * float(sm.LANDSCAPE_ZOOM) / float(sm.SCENE_ZOOM)
	return z


func _ready() -> void:
	_build_night_background()

	_backdrop_root = Node2D.new()
	add_child(_backdrop_root)

	_cam = Camera2D.new()
	_cam.enabled = true
	_cam.set_meta("sm_ignore", true) # each slide sets its own zoom; see _slide_zoom()
	add_child(_cam)
	_cam.make_current()

	_build_ui()
	_run()


# --- UI ---

func _build_ui() -> void:
	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 20
	add_child(ui_layer)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.03, 0.05, 0.10, 1.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(_fade_rect)

		# Rounded dark backing behind the caption, like the dialogue box.
	_caption_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.12, 0.72) # Dark grey, slightly see-through
	style.set_corner_radius_all(6)
	style.set_content_margin_all(6)
	_caption_panel.add_theme_stylebox_override("panel", style)
	_caption_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption_panel.modulate.a = 0.0
	ui_layer.add_child(_caption_panel)

	_caption_box = VBoxContainer.new()
	_caption_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_caption_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption_panel.add_child(_caption_box)

	_title_label = _make_label(14, Color("#ffd166"))
	_caption_label = _make_label(10, Color("#f1f5f9"))
	_typed_label = _make_label(10, Color("#a5f3fc"))
	for label in [_title_label, _caption_label, _typed_label]:
		_caption_box.add_child(label)
	

func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 3)
	label.modulate.a = 0.0
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _build_night_background() -> void:
	# Drawn behind everything (negative layer), shown only on slides with "background": "night".
	_night_layer = CanvasLayer.new()
	_night_layer.layer = -1
	_night_layer.visible = false
	add_child(_night_layer)

	var gradient := Gradient.new()
	gradient.set_color(0, night_top_color)
	gradient.set_color(1, night_bottom_color)
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	var bg := TextureRect.new()
	bg.texture = tex
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_night_layer.add_child(bg)

	var vp := get_viewport_rect().size
	var snow := CPUParticles2D.new()
	snow.amount = night_snow_amount
	snow.lifetime = 14.0
	snow.preprocess = 14.0
	snow.position = Vector2(vp.x * 0.5, -6)
	snow.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	snow.emission_rect_extents = Vector2(vp.x * 0.6, 2)
	snow.direction = Vector2(0.1, 1)
	snow.spread = 10.0
	snow.gravity = Vector2(0, 3)
	snow.initial_velocity_min = 6.0
	snow.initial_velocity_max = 12.0
	snow.scale_amount_min = 1.0
	snow.scale_amount_max = 2.0
	snow.color = Color(1, 1, 1, 0.5)
	_night_layer.add_child(snow)


func _unhandled_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed)
	if not pressed:
		return
	# First tap finishes a line that is still typing; the next tap advances.
	if _typing_tween and _typing_tween.is_running():
		_typing_tween.kill()
		_typed_label.visible_ratio = 1.0
		return
	if _text_visible:
		_advance_requested = true


# --- Flow ---

func _run() -> void:
	var slides: Array[Dictionary] = DialogueLoader.get_conversation(SLIDES_KEY)
	if slides.is_empty():
		slides = [{"speaker": "Spring", "text": "", "style": "title_card", "backdrop": "black"}]

	for i in slides.size():
		await _show_slide(slides[i], i == slides.size() - 1)
		if not is_inside_tree():
			return

	get_tree().call_deferred("change_scene_to_file", title_scene_path)


func _place_caption(is_title_card: bool) -> void:
	if is_title_card:
		# Title cards: centred, no backing box.
		_caption_panel.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
		_caption_panel.offset_top = 0
		_caption_panel.offset_bottom = 0
		_caption_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
		_caption_panel.self_modulate.a = 0.0
	else:
		# Other slides: a box along the bottom that grows upward to fit the text.
		_caption_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_caption_panel.offset_top = -20
		_caption_panel.offset_bottom = -20
		_caption_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_caption_panel.self_modulate.a = 1.0
	# On wide screens the caption keeps a readable width, centred.
	var margin := maxf(14.0, (get_viewport_rect().size.x - CAPTION_MAX_WIDTH) * 0.5)
	_caption_panel.offset_left = margin
	_caption_panel.offset_right = -margin


func _show_slide(slide: Dictionary, is_last: bool) -> void:
	var is_title_card := str(slide.get("style", "")) == "title_card"
	var backdrop_id := str(slide.get("backdrop", "black"))
	_set_backdrop(slide, backdrop_id)

	_title_label.text = str(slide.get("speaker", "")).trim_suffix(":")
	_caption_label.text = str(slide.get("text", ""))
	_typed_label.text = str(slide.get("typed_line", ""))
	_typed_label.visible_ratio = 0.0
	_title_label.add_theme_font_size_override("font_size", 22 if is_title_card else 14)
	_place_caption(is_title_card)

	# Fade in from black (title cards and "black" slides stay dark behind the text).
	if backdrop_id != "black":
		var fade_in := create_tween()
		fade_in.tween_property(_fade_rect, "color:a", 0.0, 1.4)
		await fade_in.finished

	var text_in := create_tween().set_parallel(true)
	text_in.tween_property(_title_label, "modulate:a", 1.0, 1.0)
	text_in.tween_property(_caption_panel, "modulate:a", 1.0, 0.6)
	text_in.tween_property(_caption_label, "modulate:a", 1.0, 1.3)
	if not _typed_label.text.is_empty():
		text_in.tween_property(_typed_label, "modulate:a", 1.0, 0.4)
	await text_in.finished
	_advance_requested = false
	_text_visible = true

	var typing_time := 0.0
	if not _typed_label.text.is_empty():
		await get_tree().create_timer(0.8).timeout
		typing_time = float(_typed_label.text.length()) / maxf(typing_chars_per_second, 1.0)
		_typing_tween = create_tween()
		_typing_tween.tween_property(_typed_label, "visible_ratio", 1.0, typing_time)
		if _player_sprite and rory_end_frame >= 0:
			_typing_tween.tween_interval(1.0)
			_typing_tween.tween_callback(_rory_end_pose)

	var hold := title_card_hold_duration if is_title_card else slide_hold_duration
	hold += typing_time
	if is_last:
		hold += final_slide_extra_hold
	if slide.has("pan_to"):
		var pan := create_tween()
		pan.tween_property(_cam, "position", _vec(slide["pan_to"], _cam.position), hold) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	var elapsed := 0.0
	while elapsed < hold and not _advance_requested:
		await get_tree().process_frame
		elapsed += get_process_delta_time()

	_text_visible = false
	if _typing_tween and _typing_tween.is_running():
		_typing_tween.kill()
		if _player_sprite and rory_end_frame >= 0:
			_rory_end_pose() # Skipped ahead: still show the end pose before the fade

	var fade_out := create_tween().set_parallel(true)
	fade_out.tween_property(_title_label, "modulate:a", 0.0, 0.9)
	fade_out.tween_property(_caption_panel, "modulate:a", 0.0, 0.9)
	fade_out.tween_property(_caption_label, "modulate:a", 0.0, 0.9)
	fade_out.tween_property(_typed_label, "modulate:a", 0.0, 0.9)
	fade_out.tween_property(_fade_rect, "color:a", 1.0, 1.6 if is_last else 1.3)
	await fade_out.finished


# --- Backdrops ---

func _set_backdrop(slide: Dictionary, backdrop_id: String) -> void:
	for child in _backdrop_root.get_children():
		child.queue_free()
	_player_sprite = null
	if _player_bob:
		_player_bob.kill()
	_night_layer.visible = str(slide.get("background", "")) == "night"

	_cam.position = _vec(slide.get("cam", [180, 200]), Vector2(180, 200))
	var z := _slide_zoom(float(slide.get("zoom", 1.5)))
	_cam.zoom = Vector2(z, z)

	if backdrop_id == "black":
		return

	var path := str(backdrops.get(backdrop_id, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		push_warning("Epilogue backdrop missing: %s (%s)" % [backdrop_id, path])
		return

	if path.ends_with(".tscn"):
		_add_scene_backdrop(path, slide)
	else:
		_add_image_backdrop(path)

	if slide.has("tint"):
		var tint := CanvasModulate.new()
		tint.color = Color(str(slide["tint"]))
		_backdrop_root.add_child(tint)

	if bool(slide.get("show_player", false)):
		_add_player_sprite(slide)


func _add_image_backdrop(path: String) -> void:
	# Centred on screen and scaled to fit the width, whatever the image's resolution.
	var tex: Texture2D = load(path)
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.centered = true
	var vp := get_viewport_rect().size
	var s := (vp.x * image_fit_width) / float(tex.get_width())
	# On a wide screen, fit the height too, leaving room for the caption box.
	s = minf(s, (vp.y - IMAGE_CAPTION_ROOM) / float(tex.get_height()))
	sprite.scale = Vector2(s, s)
	_backdrop_root.add_child(sprite)
	_cam.position = Vector2.ZERO
	_cam.zoom = Vector2.ONE


func _add_scene_backdrop(path: String, slide: Dictionary) -> void:
	var packed: PackedScene = load(path)
	var bg: Node = packed.instantiate()
	bg.set_script(null)
	_backdrop_root.add_child(bg)

	# Hide HUD layers (dialogue box, toasts, logbook button).
	for child in bg.get_children():
		if child is CanvasLayer:
			child.visible = false

	# Hide the in-scene player and turn off its camera and input.
	var bg_player: Node2D = bg.get_node_or_null("WorldObjects/Player")
	if bg_player:
		bg_player.visible = false
		bg_player.set_physics_process(false)
		bg_player.set_process_input(false)
		bg_player.set_process_unhandled_input(false)
		var old_cam: Camera2D = bg_player.get_node_or_null("Camera2D")
		if old_cam:
			old_cam.enabled = false
	_cam.make_current()

	for node_name in slide.get("hide", []):
		var n := _find_in(bg, str(node_name)) as CanvasItem
		if n:
			n.visible = false
	for node_name in slide.get("show", []):
		var n := _find_in(bg, str(node_name)) as CanvasItem
		if n:
			n.visible = true

	# Set specific sprite frames, e.g. "frames": {"SnowDrop": 64}
	var frames: Dictionary = slide.get("frames", {})
	for node_name in frames.keys():
		var n := _find_in(bg, str(node_name))
		if n == null:
			continue
		var spr: Sprite2D = n as Sprite2D
		if spr == null:
			spr = n.get_node_or_null("Sprite2D") as Sprite2D
		if spr:
			spr.frame = int(frames[node_name])

	# Centre the camera on a node, e.g. "focus": "SnowDrop".
	# focus_offset moves the camera down a little so the subject sits above the caption.
	if slide.has("focus"):
		var target := _find_in(bg, str(slide["focus"])) as Node2D
		if target:
			_cam.position = target.global_position + _vec(slide.get("focus_offset", [0, 20]), Vector2(0, 20))
			# Move other nodes next to the focus for this slide, e.g. "place": {"SoraLeopard": [22, 4]}
			var place: Dictionary = slide.get("place", {})
			for node_name in place.keys():
				var mover := _find_in(bg, str(node_name)) as Node2D
				if mover:
					mover.global_position = target.global_position + _vec(place[node_name], Vector2(20, 0))

## Finds a node in a backdrop scene: under WorldObjects first (the game's maps), then from the scene's root
## (scenes like the dorm that have no WorldObjects).
func _find_in(bg: Node, node_name: String) -> Node:
	var n := bg.get_node_or_null("WorldObjects/" + node_name)
	if n == null:
		n = bg.get_node_or_null(node_name)
	return n

func _add_player_sprite(slide: Dictionary) -> void:
	var row: int = int(GameState.rory_row) if "rory_row" in GameState else 0 # 0 = boy, 1 = girl
	var spr := Sprite2D.new()

	# Prefer the dedicated boy/girl dorm sheets; fall back to the shared character sheet.
	var own_tex: Texture2D = rory_girl_texture if row == 1 else rory_boy_texture
	if own_tex:
		spr.texture = own_tex
		spr.hframes = rory_sheet_hframes
		spr.vframes = rory_sheet_vframes
		spr.frame = clampi(rory_typing_frame, 0, rory_sheet_hframes * rory_sheet_vframes - 1)
		spr.scale = Vector2(rory_sheet_scale, rory_sheet_scale)
	elif character_sheet:
		spr.texture = character_sheet
		spr.hframes = character_sheet_hframes
		spr.vframes = character_sheet_vframes
		spr.frame = (row * 8) + int(slide.get("player_facing", 2))
		spr.scale = Vector2(character_scale, character_scale)
	else:
		push_warning("Epilogue: assign Rory Boy/Girl Texture or Character Sheet for the dorm slide.")
		return

	spr.position = _vec(slide.get("player_pos", [0, 10]), Vector2(0, 10))
	_backdrop_root.add_child(spr)
	_player_sprite = spr if own_tex else null # Only the dorm sheets have an end pose


## After the closing line: Rory dozes off (or waves goodbye, if the end frame is 14).
func _rory_end_pose() -> void:
	if _player_sprite == null or not is_instance_valid(_player_sprite):
		return
	if _player_bob:
		_player_bob.kill()
	_player_sprite.frame = clampi(rory_end_frame, 0, rory_sheet_hframes * rory_sheet_vframes - 1)

# --- Helpers ---

func _vec(value: Variant, fallback: Vector2) -> Vector2:
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return fallback
