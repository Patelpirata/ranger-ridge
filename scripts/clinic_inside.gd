extends GameScene
const PLANTING_CUTSCENE := preload("res://scripts/ridge_planting_cutscene.gd")
 
# Tilts a sprite back in perspective: the top edge gets narrower and closer to the bottom,
# while the bottom edge stays put. Works on centred sprites (the top corners have y < 0).
const TILT_SHADER_CODE := """
shader_type canvas_item;
uniform float top_width : hint_range(0.3, 1.0) = 0.7;
uniform float height : hint_range(0.5, 1.0) = 0.75;
 
void vertex() {
	if (VERTEX.y < 0.0) {
		VERTEX.x *= top_width;
		VERTEX.y *= (2.0 * height - 1.0);
	}
}
"""
 
@export var sanctuary_exit_pos: Vector2 = Vector2(138, 276) # Just below/in front of the Clinic door
@export var night_transition_scene: String = "res://scenes/act_transition_night.tscn"
 
@onready var exit_door: Area2D = get_node_or_null("WorldObjects/ExitDoor")
@onready var dialogue_box = get_node_or_null("DialogueBox")
@onready var item_toast = get_node_or_null("ItemToast")
@onready var player: CharacterBody2D = get_node_or_null("WorldObjects/Player")
@onready var maya_npc: Area2D = get_node_or_null("WorldObjects/MayaNPC")
@onready var maya_sprite: Sprite2D = get_node_or_null("WorldObjects/MayaNPC/Sprite2D")
@onready var dorje_npc: Area2D = get_node_or_null("WorldObjects/DorjeNPC")
@onready var dorje_sprite: Sprite2D = get_node_or_null("WorldObjects/DorjeNPC/Sprite2D")
@onready var pemba_npc: Area2D = get_node_or_null("WorldObjects/PembaNPC")
@onready var pemba_sprite: Sprite2D = get_node_or_null("WorldObjects/PembaNPC/Sprite2D")
@onready var sora_leopard: Area2D = get_node_or_null("WorldObjects/SoraLeopard")
@onready var sora_sprite: Sprite2D = get_node_or_null("WorldObjects/SoraLeopard/Sprite2D")
## Sora's row on the leopard sheet (same as ridge.gd).
@export var sora_row: int = 10
## How far Sora is tilted back on the bed. 1.0 = upright; lower = lying further back.
@export var sora_tilt_top_width: float = 0.7
@export var sora_tilt_height: float = 0.75
## Marker2D in the middle of the Clinic. Maya, Pemba and Dorje gather around it for the Act III debate.
@onready var debate_center: Node2D = get_node_or_null("WorldObjects/DebateCenter")
@export var debate_maya_offset: Vector2 = Vector2(0, -16)
@export var debate_pemba_offset: Vector2 = Vector2(-24, 2)
@export var debate_dorje_offset: Vector2 = Vector2(24, 2)
var _debate_active: bool = false
 
var is_exiting: bool = false
var active_conversation_id: String = ""
var pending_act1_night_transition: bool = false
var pending_act2_transition: bool = false
@export var act2_transition_scene: String = "res://scenes/act2_transition.tscn"
var cutscene: CanvasLayer = null
var _sora_breath_tween: Tween
var _sora_tilt: ShaderMaterial
 

func _ready() -> void:
	
	if exit_door == null:
		exit_door = get_node_or_null("ExitDoor")
 
	if maya_sprite:
		maya_sprite.frame = 16 # Dr. Maya idle facing down (Row 2 * 8)
	if dorje_sprite:
		dorje_sprite.frame = 24 # Elder Dorje idle facing down (Row 3 * 8)
	if pemba_sprite:
		pemba_sprite.frame = 32 # Pemba idle facing down (Row 4 * 8)
 
	if player and "rory_row" in GameState:
		if "facing_col" in player:
			player.facing_col = 2 # Face Up into the clinic
		if "facing_offset" in player:
			player.facing_offset = 2 # Face Up into the clinic
		var p_sprite: Sprite2D = player.get_node_or_null("Sprite2D")
		if p_sprite == null:
			p_sprite = player.get_node_or_null("PlayerSprite")
		if p_sprite:
			p_sprite.frame = (GameState.rory_row * 8) + 2
 
	_update_clinic_crew_state()
	_update_sora_on_bed()
 
	if exit_door:
		exit_door.body_entered.connect(_on_exit_door_body_entered)
 
	if maya_npc:
		maya_npc.input_event.connect(_on_maya_input_event)
	if dorje_npc:
		dorje_npc.input_event.connect(_on_dorje_input_event)
	if pemba_npc:
		pemba_npc.input_event.connect(_on_pemba_input_event)
 
	if dialogue_box:
		if dialogue_box.has_signal("event_triggered"):
			dialogue_box.event_triggered.connect(_on_dialogue_event)
		if dialogue_box.has_signal("dialogue_finished"):
			dialogue_box.dialogue_finished.connect(_on_dialogue_finished)
 
	if _should_play_planting_cutscene():
		call_deferred("_start_planting_cutscene")
	elif _is_debate_time():
		_debate_active = true
		_stage_debate()
		call_deferred("_start_debate")
 
 
