extends CanvasLayer
 
@onready var panel: PanelContainer = $PanelContainer
@onready var assignment_label: Label = $PanelContainer/VBoxContainer/Content/AssignmentsPage/AssignmentCard/ScrollContainer/AssignmentLabel
@onready var status_label: Label = $PanelContainer/VBoxContainer/Content/WildlifePage/WildlifeCard/ScrollContainer/StatusLabel
@onready var save_button: Button = $PanelContainer/VBoxContainer/SaveButton
@onready var close_button: Button = $PanelContainer/VBoxContainer/CloseButton
@onready var logbook_button: TextureButton = $LogbookButton
 
# Summit camp task counts (match the Cage and Snare nodes in summit_camp.tscn)
const CAMP_CAGE_COUNT := 2
const CAMP_SNARE_COUNT := 2
 
 
func _ready() -> void:
	panel.visible = false
 
	assignment_label.add_theme_color_override("font_color", Color("#39382F"))
	assignment_label.add_theme_font_size_override("font_size", 7)
	assignment_label.add_theme_constant_override("line_spacing", 0)
	assignment_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 
	status_label.add_theme_color_override("font_color", Color("#39382F"))
	status_label.add_theme_font_size_override("font_size", 7)
	status_label.add_theme_constant_override("line_spacing", 0)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 
	_refresh_button_visibility()
 
	if logbook_button:
		logbook_button.pressed.connect(_toggle_logbook)
	if save_button:
		save_button.pressed.connect(_on_save_pressed)
	if close_button:
		close_button.pressed.connect(close_logbook)
 
 
func _toggle_logbook() -> void:
	if panel.visible:
		close_logbook()
	else:
		open_logbook()
 
 
func _refresh_button_visibility() -> void:
	if logbook_button and "has_field_logbook" in GameState:
		logbook_button.visible = GameState.has_field_logbook
 
 
func open_logbook() -> void:
	_refresh_button_visibility()
	_refresh_assignments()
	_refresh_wildlife_records()
 
	panel.visible = true
 
	if panel.has_method("_show_assignments"):
		panel.call("_show_assignments")
 
 
func close_logbook() -> void:
	panel.visible = false
 
 
func _refresh_assignments() -> void:
	var text: String = "CURRENT OBJECTIVE\n" + _get_current_assignment()
	text += "\n\nQUEST CHECKLIST\n" + _get_quest_checklist()
	text += "\n\nCATS SAVED\n"
	text += "Snowdrop: " + _get_rescue_status("snowdrop_rescued") + "\n"
	text += "Kanchen: " + _get_rescue_status("kanchen_rescued") + "\n"
	text += "Sora: " + _get_sora_status() + "\n"
	text += "Chomolung: " + _get_rescue_status("chomolung_rescued")
	assignment_label.text = text
 
 
func _refresh_wildlife_records() -> void:
	var records: String = "GEAR\n\n"
	var owned: Array[Dictionary] = GameState.get_owned_items()
	if owned.is_empty():
		records += "- None yet"
	else:
		for item: Dictionary in owned:
			var item_name: String = str(item.get("name", ""))
			var qty: int = int(item.get("count", 0))
			if qty > 1:
				records += "- %s (x%d)\n" % [item_name, qty]
			else:
				records += "- %s\n" % item_name
 
	status_label.text = records.strip_edges()
 
 
func _get_rescue_status(flag: String) -> String:
	if _is_flag_set("leopards_released"):
		return "Released"
	if _is_flag_set(flag):
		return "Caught"
	return "Not Caught"
 
 
func _get_sora_status() -> String:
	if _is_flag_set("leopards_released"):
		return "Released"
	if _is_flag_set("sora_healed") or _is_flag_set("sora_rescued"):
		return "Healed"
	if _is_flag_set("tainted_bait_collected"):
		return "Sick (Needs Serum)"
	return "Not Caught"
 
 
func _is_flag_set(flag: String) -> bool:
	return flag in GameState and bool(GameState.get(flag))
 
 
func _check_mark(done: bool) -> String:
	return "[x]" if done else "[ ]"
 
 
