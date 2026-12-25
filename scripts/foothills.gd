extends GameScene

@onready var ground_layer: TileMapLayer = get_node_or_null("GroundLayer")
@onready var player: CharacterBody2D = get_node_or_null("WorldObjects/Player")
@onready var camera: Camera2D = get_node_or_null("WorldObjects/Player/Camera2D")

@onready var south_exit: Area2D = get_node_or_null("WorldObjects/SouthExit")
@onready var dorje_npc: Area2D = get_node_or_null("WorldObjects/DorjeNPC")
@onready var trail_camera: Area2D = get_node_or_null("WorldObjects/TrailCamera")
@onready var wire_snare: Area2D = get_node_or_null("WorldObjects/WireSnare")
@onready var dropped_bait: Area2D = get_node_or_null("WorldObjects/DroppedBait")
@onready var bait_sprite: Sprite2D = get_node_or_null("WorldObjects/DroppedBait/Sprite2D")
@onready var bait_marker: CanvasItem = get_node_or_null("WorldObjects/DroppedBait/BaitTargetMarker")
@onready var snowdrop_leopard: Area2D = get_node_or_null("WorldObjects/SnowDrop")

# Act II Beat 1 & Ridge Gate nodes
@onready var vex_npc: Area2D = get_node_or_null("WorldObjects/VexNPC")
@onready var lina_npc: Area2D = get_node_or_null("WorldObjects/LinaNPC")
@onready var pemba_npc: Area2D = get_node_or_null("WorldObjects/PembaNPC")
@onready var act2_ambush_trigger: Area2D = get_node_or_null("WorldObjects/Act2AmbushTrigger")
@onready var north_ridge_exit: Area2D = get_node_or_null("WorldObjects/NorthRidgeExit")
## 5.5 Remove snares: the Syndicate's six snares (Area2D children of WorldObjects/Snares).
@onready var snares_root: Node = get_node_or_null("WorldObjects/Snares")

@onready var dialogue_box = get_node_or_null("DialogueBox")
@onready var item_toast = get_node_or_null("ItemToast")

@export var sanctuary_north_gate_return_pos: Vector2 = Vector2(87, 36)
@export var vex_sheet_row: int = 6
@export var lina_sheet_row: int = 7

var talked_to_dorje: bool = false
var camera_checked: bool = false
var snare_disarmed: bool = false
var bait_placed: bool = false
var snowdrop_rescued: bool = false
var rescue_return_pending: bool = false
var is_transitioning: bool = false
var act2_cutscene_playing: bool = false
var bait_marker_tween: Tween


func _ready() -> void:
	_setup_camera_limits()
	_sync_state_from_gamestate()
	_init_visuals()
	_connect_signals()
	_setup_snares()
	_apply_incoming_spawn()
	_stop_player_walk()
	var logbook_ui := get_node_or_null("FieldLogbookUI")
	if logbook_ui:
		logbook_ui.visible = true

func _sync_state_from_gamestate() -> void:
	if "foothills_camera_checked" in GameState:
		camera_checked = bool(GameState.foothills_camera_checked)
	if "snowdrop_rescued" in GameState:
		snowdrop_rescued = bool(GameState.snowdrop_rescued)

	if snowdrop_rescued:
		snare_disarmed = true
		bait_placed = true

func _apply_incoming_spawn() -> void:
	if not player:
		return
	if not ("next_spawn_pos" in GameState and "next_facing_offset" in GameState):
		return
	if GameState.next_facing_offset == -1 or GameState.next_spawn_pos == Vector2.ZERO:
		return
	player.global_position = GameState.next_spawn_pos
	if "target_position" in player:
		player.target_position = player.global_position
	if "facing_col" in player:
		player.facing_col = GameState.next_facing_offset
	GameState.next_spawn_pos = Vector2.ZERO
	GameState.next_facing_offset = -1