func _update_clinic_crew_state() -> void:
	# Who is in the clinic comes from GameState.where_is(), shared by every scene.
	_set_npc_present(maya_npc, GameState.is_here("maya", "clinic"))
	_set_npc_present(dorje_npc, GameState.is_here("dorje", "clinic"))
	_set_npc_present(pemba_npc, GameState.is_here("pemba", "clinic"))
 
func _set_npc_present(npc: Area2D, present: bool) -> void:
	if npc == null:
		return
	npc.visible = present
	npc.input_pickable = present
	var col := npc.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col:
		col.disabled = not present
 
 
func _is_pemba_reporting() -> bool:
	var kanchen_saved := "kanchen_rescued" in GameState and bool(GameState.kanchen_rescued)
	var tainted_found := "tainted_bait_collected" in GameState and bool(GameState.tainted_bait_collected)
	return kanchen_saved and not tainted_found
 
func _is_pemba_in_clinic() -> bool:
	var kanchen_saved := "kanchen_rescued" in GameState and bool(GameState.kanchen_rescued)
	var sora_done := "sora_healed" in GameState and bool(GameState.sora_healed)
	return kanchen_saved and not sora_done
 
func _should_play_planting_cutscene() -> bool:
	var cutscene_done := "act2_planting_cutscene_done" in GameState and bool(GameState.act2_planting_cutscene_done)
	return _is_pemba_reporting() and not cutscene_done
 
 
func _start_planting_cutscene() -> void:
	MusicManager.play("syndicate")
	_set_player_frozen(true)
	cutscene = PLANTING_CUTSCENE.new()
	add_child(cutscene)
	if dialogue_box:
		dialogue_box.layer = 10 # Dialogue draws over the cutscene
	if item_toast:
		item_toast.layer = 11
	await cutscene.play()
	if not is_inside_tree():
		return
	_play_formatted_dialogue("act2_ridge_planting_cutscene")
 
 
func _finish_planting_cutscene() -> void:
	if "act2_planting_cutscene_done" in GameState:
		GameState.act2_planting_cutscene_done = true
	# Pemba stays for his report ("You need to see this"); next visit he's in Ranger HQ (9.5).
	if cutscene:
		await cutscene.finish()
		cutscene.queue_free()
		cutscene = null
	if not is_inside_tree():
		return
	_play_formatted_dialogue("act2_clinic_pemba_bait_report")
	MusicManager.play("indoors")
	
func _is_crew_in_clinic() -> bool:
	var act1_done := "act1_complete" in GameState and bool(GameState.act1_complete)
	var syndicate_seen := "act2_foothills_cutscene_done" in GameState and bool(GameState.act2_foothills_cutscene_done)
	var debrief_done := "act2_clinic_debrief_done" in GameState and bool(GameState.act2_clinic_debrief_done)
	var kanchen_saved := "kanchen_rescued" in GameState and bool(GameState.kanchen_rescued)
	return act1_done and syndicate_seen and not debrief_done and not kanchen_saved
 
func _resolve_night_transition_scene() -> String:
	if ResourceLoader.exists(night_transition_scene):
		return night_transition_scene
	if ResourceLoader.exists("res://scenes/act_transistion_night.tscn"):
		return "res://scenes/act_transistion_night.tscn"
	return "res://scenes/sanctuary.tscn"
 
 
