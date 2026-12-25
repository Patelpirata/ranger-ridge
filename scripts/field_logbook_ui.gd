extends CanvasLayer
## Field Logbook: a full-screen leather notebook with four pages
## (Tasks, Cats, Gear, Journal) and Rory's count at the top:
## "Snow leopards in the sanctuary: N".
##
## The whole screen is built in code, so field_logbook_ui.tscn only needs this
## CanvasLayer and its LogbookButton. All the words live in res://data/logbook.json.
## The game pauses while the logbook is open.

const DATA_PATH := "res://data/logbook.json"

# Sprite sheets (frame sizes match the sheets in assets/sprites)
const WALK_SHEET := preload("res://assets/sprites/overworld_walk_sheet.png")
const WALK_FRAME := Vector2(208, 208) # 8 columns x 12 rows; leopards are rows 8-11
const LOGBOOK_ICON_FRAME := 3

## ICON SIZES (game pixels): change these to make icons bigger or smaller.
const HEADER_ICON_SIZE := 22 # The logbook icon beside "FIELD LOGBOOK"
const GEAR_ICON_SIZE := 24   # Item icons on the Gear page
const LEOPARD_ICON_SIZE := 30 # Leopard portraits on the Cats page

# Leather notebook palette
const COL_DIM := Color(0.0, 0.0, 0.0, 0.55)
const COL_LEATHER := Color("#5B3A22")
const COL_LEATHER_DARK := Color("#3E2716")
const COL_STITCH := Color("#D9B77A")
const COL_PAGE := Color("#F3E7CC")
const COL_PAGE_EDGE := Color("#C9B48A")
const COL_RULE := Color("#D9C7A0")
const COL_INK := Color("#39382F")
const COL_INK_SOFT := Color("#7A6E58")
const COL_ACCENT := Color("#344B3A")
const COL_TAB := Color("#7A5234")
const COL_TAB_ACTIVE := Color("#F3E7CC")

# Font sizes in game pixels (the screen is 180 wide)
const FONT_TITLE := 11
const FONT_BODY := 9
const FONT_SMALL := 8

enum Page { TASKS, CATS, GEAR, JOURNAL }
const PAGE_TABS := ["Tasks", "Cats", "Gear", "Journal"]
const PAGE_TITLES := ["Assignment", "Snow leopards", "Gear", "Journal"]

@onready var logbook_button: TextureButton = get_node_or_null("LogbookButton")

var _data: Dictionary = {}
var _screen: CanvasLayer
var _root: Control
var _counter_label: Label
var _page_title: Label
var _day_label: Label
var _scroll: ScrollContainer
var _content: VBoxContainer
var _tab_buttons: Array[Button] = []
var _save_button: Button
var _menu: MenuOverlay   # the Save or Settings pop-up, when one is open
var _page: int = Page.TASKS
var _paused_by_logbook := false
var _cover: PanelContainer

## Widest the notebook gets on a wide (landscape) screen, in game pixels.
const WIDE_MAX_WIDTH := 220.0
const COVER_MARGIN := Vector2(5, 8)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	# The old popup panel is replaced by the screen built below.
	var legacy := get_node_or_null("PanelContainer")
	if legacy:
		legacy.queue_free()

	_load_data()
	_build_screen()
	_refresh_button_visibility()

	if logbook_button:
		logbook_button.pressed.connect(_toggle_logbook)
		_pin_button_top_right()
	if not GameState.inventory_changed.is_connected(_on_inventory_changed):
		GameState.inventory_changed.connect(_on_inventory_changed)

	# Fit the notebook to the screen shape (see screen_manager.gd).
	# Looked up by path, so the logbook still works if the autoload isn't installed.
	var screen_manager := get_node_or_null("/root/ScreenManager")
	if screen_manager:
		screen_manager.layout_changed.connect(_on_layout_changed)
		_on_layout_changed(screen_manager.is_wide, screen_manager.visible_size)


