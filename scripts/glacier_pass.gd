extends Node2D
## Act III: Glacier Pass
##
## Visit states (set in _init_visuals):
##   1. First climb        -> Bakhra "Meanwhile..." cutscene plays at BakhraCutsceneTrigger
##                            (Bakhra spins away from Vex and Lina, they sneak into the den,
##                             a roar sends them running, Chomolung bolts into the storm)
##   2. Cutscene done      -> path north to the Syndicate camp is open
##   3. summit_camp_cleared and not chomolung_rescued
##                         -> blizzard on, Chomolung in his den, bait + boulder cover rescue
##   4. chomolung_rescued  -> clear weather, walk back down to the Ridge
##
## Needs one new GameState flag: act3_bakhra_cutscene_done (see notes in chat).

@onready var ground_layer: TileMapLayer = get_node_or_null("GroundLayer")
@onready var player: CharacterBody2D = get_node_or_null("WorldObjects/Player")
@onready var player_cam: Camera2D = get_node_or_null("WorldObjects/Player/Camera2D")

@onready var south_exit: Area2D = get_node_or_null("WorldObjects/SouthExit")
@onready var north_exit: Area2D = get_node_or_null("WorldObjects/NorthExit")

# Bakhra cutscene actors
@onready var cutscene_trigger: Area2D = get_node_or_null("WorldObjects/BakhraCutsceneTrigger")
@onready var cutscene_root: Node2D = get_node_or_null("WorldObjects/BakhraCutscene")
@onready var vex_npc: Area2D = get_node_or_null("WorldObjects/BakhraCutscene/VexNPC")
@onready var lina_npc: Area2D = get_node_or_null("WorldObjects/BakhraCutscene/LinaNPC")
@onready var bakhra: Sprite2D = get_node_or_null("WorldObjects/BakhraCutscene/Bakhra")
## Optional Marker2D at the den's cave mouth. Without it, Chomolung's position is used.
@onready var den_entrance: Node2D = get_node_or_null("WorldObjects/BakhraCutscene/DenEntrance")
@onready var cutscene_cam: Camera2D = get_node_or_null("WorldObjects/BakhraCutscene/CutsceneCam")

# Chomolung rescue
@onready var boulder_cover: Area2D = get_node_or_null("WorldObjects/ChomolungDen/BoulderCover")
@onready var chomolung: Area2D = get_node_or_null("WorldObjects/ChomolungDen/Chomolung")
@onready var dropped_bait: Area2D = get_node_or_null("WorldObjects/ChomolungDen/DroppedBait")
@onready var bait_sprite: Sprite2D = get_node_or_null("WorldObjects/ChomolungDen/DroppedBait/Sprite2D")
@onready var bait_marker: CanvasItem = get_node_or_null("WorldObjects/ChomolungDen/DroppedBait/BaitTargetMarker")
@onready var blizzard_blocker: Area2D = get_node_or_null("WorldObjects/BlizzardBlocker")

# Weather overlay
@onready var weather_layer: CanvasLayer = get_node_or_null("Weather")
@onready var blizzard_far: TextureRect = get_node_or_null("Weather/BlizzardFar")
@onready var blizzard_near: TextureRect = get_node_or_null("Weather/BlizzardNear")
@onready var whiteout_vignette: CanvasItem = get_node_or_null("Weather/WhiteoutVignette")
@onready var thermal_overlay: ColorRect = get_node_or_null("Weather/ThermalOverlay")

@onready var dialogue_box = get_node_or_null("DialogueBox")
@onready var item_toast = get_node_or_null("ItemToast")

@export var ridge_scene_path: String = "res://scenes/ridge.tscn"
@export var camp_scene_path: String = "res://scenes/summit_camp.tscn"
## Where Rory appears on the Ridge when walking back down (just below its north exit).
@export var ridge_return_pos: Vector2 = Vector2(200, 40)
## Where Rory appears in the camp when walking in (just above its south exit).
@export var camp_entry_pos: Vector2 = Vector2(200, 600)

@export var vex_sheet_row: int = 6
@export var lina_sheet_row: int = 7
@export var bakhra_sheet_row: int = 12
## Chomolung's row on the leopard sheet. Set this once his sprite row is added.
@export var chomolung_sheet_row: int = 10

