extends CanvasLayer

signal dialogue_finished
signal event_triggered(event_name: String)
## Fired as each line appears, so a scene can react (e.g. switch Rory's phone frame).
signal line_shown(index: int, speaker: String)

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
## Speaker portraits: a small picture on the box's top-left edge, for any speaker with a
## file in assets/portraits/. On everywhere; untick it on a scene's DialogueBox to hide them there.
@export var show_portraits: bool = true
## Rory's look: "" = ranger kit, "home" = before the sanctuary (falls back to the ranger look).
var portrait_variant: String = ""
const PORTRAIT_DIR := "res://assets/portraits/"
const PORTRAIT_SIZE := 42.0
var _portrait_frame: PanelContainer
var _portrait_rect: TextureRect
var _speaker_indent: StyleBoxEmpty
static var _portrait_cache: Dictionary = {}
var _normal_font: Font
var _italic_font: FontVariation
var _normal_color: Color
## Radio static under any line spoken over a radio: a speaker with "(Radio)" or starting
## "Radio " (e.g. "Boss (Radio):", "Radio Kathmandu:"), or a line with "radio": true.
const RADIO_SFX := "res://audio/sfx/radio_static.ogg"
@export var radio_volume_db: float = -14.0
var _radio: AudioStreamPlayer
## A line with "sfx": "phone_ring" plays audio/sfx/phone_ring.ogg once; it stops when the
## next line shows (the call is answered) or the dialogue ends.
const SFX_DIR := "res://audio/sfx/"
@export var line_sfx_volume_db: float = -6.0
var _line_sfx: AudioStreamPlayer


func _ready() -> void:
	if not is_active:
		visible = false
	_setup_narration_font()
	var bold := FontVariation.new()
	bold.base_font = speaker_label.get_theme_font("font")
	bold.variation_embolden = 0.6
	speaker_label.add_theme_font_override("font", bold)
	_build_portrait()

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
	_update_portrait(speaker)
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

	line_shown.emit(index, speaker)
	_update_radio(entry, speaker)
	_play_line_sfx(str(entry.get("sfx", "")))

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
		_stop_radio()
		_play_line_sfx("")
		dialogue_finished.emit()


# --- Line sounds ---

func _play_line_sfx(sfx_name: String) -> void:
	if _line_sfx and _line_sfx.playing:
		_line_sfx.stop()
	if sfx_name == "":
		return
	var path := SFX_DIR + sfx_name + ".ogg"
	if not ResourceLoader.exists(path):
		push_warning("DialogueBox: no sound at " + path)
		return
	if _line_sfx == null:
		_line_sfx = AudioStreamPlayer.new()
		_line_sfx.bus = "SFX" # follows Settings > Sounds
		add_child(_line_sfx)
	_line_sfx.stream = load(path)
	_line_sfx.volume_db = line_sfx_volume_db
	_line_sfx.play()


# --- Radio static ---

func _update_radio(entry: Dictionary, speaker: String) -> void:
	var on := bool(entry.get("radio", false)) or speaker.contains("(Radio)") or speaker.begins_with("Radio ")
	if not on:
		_stop_radio()
		return
	if _radio == null:
		if not ResourceLoader.exists(RADIO_SFX):
			return
		_radio = AudioStreamPlayer.new()
		_radio.stream = load(RADIO_SFX)
		if "loop" in _radio.stream:
			_radio.stream.loop = true
		_radio.bus = "SFX" # follows Settings > Sounds
		add_child(_radio)
	_radio.volume_db = radio_volume_db
	if not _radio.playing:
		_radio.play(randf() * 40.0) # somewhere in the 55 s of static, so it never sounds the same


func _stop_radio() -> void:
	if _radio and _radio.playing:
		_radio.stop()


# --- Speaker portraits ---
# A speaker's picture is found by name: "Mama (Phone):" -> assets/portraits/mama.png,
# "Dr. Maya:" -> dr_maya.png (lower case, no dots, spaces become _, anything in brackets dropped).
# Rory's lines use rory_girl / rory_boy (plus "_home" when portrait_variant is "home").
# No picture for a speaker = no portrait, and the box looks exactly as before.

func _build_portrait() -> void:
	_portrait_frame = PanelContainer.new()
	_portrait_frame.name = "PortraitFrame"
	_portrait_frame.visible = false
	_portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.15, 0.24)
	sb.border_color = Color(0.85, 0.88, 0.95)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(2)
	_portrait_frame.add_theme_stylebox_override("panel", sb)
	_portrait_rect = TextureRect.new()
	_portrait_rect.custom_minimum_size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE)
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_frame.add_child(_portrait_rect)
	add_child(_portrait_frame)
	_speaker_indent = StyleBoxEmpty.new()
	_speaker_indent.content_margin_left = PORTRAIT_SIZE + 10.0
	var panel := get_node_or_null("DialoguePanel") as Control
	if panel:
		panel.item_rect_changed.connect(_place_portrait)


func _update_portrait(speaker: String) -> void:
	if _portrait_frame == null:
		return
	var tex: Texture2D = _portrait_for(speaker) if show_portraits else null
	_portrait_rect.texture = tex
	_portrait_frame.visible = tex != null
	if tex:
		speaker_label.add_theme_stylebox_override("normal", _speaker_indent)
		_place_portrait.call_deferred()
	else:
		speaker_label.remove_theme_stylebox_override("normal")


## Sits on the box's top-left edge, peeking above it, so it takes no width from the text.
func _place_portrait() -> void:
	var panel := get_node_or_null("DialoguePanel") as Control
	if panel == null or _portrait_frame == null:
		return
	_portrait_frame.reset_size()
	_portrait_frame.position = Vector2(panel.position.x + 6.0, panel.position.y - _portrait_frame.size.y + 14.0)


func _portrait_for(speaker: String) -> Texture2D:
	# "Dr. Maya (Radio):" -> "dr_maya", "Elder Dorje:" -> "elder_dorje"
	var key := speaker.split("(")[0].replace(":", "").replace(".", "").strip_edges().to_lower().replace(" ", "_")
	if key.is_empty():
		return null
	var names: Array[String] = []
	if _is_player_key(key):
		var base := "rory_girl" if int(GameState.get("rory_row")) == 1 else "rory_boy"
		if portrait_variant != "":
			names.append(base + "_" + portrait_variant)
		names.append(base)
	else:
		names.append(key)
	for n in names:
		var path := PORTRAIT_DIR + n + ".png"
		if not _portrait_cache.has(path):
			_portrait_cache[path] = load(path) if ResourceLoader.exists(path) else null
		if _portrait_cache[path] != null:
			return _portrait_cache[path]
	return null


func _is_player_key(key: String) -> bool:
	var player := str(GameState.get("player_name")).strip_edges().to_lower().replace(" ", "_")
	return key == "rory" or (not player.is_empty() and key == player)