## The button was placed 65 px from the left edge's far side (x 115 on a 180-wide screen).
## Anchoring it to the right edge keeps it in the corner on any screen width.
func _pin_button_top_right() -> void:
	if logbook_button.anchor_left != 0.0:
		return # Already anchored in the editor
	var from_right := 180.0 - logbook_button.offset_left
	var width := logbook_button.offset_right - logbook_button.offset_left
	logbook_button.anchor_left = 1.0
	logbook_button.anchor_right = 1.0
	logbook_button.offset_left = -from_right
	logbook_button.offset_right = -from_right + width


func _on_layout_changed(wide: bool, visible_size: Vector2) -> void:
	if _cover == null:
		return
	if wide and visible_size.x - COVER_MARGIN.x * 2.0 > WIDE_MAX_WIDTH:
		_cover.anchor_left = 0.5
		_cover.anchor_right = 0.5
		_cover.offset_left = -WIDE_MAX_WIDTH * 0.5
		_cover.offset_right = WIDE_MAX_WIDTH * 0.5
	else:
		_cover.anchor_left = 0.0
		_cover.anchor_right = 1.0
		_cover.offset_left = COVER_MARGIN.x
		_cover.offset_right = -COVER_MARGIN.x


func _exit_tree() -> void:
	if _paused_by_logbook and is_inside_tree():
		get_tree().paused = false
	_paused_by_logbook = false


func _input(event: InputEvent) -> void:
	var open_now := _root != null and _root.visible
	# Q6: Esc on a computer, Back on Android: closes the logbook, or opens it as the
	# pause menu (Save and Settings are in it). An open pop-up closes first on its own.
	if event.is_action_pressed("ui_cancel"):
		if open_now:
			close_logbook()
			get_viewport().set_input_as_handled()
		elif _can_open():
			open_logbook()
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key := event as InputEventKey
	if key.keycode == KEY_L or key.physical_keycode == KEY_L:
		if open_now:
			close_logbook()
		elif _can_open():
			open_logbook()
		get_viewport().set_input_as_handled()


# --- Public API (other scripts may call these) ---

func open_logbook() -> void:
	_refresh_button_visibility()
	if _root == null:
		return
	_save_button.text = "Save"
	_root.visible = true
	if not get_tree().paused:
		get_tree().paused = true
		_paused_by_logbook = true
	_show_page(Page.TASKS)


## Opens straight on the Journal page (D13: a new daytime entry was just written).
func open_journal() -> void:
	open_logbook()
	if _root and _root.visible:
		_show_page(Page.JOURNAL)


func is_open() -> bool:
	return _root != null and _root.visible


func close_logbook() -> void:
	if is_instance_valid(_menu):
		_menu.queue_free()
	if _root:
		_root.visible = false
	if _paused_by_logbook:
		get_tree().paused = false
		_paused_by_logbook = false


func _toggle_logbook() -> void:
	if _root and _root.visible:
		close_logbook()
	else:
		open_logbook()


func _can_open() -> bool:
	if not GameState.has_field_logbook:
		return false
	var scene := get_tree().current_scene
	var dialogue: Node = scene.get_node_or_null("DialogueBox") if scene else null
	return not (dialogue and "is_active" in dialogue and dialogue.is_active)


func _refresh_button_visibility() -> void:
	if logbook_button:
		logbook_button.visible = GameState.has_field_logbook


func _on_inventory_changed(_item_id: String, _count: int) -> void:
	_refresh_button_visibility()


# --- Data ---

func _load_data() -> void:
	_data = {}
	if not FileAccess.file_exists(DATA_PATH):
		push_warning("Field Logbook: missing " + DATA_PATH)
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		_data = parsed
	else:
		push_warning("Field Logbook: could not read " + DATA_PATH)


