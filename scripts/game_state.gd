extends Node

signal inventory_changed(item_id: String, new_count: int)

## The old single save. Moved into slot 1 the first time the game runs with save slots.
const SAVE_PATH := "user://save_game.json"
const SLOT_COUNT := 3
## The save slot New Game, Load Game, autosave and the logbook's Save use (1 to 3).
## Picked in Settings and remembered in settings.cfg.
var current_slot: int = 1

## Friendly names for the save slot list in Settings.
const PLACE_NAMES := {
	"res://scenes/sanctuary.tscn": "Sanctuary",
	"res://scenes/clinic_inside.tscn": "Clinic",
	"res://scenes/ranger_inside.tscn": "Ranger HQ",
	"res://scenes/shed_inside.tscn": "Shed",
	"res://scenes/sanctuary_dorm.tscn": "Dorm",
	"res://scenes/foothills.tscn": "Pine Foothills",
	"res://scenes/ridge.tscn": "Rhododendron Ridge",
	"res://scenes/glacier_pass.tscn": "Glacier Pass",
	"res://scenes/summit_camp.tscn": "Summit Camp",
	"res://scenes/kathmandu_plaza.tscn": "Kathmandu",
	"res://scenes/pharmacy_inside.tscn": "Pharmacy",
}

# Central item metadata (icon_frame matches props_sheet.png: Hframes=4, Vframes=2)
const ITEM_CATALOG := {
	"field_logbook": {
		"name": "Field Logbook",
		"category": "key",
		"icon_frame": 3,
		"description": "Tracks assignments, wildlife sightings, and saves progress."
	},
	"alpine_bait": {
		"name": "Alpine Bait",
		"category": "consumable",
		"icon_frame": 5,
		"description": "Scented pouch that lures shy snow leopards out of cover."
	},
	"rope": {
		"name": "Rope",
		"category": "tool",
		"icon_frame": 4,
		"icon_path": "res://assets/sprites/rope.png",
		"description": "Strong rope from Pemba. Pulls the carrier sled and ties gear down on steep trails."
	},
	"wire_cutters": {
		"name": "Wire Cutters",
		"category": "tool",
		"icon_frame": 4,
		"icon_path": "res://assets/sprites/wirecutters.png",
		"description": "Heavy-duty cutters for disarming illegal wire snares."
	},
	"solar_camera": {
		"name": "Solar Trail Camera",
		"category": "gear",
		"icon_frame": 6,
		"description": "Replacement motion-sensor camera for mountain ridge trails."
	},
	"thermal_goggles": {
		"name": "Thermal Goggles",
		"category": "elevation_gear",
		"icon_frame": 7,
		"description": "Detects heat signatures through high-altitude blizzards."
	},
	"tainted_bait": {
		"name": "Tainted Bait Sample",
		"category": "evidence",
		"icon_frame": 5,
		"description": "Purple-stained bait laced with synthetic sedative toxin."
	},
	"sora_antidote": {
		"name": "Antitoxin Serum",
		"category": "medicine",
		"icon_frame": 3,
		"description": "Chilled Himalayan antitoxin vial from Dr. Tenzin."
	},
	"poacher_ledger": {
		"name": "Poacher Ledger",
		"category": "evidence",
		"icon_frame": 3,
		"description": "Frost Syndicate records: supply drops, payments and leopard sightings."
	},
	"cage_keys": {
		"name": "Cage Keys",
		"category": "key",
		"icon_frame": 4,
		"description": "Iron key ring for the Syndicate's cages."
	},
	"radio_log": {
		"name": "Radio Log",
		"category": "evidence",
		"icon_frame": 3,
		"description": "The Boss's orders: capture Chomolung before the storm."
	},
	"prayer_flags": {
		"name": "Prayer Flags",
		"category": "keepsake",
		"icon_frame": 2,
		"icon_path": "res://assets/sprites/prayer_flags_icon.png",
		"description": "A gift from Sabitri Didi in Kathmandu. The wind carries their blessings into the mountains."
	},
	"tea_flatbread": {
		"name": "Tea and Flatbread",
		"category": "keepsake",
		"icon_frame": 3,
		"icon_path": "res://assets/sprites/tea_flatbread_icon.png",
		"description": "From Nima, for the road. Don't rush the mountain. But don't dawdle, either."
	}
}

var rory_row: int = 0 # 0 = Boy, 1 = Girl
var player_name: String = "Rory"
var next_spawn_pos: Vector2 = Vector2.ZERO
var next_facing_offset: int = -1

