extends Node
## Sound effects: a small pool of players for one-shots, an engine loop per human car (pitch follows speed).

const NAMES := ["engine", "skid", "rocket", "boom", "wreck", "mine", "bump", "beep", "go", "move", "select",
	"buy", "error", "splash", "boost", "fanfare"]
const POOL := 10
const QUIT_WAIT_USEC := 500_000   ## longest the game waits at exit for the audio thread, which mixes every ~10 ms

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
	for i in POOL:
		var a := AudioStreamPlayer.new()
		add_child(a)
		_pool.append(a)
	_music = AudioStreamPlayer.new()
	add_child(_music)


## On quitting: stop every sound, then wait for the audio thread to start a mix. Godot's audio server lets go of
## a stopped sound only in its next mix and shuts down without one, so a sound still playing (the music) was
## reported as leaked at exit. Leaving the tree only pauses a player; it stops when freed, too late for a mix.
func _exit_tree() -> void:
	for a in get_children():
		if a is AudioStreamPlayer:
			a.stop()
	var stopped := Time.get_ticks_usec()
	while Time.get_ticks_usec() - stopped < QUIT_WAIT_USEC:
		# The clock is read before asking, so the last mix can only seem to begin earlier than it did. A pass means
		# one began after the stop, and the audio server finishes a mix before it shuts down.
		var now := Time.get_ticks_usec()
		if now - int(AudioServer.get_time_since_last_mix() * 1_000_000.0) > stopped:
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
	_music.volume_db = -6.0 + linear_to_db(maxf(float(Game.settings.music), 0.001))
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
	a.volume_db = volume_db + linear_to_db(maxf(float(Game.settings.sfx), 0.001))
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
	a.stream = _streams.engine
	a.volume_db = -14.0 + linear_to_db(maxf(float(Game.settings.sfx), 0.001))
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
