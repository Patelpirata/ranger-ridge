extends GameScene
## Kathmandu Plaza (Act II): arrival, Dr. Tenzin's pharmacy door, the Jeep home, and the plaza NPCs.
## Attach to the KathmanduPlaza root node.

const PHARMACY_SCENE := "res://scenes/pharmacy_inside.tscn"
const DRIVE_SCENE := "res://scenes/jeep_drive.tscn"

@export var arrival_pos: Vector2 = Vector2(62, 122) # Where Rory steps out beside the Jeep
@export var pharmacy_door_pos: Vector2 = Vector2(130, 120) # Bottom of the pharmacy's wooden door
@export var pharmacy_door_size: Vector2 = Vector2(14, 10)
@export var walkable_area: Rect2 = Rect2(4, 116, 240, 54) # Rory stays inside this (keeps him off the painted buildings)
@export var interact_distance: float = 48.0

@onready var ground_layer: Node2D = get_node_or_null("GroundLayer")
@onready var props_layer: TileMapLayer = get_node_or_null("PropsLayer")
@onready var player: CharacterBody2D = get_node_or_null("WorldObjects/Player")
@onready var camera: Camera2D = get_node_or_null("WorldObjects/Player/Camera2D")
@onready var jeep: CollisionObject2D = get_node_or_null("WorldObjects/Jeep")
@onready var dialogue_box = get_node_or_null("DialogueBox")
@onready var item_toast = get_node_or_null("ItemToast")

# Plaza NPCs: node name under WorldObjects -> conversation in dialogue.json.
# What they say can change once Rory has the serum (see _npc_conversation).
const NPC_CONVERSATIONS := {
	"Krishna": "kathmandu_npc_krishna",
	"Sabitri": "kathmandu_npc_sabitri",
	"HariBaba": "kathmandu_npc_haribaba",
	"Asha": "kathmandu_npc_asha",
	"Bikash": "kathmandu_npc_bikash",
}
const KIDS_AFTER_SERUM := "kathmandu_npc_kids_after_serum"

var is_transitioning: bool = false
var door_area: Area2D


func _ready() -> void:
	var returning := _apply_incoming_spawn()
	if not returning and player:
		player.global_position = arrival_pos
		_stop_player_walk()

	_setup_camera_limits()
	_build_walk_bounds()
	_build_pharmacy_door()

	if jeep:
		jeep.input_pickable = true
		jeep.input_event.connect(_on_jeep_input_event)

	for npc_name: String in NPC_CONVERSATIONS.keys():
		var npc := get_node_or_null("WorldObjects/" + npc_name) as CollisionObject2D
		if npc:
			npc.input_pickable = true
			npc.input_event.connect(_on_npc_input_event.bind(npc, npc_name))

	if dialogue_box and dialogue_box.has_signal("dialogue_finished"):
		dialogue_box.dialogue_finished.connect(_on_dialogue_finished)
	if dialogue_box and dialogue_box.has_signal("event_triggered"):
		dialogue_box.event_triggered.connect(_on_dialogue_event)

	_fade_in(0.7)
	# Fresh arrival by Jeep (not coming back out of the pharmacy, not already holding the serum)
	if not returning and not GameState.has_item("sora_antidote"):
		get_tree().create_timer(0.8).timeout.connect(_play_dialogue_id.bind("act2_kathmandu_arrival"))


# --- Spawn, camera, bounds ---

func _apply_incoming_spawn() -> bool:
	if player == null:
		return false
	if not ("next_spawn_pos" in GameState and "next_facing_offset" in GameState):
		return false
	if GameState.next_facing_offset == -1 or GameState.next_spawn_pos == Vector2.ZERO:
		return false
	player.global_position = GameState.next_spawn_pos
	if "facing_col" in player:
		player.facing_col = GameState.next_facing_offset
	_stop_player_walk()
	GameState.next_spawn_pos = Vector2.ZERO
	GameState.next_facing_offset = -1
	return true