func _on_exit_door_body_entered(body: Node) -> void:
	if _debate_active:
		return # Never leave mid-debate
	if is_exiting or (dialogue_box and dialogue_box.is_active):
		return
	if body != player and body.name != "Player":
		return
	is_exiting = true
	if "next_spawn_pos" in GameState:
		GameState.next_spawn_pos = sanctuary_exit_pos
	if "next_facing_offset" in GameState:
		GameState.next_facing_offset = 0 # Face Down away from the Clinic door
	if not is_inside_tree():
		return

	var sora_done: bool = "sora_healed" in GameState and bool(GameState.sora_healed)
	var act3_seen: bool = "act3_intro_seen" in GameState and bool(GameState.act3_intro_seen)
	# Once Chomolung is rescued, Act III is well underway: never replay the Act II -> III intro.
	var act3_underway: bool = "chomolung_rescued" in GameState and bool(GameState.chomolung_rescued)
	if act3_underway and not act3_seen:
		GameState.act3_intro_seen = true
		act3_seen = true

	# After the debate it's evening: the fax in Ranger HQ, goodnight to Chomolung, Night 7
	# (sanctuary_hub.gd), so leaving the Clinic just goes back outside (the last branch).
	# Night 3: after the debrief Rory writes Day 3 in bed and wakes in her room (HQ next).
	if bool(GameState.act2_clinic_debrief_done) and not bool(GameState.hq_footage_checked) \
			and not bool(GameState.kanchen_rescued) \
			and GameState.send_to_bed(["day3_night"], "", "Morning! Check the night-vision monitor in Ranger HQ."):
		return
	if pending_act1_night_transition:
		pending_act1_night_transition = false
		if not GameState.nights_written.has("day2_night"):
			# Night 2: Rory writes in bed (crossing out the 0), then the Act I night caption.
			GameState.logbook_night = {"entry": "day2_night", "next": _resolve_night_transition_scene()}
			ScreenManager.go("res://scenes/sanctuary_dorm.tscn")
		else:
			ScreenManager.go(_resolve_night_transition_scene())
	elif sora_done and not act3_seen and not bool(GameState.pens_talk_done):
		# Pemba at the pens first; Night 5 and the Act II caption follow (sanctuary_hub.gd).
		ScreenManager.go("res://scenes/sanctuary.tscn")
	elif sora_done and not act3_seen:
		if ResourceLoader.exists(act2_transition_scene):
			GameState.act3_intro_seen = true
			ScreenManager.go(act2_transition_scene)
		else:
			push_warning("Act II transition scene not found at " + act2_transition_scene)
			ScreenManager.go("res://scenes/sanctuary.tscn")
	else:
		ScreenManager.go("res://scenes/sanctuary.tscn")

func _on_maya_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_exiting or (dialogue_box and dialogue_box.is_active):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if player and maya_npc and player.global_position.distance_to(maya_npc.global_position) <= 48.0:
			_face_npc_toward_player(maya_npc, maya_sprite, 2)
			_play_formatted_dialogue(_get_current_maya_assignment_id())
 
 
func _on_dorje_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_exiting or not _is_crew_in_clinic() or (dialogue_box and dialogue_box.is_active):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if player and dorje_npc and player.global_position.distance_to(dorje_npc.global_position) <= 48.0:
			_face_npc_toward_player(dorje_npc, dorje_sprite, 3)
			_play_formatted_dialogue(_get_clinic_crew_debrief_id())
 
 
func _on_pemba_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if is_exiting or not (pemba_npc and pemba_npc.visible) or (dialogue_box and dialogue_box.is_active):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if player and pemba_npc and player.global_position.distance_to(pemba_npc.global_position) <= 48.0:
			_face_npc_toward_player(pemba_npc, pemba_sprite, 4)
			if _is_pemba_reporting():
				_play_formatted_dialogue("act2_pemba_find_sora")
			elif _is_pemba_in_clinic():
				_play_formatted_dialogue("act2_pemba_kathmandu")
			else:
				_play_formatted_dialogue(_get_clinic_crew_debrief_id())
 
 
