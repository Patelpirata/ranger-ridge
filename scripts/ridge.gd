extends Node2D

const WHITEOUT_SHADER_CODE := """
shader_type canvas_item;

uniform vec2 rect_size = vec2(180.0, 320.0);
uniform vec2 center = vec2(90.0, 160.0);
uniform float radius = 30.0;
uniform float feather = 36.0;
uniform float density : hint_range(0.0, 1.0) = 0.88;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
		f.y);
}

void fragment() {
	vec2 px = UV * rect_size;
	float dist = distance(px, center);
	float open_up = smoothstep(radius, radius + feather, dist);
	float drift = value_noise(px * 0.06 + vec2(TIME * 0.9, TIME * 0.25));
	float a = density * open_up * (0.78 + 0.22 * drift);
	COLOR = vec4(0.93, 0.96, 1.0, a);
}
"""

enum BaitState { IDLE, LURING, RESOLVING }

# Set this in the Inspector to a spot just south of NorthRidgeExit in foothills.tscn
@export var foothills_return_pos: Vector2 = Vector2.ZERO
# Where Rory appears in glacier_pass.tscn (just above its SouthExit)
@export var glacier_pass_entry_pos: Vector2 = Vector2(225, 335)
@export var glacier_pass_scene_path: String = "res://scenes/glacier_pass.tscn"
@export var spawn_grace_seconds: float = 0.5
@export var whiteout_density: float = 0.88
@export var goggles_density: float = 0.18
@export var clear_radius: float = 30.0
@export var goggles_button_position: Vector2 = Vector2(4, 4)

# Kanchen bait sequence
@export var kanchen_row: int = 9
@export var lure_delay: float = 4.0 # Seconds Rory has to reach cover after placing bait
@export var approach_time: float = 2.2 # Seconds Kanchen takes to walk to the bait
@export var interact_distance: float = 56.0
@export var hide_distance: float = 90.0 # Fallback "hidden" distance when no CoverZone nodes exist
@export var require_hq_footage: bool = true

@onready var ground_layer: TileMapLayer = get_node_or_null("GroundLayer")
@onready var player: CharacterBody2D = get_node_or_null("WorldObjects/Player")
@onready var camera: Camera2D = get_node_or_null("WorldObjects/Player/Camera2D")
@onready var south_exit: Area2D = get_node_or_null("WorldObjects/SouthFoothillsExit")
@onready var north_pass: Area2D = get_node_or_null("WorldObjects/NorthPass")
@onready var kanchen: Area2D = get_node_or_null("WorldObjects/KanchenLeopard")
@onready var kanchen_sprite: Sprite2D = get_node_or_null("WorldObjects/KanchenLeopard/Sprite2D")
@onready var bait_spot: Area2D = get_node_or_null("WorldObjects/KanchenBaitSpot")
@onready var bait_sprite: Sprite2D = get_node_or_null("WorldObjects/KanchenBaitSpot/Sprite2D")
@onready var sora: Area2D = get_node_or_null("WorldObjects/SoraLeopard")
@onready var canister: Area2D = get_node_or_null("WorldObjects/TaintedBaitCanister")
@onready var thermal_overlay = get_node_or_null("ThermalOverlay")
@onready var dialogue_box = get_node_or_null("DialogueBox")
@onready var item_toast = get_node_or_null("ItemToast")

var is_transitioning: bool = false
var goggles_on: bool = false
var hud_layer: CanvasLayer
var whiteout_rect: ColorRect
var whiteout_material: ShaderMaterial
var goggles_button: Button
var thermal_tint: CanvasModulate
var goggles_tween: Tween
var heat_nodes: Array[Area2D] = []

var bait_state: int = BaitState.IDLE
var kanchen_home: Vector2 = Vector2.ZERO
var cover_zones: Array[Area2D] = []
var marker_tween: Tween
var marker_ring: Line2D
var active_conversation_id: String = ""
var sora_found: bool = false
var _spawn_grace: float = 0.0