@export var spawn_grace_seconds: float = 0.5
@export var blizzard_far_velocity: Vector2 = Vector2(-18, 32)
@export var blizzard_near_velocity: Vector2 = Vector2(-60, 95)
@export var thermal_tint: Color = Color(0.12, 0.0, 0.28, 0.35)
@export var heat_signature_modulate: Color = Color(1.7, 0.8, 0.35, 1.0)

var is_transitioning: bool = false
var cutscene_playing: bool = false
var blizzard_active: bool = false
var player_in_cover: bool = false
var bait_placed: bool = false
var chomolung_lured: bool = false
var chomolung_rescued: bool = false
var bait_marker_tween: Tween
var _spawn_grace: float = 0.0

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _fade_label: Label


func _ready() -> void:
	_setup_camera_limits()
	_apply_spawn()
	_sync_state_from_gamestate()
	_build_fade_overlay()
	_init_visuals()
	_connect_signals()
	_stop_player_walk()

func _process(delta: float) -> void:
	if _spawn_grace > 0.0:
		_spawn_grace -= delta
	if blizzard_active:
		_scroll_layer(blizzard_far, blizzard_far_velocity, delta)
		_scroll_layer(blizzard_near, blizzard_near_velocity, delta)


# --- Setup ---

func _flag(flag_name: String) -> bool:
	return flag_name in GameState and bool(GameState.get(flag_name))


func _sync_state_from_gamestate() -> void:
	chomolung_rescued = _flag("chomolung_rescued")
	blizzard_active = _flag("summit_camp_cleared") and not chomolung_rescued


func _apply_spawn() -> void:
	_spawn_grace = spawn_grace_seconds
	if not player or not ("next_spawn_pos" in GameState):
		return
	if GameState.next_spawn_pos != Vector2.ZERO:
		player.global_position = GameState.next_spawn_pos
		var facing: int = int(GameState.next_facing_offset)
		if facing >= 0 and "facing_col" in player:
			player.facing_col = facing
			var spr := player.get_node_or_null("Sprite2D") as Sprite2D
			if spr:
				spr.frame = (int(GameState.rory_row) * 8) + facing
	GameState.next_spawn_pos = Vector2.ZERO
	GameState.next_facing_offset = -1


func _setup_camera_limits() -> void:
	if not ground_layer or not player_cam:
		return
	var map_rect: Rect2i = ground_layer.get_used_rect()
	var tile_size: int = 16
	player_cam.limit_left = map_rect.position.x * tile_size
	player_cam.limit_top = map_rect.position.y * tile_size
	player_cam.limit_right = map_rect.end.x * tile_size
	player_cam.limit_bottom = map_rect.end.y * tile_size


func _init_visuals() -> void:
	var cutscene_done := _flag("act3_bakhra_cutscene_done")

	# Cutscene actors stay hidden except while the cutscene plays.
	if cutscene_root:
		cutscene_root.visible = false
	for actor in [vex_npc, lina_npc]:
		if actor:
			actor.input_pickable = false
	if cutscene_cam:
		cutscene_cam.enabled = false
	if cutscene_trigger:
		cutscene_trigger.monitoring = not cutscene_done

	_set_facing(vex_npc, vex_sheet_row, 6)  # Facing right toward Lina
	_set_facing(lina_npc, lina_sheet_row, 4)  # Facing left toward Vex
	_set_facing(bakhra, bakhra_sheet_row, 0)

	# Chomolung, bait and cover only matter during the blizzard visit.
	var show_den := blizzard_active
	if chomolung:
		_set_facing(chomolung, chomolung_sheet_row, 0)
		chomolung.visible = show_den
		chomolung.input_pickable = show_den
	if dropped_bait:
		dropped_bait.visible = show_den
		dropped_bait.input_pickable = show_den
	if bait_sprite:
		bait_sprite.visible = false
	if bait_marker:
		bait_marker.visible = show_den
		if show_den:
			bait_marker_tween = create_tween().set_loops()
			bait_marker_tween.tween_property(bait_marker, "modulate:a", 0.25, 0.7)
			bait_marker_tween.tween_property(bait_marker, "modulate:a", 0.85, 0.7)
	if boulder_cover:
		boulder_cover.monitoring = show_den

	_set_weather(blizzard_active, false)


