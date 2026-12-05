extends Node
## Screenshots for review: computer-driven "players" race and the game saves frames of its own viewport.
## godot --fixed-fps 60 res://tests/shot.tscn -- <track> <players> <out-prefix> <t1,t2,...>

var race: Race
var times: Array = []
var prefix := "/tmp/shot"


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var track: String = a[0] if a.size() > 0 else "greenfield"
	var players := int(a[1]) if a.size() > 1 else 4
	prefix = a[2] if a.size() > 2 else prefix
	times = (a[3] if a.size() > 3 else "4,12").split(",")
	Game.humans.clear()
	for i in players:
		var d := Game.join("ai%d" % i)
		d.device = "ai"
	Game.start_quick(track)
	race = Race.new()
	add_child(race)


func _process(_dt: float) -> void:
	if race == null or race.track == null:
		return
	if not times.is_empty() and race.clock >= float(times[0]):
		var img := get_viewport().get_texture().get_image()
		var path := "%s_%s.png" % [prefix, times[0]]
		img.save_png(path)
		print("saved ", path, " ", img.get_size())
		times.remove_at(0)
		if times.is_empty():
			get_tree().quit()