func _init_visuals() -> void:
	var act1_done := "act1_complete" in GameState and bool(GameState.act1_complete)
	var ambush_done := "act2_foothills_cutscene_done" in GameState and bool(GameState.act2_foothills_cutscene_done)
	var show_act2_ambush := act1_done and not ambush_done

	# Elder Dorje waits on the trail in Act I (GameState.where_is decides when).
	if dorje_npc:
		var dorje_spr := dorje_npc.get_node_or_null("Sprite2D") as Sprite2D
		if dorje_spr:
			dorje_spr.frame = 3 * 8
		var dorje_here := GameState.is_here("dorje", "foothills")
		dorje_npc.visible = dorje_here
		dorje_npc.input_pickable = dorje_here

	if snowdrop_leopard:
		var snowdrop_spr := snowdrop_leopard.get_node_or_null("Sprite2D") as Sprite2D
		if snowdrop_spr:
			snowdrop_spr.frame = 8 * 8
		snowdrop_leopard.visible = not snowdrop_rescued
		snowdrop_leopard.input_pickable = not snowdrop_rescued

	if wire_snare:
		wire_snare.visible = not snare_disarmed
		wire_snare.input_pickable = not snare_disarmed

	if bait_sprite:
		bait_sprite.visible = false

	if bait_marker:
		bait_marker.visible = false
		bait_marker_tween = create_tween().set_loops()
		bait_marker_tween.tween_property(bait_marker, "modulate:a", 0.25, 0.7)
		bait_marker_tween.tween_property(bait_marker, "modulate:a", 0.85, 0.7)

	# Act II Beat 1: Scout Vex, Scout Lina & Pemba
	for actor in [vex_npc, lina_npc]:
		if actor:
			actor.visible = show_act2_ambush
			actor.input_pickable = show_act2_ambush

	if vex_npc:
		var vex_spr := vex_npc.get_node_or_null("Sprite2D") as Sprite2D
		if vex_spr:
			vex_spr.frame = (vex_sheet_row * 8) + 6 # Facing Right toward Lina

	if lina_npc:
		var lina_spr := lina_npc.get_node_or_null("Sprite2D") as Sprite2D
		if lina_spr:
			lina_spr.frame = (lina_sheet_row * 8) + 4 # Facing Left toward Vex

	if pemba_npc:
		pemba_npc.visible = false
		var pemba_spr := pemba_npc.get_node_or_null("Sprite2D") as Sprite2D
		if pemba_spr:
			pemba_spr.frame = (4 * 8) + 2 # Facing Up

	if act2_ambush_trigger:
		act2_ambush_trigger.monitoring = show_act2_ambush

	for area in [trail_camera, dropped_bait]:
		if area:
			area.input_pickable = true


func _connect_signals() -> void:
	if dialogue_box:
		if dialogue_box.has_signal("event_triggered"):
			dialogue_box.event_triggered.connect(_on_dialogue_event)
		if dialogue_box.has_signal("dialogue_finished"):
			dialogue_box.dialogue_finished.connect(_on_dialogue_finished)

	if south_exit:
		south_exit.body_entered.connect(_on_south_exit_entered)
	if dorje_npc:
		dorje_npc.input_event.connect(_on_dorje_clicked)
	if trail_camera:
		trail_camera.input_event.connect(_on_trail_camera_clicked)
	if wire_snare:
		wire_snare.input_event.connect(_on_snare_clicked)
	if dropped_bait:
		dropped_bait.input_event.connect(_on_dropped_bait_clicked)
	if snowdrop_leopard:
		snowdrop_leopard.input_event.connect(_on_snowdrop_clicked)

	if act2_ambush_trigger:
		act2_ambush_trigger.body_entered.connect(_on_act2_ambush_entered)
	if vex_npc:
		vex_npc.input_event.connect(_on_syndicate_clicked)
	if lina_npc:
		lina_npc.input_event.connect(_on_syndicate_clicked)
	if north_ridge_exit:
		north_ridge_exit.body_entered.connect(_on_north_ridge_entered)


func _setup_camera_limits() -> void:
	if not ground_layer or not camera:
		return
	var map_rect: Rect2i = ground_layer.get_used_rect()
	var tile_size: int = 16
	camera.limit_left = map_rect.position.x * tile_size
	camera.limit_top = map_rect.position.y * tile_size
	camera.limit_right = map_rect.end.x * tile_size
	camera.limit_bottom = map_rect.end.y * tile_size


func _on_dorje_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if not _is_left_click_in_range(event, dorje_npc, 80.0):
		return
	_consume_click()
	_face_dorje_toward_player()

	if not talked_to_dorje:
		talked_to_dorje = true
		_play_dialogue("act1_meet_dorje", "act1_intro_dorje")
	else:
		_play_dialogue("foothills_dorje_reminder", "act1_intro_dorje")


