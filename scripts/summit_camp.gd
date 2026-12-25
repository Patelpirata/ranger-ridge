extends GameScene
## Act III: Frost Syndicate summit camp
##
## Tasks to clear the camp (any order, except cages need the keys):
##   LedgerCrate     tap -> Poacher Ledger + Cage Keys
##   RadioTable      tap -> Radio Log
##   Generator       tap -> switched off
##   Cages/*         tap with the keys -> unlocked and left open
##   Snares/*        tap -> disarmed
##   SyndicateBanner tap -> taken down (optional, not required)
## Pemba waits at the gate while Rory works. When every required task is done, a toast sends
## Rory back toward the trail. Walking into FrostTrigger then plays "The Return": Vex and Lina
## come in from the right along the path, Pemba runs up from the entrance, they bonk heads,
## Bakhra knocks them into a snowbank, and the blizzard rolls in (summit_camp_cleared = true).
##
## Progress is kept in GameState.summit_camp_progress so leaving and coming back keeps it.
##
## The camp arrest (K12): leaving Glacier Pass by the south exit with Chomolung sets
## GameState.camp_arrest_next and comes here first. Rory is hidden; Vex and Lina sit by the
## LedgerCrate with Pemba and Bakhra; Captain Gurung and two park rangers march up from the
## trail ("act3_camp_arrest"), cuff them and lead them away. Then vex_lina_arrested = true and
## on down to the Ridge. The rangers are made in code from their sheets.
 
@onready var ground_layer: TileMapLayer = get_node_or_null("GroundLayer")
@onready var player: CharacterBody2D = get_node_or_null("WorldObjects/Player")
@onready var player_cam: Camera2D = get_node_or_null("WorldObjects/Player/Camera2D")
 
@onready var pass_entrance: Area2D = get_node_or_null("WorldObjects/PassEntrance")
@onready var cages_root: Node = get_node_or_null("WorldObjects/Cages")
@onready var snares_root: Node = get_node_or_null("WorldObjects/Snares")
@onready var generator: Area2D = get_node_or_null("WorldObjects/Generator")
@onready var radio_table: Area2D = get_node_or_null("WorldObjects/RadioTable")
@onready var ledger_crate: Area2D = get_node_or_null("WorldObjects/LedgerCrate")
@onready var banner: Area2D = get_node_or_null("WorldObjects/SyndicateBanner")
 
# "The Return" cutscene. Vex, Lina and Bakhra start off-screen to the right; Pemba runs up from PassEntrance.
@onready var frost_trigger: Area2D = get_node_or_null("WorldObjects/FrostTrigger")
## Found by name anywhere in the scene. Its zoom is left as set in the editor.
@onready var cutscene_cam: Camera2D = find_child("CutsceneCamera", true, false) as Camera2D
@onready var pemba_npc: Node2D = get_node_or_null("WorldObjects/PembaNPC")
@onready var return_root: Node2D = get_node_or_null("WorldObjects/ReturnCutscene")
@onready var ret_vex: Node2D = get_node_or_null("WorldObjects/ReturnCutscene/VexNPC")
@onready var ret_lina: Node2D = get_node_or_null("WorldObjects/ReturnCutscene/LinaNPC")
@onready var ret_bakhra: Node2D = get_node_or_null("WorldObjects/ReturnCutscene/Bakhra")
 
@onready var dialogue_box = get_node_or_null("DialogueBox")
@onready var item_toast = get_node_or_null("ItemToast")
 
@export var pass_scene_path: String = "res://scenes/glacier_pass.tscn"
## Where Rory appears in the Glacier Pass when walking back down (just below its NorthExit).
@export var pass_return_pos: Vector2 = Vector2(70, 80)
@export var interact_distance: float = 56.0
@export var spawn_grace_seconds: float = 0.5
 
## "After" frames for each prop's Sprite2D (from the before/after sheet).
## Leave at -1 to dim the prop instead, until the art is hooked up.
@export var cage_open_frame: int = -1
## K11: who is in each cage (by cage node name), and their sheets. Opening a cage plays its
## line and the critter escapes: the marmot dives into a burrow, the yak calf ambles off.
@export var cage_critters: Dictionary = {"Cage1": "marmot", "Cage2": "yak"}
const CRITTERS := {
	"marmot": {"sheet": "res://assets/sprites/marmot.png", "frames": 4, "scale": 0.05,
		"alarm": 1, "run": [2, 3], "dialogue": "act3_cage_open_marmot", "run_to": Vector2(34, 6), "time": 0.9},
	"yak": {"sheet": "res://assets/sprites/yak_calf.png", "frames": 6, "scale": 0.07,
		"alarm": 1, "run": [2, 3, 4, 5], "dialogue": "act3_cage_open_yak", "run_to": Vector2(60, 10), "time": 2.6},
}
var _opening_cage: CollisionObject2D = null
var _cages_line_pending: bool = false
@export var snare_cut_frame: int = -1
@export var generator_off_frame: int = -1
@export var radio_off_frame: int = -1
@export var crate_empty_frame: int = -1
@export var banner_down_frame: int = -1
 