func _connect_signals() -> void:
	if dialogue_box:
		if dialogue_box.has_signal("event_triggered"):
			dialogue_box.event_triggered.connect(_on_dialogue_event)
		if dialogue_box.has_signal("dialogue_finished"):
			dialogue_box.dialogue_finished.connect(_on_dialogue_finished)

	if south_exit:
		south_exit.body_entered.connect(_on_south_exit_entered)
	if north_exit:
		north_exit.body_entered.connect(_on_north_exit_entered)
	if cutscene_trigger:
		cutscene_trigger.body_entered.connect(_on_cutscene_trigger_entered)
	if boulder_cover:
		boulder_cover.body_entered.connect(_on_cover_entered)
		boulder_cover.body_exited.connect(_on_cover_exited)
	if dropped_bait:
		dropped_bait.input_event.connect(_on_dropped_bait_clicked)
	if chomolung:
		chomolung.input_event.connect(_on_chomolung_clicked)
	if blizzard_blocker:
		blizzard_blocker.body_entered.connect(_on_blizzard_blocker_entered)


# --- Weather ---

func _has_goggles() -> bool:
	return _flag("has_thermal_goggles")


func _set_weather(active: bool, animate: bool) -> void:
	blizzard_active = active
	if blizzard_blocker:
		blizzard_blocker.monitoring = active and not _has_goggles()
	if not weather_layer:
		return

	var goggles_on := active and _has_goggles()
	for rect in [blizzard_far, blizzard_near]:
		if rect and rect.texture:
			rect.stretch_mode = TextureRect.STRETCH_TILE
			rect.set_anchors_preset(Control.PRESET_TOP_LEFT)
			rect.size = get_viewport_rect().size + rect.texture.get_size()
	if thermal_overlay:
		thermal_overlay.color = thermal_tint
		thermal_overlay.visible = goggles_on
	if whiteout_vignette:
		whiteout_vignette.modulate.a = 0.45 if goggles_on else 1.0
	if chomolung:
		chomolung.modulate = heat_signature_modulate if goggles_on else Color.WHITE

	if not animate:
		weather_layer.visible = active
		return
	if active:
		weather_layer.visible = true
	var target_a := 1.0 if active else 0.0
	var tween := create_tween().set_parallel(true)
	for child in weather_layer.get_children():
		if child is CanvasItem:
			tween.tween_property(child, "modulate:a", target_a, 2.0)
	if not active:
		await tween.finished
		weather_layer.visible = false


func _scroll_layer(rect: TextureRect, velocity: Vector2, delta: float) -> void:
	if rect == null or rect.texture == null:
		return
	var tex_size := rect.texture.get_size()
	rect.position += velocity * delta
	rect.position.x = fposmod(rect.position.x, tex_size.x) - tex_size.x
	rect.position.y = fposmod(rect.position.y, tex_size.y) - tex_size.y


func _on_blizzard_blocker_entered(body: Node) -> void:
	if body != player or not blizzard_active or _has_goggles():
		return
	_stop_player_walk()
	player.global_position.y += 12.0
	_play_dialogue("act3_blizzard_blocked")


# --- Bakhra "Meanwhile..." cutscene ---

func _build_fade_overlay() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 30
	add_child(_fade_layer)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.03, 0.05, 0.10, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade_rect)

	_fade_label = Label.new()
	_fade_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fade_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fade_label.add_theme_font_size_override("font_size", 14)
	_fade_label.add_theme_color_override("font_color", Color("#ffd166"))
	_fade_label.text = "Meanwhile..."
	_fade_label.modulate.a = 0.0
	_fade_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade_label)


func _on_cutscene_trigger_entered(body: Node) -> void:
	if body == player:
		_start_bakhra_cutscene()