# Stateful inventory: { "item_id": count }
var inventory: Dictionary = {}

# Synced convenience properties
var has_field_logbook: bool:
	get:
		return get_item_count("field_logbook") > 0
	set(value):
		set_item_count("field_logbook", 1 if value else 0)

var alpine_bait_count: int:
	get:
		return get_item_count("alpine_bait")
	set(value):
		set_item_count("alpine_bait", maxi(0, value))

var has_thermal_goggles: bool:
	get:
		return get_item_count("thermal_goggles") > 0
	set(value):
		set_item_count("thermal_goggles", 1 if value else 0)

# Act I progression flags
var maya_clinic_intro_done: bool = false
var foothills_camera_checked: bool = false
var snowdrop_rescued: bool = false
var act1_complete: bool = false

# First-time NPC greeting flags
var met_pemba_greeting: bool = false
var met_dorje_greeting: bool = false
var met_nima_greeting: bool = false

# Act II progression flags
var act2_foothills_cutscene_done: bool = false
var act2_clinic_debrief_done: bool = false
var hq_footage_checked: bool = false
var kanchen_rescued: bool = false
var act2_planting_cutscene_done: bool = false
var tainted_bait_collected: bool = false
var kathmandu_unlocked: bool = false
var sora_rescued: bool = false
var sora_healed: bool = false

# Act III progression flags
var act3_intro_seen: bool = false # Act II -> III transition screen shown
var act3_bakhra_cutscene_done: bool = false
var summit_camp_cleared: bool = false
var summit_camp_progress: Dictionary = {} # { task_key: true } for the summit camp tasks
var chomolung_rescued: bool = false
var act3_debate_done: bool = false
var leopards_released: bool = false
var vex_lina_arrested: bool = false # K9: the camp arrest played (Glacier Pass south exit)
## Set by the Glacier Pass south exit for the camp arrest: where to go afterwards. Not saved.
var camp_arrest_next: Dictionary = {}
var chomolung_pen_visited: bool = false # the night visit to Chomolung's pen (before the debate)
var release_night_shown: bool = false # the "night before the release" transition has played
var nima_snack_given: bool = false # Nima's tea and flatbread before the Kathmandu drive (D8)
var north_gate_opened: bool = false # Rory first swung the north gate open in Act I
# Flags for the assignments added from the novella (logbook.json). Saved and reset together.
const ASSIGNMENT_FLAGS := [
	"pemba_gear_collected", "snowdrop_morning_visit", "pemba_foothills_talk", "snares_removed",
	"has_carrier_sled", "hq_cam5_checked", "pens_talk_done", "trail_map_studied",
	"gear_packed_with_maya", "dorje_chomolung_heard", "glacier_prep_done",
	"ledger_sent_to_tenzin", "tenzin_fax_seen", "chomolung_goodnight", "radio_news_heard",
]
var pemba_gear_collected := false
var snowdrop_morning_visit := false
var pemba_foothills_talk := false
var snares_removed := false
var has_carrier_sled := false
var hq_cam5_checked := false
var pens_talk_done := false
var trail_map_studied := false
var gear_packed_with_maya := false
var dorje_chomolung_heard := false
var glacier_prep_done := false
var ledger_sent_to_tenzin := false
var tenzin_fax_seen := false # the pharmacy cutaway after the fax has played
## Where Rory stands outside Ranger HQ after the pharmacy cutaway (not saved).
var fax_return_pos := Vector2.ZERO
## The prologue's arrival in the Sanctuary is still to play (Jeep, Rory, Dr. Maya). Not
## saved: a save made before Dr. Maya hands over the logbook plays it again on load.
var arrival_pending := false
var chomolung_goodnight := false
var radio_news_heard := false
var snares_cut: Array = [] # 5.5: names of the Foothills snares already cut ("Snare1"...)
var nights_written: Array = [] # D12: ids of the bedtime logbook entries Rory has written
var ledger_faxed: bool = false # old saves only (the warehouse raid, now cut): read as ledger_sent_to_tenzin
var syndicate_arrested: bool = false # heard on Nima's radio at dawn (18.6)

## One-shot caption for the next night transition (title, subtitle); cleared once shown.
var night_caption: Dictionary = {}
## Request for sanctuary_dorm.tscn (Rory writing in the Field Logbook). Not saved.
var logbook_night: Dictionary = {}