func _on_trail_camera_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if not _is_left_click_in_range(event, trail_camera, 52.0):
		return
	_consume_click()
	if camera_checked:
		return
	if not GameState.has_item("solar_camera"):
		if item_toast:
			item_toast.show_item(DialogueLoader.toast("foothills_need_spare_camera"), 6, 2.2)
		return
	GameState.remove_item("solar_camera", 1) # swapped for the broken one
	camera_checked = true
	if "foothills_camera_checked" in GameState:
		GameState.foothills_camera_checked = true
	if item_toast:
		item_toast.show_item(DialogueLoader.toast("foothills_camera_wires_cut"), 6, 2.2)
	_play_dialogue("foothills_camera_checked")


func _on_snare_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if snare_disarmed or not _is_left_click_in_range(event, wire_snare, 48.0):
		return
	_consume_click()
	snare_disarmed = true
	wire_snare.visible = false
	wire_snare.input_pickable = false
	if bait_marker:
		bait_marker.visible = true
	if item_toast:
		item_toast.show_item(DialogueLoader.toast("foothills_snare_disarmed"), 4, 2.2)
	_play_dialogue("act1_snare_disarmed")


func _on_dropped_bait_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if bait_placed or snowdrop_rescued or not _is_left_click_in_range(event, dropped_bait, 56.0):
		return
	_consume_click()
	if not snare_disarmed:
		if item_toast:
			item_toast.show_item(DialogueLoader.toast("foothills_snare_first"), 4, 2.2)
		return
	if GameState.alpine_bait_count <= 0:
		if item_toast:
			item_toast.show_item(DialogueLoader.toast("bait_out"), 5, 2.5)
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
		item_toast.show_item(DialogueLoader.toast("foothills_bait_placed"), 5, 2.4)
	_lure_snowdrop_to_bait()


func _lure_snowdrop_to_bait() -> void:
	if not snowdrop_leopard or not dropped_bait:
		return
	var tween := create_tween()
	tween.tween_interval(1.0)
	tween.tween_property(snowdrop_leopard, "global_position", dropped_bait.global_position + Vector2(0, -10), 1.4)


func _on_snowdrop_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if snowdrop_rescued or not _is_left_click_in_range(event, snowdrop_leopard, 56.0):
		return
	_consume_click()
	if not bait_placed:
		_play_dialogue("act1_find_snowdrop")
		return
	_play_dialogue("act1_act_end")


# --- Act II Beat 1: Frost Syndicate Ambush & Pemba Chase ---

func _on_act2_ambush_entered(body: Node) -> void:
	if body == player or body.name == "Player":
		_start_act2_syndicate_cutscene()


func _on_syndicate_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if _is_left_click_in_range(event, vex_npc, 84.0) or _is_left_click_in_range(event, lina_npc, 84.0):
		_consume_click()
		_start_act2_syndicate_cutscene()


func _start_act2_syndicate_cutscene() -> void:
	if act2_cutscene_playing:
		return
	if "act2_foothills_cutscene_done" in GameState and bool(GameState.act2_foothills_cutscene_done):
		return

	act2_cutscene_playing = true
	_stop_player_walk()
	_frame_ambush(true)
	if act2_ambush_trigger:
		act2_ambush_trigger.set_deferred("monitoring", false)
	_play_dialogue("act2_foothills_syndicate")


func _play_pemba_enter_anim() -> void:
	if pemba_npc and player:
		pemba_npc.visible = true
		pemba_npc.global_position = player.global_position + Vector2(14, 34)
		var pemba_spr := pemba_npc.get_node_or_null("Sprite2D") as Sprite2D
		if pemba_spr:
			pemba_spr.frame = (4 * 8) + 2 # Facing Up toward Vex & Lina
		var pemba_tween := create_tween()
		pemba_tween.tween_property(pemba_npc, "global_position", player.global_position + Vector2(14, -8), 0.45)


