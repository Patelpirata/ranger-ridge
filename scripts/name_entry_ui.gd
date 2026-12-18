extends CanvasLayer

signal name_confirmed(chosen_name: String)

const MAX_CHARS := 8
const DEFAULT_NAME := "Rory"
const ROWS := [
	["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"],
	["A", "S", "D", "F", "G", "H", "J", "K", "L"],
	["Z", "X", "C", "V", "B", "N", "M", "Del", "Enter"]
]

var panel: PanelContainer
var name_box: PanelContainer
var name_label: Label
var key_grid: VBoxContainer
var current_name: String = DEFAULT_NAME
var _built: bool = false


func _ready() -> void:
	visible = false
	layer = 10
	_ensure_ui()
	_update_display()


func open_name_entry(initial_name: String = DEFAULT_NAME) -> void:
	_ensure_ui()
	_layout_panel()
	var cleaned := initial_name.strip_edges()
	if cleaned.is_empty():
		cleaned = DEFAULT_NAME
	current_name = cleaned.substr(0, MAX_CHARS)
	_update_display()
	visible = true


func _ensure_ui() -> void:
	if _built:
		return
	_built = true

	panel = find_child("Panel", true, false) as PanelContainer
	if panel == null:
		panel = PanelContainer.new()
		panel.name = "Panel"
		add_child(panel)

	var vbox := panel.find_child("VBoxContainer", true, false) as VBoxContainer
	if vbox == null:
		vbox = VBoxContainer.new()
		vbox.name = "VBoxContainer"
		add_child_to_clean_vbox(vbox)
		panel.add_child(vbox)
	vbox.add_theme_constant_override("separation", 4)

	# 1. Name entry box & readout positioned ABOVE the keyboard grid
	name_label = vbox.find_child("NameLabel", true, false) as Label
	if name_label == null:
		name_label = Label.new()
		name_label.name = "NameLabel"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 8)

	name_box = vbox.find_child("NameBox", true, false) as PanelContainer
	if name_box == null:
		name_box = PanelContainer.new()
		name_box.name = "NameBox"
	name_box.custom_minimum_size = Vector2(0, 18)
	if name_label.get_parent() != name_box:
		if name_label.get_parent():
			name_label.get_parent().remove_child(name_label)
		name_box.add_child(name_label)
	if name_box.get_parent() != vbox:
		if name_box.get_parent():
			name_box.get_parent().remove_child(name_box)
		vbox.add_child(name_box)

	# 2. Keyboard grid directly BELOW the name entry box
	key_grid = vbox.find_child("KeyGrid", true, false) as VBoxContainer
	if key_grid == null:
		key_grid = VBoxContainer.new()
		key_grid.name = "KeyGrid"
		vbox.add_child(key_grid)
	key_grid.add_theme_constant_override("separation", 2)

	# Guarantee top-to-bottom order: NameBox first, KeyGrid second
	vbox.move_child(name_box, 0)
	vbox.move_child(key_grid, 1)

	_layout_panel()
	_build_keyboard()


func add_child_to_clean_vbox(vbox: VBoxContainer) -> void:
	for child in vbox.get_children():
		child.queue_free()


func _layout_panel() -> void:
	if panel == null:
		return
	var vp_node := get_viewport()
	if vp_node == null:
		return
	var vp := vp_node.get_visible_rect().size
	var w: float = min(172.0, max(120.0, vp.x - 8.0))
	var h: float = min(116.0, max(92.0, vp.y - 24.0))
	panel.anchor_left = 0.0
	panel.anchor_top = 0.0
	panel.anchor_right = 0.0
	panel.anchor_bottom = 0.0
	panel.size = Vector2(w, h)
	panel.position = Vector2((vp.x - w) * 0.5, (vp.y - h) * 0.5)


func _build_keyboard() -> void:
	for child in key_grid.get_children():
		child.queue_free()

	for row_keys in ROWS:
		var hbox := HBoxContainer.new()
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		hbox.add_theme_constant_override("separation", 2)
		key_grid.add_child(hbox)

		for key_text in row_keys:
			var btn := Button.new()
			btn.text = str(key_text)
			var is_wide: bool = str(key_text).length() > 1
			btn.custom_minimum_size = Vector2(24 if is_wide else 14, 15)
			btn.focus_mode = Control.FOCUS_NONE
			btn.add_theme_font_size_override("font_size", 7)
			btn.pressed.connect(_on_key_pressed.bind(str(key_text)))
			hbox.add_child(btn)


func _on_key_pressed(key_text: String) -> void:
	match key_text:
		"Del":
			if current_name.length() > 0:
				current_name = current_name.substr(0, current_name.length() - 1)
				_update_display()
		"Enter":
			var final_name := current_name.strip_edges()
			if final_name.is_empty():
				final_name = DEFAULT_NAME
			if "player_name" in GameState:
				GameState.player_name = final_name
			visible = false
			name_confirmed.emit(final_name)
		_:
			if current_name.length() < MAX_CHARS:
				current_name += key_text
				_update_display()


func _update_display() -> void:
	if name_label == null:
		return
	var cursor := "_" if current_name.length() < MAX_CHARS else ""
	name_label.text = "NAME (%d/%d): %s%s" % [current_name.length(), MAX_CHARS, current_name, cursor]