func _ready() -> void:
	_setup_camera_limits()
	_apply_spawn()
	
	var logbook_ui := get_node_or_null("FieldLogbookUI")
	if logbook_ui:
		logbook_ui.visible = true
		
	for n in [kanchen, bait_spot]:
		if n:
			heat_nodes.append(n)

	# Sora and the tainted bait appear after the planting cutscene, until she's rescued
	var cutscene_done: bool = "act2_planting_cutscene_done" in GameState and bool(GameState.act2_planting_cutscene_done)
	var already_bagged: bool = "tainted_bait_collected" in GameState and bool(GameState.tainted_bait_collected)
	var sora_unlocked: bool = cutscene_done and not already_bagged
	for n in [sora, canister]:
		if n == null:
			continue
		if sora_unlocked:
			heat_nodes.append(n)
		else:
			n.visible = false
			n.input_pickable = false

	_collect_cover_zones()
	_init_kanchen_state()

	_build_whiteout()
	_build_goggles_button()

	if thermal_overlay == null or thermal_overlay.get_child_count() == 0:
		thermal_tint = CanvasModulate.new()
		add_child(thermal_tint)

	_apply_goggles(false)

	if south_exit:
		south_exit.body_entered.connect(_on_south_exit_entered)
	if north_pass:
		north_pass.body_entered.connect(_on_north_pass_entered)
	if bait_spot:
		bait_spot.input_event.connect(_on_bait_spot_clicked)
	if kanchen:
		kanchen.input_event.connect(_on_kanchen_clicked)
	if sora:
		sora.input_event.connect(_on_sora_clicked)
		_pose_sora_collapsed()
	if canister:
		canister.input_event.connect(_on_canister_clicked)
	if dialogue_box:
		if dialogue_box.has_signal("event_triggered"):
			dialogue_box.event_triggered.connect(_on_dialogue_event)
		if dialogue_box.has_signal("dialogue_finished"):
			dialogue_box.dialogue_finished.connect(_on_dialogue_finished)

	call_deferred("_show_entry_hint")


func _show_entry_hint() -> void:
	if item_toast == null:
		return
	var kanchen_saved: bool = "kanchen_rescued" in GameState and bool(GameState.kanchen_rescued)
	var cutscene_done: bool = "act2_planting_cutscene_done" in GameState and bool(GameState.act2_planting_cutscene_done)
	var bagged: bool = "tainted_bait_collected" in GameState and bool(GameState.tainted_bait_collected)
	if kanchen_saved and not cutscene_done:
		item_toast.show_item("Dr. Maya wants you back at the Clinic!", 3, 3.0)
	elif cutscene_done and not bagged:
		item_toast.show_item("Find Sora! Tap GOGGLES to spot her heat signature.", 7, 3.0)
	else:
		item_toast.show_item("Whiteout! Tap GOGGLES to see heat tracks.", 7, 3.0)


func _setup_camera_limits() -> void:
	if not ground_layer or not camera:
		return
	var map_rect: Rect2i = ground_layer.get_used_rect()
	var tile_size: int = 16
	camera.limit_left = map_rect.position.x * tile_size
	camera.limit_top = map_rect.position.y * tile_size
	camera.limit_right = map_rect.end.x * tile_size
	camera.limit_bottom = map_rect.end.y * tile_size


# --- Whiteout & goggles ---

func _build_whiteout() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 1
	add_child(hud_layer)

	# Push the UI layers above the whiteout
	var ui_layer_value: int = 5
	for node_name: String in ["FieldLogbookUI", "ItemToast", "DialogueBox"]:
		var ui_node := get_node_or_null(node_name) as CanvasLayer
		if ui_node:
			ui_node.layer = ui_layer_value
			ui_layer_value += 1

	var shader := Shader.new()
	shader.code = WHITEOUT_SHADER_CODE
	whiteout_material = ShaderMaterial.new()
	whiteout_material.shader = shader

	whiteout_rect = ColorRect.new()
	whiteout_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	whiteout_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	whiteout_rect.color = Color.WHITE
	whiteout_rect.material = whiteout_material
	hud_layer.add_child(whiteout_rect)


func _build_goggles_button() -> void:
	goggles_button = Button.new()
	goggles_button.text = "GOGGLES"
	goggles_button.focus_mode = Control.FOCUS_NONE
	goggles_button.position = goggles_button_position
	goggles_button.custom_minimum_size = Vector2(48, 18)
	goggles_button.add_theme_font_size_override("font_size", 8)

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#344B3A")
	normal.set_corner_radius_all(6)
	normal.set_content_margin_all(2)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#526D50")
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("#26382D")
	goggles_button.add_theme_stylebox_override("normal", normal)
	goggles_button.add_theme_stylebox_override("hover", hover)
	goggles_button.add_theme_stylebox_override("pressed", pressed)
	goggles_button.add_theme_color_override("font_color", Color("#F5EBD5"))

	goggles_button.pressed.connect(_toggle_goggles)
	hud_layer.add_child(goggles_button)