## How far right of the Rory-to-Vex midpoint the cutscene camera centres (shows the trail Bakhra charges in on).
@export var cutscene_cam_lead: Vector2 = Vector2(24, -6)
@export var cutscene_cam_pan_time: float = 0.8
## The y position of the path Vex and Lina walk in along.
@export var return_path_y: float = 154.0
@export var pemba_sheet_row: int = 4
@export var vex_sheet_row: int = 6
@export var lina_sheet_row: int = 7
@export var bakhra_sheet_row: int = 12
 
const DONE_TINT := Color(0.55, 0.58, 0.68, 1.0)
 
var is_transitioning: bool = false
var _spawn_grace: float = 0.0
var _progress: Dictionary = {}
var _playing_cleared_scene: bool = false
var _storm_rect: ColorRect
var _ret_arrive: Vector2 = Vector2.ZERO
var _ret_dir: float = 1.0 # Vex and Lina always come in from the right

const GURUNG_SHEET := "res://assets/sprites/captain_gurung.png"
const RANGER_SHEET := "res://assets/sprites/park_ranger.png"
const VEX_CUFFED := "res://assets/sprites/vex_cuffed.png"
const LINA_CUFFED := "res://assets/sprites/lina_cuffed.png"
## Where the arrest is staged, from the LedgerCrate (Vex and Lina sit just below it).
@export var arrest_cam_offset: Vector2 = Vector2(0, 36)
@export var arrest_walk_speed: float = 40.0
var _arrest_next: Dictionary = {}
var _rangers: Array[Sprite2D] = [] # Gurung first
var _arrest_center: Vector2 = Vector2.ZERO
 
 
func _ready() -> void:
	_setup_camera_limits()
	_apply_spawn()
	_load_progress()
	_init_visuals()
	_connect_signals()
	_stop_player_walk()

	if not GameState.camp_arrest_next.is_empty():
		_arrest_next = GameState.camp_arrest_next.duplicate()
		GameState.camp_arrest_next = {}
		_start_arrest.call_deferred()
		return
 
	if not _progress.get("arrived", false) and not _flag("summit_camp_cleared"):
		_mark("arrived")
		_play_dialogue("act3_camp_arrival")
 
 
func _process(delta: float) -> void:
	if _spawn_grace > 0.0:
		_spawn_grace -= delta
 
 
# --- Setup ---
 
func _load_progress() -> void:
	if "summit_camp_progress" in GameState and typeof(GameState.summit_camp_progress) == TYPE_DICTIONARY:
		_progress = GameState.summit_camp_progress
	else:
		_progress = {}
 
 
func _mark(key: String) -> void:
	_progress[key] = true
	if "summit_camp_progress" in GameState:
		GameState.summit_camp_progress = _progress
 
 
func _done(key: String) -> bool:
	return bool(_progress.get(key, false))
 
 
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
 
 
## Cages can be Area2D (Rory walks through) or StaticBody2D (solid, Rory walks round).
func _cages() -> Array[CollisionObject2D]:
	var list: Array[CollisionObject2D] = []
	if cages_root:
		for child in cages_root.get_children():
			if child is CollisionObject2D:
				list.append(child)
	return list
 
 
func _snares() -> Array[Area2D]:
	var list: Array[Area2D] = []
	if snares_root:
		for child in snares_root.get_children():
			if child is Area2D:
				list.append(child)
	return list
 
 