## A requirement is written in logbook.json as text:
##   "kanchen_rescued"   a GameState flag (or property such as has_thermal_goggles)
##   "item:cage_keys"    the player holds that item
##   "camp:ledger"       a summit camp task is done
##   "!flag"             the opposite
##   "a&b"               all of them;  "a|b"  any of them ("|" is checked first)
##   ""                  always met
func _met(requirement: String) -> bool:
	var req := requirement.strip_edges()
	if req.is_empty():
		return true
	for any_part in req.split("|"):
		var all_met := true
		for all_part in any_part.split("&"):
			if not _met_one(all_part.strip_edges()):
				all_met = false
				break
		if all_met:
			return true
	return false


func _met_one(req: String) -> bool:
	if req.begins_with("!"):
		return not _met_one(req.substr(1))
	if req.begins_with("item:"):
		return GameState.has_item(req.substr(5))
	if req.begins_with("camp:"):
		return bool(GameState.summit_camp_progress.get(req.substr(5), false))
	if req.begins_with("night:"):
		return GameState.nights_written.has(req.substr(6))
	if req in GameState:
		return bool(GameState.get(req))
	push_warning("Field Logbook: unknown requirement '%s'" % req)
	return false


func _camp_count(prefix: String) -> int:
	var n := 0
	for key in GameState.summit_camp_progress.keys():
		if str(key).begins_with(prefix) and bool(GameState.summit_camp_progress[key]):
			n += 1
	return n


## Fills <player> and <g:girl|boy>, the same way the dialogue does.
## "Snow leopards: ~0~ 1." → "Snow leopards: 1." (the bedtime page shows the crossing out).
func _without_crossed_out(text: String) -> String:
	if not text.contains("~"):
		return text
	var parts := text.split("~")
	var kept := ""
	for i in parts.size():
		if i % 2 == 0:
			kept += parts[i]
	return kept.replace("  ", " ").replace(" .", ".")


func _say(text: String) -> String:
	return DialogueLoader.fill_tokens(text)


# --- Building the screen ---

func _build_screen() -> void:
	# Its own layer, above the dialogue box, toasts and weather overlays.
	_screen = CanvasLayer.new()
	_screen.layer = 50
	_screen.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_screen)

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP # Taps don't reach the game behind
	_root.visible = false
	_screen.add_child(_root)

	var dim := ColorRect.new()
	dim.color = COL_DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	# Leather cover, anchored to the screen edges so it fits any height.
	var cover := PanelContainer.new()
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.offset_left = COVER_MARGIN.x
	cover.offset_top = COVER_MARGIN.y
	cover.offset_right = -COVER_MARGIN.x
	cover.offset_bottom = -COVER_MARGIN.y
	cover.add_theme_stylebox_override("panel", _box(COL_LEATHER, COL_LEATHER_DARK, 2, 6, 6))
	_root.add_child(cover)
	_cover = cover

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	cover.add_child(column)

	column.add_child(_build_header())

	# Paper page
	var paper := PanelContainer.new()
	paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paper.add_theme_stylebox_override("panel", _box(COL_PAGE, COL_PAGE_EDGE, 1, 3, 6))
	column.add_child(paper)

	var paper_column := VBoxContainer.new()
	paper_column.add_theme_constant_override("separation", 3)
	paper.add_child(paper_column)

	_page_title = _label("", FONT_TITLE, COL_ACCENT)
	paper_column.add_child(_page_title)
	paper_column.add_child(_rule())

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paper_column.add_child(_scroll)

	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 5)
	_scroll.add_child(_content)

	# Page tabs, along the bottom within thumb reach
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 2)
	for i in PAGE_TABS.size():
		var tab := _button(PAGE_TABS[i], COL_TAB, COL_PAGE)
		tab.pressed.connect(_show_page.bind(i))
		tabs.add_child(tab)
		_tab_buttons.append(tab)
	column.add_child(tabs)

	# Save, Settings and Close
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 4)
	_save_button = _button("Save", COL_ACCENT, COL_PAGE)
	_save_button.size_flags_stretch_ratio = 1.3 # room for "Slot 2 saved"
	_save_button.pressed.connect(_on_save_pressed)
	footer.add_child(_save_button)
	var settings := _button("Settings", COL_TAB, COL_PAGE)
	settings.pressed.connect(func(): _open_menu(SettingsMenu.new(MenuOverlay.THEME_LOGBOOK)))
	footer.add_child(settings)
	var close := _button("Close", COL_LEATHER_DARK, COL_PAGE)
	close.pressed.connect(close_logbook)
	footer.add_child(close)
	column.add_child(footer)