func _fade_in(duration: float) -> void:
	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 30
	add_child(fade_layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.color = Color(0.03, 0.05, 0.10, 1.0) # Same night-blue black as the drive's fade
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(rect)
	var tw := create_tween()
	tw.tween_property(rect, "color:a", 0.0, duration)
	tw.tween_callback(fade_layer.queue_free)

func _setup_camera_limits() -> void:
	if camera == null:
		return
	var area := Rect2()
	var has_area := false

	if ground_layer is Sprite2D:
		var spr := ground_layer as Sprite2D
		var r := spr.get_rect()
		area = Rect2(spr.to_global(r.position), r.size * spr.global_scale.abs())
		has_area = true
	elif ground_layer is TileMapLayer:
		var used := (ground_layer as TileMapLayer).get_used_rect()
		area = Rect2(Vector2(used.position) * 16.0, Vector2(used.size) * 16.0)
		has_area = true

	if props_layer and props_layer.get_used_rect().size != Vector2i.ZERO:
		var used := props_layer.get_used_rect()
		var props_rect := Rect2(Vector2(used.position) * 16.0, Vector2(used.size) * 16.0)
		area = area.merge(props_rect) if has_area else props_rect
		has_area = true

	if not has_area:
		return
	camera.limit_left = int(area.position.x)
	camera.limit_top = int(area.position.y)
	camera.limit_right = int(area.end.x)
	camera.limit_bottom = int(area.end.y)

	var view := get_viewport_rect().size
	if area.size.y < view.y:
		push_warning("Kathmandu Plaza is %d px tall but the screen is %d px; extend the paving below the backdrop." % [int(area.size.y), int(view.y)])


func _build_walk_bounds() -> void:
	var a := walkable_area
	var t: float = 16.0
	_add_wall(Rect2(a.position.x - t, a.position.y - t, a.size.x + t * 2.0, t)) # top (building line)
	_add_wall(Rect2(a.position.x - t, a.end.y, a.size.x + t * 2.0, t))          # bottom
	_add_wall(Rect2(a.position.x - t, a.position.y, t, a.size.y))               # left
	_add_wall(Rect2(a.end.x, a.position.y, t, a.size.y))                        # right


func _add_wall(rect: Rect2) -> void:
	var body := StaticBody2D.new()
	body.position = rect.get_center()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = rect.size
	shape.shape = box
	body.add_child(shape)
	add_child(body)


# --- Pharmacy door ---

func _build_pharmacy_door() -> void:
	door_area = get_node_or_null("WorldObjects/PharmacyDoor") as Area2D
	if door_area == null:
		door_area = Area2D.new()
		door_area.position = pharmacy_door_pos
		var shape := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = pharmacy_door_size
		shape.shape = box
		door_area.add_child(shape)
		add_child(door_area)
	door_area.body_entered.connect(_on_pharmacy_door_entered)


func _on_pharmacy_door_entered(body: Node) -> void:
	if is_transitioning or (dialogue_box and dialogue_box.is_active):
		return
	if body != player:
		return
	if not ResourceLoader.exists(PHARMACY_SCENE):
		push_warning("Kathmandu Plaza: pharmacy scene not found at " + PHARMACY_SCENE)
		player.global_position.y += 10.0
		_stop_player_walk()
		return
	is_transitioning = true
	get_tree().call_deferred("change_scene_to_file", PHARMACY_SCENE)


# --- Jeep ---

func _on_jeep_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	if not _is_tap_in_range(event, jeep, 56.0):
		return
	_consume_click()
	if not GameState.has_item("sora_antidote"):
		if item_toast:
			item_toast.show_item("Get the serum from Dr. Tenzin first!", 3, 2.4)
		return
	is_transitioning = true
	get_tree().call_deferred("change_scene_to_file", DRIVE_SCENE) # Drives home to the Clinic


# --- NPCs ---

func _on_npc_input_event(_viewport: Node, event: InputEvent, _shape_idx: int, npc: Node2D, npc_name: String) -> void:
	if not _is_tap_in_range(event, npc, interact_distance):
		return
	_consume_click()
	_play_lines(_npc_conversation(npc_name))


## Follows the novella: the kids ask about the leopards once Rory has the serum, and
## Sabitri gives the prayer flags on Rory's way back to the Jeep (only once).
func _npc_conversation(npc_name: String) -> Array:
	var has_serum: bool = GameState.has_item("sora_antidote")
	if npc_name in ["Asha", "Bikash"] and has_serum:
		return DialogueLoader.get_conversation(KIDS_AFTER_SERUM)
	var lines := DialogueLoader.get_conversation(NPC_CONVERSATIONS[npc_name])
	if npc_name == "Sabitri" and (not has_serum or GameState.has_item("prayer_flags")):
		return lines.slice(0, 1) # just her greeting; the flags come after the pharmacy
	return lines


func _on_dialogue_event(event_name: String) -> void:
	match event_name:
		"give_prayer_flags":
			if not GameState.has_item("prayer_flags"):
				GameState.add_item("prayer_flags")
				if item_toast:
					item_toast.show_item("Got Prayer Flags!", GameState.get_item_icon_frame("prayer_flags"), 3.0, GameState.get_item_icon("prayer_flags"))


# --- Dialogue & helpers ---

func _play_dialogue_id(conversation_id: String) -> void:
	_play_lines(DialogueLoader.get_conversation(conversation_id))


func _play_lines(lines: Array) -> void:
	if dialogue_box == null or lines.is_empty():
		return
	_set_player_frozen(true)
	dialogue_box.start_dialogue(lines)


func _on_dialogue_finished() -> void:
	_set_player_frozen(false)


func _is_tap_in_range(event: InputEvent, target: Node2D, max_dist: float) -> bool:
	if is_transitioning or (dialogue_box and dialogue_box.is_active):
		return false
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	return player != null and target != null and player.global_position.distance_to(target.global_position) <= max_dist
