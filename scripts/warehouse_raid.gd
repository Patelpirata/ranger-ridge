extends Node2D
## Warehouse raid (Act III): plays after the Clinic debate, once Dr. Maya has faxed the ledger.
## It opens in Dr. Tenzin's pharmacy: the fax prints the ledger, the phone rings, and
## Inspector Shrestha reads the warehouse address. At "trucks_arrive" it cuts to the
## warehouse; the radio crackles, the Boss calls for Vex and Lina, and the Wildlife Bureau
## bursts in. Then the last night before the release.
##
## The pharmacy is pharmacy_inside.tscn, loaded under the Pharmacy node without its script
## (no player, no menus), so any change to the real pharmacy shows here too.
##
## Node names match the "Warehouse raid layout" tab. Anything missing is skipped.

const NEXT_SCENE := "res://scenes/act_transistion_night.tscn"
const PHARMACY_SCENE := "res://scenes/pharmacy_inside.tscn"
const RADIO_STANDING := "res://assets/tiles/warehouse_radio.png"
const PROPS_SHEET := "res://assets/tiles/warehouse_props.png"
const FRAME_RADIO_DOWN := 4
const FRAME_FAX := 6
const FRAME_FAX_PRINTING := 7

## Captain Gurung joins the Wildlife Bureau officers in the raid.
@export var show_captain: bool = true
## Camera zoom while the scene is in the pharmacy (the warehouse uses 1).
@export var pharmacy_zoom: float = 2.0
## Seconds for the officers to walk in from the bottom of the screen.
@export var walk_in_time: float = 0.9

@onready var radio: Sprite2D = get_node_or_null("Props/Radio")
@onready var fax: Sprite2D = get_node_or_null("Props/Fax")
@onready var ledger: Sprite2D = get_node_or_null("Props/Ledger")
@onready var inspector: Sprite2D = get_node_or_null("Characters/InspectorShrestha")
@onready var captain: Sprite2D = get_node_or_null("Characters/CaptainGurung")
@onready var officer1: Sprite2D = get_node_or_null("Characters/Officer1")
@onready var officer2: Sprite2D = get_node_or_null("Characters/Officer2")
@onready var camera: Camera2D = get_node_or_null("Camera2D")
# The pharmacy, placed away from the warehouse (e.g. at x 2000) so they never overlap.
@onready var pharmacy: Node2D = get_node_or_null("Pharmacy")
@onready var pharmacy_fax: Sprite2D = get_node_or_null("Pharmacy/Fax")
@onready var pharmacy_inspector: Sprite2D = _first_node(["Pharmacy/Inspector", "Pharmacy/InspectorShrestha"])
@onready var dialogue_box: Node = get_node_or_null("DialogueBox")
@onready var fade_layer: CanvasLayer = get_node_or_null("Fade")
@onready var black: ColorRect = _find_fade_rect()

var _finished := false
var _radio_tween: Tween


func _ready() -> void:
	if camera:
		camera.set_meta("sm_ignore", true) # keep zoom 1: the whole room, not the map zoom
		camera.make_current()
	# The Fade layer can stay hidden in the editor while you work; it's switched on here.
	if fade_layer:
		fade_layer.visible = true
	if black:
		black.visible = true
		black.color.a = 1.0
		black.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Props as the scene opens: radio standing on the table, fax idle, ledger on the table.
	if radio and ResourceLoader.exists(RADIO_STANDING):
		radio.texture = load(RADIO_STANDING)
		radio.hframes = 1
		radio.vframes = 1
		radio.frame = 0
		radio.visible = true
	if fax:
		fax.frame = FRAME_FAX
		fax.visible = true
	if ledger:
		ledger.visible = true

	# The cast waits below the screen until the trucks arrive.
	for person in [inspector, officer1, officer2, captain]:
		if person:
			person.visible = false
	if captain and not show_captain:
		captain = null

	if dialogue_box:
		dialogue_box.event_triggered.connect(_on_event)
		dialogue_box.dialogue_finished.connect(_finish)

	# Open in the pharmacy if it's set up; otherwise its lines play over black.
	if _build_pharmacy():
		_look_at_pharmacy()
		_fade_to(0.0, 0.8)
	await get_tree().create_timer(0.6).timeout
	if dialogue_box:
		dialogue_box.start_dialogue(DialogueLoader.get_conversation("act3_warehouse_raid"))
	else:
		_finish()


func _on_event(event_name: String) -> void:
	match event_name:
		"fax_printing":
			if pharmacy_fax:
				pharmacy_fax.frame = FRAME_FAX_PRINTING
		"phone_ring":
			if pharmacy_fax:
				pharmacy_fax.frame = FRAME_FAX # the last page is out
		"inspector_arrives":
			if pharmacy_inspector:
				pharmacy_inspector.modulate.a = 0.0
				pharmacy_inspector.visible = true
				create_tween().tween_property(pharmacy_inspector, "modulate:a", 1.0, 0.8)
		"trucks_arrive":
			_cut_to_warehouse()
		"warehouse_radio":
			_shake_radio()
			if fax:
				fax.frame = FRAME_FAX_PRINTING # the Boss's orders keep coming in
		"officers_burst_in":
			_burst_in()
		"fade_out":
			_fade_to(1.0, 1.0)