func _build_header() -> Control:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 5)

	var icon := _icon(GameState.get_prop_icon(LOGBOOK_ICON_FRAME), Vector2(HEADER_ICON_SIZE, HEADER_ICON_SIZE))
	header.add_child(icon)

	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	# "FIELD LOGBOOK" with the semester day at the right: "DAY 3".
	var title_row := HBoxContainer.new()
	var book_title := _label("FIELD LOGBOOK", FONT_TITLE, COL_STITCH)
	book_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(book_title)
	_day_label = _label("", FONT_SMALL, COL_STITCH)
	_day_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(_day_label)
	titles.add_child(title_row)
	_counter_label = _label("", FONT_SMALL, COL_PAGE)
	titles.add_child(_counter_label)
	header.add_child(titles)
	return header


# --- Pages ---

func _show_page(page: int) -> void:
	_page = page
	for i in _tab_buttons.size():
		_set_tab_active(_tab_buttons[i], i == page)
	_page_title.text = PAGE_TITLES[page]
	_update_counter()
	if _day_label:
		_day_label.text = "DAY %d" % GameState.current_day()

	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	match page:
		Page.TASKS:
			_fill_tasks()
		Page.CATS:
			_fill_cats()
		Page.GEAR:
			_fill_gear()
		Page.JOURNAL:
			_fill_journal()
	_scroll.scroll_vertical = 0


func _update_counter() -> void:
	var released := _met("leopards_released")
	var count := 0
	if not released:
		for leopard: Dictionary in _data.get("leopards", []):
			if _met(str(leopard.get("in_care", ""))):
				count += 1
	# The book's counter: "0. (For now.)" before the first rescue, "2." while they're
	# in care, and "0. Best number ever." after the release. Words in logbook.json.
	var text := "Snow leopards in the sanctuary: %d" % count
	if released:
		text += str(_data.get("counter_released_suffix", ""))
	elif count == 0:
		text += str(_data.get("counter_empty_suffix", ""))
	else:
		text += str(_data.get("counter_suffix", ""))
	_counter_label.text = text


func _fill_tasks() -> void:
	var current: Dictionary = {}
	var finished: Array[String] = []
	for objective: Dictionary in _data.get("objectives", []):
		if not _objective_listed(objective):
			continue
		if _met(str(objective.get("done", ""))):
			finished.append(_say(str(objective.get("title", ""))))
		elif current.is_empty():
			current = objective

	if current.is_empty():
		_content.add_child(_label(_say(str(_data.get("complete_text", "Semester complete!"))), FONT_TITLE, COL_INK))
	else:
		_content.add_child(_label("NOW", FONT_SMALL, COL_INK_SOFT))
		_content.add_child(_label(_say(str(current.get("title", ""))), FONT_TITLE, COL_INK))
		var hint := _say(str(current.get("hint", "")))
		if not hint.is_empty():
			_content.add_child(_label(hint, FONT_BODY, COL_INK_SOFT))
		for step: Dictionary in current.get("steps", []):
			_content.add_child(_step_row(step))

	if not finished.is_empty():
		_content.add_child(_rule())
		_content.add_child(_label("DONE SO FAR", FONT_SMALL, COL_INK_SOFT))
		finished.reverse() # Newest first
		for title in finished:
			_content.add_child(_check_row(title, true, COL_INK_SOFT))


## "off": not built yet. "show": hidden until met. "until": passed over once met,
## unless it was done (so older saves and skipped side tasks don't hold up the list).
func _objective_listed(objective: Dictionary) -> bool:
	if bool(objective.get("off", false)):
		return false
	if not _met(str(objective.get("show", ""))):
		return false
	var until := str(objective.get("until", ""))
	if until != "" and _met(until) and not _met(str(objective.get("done", ""))):
		return false
	return true