func _process(delta: float) -> void:
	if _spawn_grace > 0.0:
		_spawn_grace -= delta
	if whiteout_material == null or player == null:
		return
	var vp := get_viewport()
	var screen_pos: Vector2 = vp.get_canvas_transform() * (player.global_position + Vector2(0, -8))
	whiteout_material.set_shader_parameter("center", screen_pos)
	whiteout_material.set_shader_parameter("rect_size", vp.get_visible_rect().size)


func _toggle_goggles() -> void:
	if dialogue_box and dialogue_box.is_active:
		return
	if "has_thermal_goggles" in GameState and not bool(GameState.has_thermal_goggles):
		if item_toast:
			item_toast.show_item("You need Pemba's Thermal Goggles!", 7, 2.4)
		return
	goggles_on = not goggles_on
	_apply_goggles(true)


func _apply_goggles(animate: bool) -> void:
	var target_density: float = goggles_density if goggles_on else whiteout_density
	var target_radius: float = clear_radius * (3.0 if goggles_on else 1.0)
	var target_tint: Color = Color(0.72, 0.86, 1.0) if goggles_on else Color.WHITE
	var heat_color: Color = Color(1.0, 0.82, 0.55, 1.0) if goggles_on else Color(1.0, 1.0, 1.0, 0.0)

	if goggles_button:
		goggles_button.text = "GOGGLES: ON" if goggles_on else "GOGGLES"

	for n in heat_nodes:
		n.input_pickable = goggles_on

	if goggles_tween:
		goggles_tween.kill()

	if not animate:
		whiteout_material.set_shader_parameter("density", target_density)
		whiteout_material.set_shader_parameter("radius", target_radius)
		if thermal_tint:
			thermal_tint.color = target_tint
		if thermal_overlay:
			thermal_overlay.visible = goggles_on
		for n in heat_nodes:
			n.modulate = heat_color
		return

	if thermal_overlay:
		thermal_overlay.visible = goggles_on

	var cur_density: float = float(whiteout_material.get_shader_parameter("density"))
	var cur_radius: float = float(whiteout_material.get_shader_parameter("radius"))

	goggles_tween = create_tween().set_parallel(true)
	goggles_tween.tween_method(func(v: float) -> void:
		whiteout_material.set_shader_parameter("density", v), cur_density, target_density, 0.5)
	goggles_tween.tween_method(func(v: float) -> void:
		whiteout_material.set_shader_parameter("radius", v), cur_radius, target_radius, 0.5)
	if thermal_tint:
		goggles_tween.tween_property(thermal_tint, "color", target_tint, 0.5)
	for n in heat_nodes:
		goggles_tween.tween_property(n, "modulate", heat_color, 0.5)


# --- Kanchen bait sequence ---

func _collect_cover_zones() -> void:
	var world := get_node_or_null("WorldObjects")
	if world == null:
		return
	for child in world.get_children():
		if child is Area2D and str(child.name).begins_with("CoverZone"):
			cover_zones.append(child as Area2D)


func _init_kanchen_state() -> void:
	_build_marker_ring()
	if kanchen:
		kanchen_home = kanchen.global_position
	if "kanchen_rescued" in GameState and bool(GameState.kanchen_rescued):
		_remove_kanchen_from_scene()
		return
	if bait_sprite:
		bait_sprite.visible = false # Only shown once bait is placed
	_start_bait_marker()

func _build_marker_ring() -> void:
	if bait_spot == null or marker_ring != null:
		return
	marker_ring = Line2D.new()
	marker_ring.width = 1.5
	marker_ring.default_color = Color(1.0, 0.95, 0.6, 1.0)
	marker_ring.closed = true
	marker_ring.z_index = 5
	var pts := PackedVector2Array()
	for i in 20:
		var a: float = TAU * float(i) / 20.0
		pts.append(Vector2(cos(a), sin(a)) * 9.0)
	marker_ring.points = pts
	bait_spot.add_child(marker_ring)

func _remove_kanchen_from_scene() -> void:
	heat_nodes.erase(kanchen)
	heat_nodes.erase(bait_spot)
	if kanchen:
		kanchen.visible = false
		kanchen.input_pickable = false
	if bait_spot:
		bait_spot.visible = false
		bait_spot.input_pickable = false
	_stop_bait_marker()