func _on_save_pressed() -> void:
	var current: Node = get_tree().current_scene
	if current and current.has_method("save_game_with_toast"):
		current.call("save_game_with_toast", "Game saved!", 3, 2.5)
		_refresh_assignments()
		_refresh_wildlife_records()
		return
 
	var scene_path: String = current.scene_file_path if current else ""
	var player_pos: Vector2 = Vector2.ZERO
	var player: Node = get_tree().get_first_node_in_group("player")
	if player == null and current:
		player = current.get_node_or_null("WorldObjects/Player")
	if player == null and current:
		player = current.find_child("Player", true, false)
	if player and player is Node2D:
		player_pos = (player as Node2D).global_position
 
	if GameState.save_game(scene_path, player_pos):
		var toast: Node = get_node_or_null("ItemToast")
		if toast == null and current:
			toast = current.get_node_or_null("ItemToast")
		if toast and toast.has_method("show_item"):
			toast.show_item("Game saved!", 3, 2.5)
		_refresh_assignments()
		_refresh_wildlife_records()
 
 
func _get_current_assignment() -> String:
	# --- ACT I: THE FOOTHILLS ---
	if not _is_flag_set("maya_clinic_intro_done"):
		return "Meet Dr. Maya inside the Sanctuary Clinic"
 
	var met_pemba: bool = _is_flag_set("met_pemba_greeting")
	var met_nima: bool = _is_flag_set("met_nima_greeting")
	var met_dorje: bool = _is_flag_set("met_dorje_greeting")
 
	if not (met_pemba and met_nima and met_dorje):
		var lines: String = "Introduce yourself to the crew:\n"
		lines += ("- Pemba (Done)\n" if met_pemba else "- Pemba\n")
		lines += ("- Nima (Done)\n" if met_nima else "- Nima\n")
		lines += ("- Elder Dorje (Done)\n" if met_dorje else "- Elder Dorje\n")
		lines += "Then head north to Pine Foothills."
		return lines.strip_edges()
 
	if not _is_flag_set("snowdrop_rescued"):
		return "Check camera -> Disarm snare -> Bait & rescue Snowdrop"
 
	if not _is_flag_set("act1_complete"):
		return "Return to Sanctuary -> Check on Snowdrop with Dr. Maya"
 
	# --- ACT II: RHODODENDRON RIDGE & KATHMANDU ---
	if not _is_flag_set("act2_foothills_cutscene_done"):
		return "Patrol Pine Foothills -> Intercept Frost Syndicate scouts"
 
	if not _is_flag_set("has_thermal_goggles"):
		return "Debrief with Dr. Maya, Dorje & Pemba in the Clinic"
 
	if not _is_flag_set("hq_footage_checked") and not _is_flag_set("kanchen_rescued"):
		return "Check night-vision monitor in Ranger HQ"
 
	if not _is_flag_set("kanchen_rescued"):
		return "Use Thermal Goggles on Rhododendron Ridge -> Rescue Kanchen"
	
	if not _is_flag_set("act2_planting_cutscene_done") and not _is_flag_set("tainted_bait_collected"):
		return "Dr. Maya radioed: Return to the Clinic immediately!"
	
	if not _is_flag_set("tainted_bait_collected") and not _is_flag_set("sora_healed"):
		return "Search upper Ridge -> Find Sora & bag tainted bait sample"
		
	if not _is_flag_set("kathmandu_unlocked") and not _is_flag_set("sora_healed"):
		return "Bring Sora & bait sample to Dr. Maya in the Clinic"
 
	if not GameState.has_item("sora_antidote") and not _is_flag_set("sora_healed"):
		return "Take Jeep to Kathmandu -> Get Antitoxin from Dr. Tenzin"
 
	if not _is_flag_set("sora_healed"):
		return "Return Antitoxin Serum to Dr. Maya to heal Sora"
 
	# --- ACT III: GLACIER PASS & FINALE ---
	if not _is_flag_set("act3_bakhra_cutscene_done") and not _is_flag_set("summit_camp_cleared"):
		return "Head north from Rhododendron Ridge -> Climb Glacier Pass"
 
	if not _is_flag_set("summit_camp_cleared"):
		return _get_camp_objective()
 
	if not _is_flag_set("chomolung_rescued"):
		return "Blizzard on Glacier Pass! Thermal Goggles on -> Bait Chomolung & hide behind the boulder"
 
	if not _is_flag_set("act3_debate_done"):
		return "Bring Chomolung back -> Meet Dr. Maya, Pemba & Dorje in the Clinic"
 
	if not _is_flag_set("leopards_released"):
		return "Head to the Sanctuary's north gate -> Release all 4 leopards"
 
	return "Semester Complete! All 4 snow leopards free."
 
 
