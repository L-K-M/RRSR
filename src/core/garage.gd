class_name Garage
## The car collection, shared by everyone who plays on this device and kept between sessions in
## user://garage.cfg. Cars start locked except the 20 starters (Cars.MODELS); finishing on the podium of a
## season race wins one more, and the series champion wins a prize car from the class above the series.

const PATH := "user://garage.cfg"

static var path := PATH         ## tests point this at a temporary file
static var _unlocked := {}      ## id -> true
static var _last := {}          ## player slot (String) -> id of the car they last picked
static var _loaded := false


static func load_file() -> void:
	_loaded = true
	_unlocked = {}
	_last = {}
	for id in Cars.starters():
		_unlocked[id] = true
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	# Ignore anything of the wrong type or unknown (hand-edited or damaged file, or a car renamed since).
	var ids = cfg.get_value("garage", "unlocked", [])
	if ids is Array or ids is PackedStringArray:
		for id in ids:
			if id is String and Cars.has(id):
				_unlocked[id] = true
	var last = cfg.get_value("garage", "last", {})
	if last is Dictionary:
		for k in last:
			if last[k] is String and Cars.has(last[k]):
				_last[str(k)] = last[k]


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("garage", "unlocked", PackedStringArray(unlocked()))
	cfg.set_value("garage", "last", _last)
	cfg.save(path)


static func _ensure() -> void:
	if not _loaded:
		load_file()


## Forget everything (tests); the next call loads `path` again.
static func reset(new_path := PATH) -> void:
	path = new_path
	_loaded = false


static func is_unlocked(id: String) -> bool:
	_ensure()
	return _unlocked.has(id)


## Unlocked ids in roster order.
static func unlocked() -> Array[String]:
	_ensure()
	var out: Array[String] = []
	for id in Cars.ids():
		if _unlocked.has(id):
			out.append(id)
	return out


static func locked() -> Array[String]:
	_ensure()
	var out: Array[String] = []
	for id in Cars.ids():
		if not _unlocked.has(id):
			out.append(id)
	return out


static func count() -> int:
	return unlocked().size()


## Returns true if the car was locked before.
static func unlock(id: String) -> bool:
	_ensure()
	if _unlocked.has(id) or not Cars.has(id):
		return false
	_unlocked[id] = true
	save()
	return true


static func last_pick(slot: int) -> String:
	_ensure()
	return _last.get(str(slot), "")


static func set_last_pick(slot: int, id: String) -> void:
	_ensure()
	_last[str(slot)] = id
	save()