func _step_row(step: Dictionary) -> Control:
	var text := _say(str(step.get("text", "")))
	var done := false
	if step.has("count_of"): # a GameState list, e.g. "snares_cut"
		var total_of := int(step.get("total", 1))
		var list: Variant = GameState.get(str(step["count_of"]))
		var n_of := mini(list.size() if list is Array else 0, total_of)
		text += " (%d/%d)" % [n_of, total_of]
		done = n_of >= total_of
	elif step.has("count"):
		var total := int(step.get("total", 1))
		var n := mini(_camp_count(str(step["count"])), total)
		text += " (%d/%d)" % [n, total]
		done = n >= total
	else:
		done = _met(str(step.get("done", "")))
	if bool(step.get("optional", false)):
		text += " (optional)"
	return _check_row(text, done, COL_INK)


func _fill_cats() -> void:
	for leopard: Dictionary in _data.get("leopards", []):
		var released := _met("leopards_released")
		var in_care := _met(str(leopard.get("in_care", "")))
		var seen := in_care or _met(str(leopard.get("seen", "")))

		var status := "not_found"
		if released and in_care:
			status = "released"
		elif in_care:
			status = "in_care"
		elif seen:
			status = "seen"

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		var portrait := _icon(_walk_frame(int(leopard.get("row", 8))), Vector2(LEOPARD_ICON_SIZE, LEOPARD_ICON_SIZE))
		if status == "not_found":
			portrait.modulate = Color(0.0, 0.0, 0.0, 0.35) # A silhouette until found
		row.add_child(portrait)

		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_theme_constant_override("separation", 0)
		var leopard_name := str(leopard.get("name", "???")) if status != "not_found" else "???"
		if status == "seen" and leopard.has("seen_name"):
			leopard_name = str(leopard["seen_name"])
		text.add_child(_label(leopard_name, FONT_BODY, COL_INK))
		text.add_child(_label(str(_data.get("status_names", {}).get(status, status)), FONT_SMALL, COL_ACCENT))
		var note := str(leopard.get("notes", {}).get(status, ""))
		if not note.is_empty():
			text.add_child(_label(_say(note), FONT_SMALL, COL_INK_SOFT))
		row.add_child(text)
		_content.add_child(row)
		_content.add_child(_rule())


func _fill_gear() -> void:
	var owned: Array[Dictionary] = GameState.get_owned_items()
	if owned.is_empty():
		_content.add_child(_label("Nothing packed yet.", FONT_BODY, COL_INK_SOFT))
		return
	for item: Dictionary in owned:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		row.add_child(_icon(GameState.get_item_icon(str(item.get("id", "")), int(item.get("icon_frame", 3))), Vector2(GEAR_ICON_SIZE, GEAR_ICON_SIZE)))

		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_theme_constant_override("separation", 0)
		var title := str(item.get("name", ""))
		var count := int(item.get("count", 0))
		if count > 1:
			title += "  x%d" % count
		text.add_child(_label(title, FONT_BODY, COL_INK))
		var item_id := str(item.get("id", ""))
		var description := str(GameState.ITEM_CATALOG.get(item_id, {}).get("description", ""))
		if not description.is_empty():
			text.add_child(_label(description, FONT_SMALL, COL_INK_SOFT))
		row.add_child(text)
		_content.add_child(row)


func _fill_journal() -> void:
	var entries: Array[Dictionary] = []
	for entry: Dictionary in _data.get("journal", []):
		if _met(str(entry.get("unlock", ""))):
			entries.append(entry)
	if entries.is_empty():
		_content.add_child(_label("Nothing written yet.", FONT_BODY, COL_INK_SOFT))
		return
	entries.reverse() # Newest first
	for entry in entries:
		_content.add_child(_label(_say(str(entry.get("title", ""))), FONT_BODY, COL_ACCENT))
		for line in entry.get("lines", []):
			_content.add_child(_label(_say(_without_crossed_out(str(line))), FONT_BODY, COL_INK))
		_content.add_child(_rule())


