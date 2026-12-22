class_name GameScene
extends Node2D
## Shared helpers for the map scenes (clinic, Foothills, Ridge, Glacier Pass, summit camp,
## Kathmandu, pharmacy). Each of those scripts starts with "extends GameScene" instead of
## "extends Node2D" and no longer carries its own copy of these functions.
##
## Scenes keep declaring their own `player` and `dialogue_box` variables as before;
## the helpers below read them by name.


func _scene_player() -> Node2D:
	return get("player") as Node2D


func _scene_dialogue_box() -> Node:
	return get("dialogue_box") as Node


func _is_dialogue_active() -> bool:
	var box := _scene_dialogue_box()
	return box != null and "is_active" in box and bool(box.is_active)


## True if a GameState flag (or property) is set.
func _flag(flag_name: String) -> bool:
	return flag_name in GameState and bool(GameState.get(flag_name))


## Freezes or unfreezes the player. Freezing also stops any walk in progress.
func _set_player_frozen(frozen: bool) -> void:
	var p := _scene_player()
	if p == null:
		return
	if "is_frozen" in p:
		p.is_frozen = frozen
	if frozen:
		if "has_tap_target" in p:
			p.has_tap_target = false
		if "is_moving_to_tap" in p:
			p.is_moving_to_tap = false
		if p is CharacterBody2D:
			(p as CharacterBody2D).velocity = Vector2.ZERO


## Cancels a tap-to-walk so the player stays where they are.
func _stop_player_walk() -> void:
	var p := _scene_player()
	if p == null:
		return
	if "target_position" in p:
		p.target_position = p.global_position
	if "has_tap_target" in p:
		p.has_tap_target = false
	if "is_moving_to_tap" in p:
		p.is_moving_to_tap = false


## Marks a tap as used (so the player doesn't also walk to it) and stops any walk.
func _consume_click() -> void:
	get_viewport().set_input_as_handled()
	_stop_player_walk()


## True for a left click or tap on a visible target within max_dist of the player,
## when no dialogue is showing.
func _is_left_click_in_range(event: InputEvent, target: Node2D, max_dist: float) -> bool:
	if _is_dialogue_active():
		return false
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	var p := _scene_player()
	return p != null and target != null and target.visible and p.global_position.distance_to(target.global_position) <= max_dist


## Sets a character's facing frame. Works with the shared sheet (row * 8 + col)
## or a character's own one-row sheet.
func _set_facing(actor: Node, row: int, col: int) -> void:
	if actor == null:
		return
	var spr: Sprite2D = actor as Sprite2D
	if spr == null:
		spr = actor.get_node_or_null("Sprite2D") as Sprite2D
	if spr == null:
		return
	var frame := (row * 8) + col
	spr.frame = frame if frame < spr.hframes * spr.vframes else col
