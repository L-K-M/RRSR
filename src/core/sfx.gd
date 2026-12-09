extends Node
## Sound effects: a small pool of players for one-shots, an engine loop per human car (pitch follows speed).

const NAMES := ["engine", "skid", "rocket", "boom", "wreck", "mine", "bump", "beep", "go", "move", "select",
	"buy", "error", "splash", "boost", "fanfare"]
const POOL := 10
const MUSIC_BUS := &"Music"
const EFFECTS_BUS := &"Effects"
const QUIT_WAIT_USEC := 500_000   ## about the longest the game waits for the audio thread at exit
const MIX_STEP_FRAMES := 512      ## the audio server mixes in steps of this many frames (its buffer_size)

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _engines := {}      ## Car -> AudioStreamPlayer
var _last := {}         ## name -> time last played (no machine-gun repeats)
var _music: AudioStreamPlayer
var _music_name := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in NAMES:
		var p := "res://assets/sfx/%s.wav" % n
		if ResourceLoader.exists(p):
			_streams[n] = load(p)
	apply_volumes()
	for i in POOL:
		var a := AudioStreamPlayer.new()
		a.bus = EFFECTS_BUS
		add_child(a)
		_pool.append(a)
	_music = AudioStreamPlayer.new()
	_music.bus = MUSIC_BUS
	add_child(_music)


func apply_volumes() -> void:
	_set_bus_volume(MUSIC_BUS, float(Game.settings.music))
	_set_bus_volume(EFFECTS_BUS, float(Game.settings.sfx))


func _set_bus_volume(bus: StringName, volume: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(index, volume <= 0.0)
	AudioServer.set_bus_volume_db(index, linear_to_db(clampf(volume, 0.001, 1.0)))


## On quitting: stop every sound, then wait until the audio thread has mixed again. Godot's audio server lets go
## of a stopped sound only in its next mix step, and the engine shuts the server down soon after freeing the
## scene tree, usually before that step: a sound still playing (the music) was then reported as leaked at exit.
## Leaving the tree only pauses a player; it stops when freed, later still.
func _exit_tree() -> void:
	for a in get_children():
		if a is AudioStreamPlayer:
			a.stop()
	var stopped := Time.get_ticks_usec()
	if AudioServer.get_time_since_last_mix() * 1_000_000.0 > QUIT_WAIT_USEC:
		return   # the audio thread is not mixing: waiting would not help
	# The driver asks for sound in batches of its own size, and a mix step runs only once the frames of the last
	# step are used up, so a batch can pass without one. Wait instead until the batches begun since the stop span
	# a step's worth of time. That takes at least two of them, and two batches of the drivers' usual sizes (441
	# frames or more) use up a step. Smaller batches, from an output latency set below about 5 ms, can fall short
	# if the audio thread stalls between them; the warning then comes back, nothing worse.
	var step_usec := MIX_STEP_FRAMES * 1_000_000.0 / AudioServer.get_mix_rate()
	var first := -1.0
	while Time.get_ticks_usec() - stopped < QUIT_WAIT_USEC:
		# Read the clock before asking (which waits for a batch in progress), so a batch can only seem to begin
		# earlier than it did.
		var now := Time.get_ticks_usec()
		var began := now - AudioServer.get_time_since_last_mix() * 1_000_000.0
		if began > stopped:
			if first < 0.0:
				first = began
			elif began - first >= step_usec:
				return
		OS.delay_msec(1)


## Background music by name (assets/music/<name>.mp3), looping; keeps playing if it is already on.
func music(name: String) -> void:
	if name == _music_name and _music.playing:
		return
	var p := "res://assets/music/%s.mp3" % name
	if not ResourceLoader.exists(p):
		return
	var st: AudioStreamMP3 = load(p)
	st.loop = true
	_music_name = name
	_music.stream = st
	_music.volume_db = -6.0
	_music.play()


func play(name: String, volume_db := 0.0, pitch := 1.0, min_gap := 0.05) -> void:
	if not _streams.has(name):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(name, -10.0)) < min_gap:
		return
	_last[name] = now
	var a := _pool[_next]
	_next = (_next + 1) % POOL
	a.stream = _streams[name]
	a.volume_db = volume_db
	a.pitch_scale = pitch
	a.play()


func _process(_dt: float) -> void:
	# The race stops calling engine_update() while the game is paused; silence the engines here.
	if get_tree().paused:
		for a in _engines.values():
			a.stream_paused = true


func engine_start(car: Node) -> void:
	if not _streams.has("engine") or _engines.has(car):
		return
	var a := AudioStreamPlayer.new()
	a.bus = EFFECTS_BUS
	a.stream = _streams.engine
	a.volume_db = -14.0
	add_child(a)
	a.play()
	_engines[car] = a


func engine_update(car: Node, speed_k: float, on: bool) -> void:
	var a: AudioStreamPlayer = _engines.get(car)
	if a == null:
		return
	a.stream_paused = not on or get_tree().paused
	a.pitch_scale = 0.7 + clampf(speed_k, 0.0, 1.4) * 0.9


func engines_stop() -> void:
	for a in _engines.values():
		a.queue_free()
	_engines.clear()