## Loads the pharmacy under the Pharmacy node, without its script, player or menus.
func _build_pharmacy() -> bool:
	if pharmacy == null or not ResourceLoader.exists(PHARMACY_SCENE):
		return false
	# Keep the pharmacy well away from the warehouse, or it draws over it.
	if pharmacy.global_position.distance_to(Vector2.ZERO) < 1000.0:
		pharmacy.global_position = Vector2(2000, 0)
	var room: Node = (load(PHARMACY_SCENE) as PackedScene).instantiate()
	room.set_script(null)
	for child in room.get_children():
		if child is CanvasLayer:
			child.queue_free() # its dialogue box, toast and logbook
	var player := room.get_node_or_null("WorldObjects/Player")
	if player:
		player.queue_free()
	var door := room.get_node_or_null("WorldObjects/PharmacyDoor") as Area2D
	if door:
		door.monitoring = false
	pharmacy.add_child(room)
	pharmacy.move_child(room, 0) # your Fax and Inspector draw on top of the room
	if pharmacy_fax:
		pharmacy_fax.frame = FRAME_FAX
	# The inspector isn't there yet: she arrives after Dr. Tenzin's call ("inspector_arrives").
	if pharmacy_inspector:
		pharmacy_inspector.visible = false
	return true


func _look_at_pharmacy() -> void:
	if camera == null:
		return
	var spot := get_node_or_null("Pharmacy/CameraSpot") as Node2D
	camera.global_position = spot.global_position if spot else pharmacy.global_position + Vector2(90, 100)
	camera.zoom = Vector2.ONE * pharmacy_zoom


## Fade to black, move the camera to the warehouse at zoom 1, fade back in.
func _cut_to_warehouse() -> void:
	if pharmacy == null or camera == null:
		_fade_to(0.0, 1.2)
		return
	_fade_to(1.0, 0.6)
	await get_tree().create_timer(0.7).timeout
	camera.position = Vector2.ZERO
	camera.zoom = Vector2.ONE
	pharmacy.visible = false
	_fade_to(0.0, 1.0)


## The radio rattles on the table while the Boss calls.
func _shake_radio() -> void:
	if radio == null:
		return
	var home := radio.position
	_radio_tween = create_tween().set_loops(6)
	_radio_tween.tween_property(radio, "position", home + Vector2(1, 0), 0.05)
	_radio_tween.tween_property(radio, "position", home + Vector2(-1, 0), 0.05)
	_radio_tween.finished.connect(func(): radio.position = home)


## Inspector Shrestha and the officers rush in from the bottom; the radio is knocked over.
func _burst_in() -> void:
	# Where each one stops: add these Marker2Ds under Markers to place them exactly.
	# The defaults stand them on the floor in front of the table, not on it.
	var start := _marker("EnterBottom", Vector2(0, 175))
	var plan := [
		[inspector, _marker("InspectorStop", Vector2(0, 132))],
		[officer1, _marker("Officer1Stop", Vector2(-52, 138))],
		[officer2, _marker("Officer2Stop", Vector2(56, 134))],
		[captain, _marker("CaptainStop", Vector2(-26, 148))],
	]
	var i := 0
	for step in plan:
		var person: Sprite2D = step[0]
		if person == null:
			continue
		person.global_position = start + Vector2(-24 + 16 * i, 0)
		person.visible = true
		_walk(person, step[1], walk_in_time + 0.12 * i)
		i += 1
	if _radio_tween:
		_radio_tween.kill()
	if radio and ResourceLoader.exists(PROPS_SHEET):
		radio.texture = load(PROPS_SHEET)
		radio.hframes = 4
		radio.vframes = 2
		radio.frame = FRAME_RADIO_DOWN
		create_tween().tween_property(radio, "position", radio.position + Vector2(-8, 14), 0.25) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if fax:
		fax.frame = FRAME_FAX


## Walks a character to a spot (world position), using the up walk frames (2-3) on the way,
## then faces up.
func _walk(person: Sprite2D, to: Vector2, time: float) -> void:
	var up_frame := 2
	var t := create_tween()
	t.tween_property(person, "global_position", to, time).set_trans(Tween.TRANS_SINE)
	var steps := maxi(int(time / 0.15), 1)
	for s in steps:
		t.parallel().tween_callback(func(): person.frame = up_frame + (s % 2)).set_delay(0.15 * s)
	t.tween_callback(func(): person.frame = up_frame)


## A marker's world position, so moving or scaling the Markers node doesn't throw it off.
func _marker(marker_name: String, fallback: Vector2) -> Vector2:
	var m := get_node_or_null("Markers/" + marker_name) as Node2D
	return m.global_position if m else fallback


func _find_fade_rect() -> ColorRect:
	var layer := get_node_or_null("Fade")
	if layer == null:
		return null
	for child in layer.get_children():
		if child is ColorRect:
			return child
	return null


func _first_node(paths: Array) -> Node:
	for path in paths:
		var n := get_node_or_null(str(path))
		if n:
			return n
	return null


func _fade_to(alpha: float, time: float) -> void:
	if black:
		create_tween().tween_property(black, "color:a", alpha, time)


## After the raid: the Syndicate is finished, then the last night before the release.
func _finish() -> void:
	if _finished:
		return
	_finished = true
	GameState.syndicate_arrested = true
	GameState.ledger_faxed = true
	if black and black.color.a < 1.0:
		_fade_to(1.0, 0.8)
		await get_tree().create_timer(0.8).timeout
	GameState.release_night_shown = true
	GameState.night_caption = {
		"title": "THE LAST NIGHT",
		"subtitle": "Snowdrop, Kanchen, Sora and Chomolung sleep in their pens one last time. At sunrise, they go home.",
	}
	GameState.autosave()
	get_tree().change_scene_to_file(NEXT_SCENE)
