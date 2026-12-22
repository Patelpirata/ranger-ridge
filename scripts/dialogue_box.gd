extends CanvasLayer

signal dialogue_finished
signal event_triggered(event_name: String)

@onready var speaker_label: Label = $DialoguePanel/MarginContainer/VBoxContainer/SpeakerLabel
@onready var text_label: Label = $DialoguePanel/MarginContainer/VBoxContainer/TextLabel
@onready var next_indicator: Label = $DialoguePanel/MarginContainer/VBoxContainer/NextIndicator

var lines: Array = []
var current_index: int = 0
var is_active: bool = false
var text_tween: Tween
## Narration (lines with no speaker) is shown slanted, like italics.
@export var narration_slant: float = 0.2
## Optional tint for narration, as an extra cue. Leave white for no change.
@export var narration_color: Color = Color.WHITE
var _normal_font: Font
var _italic_font: FontVariation
var _normal_color: Color


func _ready() -> void:
	if not is_active:
		visible = false
	_setup_narration_font()
	var bold := FontVariation.new()
	bold.base_font = speaker_label.get_theme_font("font")
	bold.variation_embolden = 0.6
	speaker_label.add_theme_font_override("font", bold)

func _setup_narration_font() -> void:
	# Keep whatever font the label already uses, and make a slanted copy of it.
	_normal_font = text_label.get_theme_font("font")
	_normal_color = text_label.get_theme_color("font_color")
	_italic_font = FontVariation.new()
	_italic_font.base_font = _normal_font
	_italic_font.variation_transform = Transform2D(Vector2(1.0, narration_slant), Vector2(0.0, 1.0), Vector2.ZERO)

func start_dialogue(dialogue_lines: Array) -> void:
	if dialogue_lines.is_empty():
		push_warning("DialogueBox: Received an empty dialogue list. Check dialogue.json for typos or JSON syntax errors.")
		return

	lines = dialogue_lines
	current_index = 0
	is_active = true
	visible = true
	_show_line(current_index)

func _show_line(index: int) -> void:
	if index < 0 or index >= lines.size():
		return

	var entry: Dictionary = lines[index]
	var speaker: String = entry.get("speaker", "")
	speaker_label.text = speaker
	speaker_label.visible = speaker != ""
	var is_narration := speaker == ""
	text_label.add_theme_font_override("font", _italic_font if is_narration else _normal_font)
	text_label.add_theme_color_override("font_color", narration_color if is_narration and narration_color != Color.WHITE else _normal_color)

	if entry.has("event") and entry["event"] != "":
		event_triggered.emit(entry["event"])
	if entry.has("music") and str(entry["music"]) != "":
		MusicManager.play(str(entry["music"]))
	if entry.has("stinger") and str(entry["stinger"]) != "":
		MusicManager.play_stinger(str(entry["stinger"]))

	var full_text: String = entry.get("text", "")
	text_label.text = full_text
	text_label.visible_ratio = 0.0
	next_indicator.visible = false

	if text_tween:
		text_tween.kill()
	var per_letter: float = GameSettings.seconds_per_letter() # Settings > Text speed
	if per_letter <= 0.0:
		text_label.visible_ratio = 1.0
		next_indicator.visible = true
		return
	text_tween = create_tween()
	text_tween.tween_property(text_label, "visible_ratio", 1.0, full_text.length() * per_letter)
	text_tween.finished.connect(func(): next_indicator.visible = true)

func _unhandled_input(event: InputEvent) -> void:
	if not is_active:
		return
	var tapped: bool = (
		(event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
		or event.is_action_pressed("ui_accept")
	)
	if not tapped:
		return

	get_viewport().set_input_as_handled()
	if text_label.visible_ratio < 1.0:
		if text_tween:
			text_tween.kill()
		text_label.visible_ratio = 1.0
		next_indicator.visible = true
		return

	current_index += 1
	if current_index < lines.size():
		_show_line(current_index)
	else:
		is_active = false
		visible = false
		dialogue_finished.emit()
