extends CharacterBody2D

@export var character_row: int = 0 # 0 = Rory (Boy), 1 = Rory (Girl)
@export var move_speed: float = 65.0

@onready var sprite: Sprite2D = $Sprite2D

var is_frozen: bool = false
var target_position: Vector2
var is_moving_to_tap: bool = false
var facing_col: int = 0 # 0 = Down, 2 = Up, 4 = Left, 6 = Right
var step_timer: float = 0.0
var step_offset: int = 0
## K20: on near-diagonal paths Rory keeps her current facing until the other axis is
## clearly stronger, so she doesn't flicker between side and up/down poses.
@export var facing_bias: float = 1.3


func _is_dialogue_blocking() -> bool:
	if is_frozen:
		return true
	var root := get_tree().current_scene
	if root and root.has_node("DialogueBox"):
		var box := root.get_node("DialogueBox")
		if "is_active" in box and bool(box.is_active):
			return true
	return false


func _ready() -> void:
	if "rory_row" in GameState:
		character_row = GameState.rory_row
	target_position = global_position
	if sprite:
		sprite.frame = (character_row * 8) + facing_col


func _unhandled_input(event: InputEvent) -> void:
	if _is_dialogue_blocking():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		target_position = get_global_mouse_position()
		is_moving_to_tap = true


func _physics_process(delta: float) -> void:
	if _is_dialogue_blocking():
		is_moving_to_tap = false
		velocity = Vector2.ZERO
		move_and_slide()
		if sprite:
			sprite.frame = (character_row * 8) + facing_col
		return

	var dir := Vector2.ZERO

	# Allow arrow keys/WASD on desktop as a handy fallback, or cancel tap-walk if pressed
	var key_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if key_dir != Vector2.ZERO:
		is_moving_to_tap = false
		dir = key_dir
	elif is_moving_to_tap:
		var to_target := target_position - global_position
		if to_target.length() > 3.0:
			dir = to_target.normalized()
		else:
			# Reached the tapped spot
			is_moving_to_tap = false

	velocity = dir * move_speed
	move_and_slide()

	# Stop walking in place if Rory bumps into a solid cliff, boulder, or fence
	if is_moving_to_tap and get_slide_collision_count() > 0:
		is_moving_to_tap = false
		dir = Vector2.ZERO

	# Animate 4-direction walk cycle
	if dir != Vector2.ZERO:
		var sideways := facing_col >= 4
		var go_side: bool
		if sideways:
			go_side = abs(dir.y) <= abs(dir.x) * facing_bias # stay sideways unless clearly vertical
		else:
			go_side = abs(dir.x) > abs(dir.y) * facing_bias # stay up/down unless clearly sideways
		if go_side:
			facing_col = 4 if dir.x < 0 else 6
		else:
			facing_col = 2 if dir.y < 0 else 0

		step_timer += delta
		if step_timer >= 0.16:
			step_timer = 0.0
			step_offset = 1 - step_offset
	else:
		step_timer = 0.0
		step_offset = 0

	if sprite:
		sprite.frame = (character_row * 8) + facing_col + step_offset