func _start_bakhra_cutscene() -> void:
	if cutscene_playing or _flag("act3_bakhra_cutscene_done"):
		return
	cutscene_playing = true
	_stop_player_walk()
	_set_player_frozen(true)
	if cutscene_trigger:
		cutscene_trigger.set_deferred("monitoring", false)

	# Fade to black, show "Meanwhile...", then cut to the staged scene.
	var to_black := create_tween()
	to_black.tween_property(_fade_rect, "color:a", 1.0, 0.8)
	await to_black.finished
	var caption_in := create_tween()
	caption_in.tween_property(_fade_label, "modulate:a", 1.0, 0.6)
	await caption_in.finished
	await get_tree().create_timer(1.4).timeout

	if player:
		player.visible = false
	if cutscene_root:
		cutscene_root.visible = true
	if cutscene_cam:
		cutscene_cam.enabled = true
		cutscene_cam.make_current()

	var reveal := create_tween().set_parallel(true)
	reveal.tween_property(_fade_label, "modulate:a", 0.0, 0.5)
	reveal.tween_property(_fade_rect, "color:a", 0.0, 0.9)
	await reveal.finished

	# If the dialogue is missing, wrap up instead of leaving the player frozen.
	if not _play_dialogue("act3_bakhra_cutscene"):
		_end_bakhra_cutscene()


func _end_bakhra_cutscene() -> void:
	var to_black := create_tween()
	to_black.tween_property(_fade_rect, "color:a", 1.0, 0.8)
	await to_black.finished

	if cutscene_root:
		cutscene_root.visible = false
	if cutscene_cam:
		cutscene_cam.enabled = false
	if player:
		player.visible = true
	if player_cam:
		player_cam.make_current()
	if "act3_bakhra_cutscene_done" in GameState:
		GameState.act3_bakhra_cutscene_done = true

	var back := create_tween()
	back.tween_property(_fade_rect, "color:a", 0.0, 0.9)
	await back.finished

	cutscene_playing = false
	if not _play_dialogue("act3_pass_after_cutscene"):
		_set_player_frozen(false)
	if item_toast:
		item_toast.show_item("The Syndicate fled! Head north to their camp.", 3, 2.6)


func _den_point() -> Vector2:
	if den_entrance:
		return den_entrance.global_position
	if chomolung:
		return chomolung.global_position
	return bakhra.global_position + Vector2(0, -40) if bakhra else Vector2.ZERO


func _shake_cam(strength: float, steps: int = 6) -> void:
	if not cutscene_cam:
		return
	var shake := create_tween()
	for i in steps:
		shake.tween_property(cutscene_cam, "offset", Vector2(randf_range(-strength, strength), randf_range(-strength, strength) * 0.6), 0.04)
	shake.tween_property(cutscene_cam, "offset", Vector2.ZERO, 0.05)


func _anim_bakhra_spins() -> void:
	if not bakhra:
		return
	var bpos := bakhra.global_position

	# Vex and Lina lunge in from both sides...
	var lunge := create_tween().set_parallel(true)
	if vex_npc:
		_set_facing(vex_npc, vex_sheet_row, 6 if bpos.x > vex_npc.global_position.x else 4)
		lunge.tween_property(vex_npc, "global_position", bpos + Vector2(-9, 0), 0.75)
	if lina_npc:
		_set_facing(lina_npc, lina_sheet_row, 4 if bpos.x < lina_npc.global_position.x else 6)
		lunge.tween_property(lina_npc, "global_position", bpos + Vector2(9, 0), 0.75)

	# ...while Bakhra spins a full circle twice (down, right, up, left) and slips out the bottom.
	var spin := create_tween()
	for i in 2:
		for col in [0, 6, 2, 4]:
			spin.tween_callback(_set_facing.bind(bakhra, bakhra_sheet_row, col))
			spin.tween_interval(0.08)
	spin.tween_callback(_set_facing.bind(bakhra, bakhra_sheet_row, 0))
	spin.tween_property(bakhra, "global_position", bpos + Vector2(0, 16), 0.2)

	await lunge.finished

	# BONK: they grab at empty air and knock heads (same bounce as the Act II Foothills scene).
	var bonk := create_tween().set_parallel(true)
	if vex_npc:
		bonk.tween_property(vex_npc, "global_position", vex_npc.global_position + Vector2(-5, 2), 0.5).set_trans(Tween.TRANS_BOUNCE)
	if lina_npc:
		bonk.tween_property(lina_npc, "global_position", lina_npc.global_position + Vector2(5, 2), 0.5).set_trans(Tween.TRANS_BOUNCE)
	_shake_cam(2.0)