## Map scenes that autosave when Rory arrives, and when the app is closed or sent to the background.
const AUTOSAVE_SCENES := [
	"res://scenes/sanctuary.tscn",
	"res://scenes/clinic_inside.tscn",
	"res://scenes/ranger_inside.tscn",
	"res://scenes/shed_inside.tscn",
	"res://scenes/sanctuary_dorm.tscn",
	"res://scenes/foothills.tscn",
	"res://scenes/ridge.tscn",
	"res://scenes/glacier_pass.tscn",
	"res://scenes/summit_camp.tscn",
	"res://scenes/kathmandu_plaza.tscn",
	"res://scenes/pharmacy_inside.tscn",
]
const AUTOSAVE_DELAY := 0.6 # seconds after arriving, so Rory is in place

func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	_start_field_checks()
	_migrate_old_save()
	GameSettings.load_settings() # volumes, text speed and save slot from user://settings.cfg
	current_slot = clampi(GameSettings.save_slot, 1, SLOT_COUNT)
	reset_to_defaults()


# --- Inventory API ---

func add_item(item_id: String, amount: int = 1) -> int:
	if amount <= 0:
		return get_item_count(item_id)
	var updated := get_item_count(item_id) + amount
	inventory[item_id] = updated
	inventory_changed.emit(item_id, updated)
	return updated


func remove_item(item_id: String, amount: int = 1) -> bool:
	if amount <= 0:
		return true
	var current := get_item_count(item_id)
	if current < amount:
		return false
	var updated := current - amount
	if updated <= 0:
		inventory.erase(item_id)
		updated = 0
	else:
		inventory[item_id] = updated
	inventory_changed.emit(item_id, updated)
	return true


func set_item_count(item_id: String, count: int) -> void:
	var clamped := maxi(0, count)
	if clamped == 0:
		inventory.erase(item_id)
	else:
		inventory[item_id] = clamped
	inventory_changed.emit(item_id, clamped)


func has_item(item_id: String, min_amount: int = 1) -> bool:
	return get_item_count(item_id) >= min_amount


func get_item_count(item_id: String) -> int:
	return int(inventory.get(item_id, 0))


func get_item_name(item_id: String) -> String:
	if ITEM_CATALOG.has(item_id):
		return str(ITEM_CATALOG[item_id].get("name", item_id))
	return item_id


## An item's icon: its own picture (icon_path) if that file exists, otherwise its
## frame on the props sheet. Use this for toasts and the logbook.
func get_item_icon(item_id: String, fallback_frame: int = 3) -> Texture2D:
	var info: Dictionary = ITEM_CATALOG.get(item_id, {})
	var path := str(info.get("icon_path", ""))
	if path != "" and ResourceLoader.exists(path):
		return load(path)
	return get_prop_icon(int(info.get("icon_frame", fallback_frame)))


func get_item_icon_frame(item_id: String) -> int:
	if ITEM_CATALOG.has(item_id):
		return int(ITEM_CATALOG[item_id].get("icon_frame", 3))
	return 3


# Tight square crops of each icon in props_sheet.png (frames 0-7), so icons fill their box
# instead of sitting small in a mostly empty 576 x 864 frame.
const PROPS_SHEET_PATH := "res://assets/sprites/props_sheet.png"
const PROP_ICON_REGIONS := [
	Rect2(70, 372, 437, 437),    # 0 plane
	Rect2(646, 365, 436, 436),   # 1 jeep
	Rect2(1300, 443, 281, 281),  # 2 letter
	Rect2(1891, 451, 265, 265),  # 3 field logbook
	Rect2(147, 1011, 297, 297),  # 4 snare / wire cutters
	Rect2(716, 1011, 297, 297),  # 5 bait pouch
	Rect2(1276, 996, 327, 327),  # 6 trail camera
	Rect2(1860, 1003, 313, 313), # 7 thermal goggles
]


## A square icon texture for a props_sheet frame (the ITEM_CATALOG icon_frame).
func get_prop_icon(frame: int) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = load(PROPS_SHEET_PATH)
	texture.region = PROP_ICON_REGIONS[clampi(frame, 0, PROP_ICON_REGIONS.size() - 1)]
	return texture


# --- Where each character is (one rule for every scene) ---

