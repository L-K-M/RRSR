extends Node
## End-to-end run through the real screens with simulated key presses: title, join two keyboard players,
## a full Rookie season (1-lap races, autopilot), press room, shop, standings, podium. Saves a screenshot
## of every screen. godot --fixed-fps 60 res://tests/flow.tscn -- <out-prefix>

func _ready() -> void:
	var d := preload("res://tests/flow_driver.gd").new()
	var a := OS.get_cmdline_user_args()
	d.prefix = a[0] if a.size() > 0 else "/tmp/flow"
	get_tree().root.add_child.call_deferred(d)
	get_tree().change_scene_to_file.call_deferred("res://src/ui/title.tscn")