func _play_formatted_dialogue(quest_id: String) -> void:
	if not dialogue_box:
		return
	if quest_id == "act2_clinic_debrief" and not bool(GameState.snares_removed):
		# 5.5: the debrief waits until all six foothills snares are cut.
		if item_toast:
			item_toast.show_item("Cut all six snares in the Pine Foothills first.", 3, 2.6)
		return
	var raw_lines: Array = DialogueLoader.get_conversation(quest_id)
	if raw_lines.is_empty():
		return
 
	active_conversation_id = quest_id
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
	if cutscene and active_conversation_id == "act2_ridge_planting_cutscene":
		cutscene.handle_event(event_name)
		return
	match event_name:
		"give_rope": # 7.5: Pemba's rope for the carrier sled
			if not GameState.has_item("rope"):
				GameState.add_item("rope", 1)
			if item_toast:
				item_toast.show_item("Got Rope!", 4, 2.4, GameState.get_item_icon("rope"))
		"gear_packed": # 13.6: packed for Glacier Pass with Dr. Maya
			GameState.gear_packed_with_maya = true
			GameState.check_glacier_prep()
		"start_assignment_1":
			if "maya_clinic_intro_done" in GameState:
				GameState.maya_clinic_intro_done = true
		"complete_act1":
			if "act1_complete" in GameState:
				GameState.act1_complete = true
			pending_act1_night_transition = true
			_update_clinic_crew_state()
		"give_thermal_goggles":
			if "act2_clinic_debrief_done" in GameState:
				GameState.act2_clinic_debrief_done = true
			if "has_thermal_goggles" in GameState and not bool(GameState.has_thermal_goggles):
				if GameState.has_method("add_item"):
					GameState.add_item("thermal_goggles", 1)
				else:
					GameState.has_thermal_goggles = true
				if item_toast:
					item_toast.show_item("Got Thermal Goggles!", 7, 2.6)
		"step_maya":
			_debate_step(maya_npc)
		"step_pemba":
			_debate_step(pemba_npc)
		"step_dorje":
			_debate_step(dorje_npc)
		"debate_done":
			if "act3_debate_done" in GameState:
				GameState.act3_debate_done = true
		"unlock_kathmandu_jeep":
			if "kathmandu_unlocked" in GameState:
				GameState.kathmandu_unlocked = true
		"heal_sora":
			var newly_healed: bool = not ("sora_healed" in GameState and bool(GameState.sora_healed))
			if "sora_rescued" in GameState:
				GameState.sora_rescued = true
			if "sora_healed" in GameState:
				GameState.sora_healed = true
			if GameState.has_item("sora_antidote"):
				GameState.remove_item("sora_antidote", 1)
			_sora_wakes_up()
			if newly_healed:
				pending_act2_transition = true
				if item_toast:
					item_toast.show_item("Sora is healed!", 3, 2.6)
 
 
func _on_dialogue_finished() -> void:
	if active_conversation_id == "act2_ridge_planting_cutscene":
		active_conversation_id = ""
		_finish_planting_cutscene()
		return
	if maya_sprite:
		maya_sprite.frame = 16
	if active_conversation_id == "act1_intro_maya" and "maya_clinic_intro_done" in GameState:
		GameState.maya_clinic_intro_done = true
	elif active_conversation_id == "clinic_maya_act1_complete":
		if "act1_complete" in GameState:
			GameState.act1_complete = true
		pending_act1_night_transition = true
		_update_clinic_crew_state()
	elif active_conversation_id == "act2_maya_kathmandu_brief":
		if item_toast:
			item_toast.show_item("Hurry to the Jeep outside the Clinic!", 3, 2.8)
	elif active_conversation_id == "act2_maya_sora_healed":
		_sora_leaves_bed()
	elif active_conversation_id == "act3_clinic_debate":
		if "act3_debate_done" in GameState:
			GameState.act3_debate_done = true
		_debate_active = false
		_crew_heads_to_gate()
	active_conversation_id = ""
	_set_player_frozen(false)
 
 
func _face_npc_toward_player(npc: Area2D, spr: Sprite2D, sheet_row: int) -> void:
	if not spr or not player or not npc:
		return
	var base := sheet_row * 8
	if player.global_position.x < npc.global_position.x - 4.0:
		spr.frame = base + 4 # Face Left
	elif player.global_position.x > npc.global_position.x + 4.0:
		spr.frame = base + 6 # Face Right
	else:
		spr.frame = base + 0 # Face Down
 
 
