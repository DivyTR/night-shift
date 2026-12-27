extends RefCounted
## Player settings, kept in user://settings.cfg (the browser's storage on the web):
## volumes, whether tips for new analysts are shown, and fullscreen.

const Audio := preload("res://scripts/audio/audio.gd")
const DEFAULT_PATH := "user://settings.cfg"

static var path := DEFAULT_PATH  ## Tests point this elsewhere.
static var master := 0.8
static var sfx := 0.8
static var ambience := 0.6
static var tips := true
static var fullscreen := false
static var screen_effects := true  ## Tiredness on screen: heavy eyelids, the coffee shakes.
static var look_3d := true  ## The office and the title in 3D; off is the pixel-art look.
static var first_person := true  ## The office through your own eyes; off, the camera stands back.
static var look_speed := 1.0  ## Mouse sensitivity.
static var fov := 58.0  ## Field of view in first person, top to bottom, in degrees.
static var seen_tips: Array = []  ## Tips already shown once.
static var _loaded := false


## Loads once per session (later calls do nothing) and applies the settings.
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		master = clampf(float(cfg.get_value("audio", "master", master)), 0.0, 1.0)
		sfx = clampf(float(cfg.get_value("audio", "sfx", sfx)), 0.0, 1.0)
		ambience = clampf(float(cfg.get_value("audio", "ambience", ambience)), 0.0, 1.0)
		tips = bool(cfg.get_value("game", "tips", tips))
		fullscreen = bool(cfg.get_value("display", "fullscreen", fullscreen))
		screen_effects = bool(cfg.get_value("display", "screen_effects", screen_effects))
		look_3d = bool(cfg.get_value("display", "look_3d", look_3d))
		first_person = bool(cfg.get_value("display", "first_person", first_person))
		look_speed = clampf(float(cfg.get_value("controls", "look_speed", look_speed)), 0.2, 3.0)
		fov = clampf(float(cfg.get_value("display", "fov", fov)), 45.0, 75.0)
		seen_tips = cfg.get_value("game", "seen_tips", [])
	apply()


## Volume by key ("master", "sfx", "ambience"), for the sliders.
static func volume(key: String) -> float:
	match key:
		"master":
			return master
		"sfx":
			return sfx
		"ambience":
			return ambience
	return 0.0


static func set_volume(key: String, v: float) -> void:
	match key:
		"master":
			master = v
		"sfx":
			sfx = v
		"ambience":
			ambience = v
	apply()


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master)
	cfg.set_value("audio", "sfx", sfx)
	cfg.set_value("audio", "ambience", ambience)
	cfg.set_value("game", "tips", tips)
	cfg.set_value("game", "seen_tips", seen_tips)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "screen_effects", screen_effects)
	cfg.set_value("display", "look_3d", look_3d)
	cfg.set_value("display", "first_person", first_person)
	cfg.set_value("controls", "look_speed", look_speed)
	cfg.set_value("display", "fov", fov)
	cfg.save(path)


static func apply() -> void:
	Audio.set_volume("Master", master)
	Audio.set_volume("SFX", sfx)
	Audio.set_volume("Ambience", ambience)
	if DisplayServer.get_name() != "headless":
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want:
			DisplayServer.window_set_mode(want)


## Forgets what was loaded (tests).
static func reset() -> void:
	_loaded = false
	master = 0.8
	sfx = 0.8
	ambience = 0.6
	tips = true
	fullscreen = false
	screen_effects = true
	look_3d = true
	first_person = true
	look_speed = 1.0
	fov = 58.0
	seen_tips = []