func _start_bait_marker() -> void:
	if marker_ring == null:
		return
	_stop_bait_marker()
	marker_ring.visible = true
	marker_ring.modulate.a = 0.4
	marker_tween = create_tween().set_loops()
	marker_tween.tween_property(marker_ring, "modulate:a", 1.0, 0.6)
	marker_tween.tween_property(marker_ring, "modulate:a", 0.4, 0.6)


func _stop_bait_marker() -> void:
	if marker_tween:
		marker_tween.kill()
		marker_tween = null
	if marker_ring:
		marker_ring.visible = false


func _is_player_hidden() -> bool:
	if player == null:
		return false
	if cover_zones.is_empty():
		return bait_spot != null and player.global_position.distance_to(bait_spot.global_position) >= hide_distance
	for zone in cover_zones:
		if zone.overlaps_body(player):
			return true
	return false


func _on_bait_spot_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if not _is_left_click_in_range(event, bait_spot, interact_distance):
		return
	_consume_click()
	if bait_state != BaitState.IDLE:
		return

	if require_hq_footage and "hq_footage_checked" in GameState and not bool(GameState.hq_footage_checked):
		if item_toast:
			item_toast.show_item("Check the night-vision monitor in Ranger HQ first.", 7, 2.6)
		return
	if GameState.alpine_bait_count <= 0:
		if item_toast:
			item_toast.show_item("Out of Alpine Bait! Visit Nima at the Sanctuary.", 5, 2.5)
		return

	GameState.alpine_bait_count -= 1
	_start_bait_sequence()


func _on_kanchen_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if bait_state != BaitState.IDLE or not _is_left_click_in_range(event, kanchen, 80.0):
		return
	_consume_click()
	if item_toast:
		item_toast.show_item("Kanchen is wary. Bait the marked spot, then hide!", 5, 2.6)


func _start_bait_sequence() -> void:
	bait_state = BaitState.LURING
	MusicManager.play("stealth")
	_stop_bait_marker()
	if bait_sprite:
		bait_sprite.visible = true
		bait_sprite.modulate.a = 1.0
	if item_toast:
		item_toast.show_item("Placed Alpine Bait! Hide behind a boulder!", 5, 2.6)

	await get_tree().create_timer(lure_delay).timeout
	if not is_inside_tree() or kanchen == null or bait_spot == null:
		return

	await _walk_kanchen(bait_spot.global_position + Vector2(0, -10), approach_time)
	if not is_inside_tree():
		return
	await get_tree().create_timer(0.4).timeout
	if not is_inside_tree():
		return

	bait_state = BaitState.RESOLVING
	if _is_player_hidden():
		_play_dialogue("act2_kanchen_rescued")
	else:
		_kanchen_missed()


func _kanchen_missed() -> void:
	MusicManager.play("ridge")
	if bait_sprite:
		bait_sprite.visible = false
	_walk_kanchen(kanchen_home, 1.4) # Runs while the dialogue plays
	_play_dialogue("act2_kanchen_bait_missed")


func _walk_kanchen(to: Vector2, duration: float) -> void:
	if kanchen == null:
		return
	var dir_col: int = 6 if to.x >= kanchen.global_position.x else 4
	var tw := create_tween().set_parallel(true)
	tw.tween_property(kanchen, "global_position", to, duration)
	tw.tween_method(func(t: float) -> void:
		_set_kanchen_frame(dir_col, int(t * duration / 0.2) % 2), 0.0, 1.0, duration)
	await tw.finished
	_set_kanchen_frame(dir_col, 0)


func _set_kanchen_frame(col: int, step: int) -> void:
	if kanchen_sprite == null:
		return
	var f: int = (kanchen_row * 8) + col + step
	if f < kanchen_sprite.hframes * kanchen_sprite.vframes:
		kanchen_sprite.frame = f

# --- Sora & the tainted bait ---

@export var sora_row: int = 10

func _pose_sora_collapsed() -> void:
	var sora_sprite := sora.get_node_or_null("Sprite2D") as Sprite2D
	if sora_sprite == null:
		return
	var f: int = sora_row * 8 + 4 # Facing left
	if f < sora_sprite.hframes * sora_sprite.vframes:
		sora_sprite.frame = f
	sora_sprite.rotation_degrees = 90.0 # Lying on her side in the snow


func _on_sora_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	_try_find_sora(event, sora)


func _on_canister_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	_try_find_sora(event, canister)