## Where a story character is right now, worked out from the story flags.
## Every scene shows a character only when this names that scene, so nobody
## appears in two places at once. Places: "sanctuary" (courtyard and north gate),
## "clinic", "ranger_hq", "foothills", "summit_camp", or "away" (not shown).
## Characters: "maya", "pemba", "dorje", "nima", "bakhra".
func where_is(who: String) -> String:
	match who:
		"maya":
			if sora_healed and not pens_talk_done and not act3_bakhra_cutscene_done and not chomolung_rescued:
				return "sanctuary" # 13.5: at the pens with Pemba
			if act3_debate_done and not leopards_released:
				return "sanctuary" # Waiting at the north gate for the release
			return "clinic"
		"pemba":
			if not act1_complete:
				return "sanctuary"
			if not act2_foothills_cutscene_done:
				# 5A: waits by Ranger HQ until Rory talks to him, then heads up for the patrol.
				return "foothills" if pemba_foothills_talk else "sanctuary"
			if not act2_clinic_debrief_done:
				return "clinic" # Debrief
			if not kanchen_rescued:
				return "ranger_hq" # Running the night-vision monitor
			if act2_planting_cutscene_done and not hq_cam5_checked and not tainted_bait_collected:
				return "ranger_hq" # 9.5: showing Rory the CAM 5 footage
			if not sora_healed:
				return "clinic" # Watching over Sora
			if not act3_bakhra_cutscene_done:
				return "sanctuary"
			if not chomolung_rescued:
				return "summit_camp" # Followed Rory up to the camp
			if not act3_debate_done:
				return "clinic" # The debate
			return "sanctuary"
		"dorje":
			if not maya_clinic_intro_done or not met_dorje_greeting:
				return "sanctuary"
			if not snowdrop_rescued:
				return "foothills" # Waiting on the trail
			if act2_foothills_cutscene_done and not act2_clinic_debrief_done:
				return "clinic" # Debrief
			if chomolung_rescued and not act3_debate_done:
				return "clinic" # The debate
			return "sanctuary"
		"nima":
			return "sanctuary"
		"bakhra":
			# Glacier Pass and the summit camp run Bakhra in their own cutscenes.
			return "sanctuary" if leopards_released else "away"
	return "away"


## True if the character should be shown in the given place.
func is_here(who: String, place: String) -> bool:
	return where_is(who) == place


func get_owned_items() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for item_id in ITEM_CATALOG.keys():
		var count := get_item_count(item_id)
		if count > 0:
			items.append({
				"id": item_id,
				"name": get_item_name(item_id),
				"count": count,
				"icon_frame": get_item_icon_frame(item_id)
			})
	return items


# --- Save / Load / Reset ---

func reset_to_defaults() -> void:
	rory_row = 0
	player_name = "Rory"
	next_spawn_pos = Vector2.ZERO
	next_facing_offset = -1
	inventory.clear()

	maya_clinic_intro_done = false
	foothills_camera_checked = false
	snowdrop_rescued = false
	act1_complete = false

	met_pemba_greeting = false
	met_dorje_greeting = false
	met_nima_greeting = false

	act2_foothills_cutscene_done = false
	act2_clinic_debrief_done = false
	hq_footage_checked = false
	kanchen_rescued = false
	act2_planting_cutscene_done = false
	tainted_bait_collected = false
	kathmandu_unlocked = false
	sora_rescued = false
	sora_healed = false

	act3_intro_seen = false
	act3_bakhra_cutscene_done = false
	summit_camp_cleared = false
	summit_camp_progress = {}
	chomolung_rescued = false
	act3_debate_done = false
	leopards_released = false
	release_night_shown = false
	ledger_faxed = false
	nima_snack_given = false
	north_gate_opened = false
	nights_written = []
	for flag in ASSIGNMENT_FLAGS:
		set(flag, false)
	snares_cut = []
	syndicate_arrested = false
	chomolung_pen_visited = false
	vex_lina_arrested = false
	camp_arrest_next = {}
	night_caption = {}
	logbook_night = {}


func clear_save(slot: int = -1) -> bool:
	var path := slot_path(slot)
	var deleted := true
	if FileAccess.file_exists(path):
		deleted = (DirAccess.remove_absolute(path) == OK)
	if slot == -1 or slot == current_slot:
		reset_to_defaults()
	return deleted


# --- Save slots ---

## The file for a slot (-1 = the current slot).
func slot_path(slot: int = -1) -> String:
	var s := current_slot if slot == -1 else slot
	return "user://save_slot_%d.json" % clampi(s, 1, SLOT_COUNT)


func has_save(slot: int = -1) -> bool:
	return FileAccess.file_exists(slot_path(slot))


func set_current_slot(slot: int) -> void:
	current_slot = clampi(slot, 1, SLOT_COUNT)
	GameSettings.save_slot = current_slot
	GameSettings.save_settings()


