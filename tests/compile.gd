extends Node
## Loads every script and scene inside the running project (autoloads present) and reports failures.
## godot --headless res://tests/compile.tscn

func _ready() -> void:
	var bad := 0
	for f in _files("res://src") + _files("res://tests"):
		if not (f.ends_with(".gd") or f.ends_with(".tscn")):
			continue
		var r := load(f)
		if r == null or (r is GDScript and not (r as GDScript).can_instantiate()):
			print("FAIL ", f)
			bad += 1
	print("COMPILE %s (%d failures)" % ["OK" if bad == 0 else "FAILED", bad])
	get_tree().quit(1 if bad > 0 else 0)


func _files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_files(dir + "/" + d))
	return out
