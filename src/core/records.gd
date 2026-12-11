class_name Records
## The best lap set on each circuit, kept between sessions in user://records.cfg. Shared by everyone who plays
## on this device, like the garage. One record per circuit, whatever the car.

const PATH := "user://records.cfg"

static var path := PATH         ## tests point this at a temporary file
static var _best := {}          ## track id -> {"time": float, "by": String}
static var _loaded := false


static func load_file() -> void:
	_loaded = true
	_best = {}
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	# Ignore anything of the wrong type or unknown (hand-edited file, or a circuit renamed since).
	var saved = cfg.get_value("records", "best", {})
	if not (saved is Dictionary):
		return
	var known := Catalog.all_tracks()
	for id in saved:
		var entry = saved[id]
		if not (id is String and id in known and entry is Dictionary):
			continue
		var time = entry.get("time")
		if typeof(time) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(time)) and float(time) > 0.0 \
				and entry.get("by") is String:
			_best[id] = {"time": float(time), "by": entry.by}


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("records", "best", _best)
	cfg.save(path)


static func _ensure() -> void:
	if not _loaded:
		load_file()


## Forget everything (tests); the next call loads `path` again.
static func reset(new_path := PATH) -> void:
	path = new_path
	_loaded = false


## The record lap of a circuit in seconds, or 0.0 when none has been set.
static func best(track_id: String) -> float:
	_ensure()
	return float(_best.get(track_id, {}).get("time", 0.0))


## Who holds the record of a circuit ("" when none has been set).
static func holder(track_id: String) -> String:
	_ensure()
	return _best.get(track_id, {}).get("by", "")


## Record `time` for a circuit if it beats the one held. Returns true when it does.
static func submit(track_id: String, time: float, by: String) -> bool:
	_ensure()
	if time <= 0.0 or not (track_id in Catalog.all_tracks()):
		return false
	var held := best(track_id)
	if held > 0.0 and time >= held:
		return false
	_best[track_id] = {"time": time, "by": by}
	save()
	return true
