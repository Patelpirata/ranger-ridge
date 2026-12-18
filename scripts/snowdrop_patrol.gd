extends Node2D # Works directly on Sprite2D, or on Area2D / CharacterBody2D / Node2D

@export var character_row: int = 8 # 8 = Snowdrop, 9 = Kanchen, 10 = Sora, 11 = Chomolung
@export var patrol_distance: float = 20.0 # Keep small (16-24 px) inside the Sanctuary enclosure
@export var move_speed: float = 22.0
@export var pause_duration: float = 1.0 # Brief pause at each end before turning

var sprite: Sprite2D = null
var start_x: float
var direction: int = 1 # 1 = Right, -1 = Left
var pause_timer: float = 0.0
var step_timer: float = 0.0
var step_offset: int = 0


func _ready() -> void:
	var self_node: Node = self
	if self_node is Sprite2D:
		sprite = self_node as Sprite2D
	else:
		sprite = get_node_or_null("Sprite2D") as Sprite2D

	start_x = position.x
	if sprite:
		sprite.frame = (character_row * 8) + 6 # Start facing Right


func _process(delta: float) -> void:
	if not visible:
		return

	if pause_timer > 0.0:
		pause_timer -= delta
		step_offset = 0
		_update_frame()
		return

	# Move horizontally
	position.x += direction * move_speed * delta

	# Check patrol boundaries and turn around
	if direction == 1 and position.x >= start_x + patrol_distance:
		position.x = start_x + patrol_distance
		direction = -1
		pause_timer = pause_duration
	elif direction == -1 and position.x <= start_x - patrol_distance:
		position.x = start_x - patrol_distance
		direction = 1
		pause_timer = pause_duration

	# Alternate stand (0) and step (1) frames every 0.20 seconds
	step_timer += delta
	if step_timer >= 0.20:
		step_timer = 0.0
		step_offset = 1 - step_offset

	_update_frame()


func _update_frame() -> void:
	if not sprite:
		return
	# Column 4 = Left, Column 6 = Right on overworld_walk_sheet.png
	var facing_col: int = 6 if direction == 1 else 4
	sprite.frame = (character_row * 8) + facing_col + step_offset