func _camp_done(key: String) -> bool:
	if not ("summit_camp_progress" in GameState):
		return false
	return bool(GameState.summit_camp_progress.get(key, false))
 
 
func _camp_count(prefix: String) -> int:
	if not ("summit_camp_progress" in GameState):
		return 0
	var n := 0
	for key in GameState.summit_camp_progress.keys():
		if str(key).begins_with(prefix) and bool(GameState.summit_camp_progress[key]):
			n += 1
	return n
 
 
func _get_camp_objective() -> String:
	var cages := _camp_count("Cage")
	var snares := _camp_count("Snare")
	var lines := "Shut down the Frost Syndicate camp:\n"
	lines += "%s Take the ledger & cage keys\n" % _check_mark(_camp_done("ledger"))
	lines += "%s Grab the radio log\n" % _check_mark(_camp_done("radio"))
	lines += "%s Switch off the generator\n" % _check_mark(_camp_done("generator"))
	lines += "%s Open the cages (%d/%d)\n" % [_check_mark(cages >= CAMP_CAGE_COUNT), cages, CAMP_CAGE_COUNT]
	lines += "%s Disarm the snares (%d/%d)" % [_check_mark(snares >= CAMP_SNARE_COUNT), snares, CAMP_SNARE_COUNT]
	return lines
 
 
func _get_quest_checklist() -> String:
	var met_crew: bool = _is_flag_set("met_pemba_greeting") and _is_flag_set("met_nima_greeting") and _is_flag_set("met_dorje_greeting")
	var items: PackedStringArray = [
		"ACT I — FOOTHILLS",
		"%s Clinic intro with Dr. Maya" % _check_mark(_is_flag_set("maya_clinic_intro_done")),
		"%s Meet Pemba, Nima & Dorje" % _check_mark(met_crew),
		"%s Inspect Pine Foothills camera" % _check_mark(_is_flag_set("foothills_camera_checked")),
		"%s Disarm snare & rescue Snowdrop" % _check_mark(_is_flag_set("snowdrop_rescued")),
		"%s Act I Clinic wrap-up" % _check_mark(_is_flag_set("act1_complete")),
		"",
		"ACT II — RIDGE & KATHMANDU",
		"%s Foothills Vex/Lina/Pemba scene" % _check_mark(_is_flag_set("act2_foothills_cutscene_done")),
		"%s Clinic debrief & Thermal Goggles" % _check_mark(_is_flag_set("has_thermal_goggles")),
		"%s Ranger HQ night-vision footage" % _check_mark(_is_flag_set("hq_footage_checked")),
		"%s Rescue Kanchen on Ridge" % _check_mark(_is_flag_set("kanchen_rescued")),
		"%s Return to Clinic: Syndicate on the Ridge" % _check_mark(_is_flag_set("act2_planting_cutscene_done") or _is_flag_set("tainted_bait_collected")),
		"%s Find sick Sora & tainted bait" % _check_mark(_is_flag_set("tainted_bait_collected")),
		"%s Maya calls Dr. Tenzin (Jeep)" % _check_mark(_is_flag_set("kathmandu_unlocked")),
		"%s Get Antitoxin in Kathmandu" % _check_mark(GameState.has_item("sora_antidote") or _is_flag_set("sora_healed")),
		"%s Heal Sora at Clinic" % _check_mark(_is_flag_set("sora_healed")),
		"",
		"ACT III — GLACIER PASS",
		"%s Climb Glacier Pass" % _check_mark(_is_flag_set("act3_bakhra_cutscene_done") or _is_flag_set("summit_camp_cleared")),
		"%s Clear Summit poacher camp" % _check_mark(_is_flag_set("summit_camp_cleared")),
		"%s Rescue Chomolung in blizzard" % _check_mark(_is_flag_set("chomolung_rescued")),
		"%s Clinic: decide Chomolung's future" % _check_mark(_is_flag_set("act3_debate_done") or _is_flag_set("leopards_released")),
		"%s Finale: Release all 4 leopards" % _check_mark(_is_flag_set("leopards_released"))
	]
	return "\n".join(items)
 
