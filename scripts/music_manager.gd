extends Node
## MusicManager (autoload).
## - Plays one music track at a time, crossfading between tracks.
## - Picks each scene's default track automatically (SCENE_TRACKS), unless the scene
##   chose its own music in _ready() with MusicManager.play(...).
## - Plays stingers on top of the music and ducks the music while they play.
## Tracks can be named short ("sanctuary") or by full path ("res://audio/music/sanctuary.ogg").
## Short names are looked up in audio/music/ first, then audio/sfx/ (stingers and sound effects).

const MUSIC_DIR := "res://audio/music/"
const SFX_DIR := "res://audio/sfx/"
const MUSIC_BUS := "Music"       # falls back to Master if the bus doesn't exist
const STINGER_BUS := "SFX"       # falls back to Master if the bus doesn't exist
const DEFAULT_FADE := 1.0        # seconds

## Tracks that play once instead of looping.
const ONE_SHOT := ["release", "credits", "spring"]

## Default track per scene. Scenes that share a track keep it playing without a restart.
## Check the paths against your project (the night scene is listed under both spellings).
const SCENE_TRACKS := {
	"res://scenes/title_screen.tscn": "title",
	"res://scenes/prologue.tscn": "title",
	"res://scenes/sanctuary.tscn": "sanctuary",
	"res://scenes/clinic_inside.tscn": "indoors",
	"res://scenes/ranger_inside.tscn": "indoors",
	"res://scenes/shed_inside.tscn": "indoors",
	"res://scenes/sanctuary_dorm.tscn": "indoors",
	"res://scenes/foothills.tscn": "foothills",
	"res://scenes/act_transition_night.tscn": "night",
	"res://scenes/act_transistion_night.tscn": "night",
	"res://scenes/act2_transition.tscn": "night",
	"res://scenes/ridge.tscn": "ridge",
	"res://scenes/jeep_drive.tscn": "urgent",
	"res://scenes/kathmandu_plaza.tscn": "kathmandu",
	"res://scenes/pharmacy_inside.tscn": "kathmandu",
	"res://scenes/glacier_pass.tscn": "glacier_pass",
	"res://scenes/summit_camp.tscn": "summit_camp",
	"res://scenes/credits.tscn": "credits",
	"res://scenes/epilogue.tscn": "spring",
}

var current_track: String = ""

var _players: Array[AudioStreamPlayer] = []
var _fade_db: Array[float] = [-80.0, -80.0]
var _fade_tweens: Array = [null, null]
var _active: int = 0
var _duck_db: float = 0.0
var _duck_tween: Tween
var _stinger: AudioStreamPlayer
var _scene_frame: int = -1
var _explicit_frame: int = -2


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # keep fading while the game is paused
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = _bus_or_master(MUSIC_BUS)
		p.volume_db = -80.0
		add_child(p)
		_players.append(p)
	_stinger = AudioStreamPlayer.new()
	_stinger.bus = _bus_or_master(STINGER_BUS)
	add_child(_stinger)
	get_tree().node_added.connect(_on_node_added)
	_apply_scene_track.call_deferred(get_tree().current_scene)


## Volumes change only during a fade or a duck, so they are set then, not every frame.
func _apply_volumes() -> void:
	for i in 2:
		_players[i].volume_db = _fade_db[i] + _duck_db


# --- Public API ---

## Switch to a track. Calling it in a scene's _ready() overrides that scene's default.
func play(track: String, fade: float = DEFAULT_FADE) -> void:
	_explicit_frame = Engine.get_process_frames()
	_play(track, fade)


func stop(fade: float = DEFAULT_FADE) -> void:
	current_track = ""
	_fade(_active, -80.0, fade, true)


## Play a short one-shot over the music, ducking the music while it plays.
func play_stinger(stinger: String, duck_db: float = -10.0) -> void:
	var stream := _load(stinger)
	if stream == null:
		return
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = false
	_stinger.stream = stream
	_stinger.play()
	if _duck_tween:
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.tween_method(_set_duck, _duck_db, duck_db, 0.15)
	_duck_tween.tween_interval(maxf(stream.get_length() - 0.6, 0.1))
	_duck_tween.tween_method(_set_duck, duck_db, 0.0, 0.6)


# --- Internals ---

func _play(track: String, fade: float) -> void:
	var path := _path(track)
	if path == current_track and _players[_active].playing:
		return   # same track already playing: keep it going
	var stream := _load(path)
	if stream == null:
		return
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = not ONE_SHOT.has(path.get_file().get_basename())
	var old := _active
	_active = 1 - _active
	var p := _players[_active]
	p.stream = stream
	_fade_db[_active] = -40.0 if fade > 0.0 else 0.0
	_apply_volumes()
	p.play()
	_fade(_active, 0.0, fade)
	_fade(old, -80.0, fade, true)
	current_track = path


func _fade(i: int, to_db: float, duration: float, stop_after: bool = false) -> void:
	if _fade_tweens[i]:
		_fade_tweens[i].kill()
	if duration <= 0.0:
		_fade_db[i] = to_db
		_apply_volumes()
		if stop_after:
			_players[i].stop()
		return
	var t := create_tween()
	t.tween_method(func(v: float) -> void:
		_fade_db[i] = v
		_apply_volumes(), _fade_db[i], to_db, duration)
	if stop_after:
		t.tween_callback(_players[i].stop)
	_fade_tweens[i] = t


func _set_duck(v: float) -> void:
	_duck_db = v
	_apply_volumes()


func _on_node_added(node: Node) -> void:
	if node.get_parent() == get_tree().root:
		_scene_frame = Engine.get_process_frames()
		_apply_scene_track.call_deferred(node)


func _apply_scene_track(node: Node) -> void:
	if node == null or not is_instance_valid(node) or node != get_tree().current_scene:
		return
	if _explicit_frame >= _scene_frame:
		return   # the scene already picked its own music in _ready()
	var track: String = SCENE_TRACKS.get(node.scene_file_path, "")
	if track != "":
		_play(track, DEFAULT_FADE)


func _path(track: String) -> String:
	if track.begins_with("res://"):
		return track
	var file := track if track.ends_with(".ogg") else track + ".ogg"
	if not ResourceLoader.exists(MUSIC_DIR + file) and ResourceLoader.exists(SFX_DIR + file):
		return SFX_DIR + file
	return MUSIC_DIR + file


func _load(track: String) -> AudioStream:
	var path := _path(track)
	if not ResourceLoader.exists(path):
		push_warning("MusicManager: missing audio file " + path)
		return null
	return load(path) as AudioStream


func _bus_or_master(bus_name: String) -> String:
	return bus_name if AudioServer.get_bus_index(bus_name) != -1 else "Master"