func _play_syndicate_bump_and_flee_anim() -> void:
	if not vex_npc or not lina_npc:
		return

	# 1. Startled, Vex and Lina back into each other and bonk heads
	var vex_mid := vex_npc.global_position + Vector2(11, 0)
	var lina_mid := lina_npc.global_position + Vector2(-11, 0)
	var vex_bounce := vex_npc.global_position + Vector2(-4, 2)
	var lina_bounce := lina_npc.global_position + Vector2(4, 2)

	var bump_tween := create_tween().set_parallel(true)
	bump_tween.tween_property(vex_npc, "global_position", vex_mid, 0.8)
	bump_tween.tween_property(lina_npc, "global_position", lina_mid, 0.8)
	bump_tween.chain().set_parallel(true)
	bump_tween.tween_property(vex_npc, "global_position", vex_bounce, 0.6).set_trans(Tween.TRANS_BOUNCE)
	bump_tween.tween_property(lina_npc, "global_position", lina_bounce, 0.6).set_trans(Tween.TRANS_BOUNCE)

	await bump_tween.finished

	# 2. Immediately turn Up (+2) and bolt north toward Rhododendron Ridge
	for actor_info in [[vex_npc, vex_sheet_row], [lina_npc, lina_sheet_row]]:
		var actor: Area2D = actor_info[0]
		var row: int = actor_info[1]
		if actor:
			var spr := actor.get_node_or_null("Sprite2D") as Sprite2D
			if spr:
				spr.frame = (row * 8) + 2 # Facing Up
			var flee_tween := create_tween()
			flee_tween.tween_property(actor, "global_position:y", actor.global_position.y - 90.0, 0.65)
			flee_tween.finished.connect(func():
				actor.visible = false
				actor.input_pickable = false
			)


func _on_north_ridge_entered(body: Node) -> void:
	if is_transitioning or (dialogue_box and dialogue_box.is_active):
		return
	if body != player and body.name != "Player":
		return

	var has_goggles := "has_thermal_goggles" in GameState and bool(GameState.has_thermal_goggles)
	if not has_goggles:
		_stop_player_walk()
		if player:
			player.global_position.y += 10.0
		_play_dialogue("ridge_heavy_snow_blocked")
		return

	is_transitioning = true
	ScreenManager.go("res://scenes/ridge.tscn")


func _play_dialogue(primary_key: String, fallback_key: String = "", fallback_lines: Array = []) -> void:
	var raw_lines: Array = DialogueLoader.get_conversation(primary_key)
	if raw_lines.is_empty() and fallback_key != "":
		raw_lines = DialogueLoader.get_conversation(fallback_key)
	if raw_lines.is_empty():
		raw_lines = fallback_lines
	if raw_lines.is_empty() or not dialogue_box:
		return

	var active_name := "Rory"
	if "player_name" in GameState and not str(GameState.player_name).strip_edges().is_empty():
		active_name = str(GameState.player_name).strip_edges()

	var formatted_lines: Array[Dictionary] = []
	for entry in raw_lines:
		var line: Dictionary = entry.duplicate(true)
		if line.has("speaker"):
			line["speaker"] = str(line["speaker"]).replace("<player>", active_name).replace("{player_name}", active_name)
			if str(line["speaker"]).begins_with("Rory"):
				line["speaker"] = str(line["speaker"]).replace("Rory", active_name)
		if line.has("text"):
			line["text"] = str(line["text"]).replace("<player>", active_name).replace("{player_name}", active_name)
		formatted_lines.append(line)

	_set_player_frozen(true)
	dialogue_box.start_dialogue(formatted_lines)


func _on_dialogue_event(event_name: String) -> void:
	match event_name:
		"capture_snowdrop":
			snowdrop_rescued = true
			rescue_return_pending = true
			if "snowdrop_rescued" in GameState:
				GameState.snowdrop_rescued = true
			if snowdrop_leopard:
				snowdrop_leopard.visible = false
				snowdrop_leopard.input_pickable = false
			if bait_sprite:
				bait_sprite.visible = false
		"pemba_yells_at_syndicate":
			_play_pemba_enter_anim()
		"syndicate_bump_and_flee":
			_play_syndicate_bump_and_flee_anim()
		"foothills_syndicate_reported":
			if "act2_foothills_cutscene_done" in GameState:
				GameState.act2_foothills_cutscene_done = true
			if pemba_npc:
				pemba_npc.visible = false
			_refresh_snares()
			if item_toast:
				item_toast.show_item(DialogueLoader.toast("foothills_snares_found"), 4, 2.8)


