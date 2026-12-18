extends CharacterBody2D

@export var move_speed: float = 68.0

@onready var sprite: Sprite2D = $PlayerSprite
@onready var dialogue_box = get_node_or_null("../../DialogueBox")

var target_position: Vector2
var has_tap_target: bool = false
var facing_offset: int = 0 # 0 = Down, 2 = Up, 4 = Left, 6 = Right
var walk_timer: float = 0.0
var walk_step: int = 0

func _ready() -> void:
	target_position = global_position
	sprite.frame = GameState.rory_row * 8

func _unhandled_input(event: InputEvent) -> void:
	if dialogue_box and dialogue_box.is_active:
		has_tap_target = false
		return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		target_position = get_global_mouse_position()
		has_tap_target = true

func _physics_process(delta: float) -> void:
	if dialogue_box and dialogue_box.is_active:
		velocity = Vector2.ZERO
		_set_idle_frame()
		return

	var input_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if input_dir != Vector2.ZERO:
		has_tap_target = false
		velocity = input_dir.normalized() * move_speed
	elif has_tap_target:
		var to_target := target_position - global_position
		if to_target.length() <= 3.0:
			has_tap_target = false
			velocity = Vector2.ZERO
		else:
			velocity = to_target.normalized() * move_speed
	else:
		velocity = Vector2.ZERO

	if velocity != Vector2.ZERO:
		var prev_pos := global_position
		move_and_slide()
		# Stop tap-to-walk if blocked by a wall or fence
		if has_tap_target and global_position.distance_to(prev_pos) < 0.2:
			has_tap_target = false
		_update_animation(delta, velocity)
	else:
		_set_idle_frame()

func _update_animation(delta: float, dir: Vector2) -> void:
	if abs(dir.x) > abs(dir.y):
		facing_offset = 6 if dir.x > 0 else 4
	else:
		facing_offset = 0 if dir.y > 0 else 2

	walk_timer += delta
	if walk_timer >= 0.16:
		walk_timer = 0.0
		walk_step = 1 - walk_step
	sprite.frame = (GameState.rory_row * 8) + facing_offset + walk_step

func _set_idle_frame() -> void:
	walk_step = 0
	sprite.frame = (GameState.rory_row * 8) + facing_offset