func _init_visuals() -> void:
	var cleared := _flag("summit_camp_cleared")
 
	# Pemba keeps watch at the gate until the camp is cleared (then he takes Vex and Lina down).
	if pemba_npc:
		pemba_npc.visible = not cleared
		if pemba_npc is Area2D:
			(pemba_npc as Area2D).input_pickable = not cleared
		_set_facing(pemba_npc, pemba_sheet_row, 0)
	if return_root:
		return_root.visible = false
	if cutscene_cam:
		cutscene_cam.enabled = false
	for cage in _cages():
		if cleared or _done(cage.name):
			_show_done(cage, cage_open_frame)
	for snare in _snares():
		if cleared or _done(snare.name):
			_show_done(snare, snare_cut_frame)
	if generator and (cleared or _done("generator")):
		_show_done(generator, generator_off_frame)
	if radio_table and (cleared or _done("radio")):
		_show_done(radio_table, radio_off_frame)
	if ledger_crate and (cleared or _done("ledger")):
		_show_done(ledger_crate, crate_empty_frame)
	if banner and _done("banner"):
		_show_done(banner, banner_down_frame)
		_lay_banner_down(false)
 
 
func _show_done(prop: CollisionObject2D, done_frame: int) -> void:
	prop.input_pickable = false
	var spr := prop.get_node_or_null("Sprite2D") as Sprite2D
	if spr == null:
		return
	if done_frame >= 0 and done_frame < spr.hframes * spr.vframes:
		spr.frame = done_frame
	else:
		spr.modulate = DONE_TINT
 
 
func _connect_signals() -> void:
	if dialogue_box:
		if dialogue_box.has_signal("event_triggered"):
			dialogue_box.event_triggered.connect(_on_dialogue_event)
		if dialogue_box.has_signal("dialogue_finished"):
			dialogue_box.dialogue_finished.connect(_on_dialogue_finished)
 
	if pass_entrance:
		pass_entrance.body_entered.connect(_on_pass_entrance_entered)
	if frost_trigger:
		frost_trigger.body_entered.connect(_on_frost_trigger_entered)
	for cage in _cages():
		cage.input_pickable = true # a StaticBody2D ignores taps unless this is on
		cage.input_event.connect(_on_cage_clicked.bind(cage))
	for snare in _snares():
		snare.input_event.connect(_on_snare_clicked.bind(snare))
	if generator:
		generator.input_event.connect(_on_generator_clicked)
	if radio_table:
		radio_table.input_event.connect(_on_radio_clicked)
	if ledger_crate:
		ledger_crate.input_event.connect(_on_ledger_clicked)
	if banner:
		banner.input_event.connect(_on_banner_clicked)
	if pemba_npc is Area2D:
		(pemba_npc as Area2D).input_event.connect(_on_pemba_clicked)
 
 
# --- Tasks ---
 
func _on_ledger_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if _done("ledger") or not _is_camp_prop_tapped(event, ledger_crate):
		return
	_consume_click()
	if not _play_dialogue("act3_ledger_found"):
		_on_dialogue_event("give_ledger_and_keys") # Dialogue missing: give the items anyway
		_check_cleared()
 
 
func _on_radio_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	_debug_tap("RadioTable", radio_table, event, _done("radio"))
	if _done("radio") or not _is_camp_prop_tapped(event, radio_table):
		return
	_consume_click()
	if not _play_dialogue("act3_radio_log"):
		_on_dialogue_event("give_radio_log") # Dialogue missing: give the item anyway
		_check_cleared()
 
 
func _on_generator_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if _done("generator") or not _is_camp_prop_tapped(event, generator):
		return
	_consume_click()
	_mark("generator")
	_show_done(generator, generator_off_frame)
	_toast(DialogueLoader.toast("camp_generator_off"), 4)
	_check_cleared()
 
 
func _on_cage_clicked(_viewport: Node, event: InputEvent, _shape_idx: int, cage: CollisionObject2D) -> void:
	_debug_tap(cage.name, cage, event, _done(cage.name))
	if _done(cage.name) or not _is_camp_prop_tapped(event, cage):
		return
	_consume_click()
	if not GameState.has_item("cage_keys"):
		_rattle(cage)
		if not _play_dialogue("act3_cage_locked"):
			_toast(DialogueLoader.toast("camp_padlocked"), 4)
		return
	_mark(cage.name)
	_rattle(cage)
	_show_done(cage, cage_open_frame)
	var critter := str(cage_critters.get(cage.name, ""))
	if CRITTERS.has(critter) and _play_dialogue(CRITTERS[critter].dialogue):
		_opening_cage = cage
		_cages_line_pending = _count_done(_cages()) == _cages().size()
		return
	_toast(DialogueLoader.toast("camp_cage_count") % [_count_done(_cages()), _cages().size()], 4)
	_check_cleared()
 
 
