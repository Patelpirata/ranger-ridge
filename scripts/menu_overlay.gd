class_name MenuOverlay
extends Control
## A small pop-up menu: a dimmed screen with one panel in the middle.
## SettingsMenu and SlotMenu build on it, and the title screen and the Field Logbook
## both use those, so the menus look and work the same everywhere.
##
## Use:  var menu := SettingsMenu.new(MenuOverlay.THEME_LOGBOOK)
##       some_full_screen_control.add_child(menu)
## The menu removes itself when closed (Back, Esc or Android Back) and emits `closed`.

signal closed

## Colours for the title screen (navy and ice).
const THEME_TITLE := {
	"bg": Color(0.07, 0.1, 0.19, 0.97), "edge": Color(0.72, 0.86, 1.0),
	"ink": Color(1.0, 0.96, 0.86), "dim": Color(0.72, 0.8, 0.92),
	"button": Color(0.2, 0.3, 0.48), "row": Color(0.12, 0.16, 0.27),
	"chosen": Color(0.2, 0.3, 0.48), "danger": Color(0.75, 0.22, 0.2),
}
## Colours for the Field Logbook (leather and paper).
const THEME_LOGBOOK := {
	"bg": Color("#5B3A22"), "edge": Color("#D9B77A"),
	"ink": Color("#F3E7CC"), "dim": Color("#D9B77A"),
	"button": Color("#3E2716"), "row": Color("#3E2716"),
	"chosen": Color("#344B3A"), "danger": Color(0.62, 0.2, 0.16),
}

const PANEL_WIDTH := 150.0

var theme_colors: Dictionary = THEME_TITLE
var body: VBoxContainer   # add rows here
var _box: PanelContainer


func _init(colors: Dictionary = THEME_TITLE) -> void:
	theme_colors = colors
	add_to_group("menu_overlay") # lets Android Back know a pop-up is open
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS # works while the logbook pauses the game

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.08, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	_box = PanelContainer.new()
	_box.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_box.add_theme_stylebox_override("panel", box_style(theme_colors.bg, theme_colors.edge, 2, 6, 8))
	add_child(_box)

	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 5)
	_box.add_child(body)


func _ready() -> void:
	build()
	get_viewport().size_changed.connect(_centre)
	_centre.call_deferred()


## Filled in by each menu.
func build() -> void:
	pass


func close() -> void:
	closed.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	# Esc on a computer, Back on Android: closes this menu only, not the screen behind it.
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _centre() -> void:
	if not is_inside_tree():
		return
	_box.reset_size()
	_box.position = ((get_viewport_rect().size - _box.size) * 0.5).floor()


# --- Builders shared by the menus ---

func title(text: String) -> void:
	var l := label(text, 12, theme_colors.ink)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(l)
	body.add_child(rule())


func label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 18)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 9)
	b.add_theme_color_override("font_color", theme_colors.ink)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(theme_colors.ink, 0.4))
	style_button(b, color)
	return b


func style_button(b: Button, color: Color, edge: Color = Color(0, 0, 0, 0)) -> void:
	var e := color.lightened(0.35) if edge.a == 0.0 else edge
	b.add_theme_stylebox_override("normal", box_style(color, e, 1, 3, 3))
	b.add_theme_stylebox_override("hover", box_style(color.lightened(0.15), e.lightened(0.2), 1, 3, 3))
	b.add_theme_stylebox_override("pressed", box_style(color.darkened(0.2), e, 1, 3, 3))
	b.add_theme_stylebox_override("disabled", box_style(color.darkened(0.3), Color(e, 0.3), 1, 3, 3))


func back_button() -> void:
	var b := button("Back", theme_colors.button)
	b.pressed.connect(close)
	body.add_child(b)


func rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(theme_colors.edge, 0.35)
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func box_style(bg: Color, edge: Color, edge_w: int, radius: int, pad: int, height: int = -1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(edge_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	if height > 0:
		sb.content_margin_top = height * 0.5
		sb.content_margin_bottom = height * 0.5
	return sb
