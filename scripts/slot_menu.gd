class_name SlotMenu
extends MenuOverlay
## Pick one of the 3 save slots. Emits slot_chosen(slot); the screen that opened the menu
## does the saving, loading or starting, then calls close().
##
##   NEW   title screen, New Game: any slot; a slot with a game asks before it's overwritten.
##   LOAD  title screen, Load Game: only slots with a game can be picked.
##   SAVE  Field Logbook, Save: any slot. Saving over the slot you're playing in needs no
##         confirm; saving over a different game asks first.
## In NEW and LOAD each slot has an X that erases it (tap twice). SAVE has no X, so a game
## can't be erased from under the player mid-play.

signal slot_chosen(slot: int)

enum Mode { NEW, LOAD, SAVE }
const TITLES := ["New Game", "Load Game", "Save Game"]
const HINTS := ["Pick a slot for the new game.", "Pick a game to continue.", "Pick a slot to save in."]

var mode: int = Mode.LOAD
var _slot_buttons: Array[Button] = []
var _clear_buttons: Array[Button] = []
var _armed_slot: int = 0      # slot waiting for a confirming second tap (0 = none)
var _armed_clear: int = 0     # slot whose X was tapped once (0 = none)
var _message: Label


func _init(menu_mode: int = Mode.LOAD, colors: Dictionary = MenuOverlay.THEME_TITLE) -> void:
	super(colors)
	mode = menu_mode


func build() -> void:
	title(TITLES[mode])
	for slot in range(1, GameState.SLOT_COUNT + 1):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		body.add_child(row)
		var slot_btn := button("", theme_colors.row)
		slot_btn.custom_minimum_size = Vector2(0, 26)
		slot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		slot_btn.add_theme_font_size_override("font_size", 7)
		slot_btn.pressed.connect(_on_slot_pressed.bind(slot))
		row.add_child(slot_btn)
		_slot_buttons.append(slot_btn)
		if mode != Mode.SAVE:
			var clear_btn := button("X", theme_colors.danger)
			clear_btn.custom_minimum_size = Vector2(18, 26)
			clear_btn.pressed.connect(_on_clear_pressed.bind(slot))
			row.add_child(clear_btn)
			_clear_buttons.append(clear_btn)

	_message = label(HINTS[mode], 8, theme_colors.dim)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(PANEL_WIDTH - 16, 10)
	body.add_child(_message)
	back_button()
	refresh()


func set_message(text: String) -> void:
	if _message:
		_message.text = text


func refresh() -> void:
	for i in _slot_buttons.size():
		var slot := i + 1
		var info: Dictionary = GameState.slot_info(slot)
		var empty := bool(info.get("empty", true))
		var btn := _slot_buttons[i]
		if empty:
			btn.text = "%d   Empty" % slot
		else:
			btn.text = "%d   %s\n     %s" % [slot, _join([info.name, info.place]), _join([info.chapter, info.when])]
		btn.disabled = mode == Mode.LOAD and empty
		var current := slot == GameState.current_slot and mode == Mode.SAVE
		var armed := slot == _armed_slot
		var colour: Color = theme_colors.chosen if (current or armed) else theme_colors.row
		var edge: Color = theme_colors.ink if (current or armed) else Color(theme_colors.edge, 0.45)
		style_button(btn, colour, edge)
		if i < _clear_buttons.size():
			_clear_buttons[i].disabled = empty
			var red: Color = theme_colors.danger
			style_button(_clear_buttons[i], red.lightened(0.25) if _armed_clear == slot else red)


func _on_slot_pressed(slot: int) -> void:
	_armed_clear = 0
	var has_game := GameState.has_save(slot)
	var needs_confirm := false
	match mode:
		Mode.NEW:
			needs_confirm = has_game
		Mode.SAVE:
			needs_confirm = has_game and slot != GameState.current_slot
		Mode.LOAD:
			if not has_game:
				return
	if needs_confirm and _armed_slot != slot:
		_arm_slot(slot)
		return
	_armed_slot = 0
	slot_chosen.emit(slot)


## First tap on a slot that holds another game: ask, and wait 3 seconds for a second tap.
func _arm_slot(slot: int) -> void:
	_armed_slot = slot
	set_message("Slot %d has a game. Tap it again to overwrite." % slot)
	refresh()
	get_tree().create_timer(3.0, true).timeout.connect(func():
		if _armed_slot == slot and is_instance_valid(self):
			_armed_slot = 0
			set_message(HINTS[mode])
			refresh())


## X erases a slot: the first tap asks, a second tap within 3 seconds erases.
func _on_clear_pressed(slot: int) -> void:
	_armed_slot = 0
	if not GameState.has_save(slot):
		return
	if _armed_clear != slot:
		_armed_clear = slot
		set_message("Tap X again to erase slot %d." % slot)
		refresh()
		get_tree().create_timer(3.0, true).timeout.connect(func():
			if _armed_clear == slot and is_instance_valid(self):
				_armed_clear = 0
				set_message(HINTS[mode])
				refresh())
		return
	_armed_clear = 0
	var ok: bool = GameState.clear_save(slot)
	set_message(("Slot %d erased." % slot) if ok else "Couldn't erase that slot.")
	refresh()


func _join(parts: Array) -> String:
	var kept := PackedStringArray()
	for p in parts:
		if str(p) != "":
			kept.append(str(p))
	return " · ".join(kept)
