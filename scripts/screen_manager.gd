extends Node
## ScreenManager (autoload): fits Ranger Ridge to any screen shape.
##
## Portrait screens (phones): nothing changes. The game is built for 180 x 320.
## Landscape screens (computers, tablets held sideways, 16:9 or 4:3):
##   - Map scenes listed in WIDE_SCENES widen to fill the screen (aspect "expand"),
##     their cameras zoom to LANDSCAPE_ZOOM, rooms smaller than the view are centred,
##     and the dialogue box and toast keep a readable width.
##   - Every other scene (title, prologue, cutscenes, credits...) stays portrait-shaped
##     with bars at the sides, exactly as today, until it is converted and added to the list.
##
## Other scripts can connect to layout_changed(is_wide, visible_size) to adjust their own UI.

signal layout_changed(is_wide: bool, visible_size: Vector2)

## Scenes laid out to work at any width. Add a scene here once it is checked on a wide screen.
const WIDE_SCENES := [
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
	# Full-screen scenes checked for wide screens (Q2)
	"res://scenes/splash_screen.tscn",
	"res://scenes/act_transition_night.tscn",
	"res://scenes/act2_transition.tscn",
	"res://scenes/warehouse_raid.tscn",
	"res://scenes/jeep_drive.tscn",
	"res://scenes/credits.tscn",
	"res://scenes/title_screen.tscn", # centres the portrait art until title_bg_wide.png exists
	"res://scenes/prologue.tscn", # column centred, sky and snow extended to the sides
	"res://scenes/epilogue.tscn", # slides zoom like the maps; images fit the height; captions capped
	# Every full-screen scene is now wide-ready (Q2 done Dec 22).
]

## The zoom scene cameras were designed at (the editor value no longer matters:
## _fit_cameras sets every camera to PORTRAIT_ZOOM or LANDSCAPE_ZOOM). Kept for scripts
## that scale their own zoom by LANDSCAPE_ZOOM / SCENE_ZOOM, like the epilogue.
const SCENE_ZOOM := 1.5
## Camera zoom on a landscape screen. Higher = closer.
## At 2.0, a 16:9 screen shows about 284 x 160 of the world and a 4:3 screen about 213 x 160.
const LANDSCAPE_ZOOM := 2.0
## Camera zoom on portrait screens (phones held upright). Change it here for the whole game.
## 1.5 shows about 7 tiles across; 2.0 shows about 5.6, closer but cramped on a phone.
const PORTRAIT_ZOOM := 1.5

## Widest each panel gets on a wide screen, in game pixels (the portrait screen is 180 wide).
const DIALOGUE_MAX_WIDTH := 260.0
const TOAST_MAX_WIDTH := 160.0 # About its natural width, so it stays centred

var is_wide := false
var visible_size := Vector2(180, 320)

## Testing aid (debug runs only): F9 cycles Auto -> Portrait -> Landscape,
## so layouts can be checked without resizing the window.
enum Force { AUTO, PORTRAIT, LANDSCAPE }
var _force: int = Force.AUTO
var _pending := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.size_changed.connect(_schedule)
	get_tree().node_added.connect(_on_node_added)
	_schedule()


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_F9:
		_force = (_force + 1) % 3
		print("ScreenManager: test mode = ", Force.keys()[_force])
		_schedule()
		get_viewport().set_input_as_handled()


func _on_node_added(node: Node) -> void:
	# A new scene root: set the screen shape before the scene's own _ready() runs,
	# so anything it sizes from the viewport gets the right size.
	if node.get_parent() == get_tree().root and node != self and not node.scene_file_path.is_empty():
		_set_aspect_for(node)
		_schedule()
		if _fade_in_pending:
			_fade_in_pending = false
			_fade_in.call_deferred()
	elif node is Camera2D:
		_schedule() # A camera created during play (e.g. for a cutscene)


func _schedule() -> void:
	if _pending:
		return
	_pending = true
	_apply.call_deferred()


func _apply() -> void:
	_pending = false
	var scene := get_tree().current_scene
	if scene == null:
		return
	_set_aspect_for(scene)
	visible_size = get_tree().root.get_visible_rect().size
	_fit_cameras(scene)
	_fit_panel(scene.get_node_or_null("DialogueBox/DialoguePanel"), DIALOGUE_MAX_WIDTH)
	_fit_panel(scene.get_node_or_null("ItemToast/ToastPanel"), TOAST_MAX_WIDTH)
	if OS.is_debug_build():
		print("ScreenManager: window %s, wide=%s, visible %s, scene %s" % [get_tree().root.size, is_wide, visible_size, scene.scene_file_path.get_file()])
	layout_changed.emit(is_wide, visible_size)


func _set_aspect_for(scene: Node) -> void:
	var window := get_tree().root
	var landscape := window.size.x > window.size.y
	if _force == Force.PORTRAIT:
		landscape = false
	elif _force == Force.LANDSCAPE:
		landscape = true
	is_wide = landscape and WIDE_SCENES.has(scene.scene_file_path)
	var aspect := Window.CONTENT_SCALE_ASPECT_EXPAND if is_wide else Window.CONTENT_SCALE_ASPECT_KEEP_WIDTH
	if window.content_scale_aspect != aspect:
		window.content_scale_aspect = aspect


# --- Cameras ---

