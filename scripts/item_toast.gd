extends CanvasLayer
## Item toast: a short message that slides down from the top with a prop icon.
## The icon is a TextureRect (not a Sprite2D), so the row lays it out:
## it keeps its size, sits centred beside the text, and stays inside the panel.
## Icons come from GameState.get_prop_icon(), which crops each one tightly.

signal toast_finished

## ICON SIZE: change this one number to make the toast icon bigger or smaller (game pixels).
const ICON_SIZE := 20

@onready var panel: PanelContainer = $ToastPanel
@onready var row: HBoxContainer = $ToastPanel/MarginContainer/HBoxContainer
@onready var message_label: Label = $ToastPanel/MarginContainer/HBoxContainer/MessageLabel
@export var max_text_width: float = 120.0 # Longer messages wrap onto extra lines

var active_tween: Tween
var toast_id: int = 0
var _icon: TextureRect


func _ready() -> void:
	_build_icon()
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message_label.custom_minimum_size.x = max_text_width
	if toast_id == 0:
		visible = false
		panel.modulate.a = 0.0


## Swaps the scene's Sprite2D icon (IconHolder/ItemIcon) for a TextureRect in the same spot.
func _build_icon() -> void:
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var old_holder := row.get_node_or_null("IconHolder")
	row.add_child(_icon)
	if old_holder:
		row.move_child(_icon, old_holder.get_index())
		row.remove_child(old_holder)
		old_holder.queue_free()
	else:
		row.move_child(_icon, 0)
	_set_icon_frame(3)


func _set_icon_frame(prop_frame: int) -> void:
	_icon.texture = GameState.get_prop_icon(prop_frame)


## prop_frame picks an icon from the props sheet; pass `icon` to use a picture instead
## (e.g. GameState.get_item_icon("prayer_flags")).
func show_item(message: String, prop_frame: int = 3, duration: float = 3.0, icon: Texture2D = null) -> void:
	if message.begins_with("Got "):
		MusicManager.play_stinger("sting_item")
	toast_id += 1
	var current_id := toast_id

	message_label.text = message
	if icon:
		_icon.texture = icon
	else:
		_set_icon_frame(prop_frame)
	panel.reset_size() # Shrink or grow to fit this message
	visible = true

	if active_tween and active_tween.is_running():
		active_tween.kill()

	panel.position.y = -24.0
	panel.modulate.a = 0.0

	# 1. Slide down and fade in
	active_tween = create_tween().set_parallel(true)
	active_tween.tween_property(panel, "position:y", 8.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	active_tween.tween_property(panel, "modulate:a", 1.0, 0.2)
	await active_tween.finished

	if current_id != toast_id:
		return

	# 2. Hold
	await get_tree().create_timer(duration).timeout

	if current_id != toast_id:
		return

	# 3. Slide up and fade out
	active_tween = create_tween().set_parallel(true)
	active_tween.tween_property(panel, "position:y", -24.0, 0.25)
	active_tween.tween_property(panel, "modulate:a", 0.0, 0.25)
	await active_tween.finished

	if current_id == toast_id:
		visible = false
		toast_finished.emit()
