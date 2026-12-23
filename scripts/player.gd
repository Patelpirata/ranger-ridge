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
## Q7: a small ring on the ground where a tap sent Rory.
var _tap_marker: Node2D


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
		_show_tap_marker(target_position)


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
	if _tap_marker and _tap_marker.visible and not is_moving_to_tap:
		_tap_marker.visible = false


func _show_tap_marker(at: Vector2) -> void:
	if _tap_marker == null:
		_tap_marker = Node2D.new()
		_tap_marker.top_level = true # stays where it was put, not on Rory
		_tap_marker.z_index = -1
		var ring := Line2D.new()
		ring.width = 1.0
		ring.default_color = Color(1, 1, 1, 0.75)
		ring.closed = true
		var pts := PackedVector2Array()
		for i in 16:
			var a := TAU * float(i) / 16.0
			pts.append(Vector2(cos(a) * 4.0, sin(a) * 2.0)) # flat oval, lying on the ground
		ring.points = pts
		_tap_marker.add_child(ring)
		add_child(_tap_marker)
	_tap_marker.global_position = at
	_tap_marker.visible = true
	_tap_marker.scale = Vector2.ONE * 1.6
	_tap_marker.modulate.a = 1.0
	var t := create_tween().set_parallel(true)
	t.tween_property(_tap_marker, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_tap_marker, "modulate:a", 0.55, 0.6)