## A short summary of a slot for the Settings list, read straight from its file.
## { "empty": true } or { "empty": false, "name", "place", "chapter", "when" }.
func slot_info(slot: int) -> Dictionary:
	var path := slot_path(slot)
	if not FileAccess.file_exists(path):
		return {"empty": true}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"empty": true}
	var chapter := "Act I"
	if bool(parsed.get("leopards_released", false)):
		chapter = "Epilogue"
	elif bool(parsed.get("sora_healed", false)):
		chapter = "Act III"
	elif bool(parsed.get("act1_complete", false)):
		chapter = "Act II"
	var when := ""
	var stamp := int(parsed.get("saved_at", 0))
	if stamp > 0:
		var t := Time.get_datetime_dict_from_unix_time(stamp + _utc_offset_seconds())
		var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
		when = "%s %d" % [months[int(t.month) - 1], int(t.day)]
	return {
		"empty": false,
		"name": str(parsed.get("player_name", "Rory")),
		"place": str(PLACE_NAMES.get(str(parsed.get("scene_path", "")), "")),
		"chapter": chapter,
		"when": when,
	}


func _utc_offset_seconds() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


## The old single save file becomes slot 1, once.
func _migrate_old_save() -> void:
	if FileAccess.file_exists(SAVE_PATH) and not FileAccess.file_exists(slot_path(1)):
		DirAccess.rename_absolute(SAVE_PATH, slot_path(1))


func save_game(current_scene_path: String = "", player_pos: Vector2 = Vector2.ZERO) -> bool:
	var cleaned_name := player_name.strip_edges()
	if cleaned_name.is_empty():
		cleaned_name = "Rory"

	var data := {
		"rory_row": rory_row,
		"player_name": cleaned_name,
		"inventory": inventory.duplicate(true),
		"maya_clinic_intro_done": maya_clinic_intro_done,
		"foothills_camera_checked": foothills_camera_checked,
		"snowdrop_rescued": snowdrop_rescued,
		"act1_complete": act1_complete,
		"met_pemba_greeting": met_pemba_greeting,
		"met_dorje_greeting": met_dorje_greeting,
		"met_nima_greeting": met_nima_greeting,
		"act2_foothills_cutscene_done": act2_foothills_cutscene_done,
		"act2_clinic_debrief_done": act2_clinic_debrief_done,
		"hq_footage_checked": hq_footage_checked,
		"kanchen_rescued": kanchen_rescued,
		"act2_planting_cutscene_done": act2_planting_cutscene_done,
		"tainted_bait_collected": tainted_bait_collected,
		"kathmandu_unlocked": kathmandu_unlocked,
		"sora_rescued": sora_rescued,
		"sora_healed": sora_healed,
		"act3_intro_seen": act3_intro_seen,
		"act3_bakhra_cutscene_done": act3_bakhra_cutscene_done,
		"summit_camp_cleared": summit_camp_cleared,
		"summit_camp_progress": summit_camp_progress.duplicate(true),
		"chomolung_rescued": chomolung_rescued,
		"act3_debate_done": act3_debate_done,
		"leopards_released": leopards_released,
		"release_night_shown": release_night_shown,
		"ledger_faxed": ledger_faxed,
		"nima_snack_given": nima_snack_given,
		"north_gate_opened": north_gate_opened,
		"nights_written": nights_written,
		"field_entries_v1": true,
		"assignment_flags": _assignment_flags(),
		"snares_cut": snares_cut,
		"syndicate_arrested": syndicate_arrested,
		"chomolung_pen_visited": chomolung_pen_visited,
		"vex_lina_arrested": vex_lina_arrested,
		"saved_at": int(Time.get_unix_time_from_system()),
		"scene_path": current_scene_path,
		"player_x": player_pos.x,
		"player_y": player_pos.y
	}

	var file := FileAccess.open(slot_path(), FileAccess.WRITE)
	if file == null:
		push_error("Failed to open save file for writing: " + slot_path())
		return false

	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true