func _fit_cameras(scene: Node) -> void:
	for node in scene.find_children("*", "Camera2D", true, false):
		var cam := node as Camera2D
		if cam.get_viewport() != get_tree().root:
			continue # Leave cameras inside SubViewports (e.g. the planting cutscene) alone
		if cam.has_meta("sm_ignore"):
			continue # The scene sets this camera's zoom itself (e.g. the epilogue's slides)
		# Every map camera gets the same zoom, whatever its editor value, so moving
		# between scenes never jumps. Change PORTRAIT_ZOOM / LANDSCAPE_ZOOM to adjust.
		var target: float = LANDSCAPE_ZOOM if is_wide else PORTRAIT_ZOOM
		cam.zoom = Vector2(target, target)
		_fit_limits(cam, scene)


## Centres the camera on a map that is smaller than the view (e.g. the clinic on a wide
## screen) by widening its limits around the map's centre. Restores them otherwise.
func _fit_limits(cam: Camera2D, scene: Node) -> void:
	if not cam.has_meta("sm_limits"):
		cam.set_meta("sm_limits", [cam.limit_left, cam.limit_top, cam.limit_right, cam.limit_bottom])
	var original: Array = cam.get_meta("sm_limits")
	var map := _map_rect(original, scene)
	if map.size == Vector2.ZERO:
		return

	var view := visible_size / cam.zoom
	var left := int(original[0])
	var top := int(original[1])
	var right := int(original[2])
	var bottom := int(original[3])
	if is_wide and map.size.x < view.x:
		var cx := map.get_center().x
		left = floori(cx - view.x * 0.5)
		right = ceili(cx + view.x * 0.5)
	if is_wide and map.size.y < view.y:
		var cy := map.get_center().y
		top = floori(cy - view.y * 0.5)
		bottom = ceili(cy + view.y * 0.5)
	cam.limit_left = left
	cam.limit_top = top
	cam.limit_right = right
	cam.limit_bottom = bottom


## The map's area in world pixels: the camera's own limits if the scene set them,
## otherwise the tiles painted on the scene's ground layer.
func _map_rect(limits: Array, scene: Node) -> Rect2:
	var unlimited := absi(int(limits[0])) >= 1000000 or absi(int(limits[2])) >= 1000000
	if not unlimited:
		return Rect2(float(limits[0]), float(limits[1]), float(limits[2]) - float(limits[0]), float(limits[3]) - float(limits[1]))
	var layer := scene.get_node_or_null("GroundLayer") as TileMapLayer
	if layer == null or layer.tile_set == null:
		return Rect2()
	var used := layer.get_used_rect()
	if used.size == Vector2i.ZERO:
		return Rect2()
	var tile := Vector2(layer.tile_set.tile_size)
	var top_left := layer.to_global(Vector2(used.position) * tile)
	var bottom_right := layer.to_global(Vector2(used.end) * tile)
	return Rect2(top_left, bottom_right - top_left)


# --- UI panels ---

## On a wide screen, centres a full-width panel and caps its width so lines stay readable.
## Restores the panel's own layout on a portrait screen.
func _fit_panel(panel: Control, max_width: float) -> void:
	if panel == null:
		return
	if not panel.has_meta("sm_layout"):
		panel.set_meta("sm_layout", [panel.anchor_left, panel.anchor_right, panel.offset_left, panel.offset_right])
	var layout: Array = panel.get_meta("sm_layout")
	var original_width := visible_size.x * (float(layout[1]) - float(layout[0])) + float(layout[3]) - float(layout[2])
	if is_wide and original_width > max_width:
		panel.anchor_left = 0.5
		panel.anchor_right = 0.5
		panel.offset_left = -max_width * 0.5
		panel.offset_right = max_width * 0.5
	else:
		panel.anchor_left = float(layout[0])
		panel.anchor_right = float(layout[1])
		panel.offset_left = float(layout[2])
		panel.offset_right = float(layout[3])


# --- Scene fades ---
# ScreenManager.go(path) fades to black, changes scene, and the new scene fades in.
# Used by every door and map exit. Cutscenes keep their own fades and change scene directly.

const FADE_OUT_TIME := 0.25
const FADE_IN_TIME := 0.3
const FADE_COLOR := Color(0.02, 0.03, 0.06)

var _fade_rect: ColorRect
var _going := false
var _fade_in_pending := false


func go(scene_path: String) -> void:
	if _going:
		return # one change at a time, even if a door fires twice
	_going = true
	_ensure_fade()
	var t := create_tween()
	t.tween_property(_fade_rect, "color:a", 1.0, FADE_OUT_TIME)
	await t.finished
	_fade_in_pending = true
	if get_tree().change_scene_to_file(scene_path) != OK:
		push_warning("ScreenManager.go: couldn't open " + scene_path)
		_fade_in_pending = false
		_fade_in()
	_going = false


func _fade_in() -> void:
	_ensure_fade()
	await get_tree().process_frame # let the new scene place Rory and its camera first
	create_tween().tween_property(_fade_rect, "color:a", 0.0, FADE_IN_TIME)


func _ensure_fade() -> void:
	if is_instance_valid(_fade_rect):
		return
	var layer := CanvasLayer.new()
	layer.layer = 100 # above every scene's UI
	add_child(layer)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(FADE_COLOR, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade_rect)