func _anim_syndicate_enter_den() -> void:
	var den := _den_point()
	var delay := 0.0
	for info in [[vex_npc, vex_sheet_row, -5.0], [lina_npc, lina_sheet_row, 5.0], [bakhra, bakhra_sheet_row, 0.0]]:
		var actor: Node2D = info[0]
		if actor == null:
			continue
		_set_facing(actor, info[1], 2) # Facing up, toward the cave
		var t := create_tween()
		t.tween_interval(delay)
		# Slow tiptoe for the scouts; Bakhra trots in last.
		t.tween_property(actor, "global_position", den + Vector2(info[2], 4), 1.2 if actor != bakhra else 0.8)
		t.tween_property(actor, "modulate:a", 0.0, 0.25)
		delay += 0.5 if actor != bakhra else 0.0


func _anim_bakhra_bleats() -> void:
	_shake_cam(1.5, 4)


func _anim_den_roar() -> void:
	_shake_cam(4.5, 12)


func _anim_syndicate_run_out() -> void:
	var den := _den_point()
	var flee_to := den + Vector2(0, -120)
	if north_exit:
		flee_to = north_exit.global_position

	for info in [[vex_npc, vex_sheet_row, -6.0, 0.0], [lina_npc, lina_sheet_row, 6.0, 0.12]]:
		var actor: Node2D = info[0]
		if actor == null:
			continue
		actor.global_position = den + Vector2(info[2], 6)
		_set_facing(actor, info[1], 2)
		var t := create_tween()
		t.tween_interval(info[3])
		t.tween_property(actor, "modulate:a", 1.0, 0.05)
		t.tween_property(actor, "global_position", flee_to + Vector2(info[2], 0), 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_callback(func(): actor.visible = false)

	# Bakhra strolls out last, completely calm, still chewing.
	if bakhra:
		bakhra.global_position = den + Vector2(0, 6)
		_set_facing(bakhra, bakhra_sheet_row, 0)
		var b := create_tween()
		b.tween_interval(1.2)
		b.tween_property(bakhra, "modulate:a", 1.0, 0.2)
		b.tween_property(bakhra, "global_position", den + Vector2(0, 22), 1.4)


# --- Chomolung rescue ---

func _on_cover_entered(body: Node) -> void:
	if body != player:
		return
	player_in_cover = true
	_try_lure_chomolung()


func _on_cover_exited(body: Node) -> void:
	if body == player:
		player_in_cover = false


func _on_dropped_bait_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if not blizzard_active or bait_placed or chomolung_rescued:
		return
	if not _is_left_click_in_range(event, dropped_bait, 56.0):
		return
	_consume_click()
	if GameState.alpine_bait_count <= 0:
		if item_toast:
			item_toast.show_item("Out of Alpine Bait! Visit Nima at the Sanctuary.", 5, 2.5)
		return

	GameState.alpine_bait_count -= 1
	bait_placed = true
	if bait_marker_tween:
		bait_marker_tween.kill()
	if bait_marker:
		bait_marker.visible = false
	if bait_sprite:
		bait_sprite.visible = true
	if item_toast:
		item_toast.show_item("Placed Alpine Bait! Hide behind the boulder.", 5, 2.4)
	_try_lure_chomolung()


func _try_lure_chomolung() -> void:
	if not bait_placed or chomolung_lured or chomolung_rescued or not player_in_cover:
		return
	if not chomolung or not dropped_bait:
		return
	chomolung_lured = true
	var tween := create_tween()
	tween.tween_interval(1.0)
	# Slow, limping approach: short steps with pauses.
	var start := chomolung.global_position
	var end := dropped_bait.global_position + Vector2(0, -10)
	for i in range(1, 4):
		tween.tween_property(chomolung, "global_position", start.lerp(end, i / 3.0), 0.6)
		tween.tween_interval(0.35)


func _on_chomolung_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if chomolung_rescued or not _is_left_click_in_range(event, chomolung, 64.0):
		return
	_consume_click()
	if not chomolung_lured:
		_play_dialogue("act3_chomolung_found")
		return
	_play_dialogue("act3_chomolung_rescued")


# --- Exits ---

func _can_use_exit(body: Node) -> bool:
	if body != player or is_transitioning or cutscene_playing or _spawn_grace > 0.0:
		return false
	return not (dialogue_box and dialogue_box.is_active)


func _on_south_exit_entered(body: Node) -> void:
	if not _can_use_exit(body):
		return
	is_transitioning = true
	GameState.next_spawn_pos = ridge_return_pos
	GameState.next_facing_offset = 0 # Face down, away from the pass
	get_tree().call_deferred("change_scene_to_file", ridge_scene_path)


func _on_north_exit_entered(body: Node) -> void:
	if not _can_use_exit(body):
		return
	if not _flag("act3_bakhra_cutscene_done"):
		_start_bakhra_cutscene()
		return
	if blizzard_active and not chomolung_rescued:
		_stop_player_walk()
		player.global_position.y += 12.0
		if item_toast:
			item_toast.show_item("Chomolung is out in this storm. Find him first!", 4, 2.4)
		return
	is_transitioning = true
	GameState.next_spawn_pos = camp_entry_pos
	GameState.next_facing_offset = 2 # Face up, into the camp
	get_tree().call_deferred("change_scene_to_file", camp_scene_path)


# --- Dialogue ---

func _play_dialogue(key: String) -> bool:
	var lines: Array[Dictionary] = DialogueLoader.get_conversation(key)
	if lines.is_empty() or not dialogue_box:
		return false
	_set_player_frozen(true)
	dialogue_box.start_dialogue(lines)
	return true


func _on_dialogue_event(event_name: String) -> void:
	match event_name:
		"bakhra_spins":
			_anim_bakhra_spins()
		"syndicate_enter_den":
			_anim_syndicate_enter_den()
		"bakhra_bleats":
			_anim_bakhra_bleats()
		"den_roar":
			_anim_den_roar()
		"syndicate_run_out":
			_anim_syndicate_run_out()
		"capture_chomolung":
			chomolung_rescued = true
			if "chomolung_rescued" in GameState:
				GameState.chomolung_rescued = true
			if chomolung:
				chomolung.visible = false
				chomolung.input_pickable = false
			if bait_sprite:
				bait_sprite.visible = false
		"blizzard_clears":
			_set_weather(false, true)


func _on_dialogue_finished() -> void:
	if cutscene_playing:
		_end_bakhra_cutscene()
		return
	_set_player_frozen(false)
	if chomolung_rescued and item_toast and not is_transitioning:
		item_toast.show_item("Chomolung Rescued! Head back down to the Sanctuary.", 3, 2.8)


# --- Helpers (same as foothills.gd) ---

func _set_facing(actor: Node, row: int, col: int) -> void:
	if actor == null:
		return
	var spr: Sprite2D = actor as Sprite2D
	if spr == null:
		spr = actor.get_node_or_null("Sprite2D") as Sprite2D
	if spr == null:
		return
	# Works whether the actor uses the shared sheet (row * 8) or its own one-row sheet.
	var frame := (row * 8) + col
	spr.frame = frame if frame < spr.hframes * spr.vframes else col


func _is_left_click_in_range(event: InputEvent, target: Node2D, max_dist: float) -> bool:
	if dialogue_box and dialogue_box.is_active:
		return false
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	return player != null and target != null and target.visible and player.global_position.distance_to(target.global_position) <= max_dist


func _set_player_frozen(frozen: bool) -> void:
	if player and "is_frozen" in player:
		player.is_frozen = frozen


func _stop_player_walk() -> void:
	if not player:
		return
	if "target_position" in player:
		player.target_position = player.global_position
	if "has_tap_target" in player:
		player.has_tap_target = false
	if "is_moving_to_tap" in player:
		player.is_moving_to_tap = false


func _consume_click() -> void:
	get_viewport().set_input_as_handled()
	_stop_player_walk()