func load_game() -> bool:
	if not FileAccess.file_exists(slot_path()):
		return false

	var raw := FileAccess.get_file_as_string(slot_path())
	var parsed = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false

	rory_row = int(parsed.get("rory_row", 0))
	var loaded_name := str(parsed.get("player_name", "Rory")).strip_edges()
	player_name = loaded_name if not loaded_name.is_empty() else "Rory"

	inventory.clear()
	var saved_inv = parsed.get("inventory", {})
	if typeof(saved_inv) == TYPE_DICTIONARY:
		for key in saved_inv.keys():
			var qty := int(saved_inv[key])
			if qty > 0:
				inventory[str(key)] = qty
	else:
		if bool(parsed.get("has_field_logbook", false)):
			inventory["field_logbook"] = 1
		var old_bait := int(parsed.get("alpine_bait_count", 0))
		if old_bait > 0:
			inventory["alpine_bait"] = old_bait

	maya_clinic_intro_done = bool(parsed.get("maya_clinic_intro_done", false))
	foothills_camera_checked = bool(parsed.get("foothills_camera_checked", bool(parsed.get("foothills_camera_fixed", false))))
	snowdrop_rescued = bool(parsed.get("snowdrop_rescued", false))
	act1_complete = bool(parsed.get("act1_complete", false))
	met_pemba_greeting = bool(parsed.get("met_pemba_greeting", false))
	met_dorje_greeting = bool(parsed.get("met_dorje_greeting", false))
	met_nima_greeting = bool(parsed.get("met_nima_greeting", false))

	act2_foothills_cutscene_done = bool(parsed.get("act2_foothills_cutscene_done", false))
	act2_clinic_debrief_done = bool(parsed.get("act2_clinic_debrief_done", false))
	hq_footage_checked = bool(parsed.get("hq_footage_checked", false))
	kanchen_rescued = bool(parsed.get("kanchen_rescued", false))
	act2_planting_cutscene_done = bool(parsed.get("act2_planting_cutscene_done", false))
	tainted_bait_collected = bool(parsed.get("tainted_bait_collected", false))
	kathmandu_unlocked = bool(parsed.get("kathmandu_unlocked", false))
	sora_rescued = bool(parsed.get("sora_rescued", false))
	sora_healed = bool(parsed.get("sora_healed", false))

	act3_intro_seen = bool(parsed.get("act3_intro_seen", false))
	act3_bakhra_cutscene_done = bool(parsed.get("act3_bakhra_cutscene_done", false))
	summit_camp_cleared = bool(parsed.get("summit_camp_cleared", false))
	var saved_camp = parsed.get("summit_camp_progress", {})
	summit_camp_progress = saved_camp if typeof(saved_camp) == TYPE_DICTIONARY else {}
	chomolung_rescued = bool(parsed.get("chomolung_rescued", false))
	act3_debate_done = bool(parsed.get("act3_debate_done", false))
	leopards_released = bool(parsed.get("leopards_released", false))
	release_night_shown = bool(parsed.get("release_night_shown", false))
	ledger_faxed = bool(parsed.get("ledger_faxed", false))
	nima_snack_given = bool(parsed.get("nima_snack_given", false))
	north_gate_opened = bool(parsed.get("north_gate_opened", false))
	nights_written = Array(parsed.get("nights_written", []))
	var flags: Variant = parsed.get("assignment_flags", {})
	for flag in ASSIGNMENT_FLAGS:
		set(flag, bool(flags.get(flag, false)) if flags is Dictionary else false)
	snares_cut = Array(parsed.get("snares_cut", []))
	if not parsed.has("field_entries_v1"): # saved before daytime entries popped up
		for entry: Dictionary in journal_entries():
			if bool(entry.get("field", false)) and requirement_met(str(entry.get("unlock", ""))):
				mark_night_written(str(entry.get("id", "")))
	arrival_pending = not has_field_logbook and not maya_clinic_intro_done
	if snowdrop_rescued and not has_item("wire_cutters"): # saved before Gear up! existed
		add_item("wire_cutters", 1)
	if ledger_faxed: # saved before the raid was cut: the fax and cutaway are done
		ledger_sent_to_tenzin = true
		tenzin_fax_seen = true
	syndicate_arrested = bool(parsed.get("syndicate_arrested", false))
	chomolung_pen_visited = bool(parsed.get("chomolung_pen_visited", false))
	# Saves from before the camp arrest: already past it once Chomolung was home.
	vex_lina_arrested = bool(parsed.get("vex_lina_arrested", bool(parsed.get("chomolung_pen_visited", false)) \
		or bool(parsed.get("act3_debate_done", false))))

	var saved_scene: String = str(parsed.get("scene_path", ""))
	if saved_scene != "":
		var loaded_pos := Vector2(float(parsed.get("player_x", 0.0)), float(parsed.get("player_y", 0.0)))
		if loaded_pos != Vector2.ZERO:
			next_spawn_pos = loaded_pos
			next_facing_offset = 0
		else:
			next_spawn_pos = Vector2.ZERO
			next_facing_offset = -1
		get_tree().call_deferred("change_scene_to_file", saved_scene)

	return true