# --- 5.5 Remove snares ---
# After the patrol with Pemba, the six snares show on the trail. Tap one when Rory is close
# (she needs the wire cutters) to cut it. All six: snares_removed. Cut snares stay cut
# (GameState.snares_cut). Before the patrol they're hidden.

const SNARE_TOTAL := 6


func _setup_snares() -> void:
	if snares_root == null:
		return
	for snare in snares_root.get_children():
		if snare is CollisionObject2D and not snare.input_event.is_connected(_on_field_snare_clicked):
			snare.input_event.connect(_on_field_snare_clicked.bind(snare))
	_refresh_snares()


func _refresh_snares() -> void:
	if snares_root == null:
		return
	var out := bool(GameState.act2_foothills_cutscene_done) and not bool(GameState.snares_removed)
	for snare in snares_root.get_children():
		if not snare is CollisionObject2D:
			continue
		var show_it := out and not GameState.snares_cut.has(str(snare.name))
		snare.visible = show_it
		(snare as CollisionObject2D).input_pickable = show_it


func _on_field_snare_clicked(_viewport: Node, event: InputEvent, _shape_idx: int, snare: CollisionObject2D) -> void:
	if not _is_left_click_in_range(event, snare, 48.0):
		return
	_consume_click()
	if not GameState.has_item("wire_cutters"):
		if item_toast:
			item_toast.show_item(DialogueLoader.toast("foothills_need_cutters"), 4, 2.2, GameState.get_item_icon("wire_cutters"))
		return
	snare.input_pickable = false
	GameState.snares_cut.append(str(snare.name))
	var fade := create_tween()
	fade.tween_property(snare, "modulate:a", 0.0, 0.35)
	fade.tween_callback(func() -> void: snare.visible = false)
	var cut := GameState.snares_cut.size()
	if cut >= SNARE_TOTAL:
		GameState.snares_removed = true
		if item_toast:
			item_toast.show_item(DialogueLoader.toast("foothills_snares_all_cut"), 4, 2.8)
		GameState.autosave()
	elif item_toast:
		item_toast.show_item(DialogueLoader.toast("foothills_snare_count") % [cut, SNARE_TOTAL], 4, 1.8)


func _on_dialogue_finished() -> void:
	_set_player_frozen(false)
	if act2_cutscene_playing:
		act2_cutscene_playing = false
		_frame_ambush(false)
		return

	if rescue_return_pending:
		rescue_return_pending = false
		if item_toast:
			item_toast.show_item(DialogueLoader.toast("foothills_snowdrop_rescued"), 3, 2.8)


func _face_dorje_toward_player() -> void:
	if not dorje_npc or not player:
		return
	var dorje_spr := dorje_npc.get_node_or_null("Sprite2D") as Sprite2D
	if not dorje_spr:
		return
	var delta_vec := player.global_position - dorje_npc.global_position
	var col_offset := 0
	if abs(delta_vec.x) > abs(delta_vec.y):
		col_offset = 6 if delta_vec.x > 0.0 else 4
	else:
		col_offset = 0 if delta_vec.y > 0.0 else 2
	dorje_spr.frame = (3 * 8) + col_offset


func _on_south_exit_entered(body: Node2D) -> void:
	if body != player or is_transitioning or (dialogue_box and dialogue_box.is_active):
		return
	is_transitioning = true
	_return_to_sanctuary()


func _return_to_sanctuary() -> void:
	if "next_spawn_pos" in GameState:
		GameState.next_spawn_pos = sanctuary_north_gate_return_pos
	if "next_facing_offset" in GameState:
		GameState.next_facing_offset = 0 # Face Down away from the North Gate
	ScreenManager.go("res://scenes/sanctuary.tscn")



## Wide screens show less height, so Vex and Lina can sit above the top edge during the
## ambush. Ease the camera up between Rory and the scouts, then back after the scene.
func _frame_ambush(on: bool) -> void:
	if camera == null or player == null:
		return
	var target := Vector2.ZERO
	if on and vex_npc and lina_npc:
		var scouts := (vex_npc.global_position + lina_npc.global_position) * 0.5
		target = (scouts - player.global_position) * 0.6
	create_tween().tween_property(camera, "offset", target, 0.8).set_trans(Tween.TRANS_SINE)