func _try_find_sora(event: InputEvent, target: Node2D) -> void:
	if sora_found or not _is_left_click_in_range(event, target, interact_distance):
		return
	_consume_click()
	sora_found = true
	_play_dialogue("act2_sora_toxin_found")

# --- Dialogue & helpers ---

func _play_dialogue(conversation_id: String) -> void:
	if dialogue_box == null:
		return
	var lines: Array = DialogueLoader.get_conversation(conversation_id)
	if lines.is_empty():
		bait_state = BaitState.IDLE
		return
	active_conversation_id = conversation_id
	_set_player_frozen(true)
	dialogue_box.start_dialogue(lines)


func _on_dialogue_event(event_name: String) -> void:
	match event_name:
		"capture_kanchen":
			if "kanchen_rescued" in GameState:
				GameState.kanchen_rescued = true
			_remove_kanchen_from_scene()
		"collect_tainted_bait":
			if "tainted_bait_collected" in GameState:
				GameState.tainted_bait_collected = true
			GameState.add_item("tainted_bait", 1)
			if canister:
				heat_nodes.erase(canister)
				canister.visible = false
				canister.input_pickable = false


func _on_dialogue_finished() -> void:
	var finished_id: String = active_conversation_id
	active_conversation_id = ""
	_set_player_frozen(false)
	match finished_id:
		"act2_kanchen_bait_missed":
			bait_state = BaitState.IDLE
			_start_bait_marker()
		"act2_kanchen_rescued":
			bait_state = BaitState.IDLE
			_play_dialogue("act2_maya_radio_return")
		"act2_maya_radio_return":
			if item_toast:
				item_toast.show_item("Return to the Clinic!", 3, 2.6)
		"act2_sora_toxin_found":
			if sora:
				heat_nodes.erase(sora)
				sora.visible = false
				sora.input_pickable = false
			if item_toast:
				item_toast.show_item("Got Tainted Bait Sample! Rush Sora to Dr. Maya!", 5, 3.0)


func _is_left_click_in_range(event: InputEvent, target: Node2D, max_dist: float) -> bool:
	if dialogue_box and dialogue_box.is_active:
		return false
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	return player != null and target != null and target.visible and player.global_position.distance_to(target.global_position) <= max_dist


func _consume_click() -> void:
	get_viewport().set_input_as_handled()
	_stop_player_walk()


func _stop_player_walk() -> void:
	if not player:
		return
	if "target_position" in player:
		player.target_position = player.global_position
	if "has_tap_target" in player:
		player.has_tap_target = false
	if "is_moving_to_tap" in player:
		player.is_moving_to_tap = false


func _set_player_frozen(frozen: bool) -> void:
	if player and "is_frozen" in player:
		player.is_frozen = frozen


func _on_south_exit_entered(body: Node) -> void:
	if is_transitioning or (dialogue_box and dialogue_box.is_active):
		return
	if body != player and body.name != "Player":
		return
	is_transitioning = true
	if foothills_return_pos != Vector2.ZERO:
		if "next_spawn_pos" in GameState:
			GameState.next_spawn_pos = foothills_return_pos
		if "next_facing_offset" in GameState:
			GameState.next_facing_offset = 0 # Face Down, walking back south
	get_tree().call_deferred("change_scene_to_file", "res://scenes/foothills.tscn")


# --- Glacier Pass (Act III) ---

# Places Rory when arriving from another scene (e.g. walking back down from Glacier Pass).
func _apply_spawn() -> void:
	_spawn_grace = spawn_grace_seconds
	if player == null or not ("next_spawn_pos" in GameState):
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


func _on_north_pass_entered(body: Node) -> void:
	if is_transitioning or _spawn_grace > 0.0 or (dialogue_box and dialogue_box.is_active):
		return
	if body != player and body.name != "Player":
		return

	# Glacier Pass opens in Act III, once Sora has been healed.
	var act3_open: bool = "sora_healed" in GameState and bool(GameState.sora_healed)
	if not act3_open:
		_stop_player_walk()
		player.global_position.y += 12.0
		if item_toast:
			item_toast.show_item("The pass is too dangerous right now. Finish helping Sora first.", 3, 2.6)
		return

	is_transitioning = true
	if "next_spawn_pos" in GameState:
		GameState.next_spawn_pos = glacier_pass_entry_pos
	if "next_facing_offset" in GameState:
		GameState.next_facing_offset = 2 # Face Up, heading into the pass
	get_tree().call_deferred("change_scene_to_file", glacier_pass_scene_path)
