extends PanelContainer

@onready var main_container: VBoxContainer = $VBoxContainer
@onready var assignments_button: Button = $VBoxContainer/Navigation/AssignmentsButton
@onready var wildlife_button: Button = $VBoxContainer/Navigation/WildlifeButton
@onready var assignments_page: VBoxContainer = $VBoxContainer/Content/AssignmentsPage
@onready var wildlife_page: VBoxContainer = $VBoxContainer/Content/WildlifePage
@onready var assignment_card: PanelContainer = $VBoxContainer/Content/AssignmentsPage/AssignmentCard
@onready var wildlife_card: PanelContainer = $VBoxContainer/Content/WildlifePage/WildlifeCard
@onready var assignment_label: Label = $VBoxContainer/Content/AssignmentsPage/AssignmentCard/ScrollContainer/AssignmentLabel
@onready var status_label: Label = $VBoxContainer/Content/WildlifePage/WildlifeCard/ScrollContainer/StatusLabel
@onready var save_button: Button = $VBoxContainer/SaveButton
@onready var close_button: Button = $VBoxContainer/CloseButton

const MARGIN_X := 24.0
const MARGIN_Y := 32.0


func _ready() -> void:
	_apply_styles()

	assignments_button.text = "TASKS"
	wildlife_button.text = "GEAR"
	save_button.text = "SAVE"
	close_button.text = "CLOSE"

	assignments_button.pressed.connect(_show_assignments)
	wildlife_button.pressed.connect(_show_wildlife)
	close_button.pressed.connect(func() -> void: visible = false)
	visibility_changed.connect(_on_visibility_changed)
	resized.connect(_on_panel_resized)

	_show_assignments()
	_fit_to_viewport()
	call_deferred("_fit_to_viewport")


func _on_visibility_changed() -> void:
	if visible:
		_fit_to_viewport()
		call_deferred("_fit_to_viewport")


func _on_panel_resized() -> void:
	var vp := get_viewport_rect().size
	var target_size := Vector2(
		min(124.0, vp.x - MARGIN_X * 2.0),
		min(195.0, vp.y - MARGIN_Y * 2.0)
	)
	if visible and not size.is_equal_approx(target_size):
		call_deferred("_fit_to_viewport")


func _fit_to_viewport() -> void:
	var vp := get_viewport_rect().size
	var w: float = min(124.0, vp.x - MARGIN_X * 2.0)
	var h: float = min(195.0, vp.y - MARGIN_Y * 2.0)

	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 0.0
	anchor_bottom = 0.0
	grow_horizontal = Control.GROW_DIRECTION_END
	grow_vertical = Control.GROW_DIRECTION_END

	custom_minimum_size = Vector2(w, h)
	size = Vector2(w, h)
	position = Vector2(
		(vp.x - w) * 0.5,
		(vp.y - h) * 0.5
	)
	clip_contents = true

	main_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_container.add_theme_constant_override("separation", 4)

	for page in [assignments_page, wildlife_page]:
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL

	for card in [assignment_card, wildlife_card]:
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.clip_contents = true

	for lbl in [assignment_label, status_label]:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.size_flags_vertical = Control.SIZE_FILL
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		lbl.custom_minimum_size = Vector2(1, 0)
		lbl.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		var scroll := lbl.get_parent() as ScrollContainer
		if scroll:
			scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			scroll.scroll_vertical = 0


func _apply_styles() -> void:
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#E8DFC9")
	panel_style.border_color = Color("#788064")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(5)
	panel_style.set_content_margin_all(5)
	add_theme_stylebox_override("panel", panel_style)

	for card in [assignment_card, wildlife_card]:
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_box(Color("#F1E8D4"), Color("#A49A7B"), 2, 7, 4))

	for btn in [assignments_button, wildlife_button]:
		btn.custom_minimum_size = Vector2(1, 22)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_text = true
		btn.add_theme_font_size_override("font_size", 8)
		_style_btn(btn)

	for btn in [save_button, close_button]:
		btn.custom_minimum_size = Vector2(1, 22)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_text = true
		btn.add_theme_font_size_override("font_size", 9)
		_style_btn(btn)


func _make_box(bg: Color, border: Color, border_w: int, radius: int, pad: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_w)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(pad)
	return box


func _style_btn(button: Button) -> void:
	button.add_theme_stylebox_override("normal", _make_box(Color("#344B3A"), Color.TRANSPARENT, 0, 6, 2))
	button.add_theme_stylebox_override("hover", _make_box(Color("#526D50"), Color.TRANSPARENT, 0, 6, 2))
	button.add_theme_stylebox_override("pressed", _make_box(Color("#26382D"), Color.TRANSPARENT, 0, 6, 2))
	button.add_theme_color_override("font_color", Color("#F5EBD5"))
	button.add_theme_color_override("font_hover_color", Color("#FFFFFF"))
	button.add_theme_color_override("font_pressed_color", Color("#FFFFFF"))
	button.add_theme_color_override("font_disabled_color", Color("#D8C9A7"))


func _show_assignments() -> void:
	assignments_page.visible = true
	wildlife_page.visible = false
	assignments_button.disabled = true
	wildlife_button.disabled = false
	call_deferred("_fit_to_viewport")


func _show_wildlife() -> void:
	assignments_page.visible = false
	wildlife_page.visible = true
	assignments_button.disabled = false
	wildlife_button.disabled = true
	call_deferred("_fit_to_viewport")
