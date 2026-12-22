class_name GameSettings
extends RefCounted
## Player settings (music, sounds, text speed), kept apart from the save game so that
## "Clear Save" never resets them. Stored in user://settings.cfg.
## GameState calls load_settings() at start-up, so the volumes are right from the first scene.

const PATH := "user://settings.cfg"
## Name shown in Settings, and seconds per letter for the dialogue box (0 = whole line at once).
const TEXT_SPEEDS := [["Slow", 0.08], ["Normal", 0.05], ["Fast", 0.025], ["Instant", 0.0]]

static var music: float = 0.8   # 0.0 to 1.0
static var sounds: float = 0.8  # 0.0 to 1.0
static var text_speed: int = 1  # index into TEXT_SPEEDS
static var save_slot: int = 1   # the save slot in use (1 to 3)
static var _loaded: bool = false


static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		music = clampf(float(cfg.get_value("audio", "music", music)), 0.0, 1.0)
		sounds = clampf(float(cfg.get_value("audio", "sounds", sounds)), 0.0, 1.0)
		text_speed = clampi(int(cfg.get_value("text", "speed", text_speed)), 0, TEXT_SPEEDS.size() - 1)
		save_slot = clampi(int(cfg.get_value("save", "slot", save_slot)), 1, 3)
	apply_audio()


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", music)
	cfg.set_value("audio", "sounds", sounds)
	cfg.set_value("text", "speed", text_speed)
	cfg.set_value("save", "slot", save_slot)
	cfg.save(PATH)


static func apply_audio() -> void:
	_set_bus("Music", music)
	_set_bus("SFX", sounds)


static func seconds_per_letter() -> float:
	load_settings()
	return float(TEXT_SPEEDS[text_speed][1])


static func text_speed_name() -> String:
	return str(TEXT_SPEEDS[text_speed][0])


static func _set_bus(bus_name: String, volume: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, volume <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(volume, 0.001)))