# --- Autosave (Q5) ---
# Saves when Rory arrives in a map scene, and when the game is closed or sent to the
# background on a phone, so closing the app never loses more than the current scene.

func _on_node_added(node: Node) -> void:
	if node.get_parent() != get_tree().root or not AUTOSAVE_SCENES.has(node.scene_file_path):
		return
	get_tree().create_timer(AUTOSAVE_DELAY).timeout.connect(autosave)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		autosave()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_android_back()


## Q6: Android's Back button. On the title screen with nothing open, it leaves the game;
## everywhere else it acts like Esc (close the open pop-up, or open/close the logbook).
## Needs Project Settings > Application > Config > Quit On Go Back switched off.
func _on_android_back() -> void:
	var scene := get_tree().current_scene
	var on_title := scene != null and scene.scene_file_path.ends_with("title_screen.tscn")
	if on_title and get_tree().get_nodes_in_group("menu_overlay").is_empty():
		get_tree().quit()
		return
	var back := InputEventAction.new()
	back.action = "ui_cancel"
	back.pressed = true
	Input.parse_input_event(back)


## Saves the current map scene and Rory's spot. Does nothing outside map scenes
## (title, prologue, cutscenes), so a save always loads somewhere Rory can walk.
func autosave() -> bool:
	var scene := get_tree().current_scene
	if scene == null or not AUTOSAVE_SCENES.has(scene.scene_file_path):
		return false
	var player: Node = get_tree().get_first_node_in_group("player")
	if player == null:
		player = scene.get_node_or_null("WorldObjects/Player")
	if player == null:
		player = scene.find_child("Player", true, false)
	var pos := (player as Node2D).global_position if player is Node2D else Vector2.ZERO
	return save_game(scene.scene_file_path, pos)


# --- D12: bedtime logbook entries (data/logbook.json "journal") ---
# An entry marked "bedtime": true is written in bed at the end of its day, in
# sanctuary_dorm.tscn. It is due once its "unlock" is met and its "id" isn't in
# nights_written. The Sanctuary shows "Time to rest" and the north gate waits until then.

const LOGBOOK_PATH := "res://data/logbook.json"
var _logbook_cache: Dictionary = {}


func _logbook() -> Dictionary:
	if _logbook_cache.is_empty():
		var f := FileAccess.open(LOGBOOK_PATH, FileAccess.READ)
		if f:
			var data: Variant = JSON.parse_string(f.get_as_text())
			if data is Dictionary:
				_logbook_cache = data
	return _logbook_cache


## data/logbook.json, read once per game (the Field Logbook uses this copy too).
func logbook_data() -> Dictionary:
	return _logbook()


func journal_entries() -> Array:
	return _logbook().get("journal", [])


## The semester day, for the top of the Field Logbook: the highest entry in
## logbook.json "days" whose "when" is met.
func current_day() -> int:
	var day := 1
	for entry: Dictionary in _logbook().get("days", []):
		if requirement_met(str(entry.get("when", ""))):
			day = maxi(day, int(entry.get("day", 1)))
	return day


## The bedtime entry Rory should write tonight, or {} if none is due.
func bedtime_entry() -> Dictionary:
	for entry: Dictionary in journal_entries():
		if not bool(entry.get("bedtime", false)):
			continue
		if nights_written.has(str(entry.get("id", ""))):
			continue
		var until := str(entry.get("until", ""))
		if until != "" and requirement_met(until):
			continue # already past that day (older saves)
		if requirement_met(str(entry.get("unlock", ""))):
			return entry
	return {}


func is_bedtime() -> bool:
	return not bedtime_entry().is_empty()


# --- D13: daytime (field) logbook entries ---
# A journal entry with "field": true is written the moment its "unlock" is met, out in the
# world: a short toast ("Field Logbook: Day 5"), then the Field Logbook opens on its Journal
# page with the new entry on top. It waits for a quiet moment: a play scene, no dialogue,
# menu or cutscene, Rory free to move, for FIELD_CALM_CHECKS checks in a row.

const FIELD_CHECK_EVERY := 0.75
const FIELD_CALM_CHECKS := 3
const FIELD_TOAST_FRAME := 3 # the logbook on the props sheet
var _field_calm := 0
var _field_busy := false


func _start_field_checks() -> void:
	var timer := Timer.new()
	timer.wait_time = FIELD_CHECK_EVERY
	timer.autostart = true
	timer.timeout.connect(_check_field_entry)
	add_child(timer)


