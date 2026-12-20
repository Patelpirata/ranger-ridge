extends CanvasLayer

signal toast_finished

@onready var panel: PanelContainer = $ToastPanel
@onready var item_icon: Sprite2D = $ToastPanel/MarginContainer/HBoxContainer/IconHolder/ItemIcon
@onready var message_label: Label = $ToastPanel/MarginContainer/HBoxContainer/MessageLabel
@export var max_text_width: float = 120.0 # Longer messages wrap onto extra lines

var active_tween: Tween
var toast_id: int = 0

func _ready() -> void:
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.custom_minimum_size.x = max_text_width
	if toast_id == 0:
		visible = false
		panel.modulate.a = 0.0

func show_item(message: String, prop_frame: int = 3, duration: float = 3.0) -> void:
	if message.begins_with("Got "):
		MusicManager.play_stinger("sting_item")
	toast_id += 1
	var current_id := toast_id

	message_label.text = message
	item_icon.frame = prop_frame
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

	# 2. Hold visible for the full 3.0 seconds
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