func _on_snare_clicked(_viewport: Node, event: InputEvent, _shape_idx: int, snare: Area2D) -> void:
	if _done(snare.name) or not _is_camp_prop_tapped(event, snare):
		return
	_consume_click()
	_mark(snare.name)
	_show_done(snare, snare_cut_frame)
	_toast(DialogueLoader.toast("camp_snare_count") % [_count_done(_snares()), _snares().size()], 4)
	_check_cleared()
 
 
func _on_banner_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if _done("banner") or not _is_camp_prop_tapped(event, banner):
		return
	_consume_click()
	_mark("banner")
	if banner_down_frame >= 0:
		_show_done(banner, banner_down_frame)
	else:
		banner.input_pickable = false
		_lay_banner_down(true)
	_toast(DialogueLoader.toast("camp_banner_down"), 3)
 
 
## Tips the banner's sprite over onto the snow (used when there's no "fallen" frame).
func _lay_banner_down(animate: bool) -> void:
	if banner_down_frame >= 0 or banner == null:
		return
	var spr := banner.get_node_or_null("Sprite2D") as Sprite2D
	if spr == null:
		return
	var tip := deg_to_rad(84.0)
	var drop := spr.position + Vector2(6, 8)
	if not animate:
		spr.rotation = tip
		spr.position = drop
		spr.modulate = DONE_TINT
		return
	var t := create_tween()
	t.tween_property(spr, "rotation", deg_to_rad(-6.0), 0.15) # wobble back first
	t.tween_property(spr, "rotation", tip, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(spr, "position", drop, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(spr, "position:y", drop.y - 2.0, 0.08) # small bounce on landing
	t.tween_property(spr, "position:y", drop.y, 0.08)
	t.tween_property(spr, "modulate", DONE_TINT, 0.3)
 
 
## Quick side-to-side shake so a tap always gets visible feedback.
func _rattle(prop: CollisionObject2D) -> void:
	var spr := prop.get_node_or_null("Sprite2D") as Sprite2D
	if spr == null:
		return
	var base := spr.position
	var t := create_tween()
	for i in 3:
		t.tween_property(spr, "position:x", base.x + 2.0, 0.04)
		t.tween_property(spr, "position:x", base.x - 2.0, 0.04)
	t.tween_property(spr, "position:x", base.x, 0.04)
 
 
func _on_pemba_clicked(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if not _is_camp_prop_tapped(event, pemba_npc):
		return
	_consume_click()
	_face_toward_player(pemba_npc, pemba_sheet_row)
	if not _play_dialogue("act3_camp_pemba"):
		_toast(DialogueLoader.toast("camp_pemba_watching"), 3)
 
 
func _count_done(props: Array) -> int:
	var n := 0
	for p in props:
		if _done(p.name):
			n += 1
	return n
 
 
func _all_required_done() -> bool:
	if not (_done("ledger") and _done("radio") and _done("generator")):
		return false
	for cage in _cages():
		if not _done(cage.name):
			return false
	for snare in _snares():
		if not _done(snare.name):
			return false
	return true
 
 
func _check_cleared() -> void:
	if _flag("summit_camp_cleared") or _done("tasks_done") or not _all_required_done():
		return
	_mark("tasks_done")
	_toast(DialogueLoader.toast("camp_shut_down_trail"), 3)
 
 
func _tasks_done_waiting_for_return() -> bool:
	return _all_required_done() and not _flag("summit_camp_cleared") and not _playing_cleared_scene
 
 
func _on_frost_trigger_entered(body: Node) -> void:
	if body != player or not _tasks_done_waiting_for_return():
		return
	if dialogue_box and dialogue_box.is_active:
		return
	_play_cleared_scene()
 
 
func _play_cleared_scene() -> void:
	_playing_cleared_scene = true
	_set_player_frozen(true)
	_stop_player_walk()
	await get_tree().create_timer(1.0).timeout
	_stage_return()
	if not _play_dialogue("act3_camp_return"):
		_playing_cleared_scene = false
		_set_player_frozen(false)
		if "summit_camp_cleared" in GameState:
			GameState.summit_camp_cleared = true
		_toast(DialogueLoader.toast("camp_shut_down_find_chomolung"), 3)
 
 
# --- "The Return" animations ---
 
func _stage_return() -> void:
	if return_root == null or player == null:
		return
	# Off-screen start: just past the right edge of the map, on the path.
	var right_edge := player.global_position.x + 160.0
	if ground_layer:
		right_edge = float(ground_layer.get_used_rect().end.x * 16)
	_ret_dir = 1.0
	_ret_arrive = Vector2(player.global_position.x + 48.0, return_path_y)
 
	if ret_vex:
		ret_vex.global_position = Vector2(right_edge + 12.0, return_path_y)
		_set_facing(ret_vex, vex_sheet_row, 4)
	if ret_lina:
		ret_lina.global_position = Vector2(right_edge + 28.0, return_path_y + 2.0)
		_set_facing(ret_lina, lina_sheet_row, 4)
	if ret_bakhra:
		ret_bakhra.global_position = Vector2(right_edge + 70.0, return_path_y + 1.0)
		_set_facing(ret_bakhra, bakhra_sheet_row, 4)
	return_root.visible = true
	_start_cutscene_cam()
	# Rory turns right to watch them come in (player.gd redraws from facing_col every frame).
	if "facing_col" in player:
		player.facing_col = 6
 
 
func _start_cutscene_cam() -> void:
	if cutscene_cam == null or player == null:
		return
	# Same map limits as the player camera, so it never shows past the edges.
	if player_cam:
		cutscene_cam.limit_left = player_cam.limit_left
		cutscene_cam.limit_top = player_cam.limit_top
		cutscene_cam.limit_right = player_cam.limit_right
		cutscene_cam.limit_bottom = player_cam.limit_bottom
		cutscene_cam.global_position = player_cam.get_screen_center_position()
	else:
		cutscene_cam.global_position = player.global_position
	cutscene_cam.enabled = true
	cutscene_cam.make_current()
 
	var frame_center := (player.global_position + _ret_arrive) * 0.5 + cutscene_cam_lead
	var pan := create_tween()
	pan.tween_property(cutscene_cam, "global_position", frame_center, cutscene_cam_pan_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
 
 
func _end_cutscene_cam() -> void:
	if cutscene_cam == null:
		return
	if player_cam:
		player_cam.make_current()
	cutscene_cam.enabled = false
 
 
func _anim_syndicate_return() -> void:
	var spots := {ret_vex: Vector2(-7.0 * _ret_dir, 0), ret_lina: Vector2(7.0 * _ret_dir, 2)}
	for actor in [ret_vex, ret_lina]:
		if actor == null:
			continue
		var dest: Vector2 = _ret_arrive + spots[actor]
		var t := create_tween()
		t.tween_property(actor, "global_position", dest, clampf(actor.global_position.distance_to(dest) / 45.0, 1.2, 4.0))
 
 
func _anim_pemba_blocks() -> void:
	if not pemba_npc:
		return
	# Pemba runs up from the camp entrance and plants himself beside Rory.
	if pass_entrance:
		pemba_npc.global_position = pass_entrance.global_position
	pemba_npc.visible = true
	var stand := player.global_position + Vector2(14, 10) if player else _ret_arrive + Vector2(-34, 0)
	_set_facing(pemba_npc, pemba_sheet_row, 2) # running up
	var t := create_tween()
	t.tween_property(pemba_npc, "global_position", stand, clampf(pemba_npc.global_position.distance_to(stand) / 120.0, 0.5, 1.6)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_callback(_set_facing.bind(pemba_npc, pemba_sheet_row, 6)) # faces Vex and Lina
	# Vex and Lina whip round toward the shout.
	_set_facing(ret_vex, vex_sheet_row, 4)
	_set_facing(ret_lina, lina_sheet_row, 4)
 
 
func _anim_syndicate_bonk() -> void:
	if not ret_vex or not ret_lina:
		return
	# Both turn to run in opposite directions... straight into each other.
	_set_facing(ret_vex, vex_sheet_row, 6 if _ret_dir > 0.0 else 4)
	_set_facing(ret_lina, lina_sheet_row, 4 if _ret_dir > 0.0 else 6)
	var mid := (ret_vex.global_position + ret_lina.global_position) * 0.5
	var bump := create_tween().set_parallel(true)
	bump.tween_property(ret_vex, "global_position", mid + Vector2(-5.0 * _ret_dir, 0), 0.35)
	bump.tween_property(ret_lina, "global_position", mid + Vector2(5.0 * _ret_dir, 0), 0.35)
	bump.chain().set_parallel(true)
	bump.tween_property(ret_vex, "global_position", mid + Vector2(-10.0 * _ret_dir, 2), 0.5).set_trans(Tween.TRANS_BOUNCE)
	bump.tween_property(ret_lina, "global_position", mid + Vector2(10.0 * _ret_dir, 2), 0.5).set_trans(Tween.TRANS_BOUNCE)
 
 
func _anim_bakhra_charge() -> void:
	if not ret_bakhra or not ret_vex:
		return
	_set_facing(ret_bakhra, bakhra_sheet_row, 4 if _ret_dir > 0.0 else 6)
	var hit := ret_vex.global_position
	if ret_lina:
		hit = (ret_vex.global_position + ret_lina.global_position) * 0.5
	var t := create_tween()
	t.tween_property(ret_bakhra, "global_position", hit + Vector2(14.0 * _ret_dir, 0), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await t.finished
	_anim_syndicate_snowbank()
 
 
func _anim_syndicate_snowbank() -> void:
	# Knocked away from Bakhra, past Rory's side, into a heap in the snow.
	var bank := _ret_arrive + Vector2(-20.0 * _ret_dir, 14)
	var landing := {ret_vex: Vector2(-6, 0), ret_lina: Vector2(6, 1)}
	for actor in [ret_vex, ret_lina]:
		if actor == null:
			continue
		var spr := actor as Sprite2D
		if spr == null:
			spr = actor.get_node_or_null("Sprite2D") as Sprite2D
		var t := create_tween().set_parallel(true)
		t.tween_property(actor, "global_position", bank + landing[actor], 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if spr:
			t.tween_property(spr, "rotation_degrees", 90.0 if actor == ret_vex else -90.0, 0.45)
			t.tween_property(spr, "modulate", Color(0.9, 0.95, 1.05), 0.45) # dusted in snow
	if ret_bakhra:
		var b := create_tween()
		b.tween_interval(0.5)
		b.tween_property(ret_bakhra, "position:y", ret_bakhra.position.y - 5.0, 0.12)
		b.tween_property(ret_bakhra, "position:y", ret_bakhra.position.y, 0.12)
 
 
func _anim_storm_rolls_in() -> void:
	if _storm_rect == null:
		var layer := CanvasLayer.new()
		layer.layer = 1 # Below the dialogue box and toasts
		add_child(layer)
		_storm_rect = ColorRect.new()
		_storm_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_storm_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_storm_rect.color = Color(0.93, 0.96, 1.0, 0.0)
		layer.add_child(_storm_rect)
	var t := create_tween()
	t.tween_property(_storm_rect, "color:a", 0.55, 0.25) # gust
	t.tween_property(_storm_rect, "color:a", 0.25, 1.2) # settles into a haze
 
 
# --- Exit ---
 
func _on_pass_entrance_entered(body: Node) -> void:
	if body != player or is_transitioning or _spawn_grace > 0.0:
		return
	if dialogue_box and dialogue_box.is_active:
		return
	# Tasks done but The Return hasn't played (FrostTrigger was missed): play it here instead.
	if _tasks_done_waiting_for_return():
		_stop_player_walk()
		player.global_position.y -= 12.0
		_play_cleared_scene()
		return
	if _playing_cleared_scene:
		return
	is_transitioning = true
	GameState.next_spawn_pos = pass_return_pos
	GameState.next_facing_offset = 0 # Face down, heading back down the pass
	ScreenManager.go(pass_scene_path)
 
 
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
		"cage_opened":
			if _opening_cage:
				_release_critter(_opening_cage)
		"give_ledger_and_keys":
			GameState.add_item("poacher_ledger")
			GameState.add_item("cage_keys")
			_mark("ledger")
			if ledger_crate:
				_show_done(ledger_crate, crate_empty_frame)
			_toast(DialogueLoader.toast("got_ledger_and_keys"), 3)
		"syndicate_return":
			_anim_syndicate_return()
		"pemba_blocks":
			_anim_pemba_blocks()
		"syndicate_bonk":
			_anim_syndicate_bonk()
		"bakhra_charge":
			_anim_bakhra_charge()
		"storm_rolls_in":
			_anim_storm_rolls_in()
			if "summit_camp_cleared" in GameState:
				GameState.summit_camp_cleared = true
		"rangers_arrive":
			_arrest_rangers_arrive()
		"cuff_vex_lina":
			_arrest_cuff()
		"bakhra_bleats":
			if ret_bakhra and not _arrest_next.is_empty():
				var hop := create_tween()
				hop.tween_property(ret_bakhra, "position:y", ret_bakhra.position.y - 4.0, 0.1)
				hop.tween_property(ret_bakhra, "position:y", ret_bakhra.position.y, 0.1)
		"rangers_leave":
			_arrest_lead_away()
		"give_radio_log":
			GameState.add_item("radio_log")
			_mark("radio")
			if radio_table:
				_show_done(radio_table, radio_off_frame)
			_toast(DialogueLoader.toast("got_radio_log"), 3)
 
 
func _on_dialogue_finished() -> void:
	if not _arrest_next.is_empty():
		_finish_arrest()
		return
	_set_player_frozen(false)
	_opening_cage = null
	if _cages_line_pending:
		# Both cages open: "Two cages, zero snow leopards..."
		_cages_line_pending = false
		if _play_dialogue("act3_cages_all_open"):
			return
	if _playing_cleared_scene:
		_playing_cleared_scene = false
		_end_cutscene_cam()
		_toast(DialogueLoader.toast("camp_shut_down_find_chomolung"), 3)
		return
	# Deferred so the dialogue box has fully closed before checking.
	_check_cleared.call_deferred()
 
 
# --- Helpers (same as foothills.gd) ---
 
func _face_toward_player(actor: Node2D, row: int) -> void:
	if actor == null or player == null:
		return
	var d := player.global_position - actor.global_position
	var col := 0
	if abs(d.x) > abs(d.y):
		col = 6 if d.x > 0.0 else 4
	else:
		col = 0 if d.y > 0.0 else 2
	_set_facing(actor, row, col)
 
 
func _toast(text: String, icon_frame: int) -> void:
	if item_toast:
		item_toast.show_item(text, icon_frame, 2.4)
 
 
func _is_camp_prop_tapped(event: InputEvent, target: Node2D) -> bool:
	if dialogue_box and dialogue_box.is_active:
		return false
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	if player == null or target == null or not target.visible:
		return false
	return player.global_position.distance_to(_tap_point(target)) <= interact_distance
 
 
## Measures from the tap area, in case the Area2D itself sits away from its art.
func _tap_point(target: Node2D) -> Vector2:
	var shape := target.get_node_or_null("CollisionShape2D") as Node2D
	return shape.global_position if shape else target.global_position
 
 
## TEMP debugging: prints every tap that reaches a prop. Set to false once the camp works.
const DEBUG_TAPS := true
 
func _debug_tap(label: String, target: Node2D, event: InputEvent, is_done: bool) -> void:
	if not DEBUG_TAPS or not (event is InputEventMouseButton and event.pressed):
		return
	print("%s tapped | distance: %.1f (limit %.1f) | done: %s | keys: %s" % [
		label, player.global_position.distance_to(_tap_point(target)), interact_distance,
		is_done, GameState.has_item("cage_keys")])
 
 


# --- K11: the critters escape from the cages ---

func _release_critter(cage: CollisionObject2D) -> void:
	var info: Dictionary = CRITTERS.get(str(cage_critters.get(cage.name, "")), {})
	if info.is_empty() or not ResourceLoader.exists(info.sheet):
		return
	var critter := Sprite2D.new()
	critter.texture = load(info.sheet)
	critter.hframes = int(info.frames)
	critter.scale = Vector2.ONE * float(info.scale)
	critter.frame = int(info.alarm)
	critter.global_position = cage.global_position + Vector2(0, 4)
	critter.z_index = 4
	var world := get_node_or_null("WorldObjects")
	(world if world else self).add_child(critter)

	var run: Array = info.run
	var t := create_tween()
	t.tween_interval(0.35) # a startled moment first
	t.tween_property(critter, "global_position", critter.global_position + info.run_to, float(info.time))
	var steps := maxi(int(float(info.time) / 0.14), 1)
	for s in steps:
		t.parallel().tween_callback(func(): critter.frame = int(run[s % run.size()])).set_delay(0.14 * s)
	# Gone: the marmot down its burrow, the yak off over the snow.
	t.tween_property(critter, "modulate:a", 0.0, 0.35)
	t.tween_callback(critter.queue_free)


# --- The camp arrest (K12) ---

func _start_arrest() -> void:
	is_transitioning = true # no exits or triggers while it plays
	if player:
		_set_player_frozen(true)
		player.visible = false
	var crate := ledger_crate.global_position if ledger_crate else Vector2(103, 25)
	_arrest_center = crate + arrest_cam_offset
	# Vex and Lina dripping on the crate, Pemba keeping watch, Bakhra close by.
	if return_root:
		return_root.visible = true
	if ret_vex:
		ret_vex.global_position = crate + Vector2(-8, 14)
		_set_facing(ret_vex, vex_sheet_row, 0)
	if ret_lina:
		ret_lina.global_position = crate + Vector2(8, 14)
		_set_facing(ret_lina, lina_sheet_row, 0)
	if ret_bakhra:
		ret_bakhra.global_position = crate + Vector2(-30, 22)
		_set_facing(ret_bakhra, bakhra_sheet_row, 6)
	if pemba_npc:
		pemba_npc.visible = true
		if pemba_npc is Area2D:
			(pemba_npc as Area2D).input_pickable = false
		pemba_npc.global_position = crate + Vector2(28, 20)
		_set_facing(pemba_npc, pemba_sheet_row, 4)
	# The camera holds on the crate.
	if cutscene_cam:
		if player_cam:
			cutscene_cam.limit_left = player_cam.limit_left
			cutscene_cam.limit_top = player_cam.limit_top
			cutscene_cam.limit_right = player_cam.limit_right
			cutscene_cam.limit_bottom = player_cam.limit_bottom
		cutscene_cam.global_position = _arrest_center
		cutscene_cam.enabled = true
		cutscene_cam.make_current()
	# Gurung and two rangers wait just out of sight down the trail.
	for i in 3:
		var spr := Sprite2D.new()
		spr.texture = load(GURUNG_SHEET if i == 0 else RANGER_SHEET)
		spr.hframes = 8
		spr.scale = Vector2(0.08, 0.08)
		spr.offset = Vector2(0, -97.5) # feet on the ground line, like the crew
		spr.frame = 2 # facing up the trail
		spr.visible = false
		var world := get_node_or_null("WorldObjects")
		(world if world else self).add_child(spr)
		spr.global_position = _arrest_center + [Vector2(0, 110), Vector2(-18, 122), Vector2(18, 122)][i]
		_rangers.append(spr)
	await get_tree().create_timer(0.6).timeout
	if is_inside_tree() and not _play_dialogue("act3_camp_arrest"):
		_finish_arrest()


## Walks a sprite to a spot, stepping through two frames (base, base + 1).
func _arrest_walk(spr: Sprite2D, dest: Vector2, base: int, flip: bool = false) -> Tween:
	spr.flip_h = flip
	var from := spr.global_position
	var secs := clampf(from.distance_to(dest) / arrest_walk_speed, 0.4, 5.0)
	var t := create_tween()
	t.tween_method(func(p: float) -> void:
		spr.global_position = from.lerp(dest, p)
		spr.frame = base + (int(p * secs / 0.22) % 2), 0.0, 1.0, secs)
	t.tween_callback(func() -> void: spr.frame = base)
	return t


func _arrest_rangers_arrive() -> void:
	var spots := [Vector2(0, 30), Vector2(-18, 36), Vector2(18, 36)]
	var crate := _arrest_center - arrest_cam_offset
	for i in _rangers.size():
		_rangers[i].visible = true
		_arrest_walk(_rangers[i], crate + spots[i], 2) # up: frames 2-3


func _arrest_cuff() -> void:
	for pair in [[ret_vex, VEX_CUFFED], [ret_lina, LINA_CUFFED]]:
		var spr := pair[0] as Sprite2D
		if spr == null or not ResourceLoader.exists(pair[1]):
			continue
		spr.texture = load(pair[1])
		spr.hframes = 4
		spr.vframes = 1
		spr.frame = 0


func _arrest_lead_away() -> void:
	var down := Vector2(0, 150)
	# The rangers turn and lead; Vex and Lina shuffle along between them.
	for i in _rangers.size():
		_arrest_walk(_rangers[i], _rangers[i].global_position + down, 0) # down: frames 0-1
	for actor in [ret_vex, ret_lina]:
		var spr := actor as Sprite2D
		if spr:
			var w := create_tween()
			w.tween_interval(0.4)
			w.tween_callback(func() -> void: _arrest_walk(spr, spr.global_position + down, 0 if spr.hframes == 4 else spr.frame))
	# Bakhra tags along a few steps... then turns round and heads the other way.
	if ret_bakhra:
		var b := ret_bakhra as Sprite2D
		var start := b.global_position
		var t := create_tween()
		t.tween_interval(0.8)
		t.tween_property(b, "global_position", start + Vector2(10, 26), 1.2)
		t.tween_interval(0.5)
		t.tween_callback(_set_facing.bind(b, bakhra_sheet_row, 2))
		t.tween_property(b, "global_position", start + Vector2(-20, -40), 1.6)


func _finish_arrest() -> void:
	GameState.vex_lina_arrested = true
	await get_tree().create_timer(1.6).timeout
	if not is_inside_tree():
		return
	var next := _arrest_next
	_arrest_next = {}
	GameState.next_spawn_pos = next.get("spawn", Vector2.ZERO)
	GameState.next_facing_offset = int(next.get("facing", 0))
	ScreenManager.go(str(next.get("scene", pass_scene_path)))
