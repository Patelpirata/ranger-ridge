extends Node2D

const SANCTUARY_SCENE := preload("res://scenes/sanctuary.tscn")
const SANCTUARY_HUB := preload("res://scripts/sanctuary_hub.gd")

@export var next_scene_path: String = "res://scenes/sanctuary.tscn"
@export var title_text: String = "ACT I COMPLETE"
@export var subtitle_text: String = "Night settles over Sagarmatha Valley Sanctuary as Snowdrop rests safely..."
@export var hold_duration: float = 5.5
@export var tint_color: Color = Color(0.24, 0.30, 0.52, 1.0) # Night blue (Act I)
@export var tint_color_end: Color = Color(0.24, 0.30, 0.52, 1.0) # Make it different

var fade_rect: ColorRect
var title_label: Label
var subtitle_label: Label
var cutscene_cam: Camera2D
var _skip_requested: bool = false
var scene_tint: CanvasModulate


func _ready() -> void:
	# The usual caption comes from dialogue.json; a caller can set GameState.night_caption
	# for a one-off night (e.g. before the release).
	subtitle_text = DialogueLoader.get_text("caption_night_act1", subtitle_text)
	if "night_caption" in GameState and not GameState.night_caption.is_empty():
		title_text = str(GameState.night_caption.get("title", title_text))
		subtitle_text = str(GameState.night_caption.get("subtitle", subtitle_text))
		GameState.night_caption = {}
	# 1. Instance the Sanctuary map as the visual backdrop
	var sanctuary_bg: Node2D = SANCTUARY_SCENE.instantiate()
	sanctuary_bg.set_script(null)
	add_child(sanctuary_bg)

	# Hide HUD layers during the cutscene
	for child in sanctuary_bg.get_children():
		if child is CanvasLayer:
			child.visible = false

	# Hide Player and disable its camera/physics
	var bg_player: Node2D = sanctuary_bg.get_node_or_null("WorldObjects/Player")
	if bg_player:
		bg_player.visible = false
		bg_player.set_physics_process(false)
		bg_player.set_process_input(false)
		bg_player.set_process_unhandled_input(false)
		var old_cam: Camera2D = bg_player.get_node_or_null("Camera2D")
		if old_cam:
			old_cam.enabled = false

	# Show only the leopards (and goat) the story has in the sanctuary by now.
	# The backdrop's own script is removed above, so its rules are applied here.
	SANCTUARY_HUB.apply_story_visibility(sanctuary_bg)

	# Hide everyone so the courtyard is empty at night
	for npc_name: String in ["NimaNPC", "PembaNPC", "DorjeNPC", "MayaNPC"]:
		var npc_node: Node2D = sanctuary_bg.get_node_or_null("WorldObjects/" + npc_name)
		if npc_node:
			npc_node.visible = false

	# 2. Apply deep alpine night tint across the Sanctuary
	scene_tint = CanvasModulate.new()
	scene_tint.color = tint_color
	add_child(scene_tint)

	# 3. Cutscene Camera panning smoothly across the Sanctuary courtyard
	cutscene_cam = Camera2D.new()
	cutscene_cam.enabled = true
	cutscene_cam.zoom = Vector2(1.5, 1.5)
	cutscene_cam.position = Vector2(180, 220)
	add_child(cutscene_cam)
	cutscene_cam.make_current()

	# 4. Build screen-space fade & caption overlay
	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 20
	add_child(ui_layer)

	fade_rect = ColorRect.new()
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.color = Color(0.03, 0.05, 0.10, 1.0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(fade_rect)

	var center_box := VBoxContainer.new()
	center_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	center_box.offset_top = -135
	center_box.offset_bottom = -28
	center_box.offset_left = 18
	center_box.offset_right = -18
	center_box.alignment = BoxContainer.ALIGNMENT_CENTER
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(center_box)

	title_label = Label.new()
	title_label.text = title_text
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 14)
	title_label.add_theme_color_override("font_color", Color("#ffd166"))
	title_label.modulate.a = 0.0
	center_box.add_child(title_label)

	subtitle_label = Label.new()
	subtitle_label.text = subtitle_text
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle_label.add_theme_font_size_override("font_size", 10)
	subtitle_label.add_theme_color_override("font_color", Color("#f1f5f9"))
	subtitle_label.modulate.a = 0.0
	center_box.add_child(subtitle_label)

	_run_cutscene()


func _unhandled_input(event: InputEvent) -> void:
	# Allow tapping/clicking once the text is visible if the player finishes reading early
	if title_label and title_label.modulate.a >= 0.9:
		if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
			_skip_requested = true


func _run_cutscene() -> void:
	# Slow pan across the moonlit Sanctuary
	var cam_tween := create_tween()
	cam_tween.tween_property(cutscene_cam, "position", Vector2(340, 200), 9.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var light_tween := create_tween()
	light_tween.tween_property(scene_tint, "color", tint_color_end, 9.5).set_trans(Tween.TRANS_SINE)

	# Gentle fade in from black
	var fade_in := create_tween()
	fade_in.tween_property(fade_rect, "color:a", 0.0, 2.0)
	await fade_in.finished

	# Fade in title and subtitle
	var text_in := create_tween()
	text_in.set_parallel(true)
	text_in.tween_property(title_label, "modulate:a", 1.0, 1.2)
	text_in.tween_property(subtitle_label, "modulate:a", 1.0, 1.5)
	await text_in.finished

	# Hold for reading (default 5.5s, or advance early on tap)
	var elapsed: float = 0.0
	while elapsed < hold_duration and not _skip_requested:
		await get_tree().process_frame
		elapsed += get_process_delta_time()

	# Gentle fade out to dawn / Act II
	var fade_out := create_tween()
	fade_out.set_parallel(true)
	fade_out.tween_property(title_label, "modulate:a", 0.0, 1.1)
	fade_out.tween_property(subtitle_label, "modulate:a", 0.0, 1.1)
	fade_out.tween_property(fade_rect, "color:a", 1.0, 1.8)
	await fade_out.finished

	if not is_inside_tree():
		return
	get_tree().call_deferred("change_scene_to_file", next_scene_path)
