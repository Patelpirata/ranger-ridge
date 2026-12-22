extends Node

signal inventory_changed(item_id: String, new_count: int)

const SAVE_PATH := "user://save_game.json"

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
	"wire_cutters": {
		"name": "Wire Cutters",
		"category": "tool",
		"icon_frame": 4,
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

func _ready() -> void:
	GameSettings.load_settings() # volumes and text speed from user://settings.cfg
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
			if act3_debate_done and not leopards_released:
				return "sanctuary" # Waiting at the north gate for the release
			return "clinic"
		"pemba":
			if not act1_complete:
				return "sanctuary"
			if not act2_foothills_cutscene_done:
				return "foothills" # On patrol with Rory
			if not act2_clinic_debrief_done:
				return "clinic" # Debrief
			if not kanchen_rescued:
				return "ranger_hq" # Running the night-vision monitor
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


func clear_save() -> bool:
	var deleted := true
	if FileAccess.file_exists(SAVE_PATH):
		deleted = (DirAccess.remove_absolute(SAVE_PATH) == OK)
	reset_to_defaults()
	return deleted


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
		"scene_path": current_scene_path,
		"player_x": player_pos.x,
		"player_y": player_pos.y
	}

	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Failed to open save file for writing: " + SAVE_PATH)
		return false

	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false

	var raw := FileAccess.get_file_as_string(SAVE_PATH)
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