# --- Save ---

## Save opens the slot menu. The chosen slot becomes the one autosave uses too.
func _on_save_pressed() -> void:
	var menu := SlotMenu.new(SlotMenu.Mode.SAVE, MenuOverlay.THEME_LOGBOOK)
	menu.slot_chosen.connect(func(slot: int):
		GameState.set_current_slot(slot)
		var saved := _save_now()
		menu.close()
		_flash_save_button(("Slot %d saved" % slot) if saved else "Couldn't save"))
	_open_menu(menu)


func _open_menu(menu: MenuOverlay) -> void:
	if is_instance_valid(_menu):
		_menu.queue_free()
	_menu = menu
	_root.add_child(menu)


func _save_now() -> bool:
	var current := get_tree().current_scene
	if current and current.has_method("save_game_with_toast"):
		current.call("save_game_with_toast", "Game saved!", 3, 2.5)
		return true
	var scene_path: String = current.scene_file_path if current else ""
	var player_pos := Vector2.ZERO
	var player: Node = get_tree().get_first_node_in_group("player")
	if player == null and current:
		player = current.get_node_or_null("WorldObjects/Player")
	if player == null and current:
		player = current.find_child("Player", true, false)
	if player is Node2D:
		player_pos = (player as Node2D).global_position
	return GameState.save_game(scene_path, player_pos)


## Shows the result on the Save button for 2 seconds (the game is paused, so the timer
## runs regardless).
func _flash_save_button(text: String) -> void:
	_save_button.text = text
	get_tree().create_timer(2.0, true).timeout.connect(func():
		if is_instance_valid(_save_button):
			_save_button.text = "Save")


# --- Small builders ---

func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("line_spacing", 0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size = Vector2(1, 0) # Lets word wrap use the width it is given
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _check_row(text: String, done: bool, color: Color) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var box := Panel.new()
	box.custom_minimum_size = Vector2(7, 7)
	box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box.add_theme_stylebox_override("panel", _box(COL_ACCENT if done else COL_PAGE, COL_ACCENT, 1, 1, 0))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box_holder := MarginContainer.new() # Nudges the box down to sit on the first line
	box_holder.add_theme_constant_override("margin_top", 3)
	box_holder.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box_holder.add_child(box)
	row.add_child(box_holder)
	row.add_child(_label(text, FONT_BODY, color))
	return row


func _rule() -> Control:
	var line := ColorRect.new()
	line.color = COL_RULE
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _icon(texture: Texture2D, min_size: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = min_size
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _walk_frame(row: int, column: int = 0) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = WALK_SHEET
	texture.region = Rect2(Vector2(column, row) * WALK_FRAME, WALK_FRAME)
	return texture


func _button(text: String, bg: Color, fg: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(1, 22) # Finger-sized on a phone
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_text = true
	button.add_theme_font_size_override("font_size", FONT_SMALL)
	button.add_theme_stylebox_override("normal", _box(bg, Color.TRANSPARENT, 0, 4, 2))
	button.add_theme_stylebox_override("hover", _box(bg.lightened(0.15), Color.TRANSPARENT, 0, 4, 2))
	button.add_theme_stylebox_override("pressed", _box(bg.darkened(0.2), Color.TRANSPARENT, 0, 4, 2))
	button.add_theme_color_override("font_color", fg)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	return button


func _set_tab_active(tab: Button, active: bool) -> void:
	var bg := COL_TAB_ACTIVE if active else COL_TAB
	var fg := COL_ACCENT if active else COL_PAGE
	tab.add_theme_stylebox_override("normal", _box(bg, Color.TRANSPARENT, 0, 4, 2))
	tab.add_theme_stylebox_override("hover", _box(bg.lightened(0.1), Color.TRANSPARENT, 0, 4, 2))
	tab.add_theme_color_override("font_color", fg)
	tab.add_theme_color_override("font_hover_color", fg)


func _box(bg: Color, border: Color, border_width: int, radius: int, padding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(padding)
	return box