func _field_entry_due() -> Dictionary:
	for entry: Dictionary in journal_entries():
		if bool(entry.get("field", false)) and not nights_written.has(str(entry.get("id", ""))) \
				and requirement_met(str(entry.get("unlock", ""))):
			return entry
	return {}


func _scene_is_calm(scene: Node) -> bool:
	if scene == null or get_tree().paused or not has_field_logbook:
		return false
	if not AUTOSAVE_SCENES.has(scene.scene_file_path) or scene.scene_file_path.ends_with("sanctuary_dorm.tscn"):
		return false
	if get_tree().get_first_node_in_group("menu_overlay"):
		return false
	var box := scene.get_node_or_null("DialogueBox")
	if box and "is_active" in box and bool(box.is_active):
		return false
	var logbook := scene.get_node_or_null("FieldLogbookUI")
	if logbook == null or not logbook.has_method("open_journal") or (logbook.has_method("is_open") and logbook.is_open()):
		return false
	var player := scene.get_node_or_null("WorldObjects/Player")
	if player == null or not player.visible or ("is_frozen" in player and bool(player.is_frozen)):
		return false
	return true


func _check_field_entry() -> void:
	if _field_busy:
		return
	var scene := get_tree().current_scene
	if not _scene_is_calm(scene) or _field_entry_due().is_empty():
		_field_calm = 0
		return
	_field_calm += 1
	if _field_calm < FIELD_CALM_CHECKS:
		return
	_field_calm = 0
	_field_busy = true
	await _show_field_entry(scene, _field_entry_due())
	_field_busy = false


func _show_field_entry(scene: Node, entry: Dictionary) -> void:
	mark_night_written(str(entry.get("id", "")))
	var toast := scene.get_node_or_null("ItemToast")
	if toast and toast.has_method("show_item"):
		var line := str(entry.get("toast", DialogueLoader.toast("field_logbook_entry") % str(entry.get("title", ""))))
		toast.show_item(DialogueLoader.fill_tokens(line), FIELD_TOAST_FRAME, 2.2)
	await get_tree().create_timer(1.2).timeout
	if not is_instance_valid(scene) or not scene.is_inside_tree() or get_tree().current_scene != scene:
		return
	var logbook := scene.get_node_or_null("FieldLogbookUI")
	if logbook and logbook.has_method("open_journal"):
		logbook.open_journal()


## 13.6: all three Glacier Pass steps done (trail map, pack with Maya, Dorje's talk).
func check_glacier_prep() -> void:
	if trail_map_studied and gear_packed_with_maya and dorje_chomolung_heard:
		glacier_prep_done = true


func _assignment_flags() -> Dictionary:
	var out := {}
	for flag in ASSIGNMENT_FLAGS:
		out[flag] = bool(get(flag))
	return out


## Sends Rory straight to bed in the dorm for these logbook pages (skipping any already
## written). With next_scene she goes on there afterwards; without it she wakes up in her room
## (morning = the toast). Returns false, and does nothing, when every page is written.
func send_to_bed(entry_ids: Array, next_scene: String = "", morning: String = "") -> bool:
	var due: Array = []
	for entry_id in entry_ids:
		if not nights_written.has(str(entry_id)):
			due.append(str(entry_id))
	if due.is_empty():
		return false
	logbook_night = {"entries": due}
	if next_scene != "":
		logbook_night["next"] = next_scene
	if morning != "":
		logbook_night["morning"] = morning
	ScreenManager.go("res://scenes/sanctuary_dorm.tscn")
	return true


func mark_night_written(entry_id: String) -> void:
	if entry_id != "" and not nights_written.has(entry_id):
		nights_written.append(entry_id)


## Same rules as the Field Logbook: a flag, item:<id>, camp:<task>, !not, a&b, a|b, or empty.
func requirement_met(requirement: String) -> bool:
	var req := requirement.strip_edges()
	if req.is_empty():
		return true
	for any_part in req.split("|"):
		var all_met := true
		for all_part in any_part.split("&"):
			if not _requirement_one(all_part.strip_edges()):
				all_met = false
				break
		if all_met:
			return true
	return false


func _requirement_one(req: String) -> bool:
	if req.begins_with("!"):
		return not _requirement_one(req.substr(1))
	if req.begins_with("item:"):
		return has_item(req.substr(5))
	if req.begins_with("camp:"):
		return bool(summit_camp_progress.get(req.substr(5), false))
	if req.begins_with("night:"):
		return nights_written.has(req.substr(6))
	if req in self:
		return bool(get(req))
	push_warning("logbook.json: unknown requirement '%s'" % req)
	return false