func _get_current_maya_assignment_id() -> String:
	var intro_done := "maya_clinic_intro_done" in GameState and bool(GameState.maya_clinic_intro_done)
	var snowdrop_saved := "snowdrop_rescued" in GameState and bool(GameState.snowdrop_rescued)
	var act1_done := "act1_complete" in GameState and bool(GameState.act1_complete)
	var syndicate_seen := "act2_foothills_cutscene_done" in GameState and bool(GameState.act2_foothills_cutscene_done)
	var has_goggles := "has_thermal_goggles" in GameState and bool(GameState.has_thermal_goggles)
	var kanchen_saved := "kanchen_rescued" in GameState and bool(GameState.kanchen_rescued)
	var tainted_found := "tainted_bait_collected" in GameState and bool(GameState.tainted_bait_collected)
	var has_antidote := GameState.has_item("sora_antidote") if GameState.has_method("has_item") else false
	var sora_saved := "sora_rescued" in GameState and bool(GameState.sora_rescued)
 
	if not intro_done:
		return "act1_intro_maya"
 
	if snowdrop_saved and not act1_done:
		return "clinic_maya_act1_complete"
 
	# Act III
	var chomolung_saved := "chomolung_rescued" in GameState and bool(GameState.chomolung_rescued)
	var debated := "act3_debate_done" in GameState and bool(GameState.act3_debate_done)
	if chomolung_saved:
		return "act3_maya_release_reminder" if debated else "act3_clinic_debate"
	# 13.6: Dr. Maya checks Rory's pack before Glacier Pass.
	if bool(GameState.sora_healed) and not bool(GameState.gear_packed_with_maya) \
			and not bool(GameState.act3_bakhra_cutscene_done):
		return "act3_pack_gear"
	if sora_saved and act1_done and "act3_intro_seen" in GameState and bool(GameState.act3_intro_seen):
		return "act3_maya_pass_reminder"

	if sora_saved and act1_done:
		return "act2_maya_sora_healed"
	if tainted_found and not has_antidote:
		return "act2_maya_kathmandu_brief"
	if kanchen_saved and not tainted_found:
		return "act2_maya_find_sora"
	if tainted_found and has_antidote:
		return "act2_maya_sora_healed"
 
	if act1_done and syndicate_seen and not kanchen_saved:
		if has_goggles:
			return "act2_check_hq_footage"
		return "act2_clinic_debrief"
 
	if act1_done:
		return "clinic_maya_act2_brief"
 
	return "clinic_maya_act1_brief"
 
 
# --- Sora on the Clinic bed (from bagging the tainted bait until she's healed) ---
 
func _update_sora_on_bed() -> void:
	if sora_leopard == null:
		return
	var bagged: bool = "tainted_bait_collected" in GameState and bool(GameState.tainted_bait_collected)
	var healed: bool = "sora_healed" in GameState and bool(GameState.sora_healed)
	var sick := bagged and not healed
	sora_leopard.visible = sick
	sora_leopard.input_pickable = false # Decoration only, so she never blocks taps on Maya or Pemba
	if sick:
		_pose_sora_sick()
 
 
func _pose_sora_sick() -> void:
	if sora_sprite == null:
		return
	var f: int = sora_row * 8 # Facing down, lying back on the bed
	if f < sora_sprite.hframes * sora_sprite.vframes:
		sora_sprite.frame = f
	sora_sprite.rotation_degrees = 0.0
	# Tilt her back onto the bed: head toward the wall, body toward the viewer.
	var shader := Shader.new()
	shader.code = TILT_SHADER_CODE
	_sora_tilt = ShaderMaterial.new()
	_sora_tilt.shader = shader
	_sora_tilt.set_shader_parameter("top_width", sora_tilt_top_width)
	_sora_tilt.set_shader_parameter("height", sora_tilt_height)
	sora_sprite.material = _sora_tilt
	sora_sprite.modulate = Color(0.82, 0.84, 0.95) # Pale and unwell
	# Slow, shallow breathing
	if _sora_breath_tween:
		_sora_breath_tween.kill()
	var base_x := sora_sprite.scale.x
	_sora_breath_tween = create_tween().set_loops()
	_sora_breath_tween.tween_property(sora_sprite, "scale:x", base_x * 1.06, 1.2).set_trans(Tween.TRANS_SINE)
	_sora_breath_tween.tween_property(sora_sprite, "scale:x", base_x, 1.2).set_trans(Tween.TRANS_SINE)
 
 
func _sora_wakes_up() -> void:
	if sora_leopard == null or sora_sprite == null or not sora_leopard.visible:
		return
	if _sora_breath_tween:
		_sora_breath_tween.kill()
	var f: int = sora_row * 8 # Facing down
	var base_y := sora_sprite.position.y
	var t := create_tween()
	t.set_parallel(true)
	# She sits up: the tilt eases back to upright while her colour returns.
	if _sora_tilt:
		t.tween_method(func(v: float) -> void:
			_sora_tilt.set_shader_parameter("top_width", v), sora_tilt_top_width, 1.0, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_method(func(v: float) -> void:
			_sora_tilt.set_shader_parameter("height", v), sora_tilt_height, 1.0, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(sora_sprite, "modulate", Color.WHITE, 0.8)
	t.set_parallel(false)
	t.tween_callback(func():
		sora_sprite.material = null
		if f < sora_sprite.hframes * sora_sprite.vframes:
			sora_sprite.frame = f)
	t.tween_property(sora_sprite, "position:y", base_y - 4.0, 0.12) # little hop
	t.tween_property(sora_sprite, "position:y", base_y, 0.12)
 
 
func _sora_leaves_bed() -> void:
	if sora_leopard == null or not sora_leopard.visible:
		return
	var t := create_tween()
	t.tween_property(sora_leopard, "modulate:a", 0.0, 0.8)
	t.tween_callback(func(): sora_leopard.visible = false)
 
 
func _get_clinic_crew_debrief_id() -> String:
	if "has_thermal_goggles" in GameState and bool(GameState.has_thermal_goggles):
		return "act2_check_hq_footage"
	return "act2_clinic_debrief"


# --- Act III: the debate over Chomolung's future (Rory stays where he walked in) ---

func _is_debate_time() -> bool:
	var rescued: bool = "chomolung_rescued" in GameState and bool(GameState.chomolung_rescued)
	var debated: bool = "act3_debate_done" in GameState and bool(GameState.act3_debate_done)
	var visited: bool = "chomolung_pen_visited" in GameState and bool(GameState.chomolung_pen_visited)
	return rescued and visited and not debated


func _stage_debate() -> void:
	# Pemba and Dorje join Maya in the middle of the Clinic.
	_set_npc_present(pemba_npc, true)
	_set_npc_present(dorje_npc, true)
	var center := Vector2.ZERO
	if debate_center:
		center = debate_center.global_position
	elif maya_npc:
		center = maya_npc.global_position + Vector2(0, 24)
	if maya_npc:
		maya_npc.global_position = center + debate_maya_offset
	if maya_sprite:
		maya_sprite.frame = 16 # Facing down
	if pemba_npc:
		pemba_npc.global_position = center + debate_pemba_offset
	if pemba_sprite:
		pemba_sprite.frame = (4 * 8) + 6 # Facing right, toward Maya
	if dorje_npc:
		dorje_npc.global_position = center + debate_dorje_offset
	if dorje_sprite:
		dorje_sprite.frame = (3 * 8) + 4 # Facing left, toward Maya


func _start_debate() -> void:
	MusicManager.play("debate")
	_set_player_frozen(true)
	await get_tree().create_timer(0.4).timeout
	if not is_inside_tree():
		return
	_play_formatted_dialogue("act3_clinic_debate")
	if active_conversation_id != "act3_clinic_debate":
		# Dialogue missing from dialogue.json: don't leave the player stuck.
		push_warning("act3_clinic_debate not found in dialogue.json")
		_debate_active = false
		_set_player_frozen(false)


## The speaker leans in toward the middle of the group, then settles back.
func _debate_step(npc: Area2D) -> void:
	if npc == null:
		return
	var home := npc.global_position
	var toward := Vector2(0, 3)
	if debate_center:
		toward = (debate_center.global_position - home).normalized() * 3.0
	var t := create_tween()
	t.tween_property(npc, "global_position", home + toward, 0.15)
	t.tween_property(npc, "global_position", home, 0.2)


func _crew_heads_to_gate() -> void:
	for npc in [pemba_npc, dorje_npc, maya_npc]: # Maya goes too: she meets Rory at the gate
		if npc == null or not npc.visible:
			continue
		var t := create_tween()
		t.tween_property(npc, "modulate:a", 0.0, 0.8)
		t.tween_callback(_set_npc_present.bind(npc, false))
		t.tween_callback(func(): npc.modulate.a = 1.0)
	if item_toast:
		item_toast.show_item("Meet everyone at the Sanctuary's north gate!", 3, 3.0)
