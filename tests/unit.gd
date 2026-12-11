extends Node
## Headless regression tests for game rules (season, money, press room, input), one function per bug.
## godot --headless res://tests/unit.tscn   → prints "UNIT DONE failures=0", exit code 1 on any failure.
## godot --headless res://tests/unit.tscn -- --shard=K/N runs every Nth test from the Kth (0-based); tests/unit.sh
## runs all N shards in parallel processes, each with its own garage file.
## An error logged while a test runs fails it too, unless the test expects it (expect_error). A script error stops
## the test function and the runner goes on to the next, so without this a test that crashed passed, with its
## remaining checks never run.

var failures := 0
var _name := ""
var _errors := _ErrorLog.new()
var _expected: Array[String] = []


## Collects the errors Godot logs (script errors, push_error, engine errors), not warnings. Godot may log from
## any thread.
class _ErrorLog extends Logger:
	var _mutex := Mutex.new()
	var _seen: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		var at := "%s:%d in %s" % [file, line, function]
		for bt in script_backtraces:
			if bt.get_frame_count() > 0:
				at = "%s:%d in %s" % [bt.get_frame_file(0), bt.get_frame_line(0), bt.get_frame_function(0)]
				break
		_mutex.lock()
		_seen.append("%s%s (%s)" % [code, "" if rationale.is_empty() else ": " + rationale, at])
		_mutex.unlock()

	func take() -> Array[String]:
		_mutex.lock()
		var out := _seen
		_seen = []
		_mutex.unlock()
		return out


func _ready() -> void:
	var shard := _shard(OS.get_cmdline_user_args())
	if shard.y < 1:
		print("UNIT ERROR: expected --shard=K/N with 0 <= K < N, got %s" % " ".join(OS.get_cmdline_user_args()))
		get_tree().quit(2)
		return
	if shard.y > 1:
		_test_garage = "user://test_garage_%d.cfg" % shard.x
		_test_records = "user://test_records_%d.cfg" % shard.x
		print("UNIT SHARD %d/%d" % [shard.x, shard.y])
	# Tests build against the defaults, never the player's saved file: a saved COMPUTER DRIVERS level or
	# lap count must not change what the suite builds. Individual tests set what they need.
	Game.settings = Game.DEFAULT_SETTINGS.duplicate()
	OS.add_logger(_errors)
	var index := -1
	for m in get_method_list():
		var n: String = m.name
		if n.begins_with("test_"):
			index += 1
			if index % shard.y != shard.x:
				continue
			_name = n
			_reset()
			var t0 := Time.get_ticks_msec()
			call(n)
			print("TIME %s %.3f" % [n, (Time.get_ticks_msec() - t0) / 1000.0])
			_check_errors()
	print("UNIT DONE failures=%d" % failures)
	_reset()
	OS.remove_logger(_errors)
	get_tree().quit(1 if failures > 0 else 0)


## The shard to run from the user arguments: Vector2i(K, N) for "--shard=K/N", (0, 1) without one, and
## (0, 0) for a malformed one.
static func _shard(args: PackedStringArray) -> Vector2i:
	for a in args:
		if not a.begins_with("--shard="):
			continue
		var parts := a.trim_prefix("--shard=").split("/")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			return Vector2i.ZERO
		var k := parts[0].to_int()
		var n := parts[1].to_int()
		return Vector2i(k, n) if n >= 1 and k >= 0 and k < n else Vector2i.ZERO
	return Vector2i(0, 1)


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL %s: %s" % [_name, what])


## The test is about to cause an error whose message contains `what`. That error is not a failure, but it must
## happen.
func expect_error(what: String) -> void:
	_expected.append(what)


## Fails the test once for each error logged while it ran, other than the ones it expected, and once for each
## expected error that never came.
func _check_errors() -> void:
	for e in _errors.take():
		var i := _expected.find_custom(func(w: String) -> bool: return w in e)
		if i >= 0:
			_expected.remove_at(i)
			print("EXPECTED %s: %s" % [_name, e])
			continue
		failures += 1
		print("FAIL %s: error: %s" % [_name, e])
	for w in _expected:
		failures += 1
		print("FAIL %s: expected an error about \"%s\"" % [_name, w])
	_expected.clear()


## Never the player's real garage or records, and one per shard: shards run at the same time in one user:// folder.
var _test_garage := "user://test_garage.cfg"
var _test_records := "user://test_records.cfg"


func _reset() -> void:
	DirAccess.remove_absolute(_test_garage)
	Garage.reset(_test_garage)
	DirAccess.remove_absolute(_test_records)
	Records.reset(_test_records)
	Game.new_unlocks = []
	Game.humans.clear()
	Game.field.clear()
	Game.last_order = []
	Game.quick = false
	Game.quick_rules = Game.QuickRules.CLASSIC
	Game.autopilot = false


func _human(device: String) -> Driver:
	return Game.join(device)


## A tap in the shop header must not buy the first visible row.
func test_touch_shop_header_is_outside_list() -> void:
	for count in [1, 5]:
		Game.humans.clear()
		var d := _human("touch")
		for i in range(1, count):
			_human("joy:%d" % i)
		Game.start_season(0)
		d.damage = 5.0
		var money := d.money
		var shop: Control = load("res://src/ui/shop.gd").new()
		add_child(shop)
		var panel: Rect2 = shop._panel_rect(0)
		var row_start := Vector2(panel.get_center().x, panel.position.y + (40 if count == 1 else 38))
		shop._on_tap(row_start - Vector2.DOWN)
		check(d.damage == 5.0 and d.money == money, "shop header bought a repair with %d players" % count)
		shop._on_tap(row_start)
		check(d.damage == 0.0 and d.money == money - 5 * Catalog.REPAIR_PER_POINT, "first row did not repair")
		shop.free()


# --- Test runner ----------------------------------------------------------------

## The runner sees the errors logged during a test: a test that stopped on a script error passed before. This
## one expects its error, so it passes, and prints the error below.
func test_runner_sees_errors() -> void:
	expect_error("unit runner self-check")
	push_error("unit runner self-check: this error is expected")


## tests/unit.sh splits the suite with --shard=K/N; anything else malformed must stop the run, not run nothing.
func test_runner_reads_its_shard() -> void:
	check(_shard(PackedStringArray()) == Vector2i(0, 1), "no shard argument does not run everything")
	check(_shard(PackedStringArray(["--shard=2/4"])) == Vector2i(2, 4), "--shard=2/4 misread")
	for bad in ["--shard=4/4", "--shard=-1/4", "--shard=1/0", "--shard=x/4", "--shard=1"]:
		check(_shard(PackedStringArray([bad])) == Vector2i.ZERO, "%s accepted" % bad)


# --- Season and money -----------------------------------------------------------

## A new season must not reuse the press-room interview cached for the same round of an earlier season
## (it held a Driver from the old season, who got the money).
func test_press_pick_is_per_season() -> void:
	var devices := ["kb_a", "kb_b", "joy:0", "joy:1"]
	var old := {}
	for n in range(1, 5):
		# Find a field size that gets an interview in round 1.
		_reset()
		Press._picked = {}
		for i in n:
			_human(devices[i])
		Game.start_season(0)
		Game.last_order = Game.grid_order()
		Game.finish_race(Game.last_order)
		old = Press.pick()
		if not old.is_empty():
			break
	check(not old.is_empty(), "no interview in any setup")
	var count := Game.humans.size()
	_reset()
	for i in count:
		_human(devices[i])
	Game.start_season(0)
	Game.last_order = Game.grid_order()
	Game.finish_race(Game.last_order)
	var d := Press.pick()
	check(d.is_empty() or d.player in Game.humans, "interview for a driver from an earlier season")


## Only players who drove in the race can be interviewed, not one knocked out in an earlier round.
func test_press_skips_players_who_did_not_race() -> void:
	var a := _human("kb_a")
	var b := _human("kb_b")
	Game.start_season(0)
	a.last_pos = 5      # stale result from an earlier round
	a.out = true
	var order := Game.grid_order()
	check(not (a in order), "an eliminated driver is on the grid")
	for r in 8:
		Game.round_index = r % 3
		Game.season_id += 1
		Game.finish_race(order)
		var d := Press.pick()
		check(d.is_empty() or d.player == b, "interviewed a player who did not race")


## A licence can be bought back once per season, and a lone player who is out can still reach the shop.
func test_licence_buy_back_once() -> void:
	var a := _human("kb_a")
	Game.start_season(0)
	a.out = true
	a.licence = 0
	a.money = Catalog.LICENCE_PRICE
	check(Game.can_buy_licence(a), "cannot buy a licence")
	check(not Game.season_over(), "season over although the player can buy a licence back")
	a.licence_bought = true
	check(not Game.can_buy_licence(a), "a second licence is for sale")
	check(Game.season_over(), "season goes on with every human out for good")
	Game.start_season(0)
	check(not a.licence_bought, "licence purchase carried into a new season")


func test_season_over_at_last_round() -> void:
	_human("kb_a")
	Game.start_season(0)
	Game.round_index = Game.series_length() - 1
	check(Game.season_over(), "season not over after the last round")
	Game.round_index = 0
	check(not Game.season_over(), "season over after round 1")


func test_four_complete_cups() -> void:
	check(Catalog.SERIES.size() == 4, "expected four cups")
	var tracks := Catalog.all_tracks()
	check(tracks.size() == 16 + Catalog.QUICK_RACE_TRACKS.size(), "expected sixteen cup races and the quick-race circuits")
	for id in Catalog.QUICK_RACE_TRACKS:
		check(not Track.load_file(id).is_empty(), "missing quick-race track %s" % id)
		check(Catalog.SERIES.all(func(cup): return not id in cup.tracks), "quick-race track %s is in a cup" % id)
	var seen := {}
	for cup in Catalog.SERIES:
		check(cup.tracks.size() == 4, "%s does not have four races" % cup.name)
		for id in cup.tracks:
			check(not seen.has(id), "duplicate cup track %s" % id)
			seen[id] = true
			var track_data := Track.load_file(id)
			check(not track_data.is_empty(), "missing track %s" % id)
			var profile: Array = track_data.get("width_profile", [])
			if not profile.is_empty():
				check(profile[0][0] == 0 and profile[-1][0] == 1 and profile[0][1] == profile[-1][1], "%s width profile does not loop" % id)
				for i in range(1, profile.size()):
					check(profile[i][0] > profile[i - 1][0] and profile[i][1] >= 0.6 and profile[i][1] <= 1.5, "%s has invalid width profile" % id)
	var player := _human("kb_a")
	Game.start_season(0)
	for round in 3:
		var order := Game.grid_order()
		order.erase(player)
		order.append(player)
		Game.finish_race(order)
		check(not player.out and not Game.season_over(), "poor finish ended cup in round %d" % (round + 1))
		check(Game.next_round(), "cup ended before fourth race")
	check(Game.round_index == 3 and Game.season_over(), "fourth race is not the last")


func test_quick_race_pages_reach_all_circuits() -> void:
	Game.quick = true
	Devices._now = {}
	Devices._prev = {}
	var screen = load("res://src/ui/select.tscn").instantiate()
	add_child(screen)
	check(screen._labels().size() == Catalog.all_tracks().size(), "quick race does not list all tracks")
	var width: float = screen.get_viewport_rect().size.x
	var previous: Vector2 = screen._page_button(width, 0).get_center()
	var next: Vector2 = screen._page_button(width, 1).get_center()
	screen._on_tap(previous)
	check(screen.sel == 0, "previous changed the selection on the first page")
	screen._on_tap(next)
	check(screen.sel == 8, "next page did not select the ninth track")
	screen._on_tap(next)
	check(screen.sel == 16 and screen._tracks[16] == Catalog.QUICK_RACE_TRACKS[0], "third page did not reach the quick-race circuits")
	screen._on_tap(next)
	check(screen.sel == 16, "next changed the selection on the last page")
	screen._on_tap(previous)
	check(screen.sel == 8, "previous page did not return to the ninth track")
	screen._on_tap(previous)
	check(screen.sel == 0, "previous page did not return to first track")
	screen.free()


func test_quick_race_rules_follow_the_selected_cars() -> void:
	var player := _human("kb_a")
	Game.start_quick("wrecking_yard", Game.QuickRules.STOCK)
	player.model = Cars.of_classes(["S"])[0]
	var chosen := player.model
	Game.fit_quick_field()
	check(Game.quick_rules == Game.QuickRules.STOCK and player.model == chosen,
		"fitting the field reset the rules or the player's car")
	for driver in Game.field:
		check(driver.ammo == Game.STOCK_AMMO and not driver.ram, "Stock car has a combat loadout")
	Game.start_quick("wrecking_yard", Game.QuickRules.MAYHEM)
	Game.fit_quick_field()
	for driver in Game.field:
		check(driver.ammo == Game.MAYHEM_AMMO and driver.ram, "Mayhem loadout missing from a car")
	player.ammo.rocket -= 1
	check(Game.field[1].ammo.rocket == Game.MAYHEM_AMMO.rocket, "cars share an ammo dictionary")
	Game.start_season(0)
	check(Game.quick_rules == Game.QuickRules.CLASSIC and player.ammo == Catalog.START_AMMO and not player.ram,
		"Quick Race rules leaked into a cup")


func test_rules_change_supply_docks() -> void:
	for rules in [Game.QuickRules.STOCK, Game.QuickRules.MAYHEM]:
		Game.start_quick("wrecking_yard", rules)
		var r := Race.new()
		r.headless = true
		add_child(r)
		r.setup(Game.track_id(), Game.grid_order(), 2)
		var box: Dictionary = r.pickups.boxes[0]
		if rules == Game.QuickRules.STOCK:
			check(r.pickups.boxes.all(func(b): return b.item == "boost"), "Stock spawned a weapon")
		var car := r.cars[0]
		car.global_position = box.pos
		r.pickups.tick(0.0, [car])
		var expected: float = Race.MAYHEM_REFILL if rules == Game.QuickRules.MAYHEM else r.pickups.RESPAWN
		check(is_equal_approx(box.cooldown, expected), "supply dock has the wrong refill time")
		r.pickups.tick(expected, [])
		if rules == Game.QuickRules.STOCK:
			check(box.item == "boost", "Stock dock recharged with a weapon")
		_drop(r)


## Results pay bonuses for the fastest lap and the most wrecks caused (DESIGN.md "Results").
func test_bonuses() -> void:
	var a := _human("kb_a")
	Game.start_season(1)
	var order := Game.grid_order()
	for d in order:
		d.best_lap = 30.0
		d.last_hits = 0
	order[3].best_lap = 25.0
	order[5].last_hits = 2
	var money := {}
	for d in order:
		money[d] = d.money
	Game.finish_race(order)
	var mult: float = Catalog.SERIES[1].prize
	check(order[3].money - money[order[3]] == int(Catalog.PRIZES[3] * mult) + int(Catalog.FASTEST_LAP_BONUS * mult), "fastest lap bonus")
	check(order[5].money - money[order[5]] == int(Catalog.PRIZES[5] * mult) + int(Catalog.MOST_HITS_BONUS * mult), "most hits bonus")
	check(order[0].last_bonus == 0, "bonus for nothing")
	order[6].last_hits = 2
	check(Game.most_hits(order) == null, "most-hits bonus on a tie")
	check(a in order, "human not on the grid")


## Settings with the wrong type (hand-edited file) are ignored instead of breaking the options screen.
func test_settings_type_check() -> void:
	var keep := Game.settings.duplicate()
	var path := "user://unit_settings.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "laps", "four")
	cfg.set_value("settings", "cars", 6)
	cfg.set_value("settings", "sfx", 1)
	cfg.save(path)
	Game._load_settings(path)
	check(typeof(Game.settings.laps) == TYPE_INT and Game.settings.laps == keep.laps, "string laps accepted")
	check(Game.settings.cars == 6, "valid value ignored")
	check(typeof(Game.settings.sfx) == TYPE_FLOAT, "int volume not converted")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Game.settings = keep


## COMPUTER DRIVERS shifts the field: EASY drivers keep to a slower pace and are calmer, HARD ones are faster and
## bolder. The draws are the same at every level, so the same drivers race the same cars and NORMAL keeps each
## series' numbers.
func test_driver_level_shifts_the_field() -> void:
	var keep := Game.settings.duplicate()
	_human("kb_a")
	var fields := {}
	for level in Game.DriverLevel.values():
		Game.settings.drivers = level
		Game.start_season(1)
		fields[level] = Game.field.filter(func(d): return not d.human)
	var easy: Array = fields[Game.DriverLevel.EASY]
	var normal: Array = fields[Game.DriverLevel.NORMAL]
	var hard: Array = fields[Game.DriverLevel.HARD]
	for i in normal.size():
		check(easy[i].name == normal[i].name and hard[i].model == normal[i].model, "the level changed who races what")
		check(easy[i].skill == normal[i].skill and is_equal_approx(hard[i].skill, normal[i].skill + 0.04),
			"skill %.3f / %.3f / %.3f not set by the level" % [easy[i].skill, normal[i].skill, hard[i].skill])
		check(easy[i].pace < 1.0 and normal[i].pace == 1.0 and hard[i].pace == 1.0,
			"pace %.2f / %.2f / %.2f not set by the level" % [easy[i].pace, normal[i].pace, hard[i].pace])
		check(easy[i].aggression < normal[i].aggression and hard[i].aggression >= normal[i].aggression,
			"aggression not scaled by the level")
	Game.settings = keep


## An EASY driver eases off on open road but takes a gap or a jump flat out, so it clears it like anyone else.
func test_easy_driver_keeps_its_pace_except_before_a_jump() -> void:
	for n in get_children():
		if n is Race and n.is_queued_for_deletion():
			n.free()   # races dropped by earlier tests still share the physics space
	var r := _race("pretzel_flyover")
	var t := r.track
	var jump: Dictionary = t.drop_jumps[0]
	var car: Car = r.cars[0]
	var ai: AIDriver = r.ai[car]
	for case in [[1.0, 600.0, 1.0], [0.9, 600.0, 0.9], [0.9, 150.0, 1.0]]:
		car.driver.pace = case[0]
		var o := fposmod(float(jump.from) - case[1], t.length)
		car.place_at(t.point_at(o), t.heading_at(o), o)
		car.velocity = Vector2.ZERO
		ai.think(car, r.cars, 1.0 / 60.0)
		check(is_equal_approx(car.controls.throttle, case[2]),
			"pace %.1f, %d px before the jump: throttle %.2f, not %.2f" % [case[0], case[1], car.controls.throttle, case[2]])
	r.free()


## The saved COMPUTER DRIVERS level stays within the option's values, and the Options row steps through them.
func test_driver_level_setting() -> void:
	var keep := Game.settings.duplicate()
	var keep_path := Game.settings_path
	var path := _test_garage.replace("garage", "drivers_settings")   # one file per shard, never the real settings
	Game.settings_path = path
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "drivers", 7)
	cfg.save(path)
	Game._load_settings(path)
	check(Game.settings.drivers == Game.DriverLevel.HARD, "saved level %s outside the option" % Game.settings.drivers)
	cfg.set_value("settings", "drivers", "easy")
	cfg.save(path)
	Game._load_settings(path)
	check(Game.settings.drivers == Game.DriverLevel.HARD, "a level of the wrong type replaced a valid one")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Game.settings.drivers = Game.DriverLevel.NORMAL
	var screen: Screen = preload("res://src/ui/options.gd").new()
	add_child(screen)
	screen.sel = screen._ids().find("drivers")
	Devices.inject("kb_a", "right")
	Devices._process(0.0)
	screen._input_screen()
	check(Game.settings.drivers == Game.DriverLevel.HARD and "COMPUTER DRIVERS: HARD" in screen._items(),
		"RIGHT on COMPUTER DRIVERS did not step to HARD")
	Devices._injected.erase("kb_a")
	Devices._process(0.0)
	screen.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Game.settings_path = keep_path
	Game.settings = keep


## An EASY field still finishes. When EASY lowered skill, the slowest computer car, once damaged, was too slow to
## clear Pretzel Flyover's drop jump: it fell through it every lap and never finished.
func test_easy_drivers_finish_pretzel_flyover() -> void:
	for n in get_children():
		if n is Race and n.is_queued_for_deletion():
			n.free()   # races dropped by earlier tests still share the physics space
	var keep := Game.settings.duplicate()
	Game.settings.cars = 8
	Game.settings.drivers = Game.DriverLevel.EASY
	Game.humans.clear()
	Game.start_quick("pretzel_flyover")
	var r := Race.new()
	r.headless = true
	add_child(r)
	r.setup("pretzel_flyover", Game.grid_order(), 2)
	while r.state != "done" and r.clock < 300.0:
		r.step(1.0 / 60.0)
	var out := r.cars.filter(func(c): return not c.finished).map(func(c): return "%s on lap %d" % [c.driver.name, c.lap])
	check(out.is_empty(), "EASY drivers still racing after %.0f s: %s" % [r.clock, str(out)])
	r.free()
	Game.settings = keep


func test_saved_setting_bounds() -> void:
	var keep := Game.settings.duplicate()
	var path := "user://unit_settings_bounds.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "laps", 0)
	cfg.set_value("settings", "cars", 120.0)
	cfg.set_value("settings", "sfx", -1)
	cfg.set_value("settings", "music", 2.0)
	cfg.save(path)
	Game._load_settings(path)
	check(Game.settings.laps == 1 and Game.settings.cars == Game.MAX_HUMANS + 1, "race settings outside menu limits")
	check(Game.settings.sfx == 0.0 and Game.settings.music == 1.0, "audio gains outside unit interval")
	cfg.set_value("settings", "music", NAN)
	cfg.save(path)
	Game._load_settings(path)
	check(Game.settings.music == 1.0, "non-finite gain replaced valid setting")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Game.settings = keep


func test_volume_and_fullscreen_settings_round_trip() -> void:
	var keep := Game.settings.duplicate()
	var path := "user://unit_settings2.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "sfx", 0.5)
	cfg.set_value("settings", "music", 0.2)
	cfg.set_value("settings", "fullscreen", true)
	cfg.set_value("settings", "rumble", "yes")   # wrong type: ignored
	cfg.save(path)
	Game._load_settings(path)
	check(Game.settings.sfx == 0.5, "sfx volume not loaded")
	check(Game.settings.music == 0.2, "music volume not loaded")
	check(Game.settings.fullscreen == true, "fullscreen not loaded")
	check(Game.settings.rumble == keep.rumble, "wrong-typed rumble overwritten")
	# Saving writes every key back, so the options screen keeps them across restarts.
	Game.save_settings(path)
	var again := ConfigFile.new()
	check(again.load(path) == OK, "settings file not written")
	check(again.get_value("settings", "fullscreen", false) == true, "fullscreen not saved")
	check(absf(again.get_value("settings", "music", 0.0) - 0.2) < 0.001, "music not saved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Game.settings = keep


## F11, and Ctrl+Cmd+F as in other Mac apps, switch fullscreen; F alone, Cmd+F and Alt+Enter do not.
func test_fullscreen_shortcut_keys() -> void:
	var cases := [[KEY_F11, false, false, false, true], [KEY_F, true, true, false, true], [KEY_F, false, false, false, false],
		[KEY_F, false, true, false, false], [KEY_ENTER, false, false, true, false]]
	for c in cases:
		var e := InputEventKey.new()
		e.keycode = c[0]
		e.ctrl_pressed = c[1]
		e.meta_pressed = c[2]
		e.alt_pressed = c[3]
		e.pressed = true
		check(Game.is_fullscreen_shortcut(e) == c[4], "fullscreen shortcut wrong for %s" % [c])
		e.echo = true
		check(not Game.is_fullscreen_shortcut(e), "a held key repeats the fullscreen switch: %s" % [c])


## Options saved only when left with BACK, so a change was lost when the game was quit from the screen. Each
## change is saved at once.
func test_options_save_each_change() -> void:
	var keep := Game.settings.duplicate()
	var path := _test_garage.replace("garage", "options")   # one file per shard, never the real settings
	Game.settings_path = path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var screen: Screen = preload("res://src/ui/options.gd").new()
	add_child(screen)
	screen.sel = screen._ids().find("laps")
	var laps: int = Game.settings.laps
	Devices.inject("kb_a", "right")
	Devices._process(0.0)
	screen._input_screen()
	var saved := ConfigFile.new()
	check(saved.load(path) == OK and int(saved.get_value("settings", "laps", 0)) == int(Game.settings.laps) \
		and int(Game.settings.laps) != laps, "a changed setting was not saved at once")
	Devices._injected.erase("kb_a")
	Devices._process(0.0)
	screen.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Game.settings_path = Game.SAVE_PATH
	Game.settings = keep


func test_options_focusing_back_keeps_screen_open() -> void:
	var screen: Screen = preload("res://src/ui/options.gd").new()
	add_child(screen)
	var current := get_tree().current_scene
	Devices.inject("kb_a", "up")
	Devices._process(0.0)
	screen._input_screen()
	check(screen.sel == screen._ids().size() - 1, "Up did not focus Back")
	check(get_tree().current_scene == current, "focusing Back navigated away")
	Devices._injected.erase("kb_a")
	Devices._process(0.0)
	screen.free()


func test_sound_buses_apply_settings_to_active_players() -> void:
	var keep := Game.settings.duplicate()
	var owner := Node.new()
	add_child(owner)
	Sfx.engine_start(owner)
	Game.settings.sfx = 0.0
	Game.settings.music = 0.4
	Sfx.apply_volumes()
	var effects := AudioServer.get_bus_index(Sfx.EFFECTS_BUS)
	var music := AudioServer.get_bus_index(Sfx.MUSIC_BUS)
	check(effects >= 0 and music >= 0, "missing sound buses")
	if effects >= 0 and music >= 0:
		check(AudioServer.is_bus_mute(effects), "zero did not mute sound effects")
		check(not AudioServer.is_bus_mute(music), "muting sound effects muted music")
		check(is_equal_approx(AudioServer.get_bus_volume_db(music), linear_to_db(0.4)), "music volume was not updated")
	check(Sfx._music.bus == Sfx.MUSIC_BUS, "music player is on the wrong bus")
	check(Sfx._pool[0].bus == Sfx.EFFECTS_BUS, "sound player is on the wrong bus")
	check(Sfx._engines.has(owner) and Sfx._engines[owner].bus == Sfx.EFFECTS_BUS, "engine player is on the wrong bus")
	Game.settings.sfx = 0.5
	Sfx.apply_volumes()
	if effects >= 0:
		check(not AudioServer.is_bus_mute(effects), "raising the volume did not unmute sound effects")
		check(is_equal_approx(AudioServer.get_bus_volume_db(effects), linear_to_db(0.5)), "active engine bus volume was not updated")
	Sfx.engines_stop()
	owner.free()
	Game.settings = keep
	Sfx.apply_volumes()
func test_garage_tap_targets() -> void:
	var g: Control = preload("res://src/ui/garage.gd").new()
	add_child(g)   # _ready calls _enter, which builds the roster
	var size := Vector2(640, 360)
	var card: Rect2 = g._card_rect(size)
	check(card.position.x >= g.GRID_POS.x + g.COLS * g.CELL.x, "details card not right of the grid")
	check(card.end.x <= size.x and card.end.y <= size.y, "details card leaves the view")
	g._on_tap(g.GRID_POS + g.CELL * Vector2(2.5, 1.5))
	check(g.sel == g.COLS + 2, "grid tap selected %d, not the tapped cell" % g.sel)
	var current := get_tree().current_scene
	g._on_tap(card.get_center())
	check(get_tree().current_scene == current, "a tap on the details card left the screen")
	check(g.sel == g.COLS + 2, "a tap on the details card changed the selection (or left the screen)")
	# A touch player needs a deliberate, visible way out; it must not sit on the grid or the card.
	var back: Rect2 = g._back_rect(size)
	check(back.size.x >= 44.0 and back.size.y >= 18.0, "garage back target is too small to tap")
	check(Rect2(Vector2.ZERO, size).encloses(back), "garage back target leaves the view")
	check(not back.intersects(card), "garage back target overlaps the details card")
	var grid: Rect2 = g._grid_rect().grow_individual(0, g.STRIP, 0, g.STRIP)
	check(not back.intersects(grid), "garage back target overlaps the car grid or its paging strips")
	g.free()


## The garage grid scrolls: the view follows the highlight, the arrows wrap round within a column (the last row is
## short), the strips above and below the grid page it, and the mouse wheel scrolls it a row at a time.
func test_garage_scrolls() -> void:
	var g: Control = preload("res://src/ui/garage.gd").new()
	add_child(g)
	var n: int = g._ids.size()
	var rows: int = g._row_count()
	var grid: Rect2 = g._grid_rect()
	check(rows > g.ROWS, "the whole garage fits on one screen")
	check(grid.end.y + g.STRIP <= 360 - 18, "the grid runs into the footer")
	for i in rows - 1:
		g.sel = g._vertical(1)
		g._follow()
	check(g.sel == (rows - 1) * g.COLS, "down the first column ended on %d" % g.sel)
	check(g._top == rows - g.ROWS, "the view did not follow the highlight down: top row %d" % g._top)
	check(g._vertical(1) == 0, "down from the bottom of a column did not wrap to its top")
	for c in g.COLS:
		g.sel = c
		var up: int = g._vertical(-1)
		check(up % g.COLS == c and up < n and up + g.COLS >= n, "up from the top of column %d went to %d" % [c, up])
	g.sel = 0
	g._top = 0
	g._on_tap(Vector2(grid.get_center().x, grid.end.y + g.STRIP / 2.0))
	var page: int = mini(g.ROWS, rows - g.ROWS)
	check(g._top == page and g.sel == page * g.COLS, "a tap below the grid did not page it (top %d, sel %d)" % [g._top, g.sel])
	g._on_tap(g.GRID_POS + g.CELL * Vector2(2.5, 1.5))
	check(g.sel == (page + 1) * g.COLS + 2, "a tap on the scrolled grid selected %d" % g.sel)
	g._on_tap(Vector2(grid.get_center().x, grid.position.y - g.STRIP / 2.0))
	check(g._top == 0 and g.sel == g.COLS + 2, "a tap above the grid did not page it back (top %d, sel %d)" % [g._top, g.sel])
	g._scroll(rows)
	var last: Vector2 = g.GRID_POS + g.CELL * Vector2(g.COLS - 0.5, g.ROWS - 0.5)
	if n % g.COLS != 0:
		var keep: int = g.sel
		g._on_tap(last)
		check(g.sel == keep, "a tap on an empty cell changed the highlight to %d" % g.sel)
	g._top = 0
	g.sel = 0
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	g._gui_input(wheel)
	check(g._top == 1 and g.sel == g.COLS, "the mouse wheel did not scroll one row (top %d, sel %d)" % [g._top, g.sel])
	g.free()


## Paging and the wheel keep the highlight on a real car on screen from every view and highlight, including at the
## ends of the grid where the scroll is clamped and in the short last row. The highlight keeps its row on screen.
func test_garage_scroll_keeps_the_highlight() -> void:
	var g: Control = preload("res://src/ui/garage.gd").new()
	add_child(g)
	var n: int = g._ids.size()
	var max_top: int = g._row_count() - g.ROWS
	var bad := 0
	for top in max_top + 1:
		for sel in n:
			for by in [-g.ROWS, -1, 1, g.ROWS]:
				g._top = top
				g.sel = sel
				g._scroll(by)
				var row: int = g.sel / g.COLS
				var moved: bool = g._top != top
				var valid: bool = g.sel >= 0 and g.sel < n and row >= g._top and row < g._top + g.ROWS
				var on_screen: bool = sel / g.COLS >= top and sel / g.COLS < top + g.ROWS
				# From a highlight on screen, it keeps its row on screen unless the short last row moves it up.
				var kept: bool = not on_screen or row - g._top == sel / g.COLS - top or g.sel == n - 1
				if (moved or on_screen) and not (valid and kept):
					bad += 1
					if bad <= 3:
						check(false, "scrolling %d from top %d, sel %d gave top %d, sel %d" % [by, top, sel, g._top, g.sel])
	check(bad == 0, "%d scrolls lost the highlight" % bad)
	g.free()


func test_eight_humans_join_and_ninth_is_refused() -> void:
	check(Game.MAX_HUMANS == 8, "maximum is %d, not 8" % Game.MAX_HUMANS)
	for i in 8:
		check(Game.join("joy:%d" % i) != null, "player %d could not join" % (i + 1))
	check(Game.humans.size() == 8, "%d humans joined" % Game.humans.size())
	check(Game.join("joy:8") == null, "a ninth human joined")
	var slots := {}
	for h in Game.humans:
		check(h.slot >= 0 and h.slot < 8, "player slot %d out of range" % h.slot)
		slots[h.slot] = true
	check(slots.size() == 8, "player slots are not unique")


func _color_distance(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func test_lobby_leave_hint_matches_each_device() -> void:
	var lobby: Control = preload("res://src/ui/join.gd").new()
	check(lobby.call("_leave_hint", "kb_a") == "Q: LEAVE", "WASD seat did not show Q")
	check(lobby.call("_leave_hint", "kb_b") == "BACKSPACE: LEAVE", "arrows seat did not show Backspace")
	check(lobby.call("_leave_hint", "joy:0") == "B: LEAVE", "pad seat did not show B")
	check(lobby.call("_leave_hint", "touch") == "BACK: LEAVE", "touch seat did not show Android Back")
	lobby.free()


func test_eight_distinct_player_colours() -> void:
	check(Catalog.PLAYER_COLORS.size() == 8, "%d player colours" % Catalog.PLAYER_COLORS.size())
	for i in Catalog.PLAYER_COLORS.size():
		for j in range(i + 1, Catalog.PLAYER_COLORS.size()):
			check(_color_distance(Catalog.PLAYER_COLORS[i], Catalog.PLAYER_COLORS[j]) > 0.25, "player colours %d and %d too close" % [i + 1, j + 1])
		for ai in Catalog.AI_COLORS:
			check(_color_distance(Catalog.PLAYER_COLORS[i], ai) > 0.25, "player colour %d too close to a computer colour" % (i + 1))


func test_eight_human_grid_places_every_car_on_road() -> void:
	for i in 8:
		_human("joy:%d" % i)
	Game.start_quick("storm_spire")
	check(Game.field.size() == 9, "%d cars in an eight-human race" % Game.field.size())
	check(Game.field.filter(func(d): return not d.human).size() == 1, "eight humans did not get a computer rival")
	var r := Race.new()
	r.headless = true
	add_child(r)
	r.setup(Game.track_id(), Game.grid_order(), 1)
	check(r.cars.size() == 9, "%d cars placed" % r.cars.size())
	for c in r.cars:
		var margin := r.track.half_width_at(c.offset) - absf(c.lateral) - c.size.x * 0.5
		check(margin >= 0.0, "%s starts %.1f px beyond the road edge" % [c.driver.name, -margin])
	var longest := 0.0
	for id in Cars.ids():
		longest = maxf(longest, Cars.get_car(id).size.y)
	check(Track.GRID_ROW_SPACING > longest, "grid rows overlap the longest car")
	_drop(r)


## A full nine-car grid faces along the road at each slot, and even nine of the longest cars do not overlap,
## on every track. (Every car used to face the start line's heading, so the back rows of the grid pointed
## across a nearby bend.)
func test_full_grid_faces_the_road_without_overlaps() -> void:
	var longest := ""
	for id in Cars.ids():
		if longest == "" or Cars.get_car(id).size.y > Cars.get_car(longest).size.y:
			longest = id
	for track_id in Catalog.all_tracks():
		Game.humans.clear()
		for i in 8:
			_human("joy:%d" % i)
		Game.start_quick(track_id)
		for d in Game.field:
			d.model = longest
		var r := Race.new()
		r.headless = true
		add_child(r)
		r.setup(track_id, Game.grid_order(), 1)
		var boxes: Array[PackedVector2Array] = []
		for c in r.cars:
			var off := rad_to_deg(absf(angle_difference(c.rotation, r.track.heading_at(c.offset))))
			check(off < 12.0, "%s: a grid car starts %.0f degrees off the road" % [track_id, off])
			var half := c.size * Vector2(0.9, 0.92) * 0.5
			boxes.append(c.global_transform * PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)]))
		for i in boxes.size():
			for j in range(i + 1, boxes.size()):
				check(Geometry2D.intersect_polygons(boxes[i], boxes[j]).is_empty(), "%s: grid slots %d and %d overlap" % [track_id, i, j])
		_drop(r)


# --- Input --------------------------------------------------------------------

## A pad that comes back with a new id (or a spare pad) takes over for the player whose pad is gone.
func test_rebind_joypad() -> void:
	var a := _human("joy:0")
	var b := _human("joy:1")
	check(not Game.rebind_joypad("joy:1", [0, 1]), "rebound a pad that is in use")
	check(not Game.rebind_joypad("joy:2", [0, 1, 2]), "rebound with nobody missing a pad")
	check(Game.rebind_joypad("joy:2", [1, 2]), "no rebind for a lost pad")
	check(a.device == "joy:2" and b.device == "joy:1", "wrong player rebound")


# --- Race -----------------------------------------------------------------------

func _race(track_id: String, parent: Node = self) -> Race:
	Game.start_quick(track_id)
	var r := Race.new()
	r.headless = true
	parent.add_child(r)
	r.setup(track_id, Game.grid_order(), 3)
	return r


## Free a race at once. The whole suite runs inside one frame, so a queued deletion would leave its cars and
## walls in the physics space for every test that follows, on the same track and grid slots.
func _drop(r: Race) -> void:
	r.free()


## Races dropped by earlier tests stay until the end of the frame, after every test has run, and their walls share
## the physics space with a new headless race. A test that drives a race for a while frees them first.
func _free_dropped_races() -> void:
	for n in get_children():
		if n is Race:
			n.free()


## A car past the line for the last time drives on round a cool-down lap at a gentle pace, clear of the cars
## still racing. It used to brake to a stop on the racing line just past the finish, then reverse off the track.
func test_finished_cars_drive_a_cool_down_lap() -> void:
	_free_dropped_races()
	Game.start_quick("greenfield")
	var r := Race.new()
	r.headless = true
	add_child(r)
	r.setup("greenfield", Game.grid_order(), 1)
	var first: Car = null
	while r.clock < 120.0 and first == null:
		r.step(1.0 / 60.0)
		if not r.finish_order.is_empty():
			first = r.finish_order[0]
	check(first != null, "nobody finished a lap")
	if first == null:
		_drop(r)
		return
	check(first.collision_layer == 0 and first.collision_mask == 1 << (Car.WALL_LAYER - 1),
		"a finished car still meets other cars (layer %d, mask %d)" % [first.collision_layer, first.collision_mask])
	var start := first.race_distance
	var slowest := INF
	for i in 240:
		r.step(1.0 / 60.0)
		slowest = minf(slowest, first.speed())
	var travelled := first.race_distance - start
	check(slowest > 0.0, "a finished car stopped or reversed (slowest %.1f)" % slowest)
	check(travelled > 400.0, "a finished car drove only %.0f px in four seconds" % travelled)
	var pace := first.speed() / first.max_speed
	check(pace > AIDriver.COOL_DOWN_THROTTLE - 0.1 and pace < AIDriver.COOL_DOWN_THROTTLE + 0.1,
		"cool-down pace is %.2f of top speed" % pace)
	_drop(r)


## A player past the line hands the car to a computer driver for the cool-down lap: it drives on along the road,
## and the player's held keys (here steering into the wall and firing) no longer reach it. Pads give it no boost.
func test_finished_player_is_driven_round_the_cool_down_lap() -> void:
	_free_dropped_races()
	_human("kb_a")
	var r := _race("greenfield")
	r.state = "racing"
	r.clock = 60.0
	var car: Car = r.humans[0]
	var o := r.track.length * 0.05
	car.place_at(r.track.point_at(o), r.track.heading_at(o), o)
	car.race_distance = r.laps * r.track.length + o
	r._laps_and_places()
	check(car.finished, "test setup: the player did not finish")
	car.driver.ammo.rocket = 3
	var keys := [KEY_SPACE, KEY_A]
	for key in keys:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.keycode = key
		e.pressed = true
		Input.parse_input_event(e)
	Input.flush_buffered_events()
	var start := car.race_distance
	var hits := r.track.pad_hits
	for i in 180:
		r.step(1.0 / 60.0)
	check(r._cool_down.has(car), "no cool-down driver for the player")
	check(not car.controls.fire_front and car.driver.ammo.rocket == 3, "the player's fire key reached a finished car")
	check(car.race_distance - start > 250.0, "a finished player's car drove only %.0f px in three seconds" % (car.race_distance - start))
	for key in keys:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.keycode = key
		e.pressed = false
		Input.parse_input_event(e)
	Input.flush_buffered_events()
	var pad: Dictionary = r.track.pads[0]
	var at: float = (pad.from + pad.to) * 0.5
	car.place_at(r.track.point_at(at) + r.track.right_at(at) * float(pad.lat), r.track.heading_at(at), at)
	car.boost_timer = 0.0
	car._track_progress()
	check(car.boost_timer == 0.0 and r.track.pad_hits == hits, "a boost pad boosted a finished car")
	_drop(r)


## Shots, seekers and blasts pass a car on its cool-down lap: it is out of the race, not a shield.
func test_weapons_ignore_finished_cars() -> void:
	var r := _race("greenfield")
	r.state = "racing"
	r.clock = 10.0
	var shooter := r.cars[0]
	var done := r.cars[1]
	var o := r.track.length * 0.5
	done.place_at(r.track.point_at(o), r.track.heading_at(o), o)
	done.finished = true
	var damage := done.damage
	r.spawn_weapon(shooter, "rocket")
	var rocket: Weapon = r.weapons.back()
	rocket.position = done.global_position
	rocket.vel = Vector2.ZERO
	rocket._from = Vector2.INF
	rocket.step(1.0 / 60.0)
	check(not rocket.dead, "a rocket exploded on a finished car")
	r.spawn_weapon(shooter, "homing")
	var seeker: Weapon = r.weapons.back()
	var aim := Vector2.UP.rotated(0.6)
	seeker.position = done.global_position - aim * 150.0
	seeker.vel = aim.rotated(0.5) * 400.0
	seeker._from = Vector2.INF
	var heading := seeker.vel.angle()
	seeker.step(1.0 / 60.0)
	check(is_equal_approx(seeker.vel.angle(), heading), "a seeker turned toward a finished car")
	var velocity := done.velocity
	r.explode(done.global_position, 30.0, 34.0, shooter, true)
	check(done.velocity == velocity and done.damage == damage and done.spin_timer == 0.0,
		"a blast moved or hurt a finished car")
	_drop(r)


## A car on its cool-down lap is no traffic: the crossing lamps stay dark and drivers on the other road do not
## stop for it. The camera keeps finished players while others race; a laggard is never put behind one, past
## the line. A car that finishes while wrecked comes back as translucent as the other finished cars.
func test_finished_cars_are_out_of_the_traffic() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var c: Dictionary = t.crossings[0]
	for car in r.cars:
		car.place_at(t.point_at(c.a - 1500.0), t.heading_at(c.a - 1500.0), c.a - 1500.0)
	var done: Car = r.cars[1]
	done.place_at(t.point_at(c.b - 120.0), t.heading_at(c.b - 120.0), c.b - 120.0)
	done.finished = true
	t._tick_crossings()
	check(not c.busy_b, "a finished car approaching a crossing made it busy")
	var laggard: Car = r.cars[2]
	laggard.race_distance = 1000.0
	done.race_distance = 3.0 * t.length
	check(Race.catch_up_target(laggard, [done]) == null, "a laggard was put behind a finished car")
	_drop(r)
	Game.start_quick("greenfield")
	var shown := Race.new()   # drawn: headless cars have no model
	add_child(shown)
	var wrecked: Car = shown.cars[1]
	wrecked.take_damage(200.0, null)
	wrecked.finished = true
	wrecked.step(Car.WRECK_TIME)
	check(wrecked.active() and is_equal_approx(wrecked._model.modulate.a, Car.FINISHED_ALPHA),
		"a car that finished wrecked came back drawn as racing")
	shown.free()


## A finished car that misses a jump is put straight back on the road past the water: it cannot wreck, and used
## to sit in the creek for the rest of the race.
func test_finished_car_is_lifted_out_of_the_water() -> void:
	var r := _race("red_mesa")
	r.state = "racing"
	var car := r.cars[0]
	var gap: Dictionary = r.track.gaps[0]
	var o: float = (gap.from + gap.to) * 0.5
	car.place_at(r.track.point_at(o), r.track.heading_at(o), o)
	car.finished = true
	var damage := car.damage
	car.step(1.0 / 60.0)
	check(not r.track.is_gap(car.offset, car.lateral) and car.offset > gap.to, "a finished car stays in the water")
	check(car.active() and car.damage == damage, "a finished car was wrecked or damaged by the water")
	_drop(r)


func test_takedown_turbo_rewards_recent_hits() -> void:
	var r := _race("greenfield")
	r.state = "racing"
	r.clock = 10.0
	var attacker := r.cars[0]
	var victim := r.cars[1]
	victim.take_damage(200.0, attacker)
	check(is_equal_approx(attacker.boost_timer, Race.TAKEDOWN_BOOST), "takedown did not award turbo")
	check(attacker.wrecks_caused == 1 and not victim.active(), "takedown changed wreck credit")
	victim.step(Car.WRECK_TIME)
	attacker.boost_timer = 2.2
	victim.take_damage(200.0, attacker)
	check(is_equal_approx(attacker.boost_timer, 2.2), "takedown shortened a longer turbo")
	victim.step(Car.WRECK_TIME)
	attacker.boost_timer = 0.0
	victim.take_damage(10.0, attacker)
	r.clock += Race.TAKEDOWN_WINDOW + 0.1
	victim._splash()
	check(attacker.boost_timer == 0.0 and attacker.wrecks_caused == 3, "stale contact awarded turbo or lost wreck credit")
	_drop(r)


func test_clean_landings_reward_a_fast_aligned_jump() -> void:
	var r := _race("greenfield")
	r.state = "racing"
	var t := r.track
	var car := r.cars[0]
	var o := t.length * 0.05
	for attempt in ["clean", "wide", "slow", "sideways"]:
		var lat := 0.0 if attempt != "wide" else t.half_width_at(o)
		car.place_at(t.point_at(o) + t.right_at(o) * lat, t.heading_at(o), o)
		var direction := t.right_at(o) if attempt == "sideways" else t.tangent_at(o)
		car.velocity = direction * (90.0 if attempt == "slow" else car.max_speed)
		car.launch(car.max_speed)
		car._land()
		var expected := Car.LANDING_BOOST if attempt == "clean" else 0.0
		check(is_equal_approx(car.drift_boost, expected), "%s landing awarded the wrong turbo" % attempt)
	_drop(r)


func test_combat_wreck_splatters_stay_on_the_bridge() -> void:
	var r := _race("pretzel_flyover")
	r.effects_enabled = true
	r.state = "racing"
	var victim := r.cars[0]
	var attacker := r.cars[1]
	var o: float = (r.track.bridges[0].from + r.track.bridges[0].to) * 0.5
	victim.place_at(r.track.point_at(o), r.track.heading_at(o), o)
	victim.velocity = victim.forward() * 200.0
	victim.take_damage(200.0, attacker)
	var blood := r.particles_deck_air.particles.filter(func(p): return p.kind == ParticleFx.Kind.DROPLET)
	check(not blood.is_empty() and blood[0].vel.dot(victim.forward()) > 0.0, "combat spray did not use the wreck's momentum")
	check(not r.particles_deck.particles.is_empty(), "combat stain missing on the deck")
	check(r.particles.particles.is_empty() and r.particles_air.particles.is_empty(), "bridge wreck splattered the road below")
	_drop(r)


## Exercise the same throttle and brake samples the touch overlay sends, including its auto gas.
func test_standing_start_window() -> void:
	const DT := 1.0 / 60.0
	for attempt in ["timed", "held", "braking", "late"]:
		Game.humans.clear()
		_human("touch")
		var race := _race("greenfield")
		var car := race.humans[0]
		var slot := car.position
		var launch_speeds: Array[float] = []
		car.fired.connect(func(c: Car, kind: String):
			if kind == "boost": launch_speeds.append(c.speed()))
		race.clock = -DT * 1.5
		Devices.touch.clear()
		Devices.touch.throttle = 1.0 if attempt == "held" else 0.0
		Devices.touch.brake = 0.0 if attempt == "held" else 1.0
		race.step(DT)
		check(car.position == slot and car.velocity == Vector2.ZERO, "car moved before green")
		if attempt == "late":
			while race.clock < Race.LAUNCH_WINDOW:
				race.step(DT)
		Devices.touch.throttle = 1.0
		Devices.touch.brake = 1.0 if attempt == "braking" else 0.0
		race.step(DT)
		check(car.launch_start == (attempt == "timed"), "%s start bonus" % attempt)
		if attempt == "timed":
			check(launch_speeds.size() == 1 and launch_speeds[0] > car.max_speed * 0.2,
				"timed start had no acceleration advantage")
			race.step(DT)
			check(launch_speeds.size() == 1, "start impulse repeated")
		_drop(race)
	Devices.touch.clear()


func test_restart_restores_grid_ammo() -> void:
	var human := _human("kb_a")
	Game.start_season(0)
	var rival := Game.field[1]
	human.ammo.rocket = 6   # purchases before the race are part of the starting inventory
	rival.ammo.mine = 5
	var race := Race.new()
	race.headless = true
	add_child(race)
	race.setup("greenfield", Game.grid_order(), 3)
	for attempt in 2:
		human.ammo.rocket -= 1
		human.ammo.homing += 1
		rival.ammo.mine -= 1
		race._restore_starting_ammo()
		check(human.ammo.rocket == 6 and human.ammo.homing == 0, "restart kept the human's ammo changes")
		check(rival.ammo.mine == 5, "restart kept the rival's ammo changes")
	_drop(race)


func test_held_fire_does_not_fire_after_respawn() -> void:
	var race := _race("greenfield")
	race.state = "racing"
	const STEP := 1.0 / 60.0
	for i in 2:
		var car := race.cars[i]
		car.driver.ammo.rocket = 2
		var fired: Array[String] = []
		car.fired.connect(func(_car: Car, kind: String): fired.append(kind))
		car.controls.fire_front = i == 0
		car.take_damage(200.0, null)
		check(not car.active(), "car was not wrecked")
		car.wreck_timer = 2.5 * STEP
		car.step(STEP)
		# In the second case the press begins after the wreck, before respawn.
		check(not car.active(), "car respawned before the test press")
		car.controls.fire_front = true
		car.step(STEP)
		car.step(STEP)
		check(car.active() and car.damage == 45.0, "car had not respawned before the check")
		car.step(STEP)
		check(fired.is_empty(), "fire held through wreck %d fired on the first active step" % i)
		car.controls.fire_front = false
		car.step(STEP)
		car.controls.fire_front = true
		car.step(STEP)
		check(fired == ["rocket"], "a new fire press after wreck %d did not fire once" % i)
	_drop(race)


## A laggard moved up behind the pack must not get a lap time for a lap it did not drive.
func test_catch_up_does_not_time_laps() -> void:
	var r := _race("greenfield")
	var L := r.track.length
	r.state = "racing"
	r.clock = 30.0
	var lead: Car = r.cars[0]
	var lag: Car = r.cars[1]
	lead.place_at(r.track.point_at(L * 0.995 + 46.0), 0.0)
	lead.race_distance = L * 1.995 + 46.0
	check(Race.catch_up_target(lag, [lead]) == lead, "no catch-up target ahead")
	check(lag.respawn_behind(lead, Race.CATCH_UP_GAP), "catch-up refused on open road")
	r._laps_and_places()
	check(lag.lap == 1, "skipped lap not counted (lap %d)" % lag.lap)
	lag.race_distance = L * 2.0 + 1.0
	r.clock += 0.2
	r._laps_and_places()
	check(lag.lap == 2, "lap not counted after catch-up")
	check(lag.best_lap == 0.0, "fake fastest lap %.2f after a catch-up" % lag.best_lap)
	lag.race_distance = L * 3.0 + 1.0
	r.clock += 25.0
	r._laps_and_places()
	check(is_equal_approx(lag.best_lap, 25.0), "a fully driven lap is not timed (%.2f)" % lag.best_lap)
	_drop(r)


## The HUD shows each player's last lap time: it is recorded on a fully driven lap only.
func test_last_lap_time_is_recorded() -> void:
	var r := _race("greenfield")
	var L := r.track.length
	r.state = "racing"
	var car: Car = r.cars[0]
	check(car.last_lap == 0.0, "last_lap set before the first lap")
	r.clock = 30.0
	car.lap_start = 30.0
	car.race_distance = L + 1.0
	r.clock = 52.5
	r._laps_and_places()
	check(car.lap == 1, "lap not counted")
	check(is_equal_approx(car.last_lap, 22.5), "last lap %.2f, not 22.50" % car.last_lap)
	check(is_equal_approx(car.best_lap, 22.5), "the first driven lap is the best lap")
	# A catch-up skip counts the lap but records no time for it.
	car.race_distance = L * 1.995 + 46.0
	var lag: Car = r.cars[1]
	lag.place_at(r.track.point_at(L * 0.995 + 46.0), 0.0)
	lag.race_distance = L * 1.995 + 46.0
	lag.respawn_behind(car, Race.CATCH_UP_GAP)
	r._laps_and_places()
	check(lag.lap == 1, "skipped lap not counted (lap %d)" % lag.lap)
	check(lag.last_lap == 0.0, "a catch-up set a last lap (%.2f)" % lag.last_lap)
	_drop(r)


## The shop's info line says what the next level of a part changes, and the legend matches the devices shopping.
func test_shop_part_info_states_the_gain() -> void:
	var shop: GDScript = load("res://src/ui/shop.gd")
	var d := Driver.new()
	check(shop._info({"id": "part:engine"}, d) == "TOP SPEED +6%", "engine: %s" % shop._info({"id": "part:engine"}, d))
	check(shop._info({"id": "part:turbo"}, d) == "ACCELERATION +11%", "turbo: %s" % shop._info({"id": "part:turbo"}, d))
	check(shop._info({"id": "part:tyres"}, d) == "GRIP +8%", "tyres: %s" % shop._info({"id": "part:tyres"}, d))
	check(shop._info({"id": "part:armour"}, d) == "DAMAGE TAKEN -13%", "armour: %s" % shop._info({"id": "part:armour"}, d))
	d.parts.armour = 1
	check(shop._info({"id": "part:armour"}, d) == "DAMAGE TAKEN -12%", "second armour level: %s" % shop._info({"id": "part:armour"}, d))
	d.parts.engine = 3
	check(shop._info({"id": "part:engine"}, d) == "TOP SPEED MAXED", "a maxed part: %s" % shop._info({"id": "part:engine"}, d))
	check(shop._info({"id": "item:rocket"}, d) == "FIRE FORWARD", "an item row")
	# The legend names the devices that are actually shopping.
	var screen: Control = load("res://src/ui/shop.gd").new()
	var pad := Driver.new()
	pad.device = "joy:0"
	var touch := Driver.new()
	touch.device = "touch"
	screen.panels.assign([{"driver": pad}])
	check(screen._footer().begins_with("A / SPACE / ENTER"), "the legend for a pad player: %s" % screen._footer())
	screen.panels.assign([{"driver": pad}, {"driver": touch}])
	check(screen._footer().begins_with("TOUCH: TAP A ROW"), "the legend with a touch player: %s" % screen._footer())
	screen.free()
	# The gains are the multipliers the car really applies.
	_human("kb_a")
	var r := _race("greenfield")
	var car := r.humans[0]
	car.driver.parts = {"engine": 2, "turbo": 1, "tyres": 3, "armour": 1}
	car.setup(car.driver, r.track, r)
	var c: Dictionary = Cars.get_car(car.driver.model)
	check(is_equal_approx(car.max_speed, c.speed * 1.12) and is_equal_approx(car.accel, c.accel * 1.11)
		and is_equal_approx(car.grip, c.grip * 1.24) and is_equal_approx(car.armour, c.armour * 1.15), "a part no longer changes its stat")
	_drop(r)


## Driving against the road for more than a second raises the state the HUD shows as WRONG WAY.
func test_wrong_way_warning() -> void:
	const DT := 1.0 / 60.0
	var r := _race("greenfield")
	r.state = "racing"
	var t := r.track
	var car: Car = r.cars[0]
	var o := t.length * 0.3
	car.place_at(t.point_at(o), t.heading_at(o), o)
	var along := t.tangent_at(o)
	car.velocity = along * 150.0
	for i in 90:
		car._update_visuals(DT)
	check(not car.wrong_way(), "driving with the road counts as the wrong way")
	car.velocity = -along * 150.0
	for i in 50:
		car._update_visuals(DT)
	check(not car.wrong_way(), "half a second backwards already counts as the wrong way")
	for i in 20:
		car._update_visuals(DT)
	check(car.wrong_way(), "driving backwards for over a second does not count")
	car.velocity = along * 150.0
	car._update_visuals(DT)
	check(not car.wrong_way(), "the warning stays after turning round")
	car.velocity = -along * (Car.WRONG_WAY_SPEED - 5.0)
	for i in 120:
		car._update_visuals(DT)
	check(not car.wrong_way(), "creeping back below the speed threshold counts as the wrong way")
	car.velocity = -along * 150.0
	for i in 90:
		car._update_visuals(DT)
	car.take_damage(200.0, null)
	check(not car.wrong_way(), "a wrecked car still counts as the wrong way")
	# On a shortcut the road is the branch's own line, not the main road's.
	var route := t.alternate_routes[0]
	car.place_at(route.start + route.direction * (route.length * 0.5), route.direction.angle() + PI / 2.0)
	car.alternate_route = route
	car.velocity = route.direction * 150.0
	for i in 90:
		car._update_visuals(DT)
	check(not car.wrong_way(), "a shortcut driven forwards counts as the wrong way")
	car.velocity = -route.direction * 150.0
	for i in 90:
		car._update_visuals(DT)
	check(car.wrong_way(), "a shortcut driven backwards does not count")
	_drop(r)


## Lap records survive a save, ignore a damaged file and only move to a faster lap.
func test_lap_records_round_trip() -> void:
	Records.reset(_test_records)
	DirAccess.remove_absolute(_test_records)
	check(Records.best("greenfield") == 0.0 and Records.holder("greenfield") == "", "a fresh file has a record")
	check(Records.submit("greenfield", 30.0, "P1"), "the first lap is not a record")
	check(not Records.submit("greenfield", 31.0, "P2"), "a slower lap replaced the record")
	check(not Records.submit("greenfield", 30.0, "P2"), "an equal lap replaced the record")
	check(Records.submit("greenfield", 29.5, "P2"), "a faster lap is not a record")
	check(not Records.submit("no_such_circuit", 10.0, "P1"), "an unknown circuit took a record")
	check(not Records.submit("beach_bay", 0.0, "P1"), "a missing time took a record")
	Records.reset(_test_records)
	check(is_equal_approx(Records.best("greenfield"), 29.5) and Records.holder("greenfield") == "P2", "the record did not survive a reload")
	# A hand-edited file with the wrong types is ignored rather than breaking the game.
	var cfg := ConfigFile.new()
	cfg.set_value("records", "best", {"greenfield": {"time": "fast", "by": "P1"}, "beach_bay": {"time": 40.0, "by": 7},
		"frostbite": 12.0, "red_mesa": {"time": -3.0, "by": "P1"}, "castle_keep": {"time": 44.0, "by": "P3"}})
	cfg.save(_test_records)
	Records.reset(_test_records)
	check(Records.best("greenfield") == 0.0 and Records.best("beach_bay") == 0.0 and Records.best("frostbite") == 0.0
		and Records.best("red_mesa") == 0.0, "a damaged entry was kept")
	check(is_equal_approx(Records.best("castle_keep"), 44.0), "a valid entry beside damaged ones was dropped")
	DirAccess.remove_absolute(_test_records)


## A player's best lap of a race becomes the circuit's record; a slower one does not, and nobody else is credited.
func test_race_sets_a_lap_record() -> void:
	_human("kb_a")
	var r := _race("greenfield")
	r.state = "racing"
	r.humans[0].best_lap = 24.0
	r.cars[1].best_lap = 21.0     # a computer driver: its laps do not enter the records
	r._end()
	check(is_equal_approx(Records.best("greenfield"), 24.0) and Records.holder("greenfield") == "P1", "the human's lap is not the record")
	check(Game.new_records.size() == 1 and is_equal_approx(Game.new_records[0].time, 24.0)
		and Game.new_records[0].previous == 0.0, "the race did not report its new record")
	_drop(r)
	var again := _race("greenfield")
	again.state = "racing"
	again.humans[0].best_lap = 26.0
	again._end()
	check(is_equal_approx(Records.best("greenfield"), 24.0) and Game.new_records.is_empty(), "a slower lap was reported as a record")
	_drop(again)


## Two cars that cross the line in the same step finish in the order they crossed, not in grid order, and their
## times differ by when in the step each one crossed.
func test_finish_order_follows_crossing_time() -> void:
	const DT := 1.0 / 60.0
	_human("kb_a")
	_human("kb_b")
	var r := _race("greenfield")
	var L := r.track.length
	r.state = "racing"
	r.laps = 1
	r.clock = 10.0
	var slow: Car = r.humans[0]    # first in the array: it is 1.5 px short and takes 0.9 of the step
	var fast: Car = r.humans[1]    # 0.5 px short: it crosses after 0.075 of the step
	slow.race_distance = L - 1.5
	fast.race_distance = L - 0.5
	slow.velocity = slow.forward() * 100.0
	fast.velocity = fast.forward() * 400.0
	# Nothing may deflect them: the races of earlier tests are only queued for deletion, so their cars are
	# still standing on these very grid slots.
	for car: Car in [slow, fast]:
		car.collision_layer = 0
		car.collision_mask = 0
	r.step(DT)
	check(slow.finished and fast.finished, "both cars should have finished in the same step")
	check(r.finish_order == [fast, slow], "same-step finishers are in grid order: %s" % [r.finish_order.map(func(c): return c.driver.label())])
	var lead := slow.finish_time - fast.finish_time
	check(absf(lead - 0.825 * DT) < 0.001, "the gap between the two crossings is %.4f s, not %.4f" % [lead, 0.825 * DT])
	check(is_equal_approx(fast.place, 1) and is_equal_approx(slow.place, 2), "places do not follow the crossing order")
	_drop(r)


## A lap time is measured to the moment the car crossed the line inside the step, not to the end of the step.
func test_lap_time_uses_crossing_time() -> void:
	const DT := 1.0 / 60.0
	_human("kb_a")
	var r := _race("greenfield")
	var L := r.track.length
	r.state = "racing"
	r.clock = 30.0
	var car := r.humans[0]
	car.lap_start = 10.0
	car.race_distance = L - 3.0   # 5 px a step: it crosses after three fifths of the step
	car.velocity = car.forward() * 300.0
	car.collision_layer = 0   # see test_finish_order_follows_crossing_time: nothing may deflect it
	car.collision_mask = 0
	r.step(DT)
	check(car.lap == 1, "lap not counted")
	var whole_step := 30.0 + DT - 10.0
	check(absf(car.last_lap - (whole_step - 0.4 * DT)) < 0.001, "lap time %.4f is not the crossing time %.4f" % [car.last_lap, whole_step - 0.4 * DT])
	check(absf(car.lap_start - (30.0 + 0.6 * DT)) < 0.001, "the next lap does not start at the crossing")
	_drop(r)


## A car put somewhere else during the step did not drive that distance: its crossing counts as the end of the step.
func test_teleport_does_not_interpolate_a_crossing() -> void:
	var r := _race("greenfield")
	var L := r.track.length
	r.state = "racing"
	r.clock = 50.0
	var car: Car = r.cars[0]
	car.lap_start = 30.0
	car.prev_distance = L - 1.0
	car.has_prev = true
	car.moved_by_teleport = true
	car.race_distance = L + 400.0
	r._laps_and_places()
	check(is_equal_approx(car.last_lap, 20.0), "a teleport produced an interpolated lap time %.4f" % car.last_lap)
	_drop(r)


## The finish call names a photo finish when the car crossed within a few hundredths of the one before it.
func test_photo_finish_call() -> void:
	_human("kb_a")
	var r := _race("greenfield")
	# Not added to the tree: the call only sets what the next frame draws.
	var hud: Node = load("res://src/race/hud.gd").new()
	var car := r.humans[0]
	hud.player_finished(car)
	check(hud._finish_banner == "%s FINISHED" % car.driver.label(), "the first finisher is not simply announced")
	hud.player_finished(car, 0.4)
	check(hud._finish_banner == "%s FINISHED" % car.driver.label(), "a clear finish was called a photo finish")
	hud.player_finished(car, 0.012)
	check(hud._finish_banner == "PHOTO FINISH" and hud._finish_detail.contains("0.012"), "a close finish was not called")
	hud.free()
	_drop(r)


## No heading or value of the results table is cut off, and no two columns touch.
func test_results_columns_fit_their_text() -> void:
	var results: GDScript = load("res://src/ui/results.gd")
	var columns: Array = [results.TIME_COLUMN, results.GAP_COLUMN, results.LAP_COLUMN, results.PRIZE_COLUMN, results.POINTS_COLUMN]
	var widest := ["10:00.00", "+59.999", "BEST LAP", "$25,000", "PTS"]
	for i in columns.size():
		check(UI.text_width(widest[i]) <= float(columns[i].y), "%s needs %.0f px and has %.0f" % [widest[i], UI.text_width(widest[i]), columns[i].y])
		if i > 0:
			check(float(columns[i - 1].x) + float(columns[i - 1].y) <= float(columns[i].x), "column %d touches the one before it" % i)
	check(64.0 + UI.text_width("PLAYER 1 (P1)") <= float(results.TIME_COLUMN.x), "the longest driver name runs into the time column")
	check(results.TABLE_WIDTH <= 640.0 - 80.0, "the table does not fit the narrowest view")


## The results table's time and gap columns read what the race measured.
func test_results_time_and_gap() -> void:
	check(UI.race_time(83.456) == "1:23.46", "race time %s" % UI.race_time(83.456))
	check(UI.race_time(59.996) == "1:00.00", "race time %s" % UI.race_time(59.996))
	check(UI.race_time(7.0) == "0:07.00", "race time %s" % UI.race_time(7.0))
	var r := _race("greenfield")
	r.state = "racing"
	var winner: Car = r.cars[0]
	var next: Car = r.cars[1]
	var rest: Car = r.cars[2]
	winner.race_distance = r.track.length * 3.0 + 2.0
	winner.finished = true
	winner.finish_time = 100.0
	r.finish_order.append(winner)
	next.race_distance = r.track.length * 3.0 + 1.0
	next.finished = true
	next.finish_time = 100.25
	r.finish_order.append(next)
	r._end()
	check(is_equal_approx(winner.driver.finish_time, 100.0) and is_equal_approx(next.driver.finish_time, 100.25), "finish times did not reach the drivers")
	check(rest.driver.finish_time == 0.0, "a car that did not finish has a time")
	_drop(r)


## Moving the mouse over a menu row lights it without moving the selection, and a click still works.
func test_menu_hover_lights_a_row_without_selecting_it() -> void:
	var screen: Control = load("res://src/ui/options.gd").new()
	add_child(screen)
	screen._rows.assign([Rect2(100, 70, 260, 16), Rect2(100, 88, 260, 16)])
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(120, 92)
	screen._gui_input(motion)
	check(screen._hover == 1, "the row under the pointer is not the hovered one")
	check(screen.sel == 0, "the pointer moved the selection")
	motion.position = Vector2(400, 300)
	screen._gui_input(motion)
	check(screen._hover == -1, "a row stays lit with the pointer elsewhere")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(120, 92)
	screen._gui_input(click)
	check(screen.take_tap() == 1, "a click on the row did not register")
	screen.queue_free()


## A train that hits a car without wrecking it is still felt: it bumps like a hard wall hit.
func test_train_hit_is_felt() -> void:
	var r := _race("red_mesa")
	var t := r.track
	check(not t.trains.is_empty(), "red_mesa has no train")
	var tr: Dictionary = t.trains[0]
	var car: Car = r.cars[0]
	var bumps: Array[float] = []
	car.bumped.connect(func(_c: Car, strength: float): bumps.append(strength))
	# The moment the train's head is level with the crossing.
	t.time = -float(tr.phase) + float(tr.reach) / float(tr.speed)
	car.place_at(tr.centre, t.heading_at(float(tr.at)), float(tr.at))
	var before := car.damage
	t._tick_trains()
	check(t.train_hits == 1 and car.damage > before and car.damage < 100.0, "the train did not hit the car once")
	check(bumps == [Track.TRAIN_HIT], "the hit did not bump: %s" % [bumps])
	_drop(r)


## The first red light sounds: the countdown clock starts on -3.0, so step() never sees it change.
func test_first_countdown_light_beeps() -> void:
	Sfx._last.erase("beep")
	Game.start_quick("greenfield")
	var r := Race.new()   # a rendered race: setup() only sounds the lights when it has a HUD
	add_child(r)
	check(Sfx._last.has("beep"), "the countdown started without its first beep")
	_drop(r)


## A paused race keeps its last world frame instead of rendering the course again every frame.
func test_paused_race_stops_rendering_the_world() -> void:
	Game.start_quick("greenfield")
	var r := Race.new()
	add_child(r)
	var view: RoadReliefView = null
	for child in r.get_children():
		if child is RoadReliefView:
			view = child
	check(view != null and view.source.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "the world is not drawn while the race runs")
	get_tree().paused = true
	view._sync_camera()
	check(view.source.render_target_update_mode == SubViewport.UPDATE_DISABLED, "the world is still redrawn while paused")
	# A window resize clears the render target, so that one frame is drawn again.
	view._resize()
	check(view.source.render_target_update_mode == SubViewport.UPDATE_ONCE, "a resize while paused did not redraw the world once")
	get_tree().paused = false
	view._sync_camera()
	check(view.source.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "the world is not redrawn after resuming")
	_drop(r)



## Equal race distances keep grid order, and more distance wins: sort_custom is not stable, so a tie
## could otherwise flicker between ticks.
func test_ranking_is_stable_for_equal_distance() -> void:
	var r := _race("greenfield")
	var a: Car = r.cars[0]
	var b: Car = r.cars[1]
	a.race_distance = 500.0
	b.race_distance = 500.0
	var first := r.ranking()
	check(first == r.ranking(), "ranking changed between identical calls")
	check(first.find(a) < first.find(b), "equal distances did not keep grid order")
	b.race_distance = 501.0
	check(r.ranking().find(b) < r.ranking().find(a), "more distance did not win")
	_drop(r)

## The AI ignores cars on another bridge level or in the air, for both swerving and firing: a car overhead
## or below is not an obstacle on this road.
func test_ai_ignores_cars_on_other_bridge_level() -> void:
	var r := _race("pretzel_flyover")
	r.state = "racing"
	var t := r.track
	var ov: Dictionary = t.overpasses[0]
	var upper: Car = r.cars[0]
	var lower: Car = r.cars[1]
	upper.place_at(t.point_at(ov.upper), t.heading_at(ov.upper), ov.upper)
	lower.place_at(upper.global_position + upper.forward() * 30.0, upper.heading, ov.a if ov.upper == ov.b else ov.b)
	upper.level = 1
	lower.level = 0
	upper.driver.ammo.rocket = 5
	var driver := AIDriver.new(42, 0.0)
	driver.fire_wait = 0.0
	driver.think(upper, [upper, lower], 1.0 / 60.0)
	check(not upper.controls.fire_front, "AI fired forward at a car on a different bridge level")
	check(is_zero_approx(driver.swerve), "AI swerved for a car on a different bridge level")
	# Same level but airborne must be ignored for weapons and swerving too.
	lower.level = 1
	lower.airborne = 0.4
	driver.fire_wait = 0.0
	driver.think(upper, [upper, lower], 1.0 / 60.0)
	check(not upper.controls.fire_front, "AI fired forward at an airborne car")
	check(is_zero_approx(driver.swerve), "AI swerved for an airborne car")
	_drop(r)

## The catch-up never moves a car backwards (a kept car can be behind a dropped one).
func test_catch_up_never_backwards() -> void:
	var r := _race("greenfield")
	var a: Car = r.cars[0]
	var b: Car = r.cars[1]
	a.race_distance = 1000.0
	b.race_distance = 1020.0
	check(Race.catch_up_target(a, [b]) == null, "target only 20 px ahead puts the car back")
	b.race_distance = 600.0
	check(Race.catch_up_target(a, [b]) == null, "target behind the car")
	_drop(r)


## The catch-up does not drop a car into the water gap.
func test_catch_up_avoids_gap() -> void:
	var r := _race("red_mesa")
	var g: Dictionary = r.track.gaps[0]
	var lead: Car = r.cars[0]
	var lag: Car = r.cars[1]
	var o: float = g.from + 20.0 + Race.CATCH_UP_GAP
	lead.place_at(r.track.point_at(o), r.track.heading_at(o))
	lead.race_distance = r.track.length + o
	var before := lag.global_position
	check(not lag.respawn_behind(lead, Race.CATCH_UP_GAP), "catch-up into the gap")
	check(lag.global_position == before, "car moved although the spot was refused")
	_drop(r)


## A Knockout race with `players` computer-driven players, and the game's camera in a viewport the size of the
## game's: who is knocked out depends on what the screen shows.
func _knockout_race(track_id: String, players: int) -> Race:
	for i in players:
		_human("ai%d" % i).device = "ai"
	Game.start_quick(track_id, Game.QuickRules.KNOCKOUT)
	var r := Race.new()
	r.headless = true
	add_child(r)
	r.setup(track_id, Game.grid_order(), 3)
	var view := SubViewport.new()
	view.size = Vector2i(640, 360)
	r.add_child(view)
	var cam := RaceCamera.new()
	cam.relief = r.track.road_relief
	cam.far = RaceCamera.KNOCKOUT_FAR
	view.add_child(cam)
	cam.make_current()
	cam.targets = r.humans.duplicate()
	r.camera = cam
	return r


static func _put(car: Car, o: float, distance: float) -> void:
	car.place_at(car.track.point_at(o), car.track.heading_at(o), o)
	car.race_distance = distance


## An offset behind `o` whose point is at least `gap` px in a straight line from the point at `o`: far enough
## to be off any screen the camera shows.
static func _far_behind(track: Track, o: float, gap: float) -> float:
	var back := o - 200.0
	while track.point_at(back).distance_to(track.point_at(o)) < gap:
		back -= 40.0
	return back


## Knockout is the players alone, with the Classic loadout.
func test_knockout_field_is_the_players() -> void:
	for i in 3:
		_human("ai%d" % i)
	Game.start_quick("greenfield", Game.QuickRules.KNOCKOUT)
	Game.fit_quick_field()
	check(Game.field.size() == 3 and Game.field.all(func(d): return d.human), "computer cars in a Knockout field")
	check(Game.field_size() == 3, "the Knockout field is not the players")
	check(Game.field.all(func(d): return d.ammo == Catalog.START_AMMO and not d.ram), "Knockout changed the Classic loadout")
	Game.quick_rules = Game.QuickRules.CLASSIC
	check(Game.field_size() == maxi(int(Game.settings.cars), 4), "the Classic field size changed")


## Knockout needs two players: with one, picking a circuit does not start the race.
func test_knockout_needs_two_players() -> void:
	Game.quick = true
	Game.quick_rules = Game.QuickRules.KNOCKOUT
	_human("kb_a")
	Devices._now = {}
	Devices._prev = {}
	var screen = load("res://src/ui/select.tscn").instantiate()
	add_child(screen)
	check(not screen._rules_playable(), "Knockout playable by one player")
	screen._tapped = 0
	screen._input_screen()
	check(Game.field.is_empty(), "a one-player Knockout started")
	_human("kb_b")
	check(screen._rules_playable(), "Knockout not playable by two players")
	Game.quick_rules = Game.QuickRules.CLASSIC
	Game.leave("kb_b")
	check(screen._rules_playable(), "Classic not playable by one player")
	screen.free()


## A knocked-out car is out of play until the next line-up: hidden, touching nothing, standing still and immune.
## The line-up puts it back at a standstill and ends a wreck it was knocked out in, as a respawn would.
func test_knocked_out_car_is_inert() -> void:
	var r := _race("greenfield")
	r.state = "racing"
	r.clock = 10.0
	var car: Car = r.cars[0]
	var at := car.global_position
	car.knocked_out = true
	car.velocity = Vector2(0, -200)
	car.controls.throttle = 1.0
	car.step(1.0 / 60.0)
	check(car.global_position == at, "a knocked-out car moved")
	check(not car.active() and not car.visible, "a knocked-out car is in play or visible")
	check(car.collision_layer == 0 and car.collision_mask == 0, "a knocked-out car collides")
	car.take_damage(200.0, r.cars[1])
	check(car.wrecks == 0 and car.damage == 0.0, "a knocked-out car took damage")
	car.knocked_out = false
	car.take_damage(200.0, null)
	car.knocked_out = true
	var o := r.track.length * 0.25
	car.line_up(r.track.point_at(o), r.track.heading_at(o), o, r.track.length * 1.25)
	check(car.active() and car.visible and car.collision_layer != 0, "a lined-up car is not back in play")
	check(car.damage == Car.RESPAWN_DAMAGE and car.wreck_timer == 0.0, "the line-up did not end the wreck")
	check(car.velocity == Vector2.ZERO and car.lap == 0 and not car.lap_timed, "the lined-up car's lap state is wrong")
	_drop(r)


## Knockout: a player who falls off the screen is out of the round, and the last one on it wins the round. Then
## everyone lines up again behind the winner, held still until the next round starts.
func test_knockout_rounds() -> void:
	var r := _knockout_race("greenfield", 3)
	r.state = "racing"
	r.clock = 20.0
	var L := r.track.length
	var a: Car = r.humans[0]
	var b: Car = r.humans[1]
	var c: Car = r.humans[2]
	var o := L * 0.3
	_put(a, o, L + o)
	_put(b, o - 60.0, L + o - 60.0)
	var far := _far_behind(r.track, o, 1400.0)
	_put(c, far, L + far)
	check(c in r.camera.frame_targets(0.0, true), "setup: the last car fits the picture")
	r._camera(1.0 / 60.0)
	check(c.knocked_out and not c.active(), "the car off the screen was not knocked out")
	check(not a.knocked_out and not b.knocked_out, "a car on the screen was knocked out")
	check(a.rounds == 0 and r.round_number == 1 and r.line_up_time == 0.0, "the round ended with two players left")
	check(not (c in r.camera.targets), "the camera still frames a knocked-out car")
	var hud = preload("res://src/race/hud.gd").new()
	hud.race = r
	check(not (c in hud._map_cars()) and a in hud._map_cars(), "the map shows a knocked-out car, or hides one in play")
	hud.free()
	var won_at := a.race_distance
	_put(b, far, L + far)
	r.camera.frame_targets(0.0, true)
	r._camera(1.0 / 60.0)
	check(a.rounds == 1 and b.rounds == 0 and c.rounds == 0 and r.round_number == 2, "the last car on the screen did not win the round")
	check(not b.knocked_out and not c.knocked_out and r.camera.targets.size() == 3, "the line-up left a car out")
	check(r.line_up_time == Race.ROUND_PAUSE and r.ranking()[0] == a, "no line-up, or the winner does not lead")
	for car: Car in [a, b, c]:
		var behind := won_at - car.race_distance
		check(car.velocity == Vector2.ZERO and not car.lap_timed, "a lined-up car is moving or timing its lap")
		check(behind >= 0.0 and behind < 150.0, "a lined-up car is %.0f px from the winner" % behind)
	var held := b.global_position
	for i in int(Race.ROUND_PAUSE * 60.0) - 2:
		r.step(1.0 / 60.0)
	check(b.global_position == held and r.line_up_time > 0.0, "a lined-up car moved before the round started")
	for i in 30:
		r.step(1.0 / 60.0)
	check(b.global_position.distance_to(held) > 5.0, "the cars did not drive after the line-up")
	check(not a.knocked_out and not b.knocked_out and not c.knocked_out, "a car was knocked out at the start of a round")
	_drop(r)


## Knockout: the first car across the line on the last lap wins the last round, and the race ends soon after.
## Rounds won decide the order; the race order breaks ties.
func test_knockout_finish() -> void:
	var r := _knockout_race("greenfield", 2)
	r.state = "racing"
	r.clock = 90.0
	var L := r.track.length
	var a: Car = r.humans[0]
	var b: Car = r.humans[1]
	b.rounds = 2
	a.race_distance = r.laps * L + 1.0
	b.race_distance = r.laps * L - 40.0
	r._laps_and_places()
	check(a.finished and a.rounds == 1 and b.rounds == 2, "the first finisher did not win the last round")
	check(r.ranking()[0] == b and b.place == 1, "rounds won do not lead the standings")
	b.rounds = 1
	check(r.ranking()[0] == a, "the race order does not break a tie on rounds")
	b.rounds = 2
	r._check_end(0.0)
	check(r.end_timer == Race.KNOCKOUT_END_WAIT, "the race does not end after the first finisher")
	var orders := []
	r.race_over.connect(func(order): orders.append(order))
	b.race_distance = r.laps * L + 1.0
	r._laps_and_places()
	r._check_end(1.0)
	check(r.state != "done" and b.rounds == 2, "everyone finishing cut the last round's call short")
	r._check_end(Race.KNOCKOUT_END_WAIT)
	check(r.state == "done" and orders.size() == 1, "the race did not end")
	if not orders.is_empty():
		check(orders[0][0] == b.driver and b.driver.last_rounds == 2 and a.driver.last_rounds == 1, "the result lost the rounds")
	_drop(r)


## A line-up holds the cars still for Race.ROUND_PAUSE, so its slots must stay clear of a coming train or a
## closing gate for that long, not only for as long as a car that drives off at once needs.
func test_line_up_keeps_clear_of_coming_hazards() -> void:
	var r := _race("red_mesa")
	var t := r.track
	var tr: Dictionary = t.trains[0]
	tr.head = -tr.speed * 3.0
	check(t.respawn_clear(tr.at), "a train three seconds away blocks a respawn")
	check(not t.respawn_clear(tr.at, Race.ROUND_PAUSE), "a train due during the line-up does not block it")
	var front := r._line_up_front(tr.at + 20.0, 2)
	for i in 2:
		var o := t.lineup_offset(front, i)
		check(absf(wrapf(o - tr.at, -t.length * 0.5, t.length * 0.5)) >= 60.0, "line-up slot %d is on the crossing" % i)
	_drop(r)
	r = _race("greenfield")
	t = r.track
	var g: Dictionary = t.gates[0]
	g.shut = false
	t.time = fposmod(g.open - 1.5 - g.phase, g.open + g.closed)
	check(t.respawn_clear(g.at), "a gate closing in 1.5 s blocks a respawn")
	check(not t.respawn_clear(g.at, Race.ROUND_PAUSE), "a gate closing during the line-up does not block it")
	_drop(r)


## Moving cars across the painted line preserves each driver's progress and the race-order tiebreak.
func test_line_up_keeps_laps() -> void:
	var r := _knockout_race("greenfield", 3)
	r.state = "racing"
	r.clock = 30.0
	var length := r.track.length
	var a := r.humans[0]
	var b := r.humans[1]
	var c := r.humans[2]
	_put(a, 5.0, 2.0 * length + 5.0)
	_put(b, length - 1.0, length - 1.0)
	_put(c, length - 100.0, 3.0 * length - 100.0)
	r._laps_and_places()
	r._win_round(a)
	r._laps_and_places()
	check(b.lap == 0, "the line-up gave the laggard a lap")
	check(c.lap == 2, "the line-up took a lap from the race leader")
	check(r.ranking() == [a, c, b], "the line-up changed the race-order tiebreak")
	b.race_distance += 2.0
	r._laps_and_places()
	check(b.lap == 1, "the driver advanced enough to complete their first lap")
	c.race_distance += 100.0
	r._laps_and_places()
	check(not c.finished and c.lap == 2, "the driver finished before reaching the painted line")
	c.race_distance = (floorf(c.race_distance / length) + 1.0) * length
	r._laps_and_places()
	check(c.finished and c.rounds == 1, "crossing the painted line after covering the race distance did not finish")
	_drop(r)


## A gate ignores eliminated cars, but still waits for cars at the same spot that are in the round.
func test_knocked_out_car_does_not_block_gate() -> void:
	var r := _knockout_race("greenfield", 2)
	var g: Dictionary = r.track.gates[0]
	var car := r.humans[0]
	car.global_position = g.centre
	g.shut = false
	r.track.time = fposmod(g.open + g.closed * 0.5 - g.phase, g.open + g.closed)
	r.track._tick_gates()
	check(not g.shut, "the gate closed on the car")
	car.knocked_out = true
	r.track._tick_gates()
	check(g.shut, "the eliminated car kept the gate open")
	_drop(r)


## The off-screen arrow, and the blast that replaces it, sit 12 px inside the edge of the screen towards the car.
func test_edge_point() -> void:
	var hud := preload("res://src/race/hud.gd")
	var size := Vector2(640, 360)
	check(hud._edge_point(Vector2(1000, 180), size).is_equal_approx(Vector2(628, 180)), "right edge")
	check(hud._edge_point(Vector2(320, -500), size).is_equal_approx(Vector2(320, 12)), "top edge")
	var corner: Vector2 = hud._edge_point(Vector2(-2000, 2000), size)
	check(is_equal_approx(corner.y, 348.0) and corner.x > 12.0 and corner.x < 320.0, "bottom-left")


## The blast for a car that left the screen at a corner is not hidden under the panel in that corner.
func test_edge_blast_clears_panels() -> void:
	for i in 3:
		_human("ai%d" % i)
	var r := _race("greenfield")
	var hud = preload("res://src/race/hud.gd").new()
	hud.race = r
	var size := Vector2(640, 360)
	var panel := Rect2(hud._panel_position(2, size), hud.PANEL)
	check(panel.has_point(hud._edge_point(Vector2(-1000, 1000), size)), "setup: the arrow is not under the panel")
	var corner: Vector2 = hud._blast_point(Vector2(-1000, 1000), size)
	check(not panel.grow(hud.BLAST_CLEARANCE).has_point(corner), "the blast is under the bottom-left panel")
	check(corner.x > 0.0 and corner.y < size.y, "the blast left the screen")
	check(hud._blast_point(Vector2(1000, 180), size).is_equal_approx(Vector2(628, 180)), "a blast on a clear edge moved")
	hud.free()
	_drop(r)


## An oil slick over the water gap must not bridge it.
func test_oil_does_not_bridge_gap() -> void:
	var r := _race("red_mesa")
	var t := r.track
	var g: Dictionary = t.gaps[0]
	var o: float = (g.from + g.to) / 2.0
	var p := t.point_at(o)
	t.add_patch("oil", p, 15.0, 14.0)
	check(t.surface_at(p, o, t.lateral_of(p, o)) == "gap", "oil over the gap is drivable")
	_drop(r)


## A car in the air is off the car layer, so cars on the ground are not blocked by it.
func test_airborne_car_is_not_an_obstacle() -> void:
	var r := _race("greenfield")
	var c: Car = r.cars[0]
	c.launch(300.0)
	check(c.collision_layer == 0, "airborne car still on the car layer")
	c._land()
	check(c.collision_layer == 1 << (Car.CAR_LAYER - 1), "landed car not back on the car layer")
	_drop(r)


## Rockets stop at a closed gate and at a train.
func test_shots_hit_gates_and_trains() -> void:
	var r := _race("greenfield")
	var t := r.track
	var g: Dictionary = t.gates[0]
	var along: Vector2 = g.across.orthogonal()
	g.shut = true
	check(t.blocks_shot(g.centre - along * 10.0, g.centre + along * 10.0), "rocket through a closed gate")
	g.shut = false
	check(not t.blocks_shot(g.centre - along * 10.0, g.centre + along * 10.0), "open gate stops a rocket")
	_drop(r)
	r = _race("red_mesa")
	t = r.track
	var tr: Dictionary = t.trains[0]
	tr.head = 30.0
	check(t.blocks_shot(tr.centre - tr.along * 12.0, tr.centre), "rocket through a train")
	tr.head = -INF
	check(not t.blocks_shot(tr.centre - tr.along * 12.0, tr.centre), "no train, but the shot stopped")
	_drop(r)


## The batched particle system keeps a hard cap and drops older particles when it is full.
func test_particle_cap() -> void:
	var fx := ParticleFx.new()
	add_child(fx)
	for i in ParticleFx.MAX_PARTICLES + 80:
		fx.spawn(ParticleFx.Kind.PUFF, Vector2(i, 0), Vector2.ZERO, 2.0, 4.0, 12.0, Color.WHITE)
	check(fx.particles.size() == ParticleFx.MAX_PARTICLES, "particle cap not respected: %d" % fx.particles.size())
	check(fx.particles[0].pos == Vector2(80, 0), "oldest particle was not dropped first")
	fx.free()


## Dust, smoke and debris are cosmetic: they use their own RNG and must not change a race replay.
func test_effects_do_not_change_race() -> void:
	var runs := []
	var rng_after := []
	var spawned := 0
	var marked := 0
	for enabled in [false, true]:
		seed(9137)
		var r := _race("greenfield")
		r.effects_enabled = enabled
		r.state = "racing"
		var c: Car = r.cars[0]
		var o := r.track.length * 0.335
		c.place_at(r.track.point_at(o), r.track.heading_at(o))
		c.velocity = c.forward() * 210.0 + c.forward().orthogonal() * 75.0
		for step in 300:
			r.step(1.0 / 60.0)
			if enabled:
				spawned = maxi(spawned, r.particles.particles.size())
		rng_after.append(randf())
		var snapshot := []
		for car in r.cars:
			snapshot.append([car.global_position, car.velocity, car.heading, car.race_distance])
		runs.append(snapshot)
		if enabled:
			marked = r.track.marks[0].laid_in_race().size()
		else:
			check(r.track.marks[0].laid_in_race().is_empty(), "effects disabled, but tyre marks were laid")
		r.free()
	check(spawned > 0, "effects enabled, but no particles spawned")
	check(marked > 0, "effects enabled, but no tyre marks laid")
	check(rng_after[0] == rng_after[1], "effects consumed the race RNG")
	check(runs[0] == runs[1], "effects changed car positions or velocities")


## A hard wall hit puts its dust under the cars with the other dust; only the fragments fly over them.
func test_wall_hit_dust_stays_under_the_cars() -> void:
	var r := _race("greenfield")
	r.effects_enabled = true
	r.particles.clear()
	r.particles_air.clear()
	r.impact(Vector2(100, 100), Vector2.UP, 200.0, "dirt")
	var air_dust := r.particles_air.particles.filter(func(p): return p.kind == ParticleFx.Kind.PUFF).size()
	var air_debris := r.particles_air.particles.filter(func(p): return p.kind == ParticleFx.Kind.DEBRIS).size()
	check(r.particles.particles.size() >= 10, "wall hit threw no dust under the cars")
	check(air_dust == 0, "wall-hit dust drawn over the cars")
	check(air_debris >= 3, "wall hit threw no fragments over the cars")
	r.free()


# --- Tyre marks -------------------------------------------------------------------

## Whether the plain road of `level` (no patch, stretch of dirt, gap or pad) is at `p`, or within 1.5 px of it:
## a mark laid up to the ragged edge of a stretch can end a fraction of a pixel past it.
func _plain_road_near(t: Track, p: Vector2, level: int) -> bool:
	for d: Vector2 in [Vector2.ZERO, Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, 1.5), Vector2(0, -1.5)]:
		var q := p + d
		var o := t.offset_of(q) if level == 0 else t.offset_near(q, t.bridges[0].from)
		var lat := t.lateral_of(q, o)
		if level > 0 and absf(lat) > t.half_width_at(o):
			continue   # surface_at takes a whole deck as road: off its side is off the bridge
		if t.surface_at(q, o, lat, level) == t.road_surface and not t.pad_at(q, level):
			return true
	return false


## A paved road takes rubber only from a car that drifts, slides, brakes hard at speed or spins its wheels pulling
## away. Loose ground takes a rut from any rolling wheel. Ice, oil and water take no mark.
func test_tyre_mark_strength() -> void:
	var up := Vector2.UP
	var cruise := up * 200.0
	var slide := cruise + Vector2.RIGHT * 90.0
	check(TyreMarks.strength("asphalt", up, cruise, false, 0.0, 1.0) == 0.0, "a car cruising on asphalt marked it")
	check(TyreMarks.strength("asphalt", up, cruise, true, 0.0, 1.0) > 0.0, "a drifting car left no rubber")
	check(TyreMarks.strength("asphalt", up, slide, false, 0.0, 1.0) > 0.0, "a sliding car left no rubber")
	check(TyreMarks.strength("concrete", up, cruise, false, 1.0, 0.0) > 0.0, "braking hard at speed left no rubber")
	check(TyreMarks.strength("asphalt", up, up * 60.0, false, 0.5, 0.0) == 0.0, "easing off at low speed left rubber")
	check(TyreMarks.strength("asphalt", up, up * 10.0, false, 0.0, 1.0) > 0.0, "spinning the wheels left no rubber")
	check(TyreMarks.strength("dirt", up, cruise, false, 0.0, 1.0) > 0.0, "a car rolling over dirt left no rut")
	check(TyreMarks.strength("dirt", up, Vector2.ZERO, false, 0.0, 0.0) == 0.0, "a standing car left a rut")
	for s in ["ice", "oil", "gap"]:
		check(TyreMarks.strength(s, up, slide, true, 1.0, 0.0) == 0.0, "a sliding car marked %s" % s)


## A car sliding across the road leaves rubber exactly where its rear wheels were, as drawn; the same car driving
## straight leaves none.
func test_tyre_marks_follow_a_sliding_car() -> void:
	for sideways in [0.0, 90.0]:
		var r := _race("greenfield")
		r.effects_enabled = true
		r.state = "racing"
		var c: Car = r.cars[0]
		var o := 60.0   # past the start line, ahead of the grid, on plain asphalt
		c.place_at(r.track.point_at(o), r.track.heading_at(o))
		c.velocity = c.forward() * 200.0 + c.forward().orthogonal() * sideways
		c.controls.clear()
		c.controls.throttle = 1.0
		c.collision_mask = 0   # the cars of earlier tests' races stay in the physics space until the frame ends
		var wheels := PackedVector2Array()
		for step in 20:
			c.step(1.0 / 60.0)   # only this car, driven straight on, with no computer driver to brake it
			wheels.append_array(c.rear_wheels())
			check(c.surface == "asphalt", "the test car left the asphalt (%s)" % c.surface)
		var laid := r.track.marks[0].laid_in_race()
		var stray := 0
		for p in laid:
			var nearest := INF
			for q in wheels:
				nearest = minf(nearest, p.distance_to(q))
			if nearest > 0.01:
				stray += 1
		if sideways > 0.0:
			check(laid.size() >= 8, "a sliding car left only %d ends of rubber" % laid.size())
			check(stray == 0, "%d ends of rubber lie where no rear wheel was" % stray)
		else:
			check(laid.is_empty(), "a car driving straight left %d ends of rubber" % laid.size())
		r.free()


## A car that has just driven onto a bridge lays deck marks only on the deck. Its rear wheels, still on the road
## behind where the deck starts, lay none there: the deck marks are drawn above the cars on the ground.
func test_tyre_marks_stay_on_their_level() -> void:
	var r := _race("pretzel_flyover")
	r.effects_enabled = true
	var t := r.track
	var c: Car = r.cars[0]
	var start: float = t.bridges[0].from
	var o := start + 3.0
	c.place_at(t.point_at(o), t.heading_at(o), o)
	c.collision_mask = 0
	c.velocity = c.forward() * 200.0 + c.forward().orthogonal() * 90.0
	c.controls.clear()
	c.controls.throttle = 1.0
	for step in 8:
		c.step(1.0 / 60.0)
	check(c.level == 1, "the test car is not on the bridge")
	var laid := t.marks[1].laid_in_race()
	var off := 0
	for p in laid:
		if t.level_at(t.offset_near(p, o)) != 1:
			off += 1
	check(not laid.is_empty(), "the sliding car left no marks on the deck")
	check(off == 0, "%d of %d ends of deck marks lie off the deck" % [off, laid.size()])
	r.free()


## Marks laid during a race stop at a cap, and the oldest go first.
func test_tyre_marks_cap() -> void:
	var t := Track.new()
	t.build(Track.load_file("greenfield"))
	var m: TyreMarks = t.marks[0]
	var most := TyreMarks.MAX_CHUNKS * TyreMarks.CHUNK
	for i in most + 300:
		m.mark(Vector2(i, 0), Vector2(i, 2), 1.0, false)
	var laid := m.laid_in_race()
	check(laid.size() / 2 <= most, "%d pieces of mark kept, over the cap of %d" % [laid.size() / 2, most])
	check(laid[0].x >= TyreMarks.CHUNK, "the oldest marks were not dropped first")
	t.free()


## The marks laid with a track are the same on every build and lie on its plain road: not on a stretch of dirt, a
## patch, the water of a gap or a boost pad. Greenfield's bends and grid get plenty.
func test_track_rubber() -> void:
	for id in Catalog.all_tracks():
		var a := Track.new()
		a.build(Track.load_file(id))
		var b := Track.new()
		b.build(Track.load_file(id))
		var level := 0
		for m: TyreMarks in a.marks:
			var pa := m.laid_with_track()
			check(pa == b.marks[level].laid_with_track(), "%s: the marks on level %d changed between builds" % [id, level])
			var off := 0
			for i in range(0, pa.size(), 3):
				if not _plain_road_near(a, pa[i], level):
					off += 1
			check(off == 0, "%s: %d marks on level %d lie off the plain road" % [id, off, level])
			level += 1
		if id == "greenfield":
			check(a.marks[0].laid_with_track().size() / 2 > 500, "Greenfield got only %d pieces of rubber"
				% [a.marks[0].laid_with_track().size() / 2])
		a.free()
		b.free()


# --- Input and HUD ----------------------------------------------------------------

## Touch events reach _input in viewport coordinates; the overlay used to apply the stretch transform again,
## so on a scaled screen the buttons on the right could not be hit.
func test_touch_buttons_hit() -> void:
	var t: CanvasLayer = preload("res://src/race/touch_controls.gd").new()
	add_child(t)
	t._layout()
	var fire: Dictionary = t._buttons.filter(func(b): return b.role == "fire_front")[0]
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = fire.pos
	e.pressed = true
	t._input(e)
	check(Devices.touch.fire_front, "FIRE button not hit")
	e.pressed = false
	t._input(e)
	check(not Devices.touch.fire_front, "FIRE still held after release")
	t.free()
	Devices.touch.clear()


func test_touch_controls_use_overlay_coordinates() -> void:
	var t: CanvasLayer = preload("res://src/race/touch_controls.gd").new()
	add_child(t)
	t._canvas.position = Vector2(120, 30)
	t._layout()
	var fire: Dictionary = t._buttons.filter(func(b): return b.role == "fire_front")[0]
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = t._canvas.get_global_transform_with_canvas() * fire.pos
	e.pressed = true
	t._input(e)
	check(Devices.touch.fire_front, "transformed FIRE button not hit")
	e.pressed = false
	t._input(e)
	t.free()
	Devices.touch.clear()


func test_paused_touch_weapons_do_not_reach_physics() -> void:
	var overlay: CanvasLayer = preload("res://src/race/touch_controls.gd").new()
	add_child(overlay)
	overlay._layout()
	for role in ["fire_front", "fire_rear", "item"]:
		var button: Dictionary = overlay._buttons.filter(func(b): return b.role == role)[0]
		var tap := InputEventScreenTouch.new()
		tap.position = button.pos
		tap.pressed = true
		get_tree().paused = true
		overlay._input(tap)
		get_tree().paused = false
		var controls := Controls.new()
		Devices.read("touch", controls)
		check(not controls.get(role), "%s pressed during pause survived resume" % role)
		tap.pressed = false
		overlay._input(tap)
	overlay.free()


func test_pause_entry_discards_held_and_queued_touches() -> void:
	_human("touch")
	Game.start_quick("greenfield")
	var race := Race.new()
	add_child(race)
	var overlays := race.get_children().filter(func(child): return child.get_script() == preload("res://src/race/touch_controls.gd"))
	var overlay: CanvasLayer = overlays[0]
	overlay._layout()
	var fire: Dictionary = overlay._buttons.filter(func(b): return b.role == "fire_front")[0]
	var pause: Dictionary = overlay._buttons.filter(func(b): return b.role == "pause")[0]
	var tap := InputEventScreenTouch.new()
	tap.position = fire.pos
	tap.pressed = true
	overlay._input(tap)
	check(Devices.touch.fire_front and Devices.touch_presses.has("fire_front"), "fire was not set up")
	race.hud._pause("kb_a")
	check(not Devices.touch.fire_front and Devices.touch_presses.is_empty(), "pause left gameplay touch input active")

	# The pause button still resumes. The old touch index must stay inert until a new press.
	tap.index = 1
	tap.position = pause.pos
	overlay._input(tap)
	check(not get_tree().paused, "touch pause button did not resume")
	var drag := InputEventScreenDrag.new()
	drag.position = fire.pos
	overlay._input(drag)
	var controls := Controls.new()
	Devices.read("touch", controls)
	check(not controls.fire_front, "a touch from before pause fired after resume")
	tap.index = 0
	tap.position = fire.pos
	overlay._input(tap)
	Devices.read("touch", controls)
	check(controls.fire_front, "a fresh touch after resume did not fire")
	race.free()


## The key that chooses RESUME fires on most keyboard layouts: SPACE and L fire forward, K drops a mine. Still held
## on the first step back, it used to fire as a fresh press. Letting go and pressing again still fires.
func test_resuming_with_a_fire_key_fires_nothing() -> void:
	for binding in [["kb_a", KEY_SPACE, "rocket"], ["kb_b", KEY_L, "rocket"], ["kb_b", KEY_K, "mine"]]:
		Game.humans.clear()
		_human(binding[0])
		Game.start_quick("greenfield")
		var race := Race.new()
		add_child(race)
		race.state = "racing"
		race.clock = 5.0
		var car: Car = race.humans[0]
		var kind: String = binding[2]
		car.driver.ammo.rocket = 0
		car.driver.ammo.homing = 0
		car.driver.ammo.mine = 0
		car.driver.ammo[kind] = 3
		race.hud._pause(binding[0])
		_key(binding[1], true)
		race.hud._choose(0)
		check(not get_tree().paused, "%s did not resume" % binding[0])
		race.step(1.0 / 60.0)
		check(car.driver.ammo[kind] == 3, "%s: the key that resumed the race fired a %s" % [binding[0], kind])
		_key(binding[1], false)
		race.step(1.0 / 60.0)
		_key(binding[1], true)
		race.step(1.0 / 60.0)
		check(car.driver.ammo[kind] == 2, "%s: a fresh press after resuming did not fire" % binding[0])
		_key(binding[1], false)
		race.free()
	# Resumed in the countdown: a fresh press before the green light still fires at it.
	Game.humans.clear()
	_human("kb_a")
	Game.start_quick("greenfield")
	var r := Race.new()
	add_child(r)
	r.clock = -1.0
	var c: Car = r.humans[0]
	c.driver.ammo.rocket = 3
	r.hud._pause("kb_a")
	_key(KEY_SPACE, true)
	r.hud._choose(0)
	_key(KEY_SPACE, false)
	r.step(1.0 / 60.0)
	_key(KEY_SPACE, true)
	while r.state == "countdown":
		r.step(1.0 / 60.0)
	r.step(1.0 / 60.0)
	check(c.driver.ammo.rocket == 2, "a press before the green light, after resuming in the countdown, did not fire")
	_key(KEY_SPACE, false)
	r.free()


func _key(key: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.keycode = key
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func test_touch_controls_follow_viewport_resize() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(640, 360)
	add_child(view)
	var overlay: CanvasLayer = preload("res://src/race/touch_controls.gd").new()
	view.add_child(overlay)
	var fire_centres := func() -> Array:
		return overlay._buttons.filter(func(b): return b.role == "fire_front").map(func(b): return b.pos)

	check(fire_centres.call() == [Vector2(596, 290)], "layout was missing before the first tap")
	view.size = Vector2i(800, 400)
	check(fire_centres.call() == [Vector2(756, 330)], "buttons did not move on viewport resize")
	var tap := InputEventScreenTouch.new()
	tap.position = Vector2(756, 330)
	tap.pressed = true
	overlay._input(tap)
	check(Devices.touch.fire_front, "tap at the resized FIRE centre missed")
	view.size = Vector2i(760, 400)
	check(not Devices.touch.fire_front and Devices.touch_presses.is_empty(), "resize kept input from the old viewport")
	view.free()


func test_quick_touch_is_read_by_physics() -> void:
	var t: CanvasLayer = preload("res://src/race/touch_controls.gd").new()
	add_child(t)
	t._layout()
	for role in ["fire_front", "fire_rear", "item"]:
		var button: Dictionary = t._buttons.filter(func(b): return b.role == role)[0]
		var e := InputEventScreenTouch.new()
		e.position = button.pos
		e.pressed = true
		t._input(e)
		e.pressed = false
		t._input(e)
		var controls := Controls.new()
		Devices.read("touch", controls)
		check(controls.get(role), "%s quick tap lost before physics read" % role)
		Devices.read("touch", controls)
		check(not controls.get(role), "%s quick tap repeated after consumption" % role)
	t.free()


## QUIT TO TITLE in a cup asks first, with KEEP RACING selected: the cup's points, money and parts would be lost.
## KEEP RACING, B or ESC, and a tap on it go back to the pause menu, on QUIT TO TITLE.
func test_quitting_a_cup_asks_first() -> void:
	_human("kb_a")
	Game.start_season(0)
	var race := Race.new()
	add_child(race)
	var hud := race.hud
	var view: Vector2 = hud._draw_node.get_viewport_rect().size
	hud._pause("kb_a")
	hud._choose(2)
	check(hud._confirming_quit and hud._pause_index == 0 and get_tree().paused, "QUIT TO TITLE left a cup without asking")
	var panel: Rect2 = hud._menu_rect(view)
	check(Rect2(Vector2.ZERO, view).encloses(panel), "the question does not fit the %s screen: %s" % [view, panel])
	hud._choose(0)
	check(not hud._confirming_quit and hud._pause_index == 2 and get_tree().paused, "KEEP RACING did not go back to the pause menu")
	hud._choose(2)
	Devices.inject("kb_a", "back")
	Devices._process(0.0)
	hud._pause_input()
	check(not hud._confirming_quit and get_tree().paused, "ESC did not go back to the pause menu")
	Devices._injected.erase("kb_a")
	Devices._process(0.0)
	hud._choose(2)
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	tap.position = hud._row_rect(0, panel.position, hud.QUIT_ROWS_TOP).get_center()
	hud._input(tap)
	check(not hud._confirming_quit and get_tree().paused, "a tap on KEEP RACING did not go back to the pause menu")
	hud._choose(0)
	check(not get_tree().paused, "RESUME did not resume after the question")
	race.free()
	get_tree().paused = false


func test_dirt_sections_cover_the_road() -> void:
	for spec in [["greenfield", 0.335], ["red_mesa", 0.325]]:
		var t := Track.new()
		t.build(Track.load_file(spec[0]))
		var offset: float = t.length * float(spec[1])
		for lateral in [-t.half_width * 0.8, 0.0, t.half_width * 0.8]:
			var side := t.right_at(offset) * float(lateral)
			check(t.surface_at(t.point_at(offset) + side, offset, float(lateral)) == "dirt", "%s dirt section misses the road" % spec[0])
		# Halfway out across the road: sections reach out to the walls, so that is a fraction of the reach.
		var section: Dictionary = t.sections[0]
		var reach := t.edge_reach(section.from, 1.0)
		var frac := t.half_width_at(section.from) * 0.5 / reach
		var edge := t.section_edges(section, frac, 1.0)
		var before_lat := t.edge_reach(edge.x - 1, 1.0) * frac
		var after_lat := t.edge_reach(edge.x + 1, 1.0) * frac
		var before: Vector2 = t.point_at(edge.x - 1) + t.right_at(edge.x - 1) * before_lat
		var after: Vector2 = t.point_at(edge.x + 1) + t.right_at(edge.x + 1) * after_lat
		check(t.surface_at(before, edge.x - 1, before_lat) == t.road_surface, "section starts outside its visible edge")
		check(t.surface_at(after, edge.x + 1, after_lat) == "dirt", "section starts after its visible edge")
		t.free()


func test_variable_width_controls_surface_and_joins_smoothly() -> void:
	var t := Track.new()
	var data := Track.load_file("greenfield")
	data.sections = []
	data.routes = []
	t.build(data)
	var narrow := t.length * 0.32
	var wide := t.length * 0.5
	check(t.half_width_at(narrow) < t.half_width_at(wide) * 0.8, "road does not narrow")
	check(absf(t.half_width_at(0.0) - t.half_width_at(t.length - 0.1)) < 0.1, "width jumps at start line")
	var lat := (t.half_width_at(narrow) + t.half_width_at(wide)) * 0.5
	check(t.surface_at(t.point_at(narrow) + t.right_at(narrow) * lat, narrow, lat) != t.road_surface, "narrow verge still treated as road")
	check(t.surface_at(t.point_at(wide) + t.right_at(wide) * lat, wide, lat) == t.road_surface, "wide road treated as verge")
	var walls: Array = []
	for node in t.get_children():
		if node is StaticBody2D:
			for shape in node.get_children():
				if shape is CollisionPolygon2D:
					walls.append(shape)
	check(walls.size() == 2, "track is missing side walls")
	for offset in [narrow, wide]:
		for side in [-1.0, 1.0]:
			var room: float = t.edge_reach(offset, side) - t.half_width_at(offset)
			check(room >= t.verge + Track.WALL_GAP - 0.1 and room <= t.verge + Track.WALL_GAP + t.runoff + 0.1, "wall room out of range: %.1f" % room)
			var expected: Vector2 = t.point_at(offset) + t.right_at(offset) * side * t.edge_reach(offset, side)
			var nearest := INF
			for wall in walls:
				for p in wall.polygon:
					nearest = minf(nearest, p.distance_to(expected))
			check(nearest < 12.0, "wall does not follow variable road width (%.1f off at %.0f side %d)" % [nearest, offset, side])
	t.free()


# --- Leaving the road --------------------------------------------------------------

## Past the verge there is room to drive before the wall, but it is slow going (less so for off-road cars).
func test_runoff_is_drivable_but_slow() -> void:
	var t := Track.new()
	var data := Track.load_file("greenfield")
	data.sections = []
	t.build(data)
	var found := false
	for i in 40:
		var o := t.length * i / 40.0
		var reach := t.edge_reach(o, 1.0)
		var lat := t.half_width_at(o) + t.verge + 20.0
		if reach < lat + 10.0:
			continue
		found = true
		var pos := t.point_at(o) + t.right_at(o) * lat
		check(t.inside_walls(pos), "runoff at %.0f outside the walls" % o)
		check(t.off_track(o, lat), "runoff at %.0f not off the track" % o)
		check(not t.off_track(o, t.half_width_at(o) + t.verge - 2.0), "verge counted as off the track")
		break
	check(found, "greenfield has no runoff anywhere")
	var c := Car.new()
	c.surface = "grass"
	c.off_track = true
	check(c.surface_handling().speed <= Track.OFF_TRACK_SPEED + 0.001, "off the track is not slow")
	c.offroad = 1.0
	var rough := c.surface_handling()
	check(rough.speed > Track.OFF_TRACK_SPEED + 0.1 and rough.speed <= Track.OFF_TRACK_SPEED_OFFROAD + 0.001, "off-road cars not better off the track")
	c.surface = "asphalt"
	c.off_track = true
	check(c.surface_handling().speed <= Track.OFF_TRACK_SPEED_OFFROAD + 0.001, "off the track on a hard ground surface is not slow")
	c.free()
	t.free()


## Around gaps, gates and level crossings the walls hug the verge, so nobody drives round them.
func test_walls_hug_hazards() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var spots: Array[float] = []
		for g in t.gaps:
			spots.append_array([g.from, g.to])
		for g in t.gates:
			spots.append(g.at)
		for tr in t.trains:
			spots.append(tr.at)
		for o in spots:
			for side in [-1.0, 1.0]:
				var room: float = t.edge_reach(o, side) - t.half_width_at(o)
				check(room <= t.verge + Track.WALL_GAP + 0.1, "%s: wall leaves room round a hazard at %.0f (%.0f)" % [id, o, room])
		t.free()


## A car against a wall is still nearer its own stretch of road than any other part of the track, so lap
## counting never jumps across to it.
func test_walls_keep_cars_on_their_own_road() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var n := t.centre.size()
		var worst := 0.0
		for side in [-1.0, 1.0]:
			for i in range(0, n, 2):
				var o := float(i) * t.length / n
				if t.near_crossing(o) or t.near_overpass(o):
					continue   # the other road is meant to be close there: cars follow theirs with offset_near
				var inside := t.edge_reach(o, side) - 9.0
				var q: Vector2 = t.centre[i] + t.normals[i] * side * inside
				var along := absf(t.offset_of(q) - o)
				along = minf(along, t.length - along)
				worst = maxf(worst, along - inside)
		check(worst < 60.0, "%s: a car at the wall reads as %.0f further along the track" % [id, worst])
		t.free()


## One-sided sections cover their own side out to the wall and leave the far side paved; "inside" ones sit on
## the inside of their bend, the shorter way round.
func test_side_sections_cover_one_side() -> void:
	var count := 0
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		for section in t.sections:
			if section.side == 0.0:
				continue
			count += 1
			var side: float = section.side
			var o: float = (section.from + section.to) * 0.5
			var w := t.half_width_at(o)
			var near := side * (t.edge_reach(o, side) - 6.0)
			var far := -side * w * 0.8
			check(t.surface_at(t.point_at(o) + t.right_at(o) * near, o, near) == section.surface, "%s: one-sided section misses its side" % id)
			check(not t.off_track(o, near), "%s: one-sided section counts as off the track" % id)
			check(t.surface_at(t.point_at(o) + t.right_at(o) * far, o, far) != section.surface, "%s: one-sided section covers the far side" % id)
			check(t.side_section_inner(section, o) < w * 0.5, "%s: one-sided section barely reaches the road" % id)
			if section.placed != "inside":
				continue
			var mine := 0.0
			var other := 0.0
			for k in 20:
				var a: float = lerpf(section.from, section.to, k / 20.0)
				var b: float = lerpf(section.from, section.to, (k + 1) / 20.0)
				mine += (t.point_at(a) + t.right_at(a) * side * w).distance_to(t.point_at(b) + t.right_at(b) * side * w)
				other += (t.point_at(a) - t.right_at(a) * side * w).distance_to(t.point_at(b) - t.right_at(b) * side * w)
			check(mine < other, "%s: inside section on the outside of its bend" % id)
		t.free()
	check(count >= 8, "only %d one-sided sections" % count)


## Each world's landmarks stand on it, and no other world's: every kind it lists at least once and no more than its
## most, LANDMARK_BAND beyond the walls of the nearest road, in view of it, and apart from each other but for the
## members of one group. The beach, the harbour and the tracks without a world have none.
func test_each_world_has_its_landmarks() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var kinds: Dictionary = Track.LANDMARKS.get(t.data.get("theme", ""), {})
		var marks := _landmarks(t)
		check(not kinds.is_empty() or marks.is_empty(), "%s: landmarks on a track whose world has none" % id)
		var counts := {}
		for mark in marks:
			counts[mark.kind] = counts.get(mark.kind, 0) + 1
			check(kinds.has(mark.kind), "%s: a %s, of another world" % [id, mark.kind])
			check(not t.inside_walls(mark.pos), "%s: a %s inside the walls" % [id, mark.kind])
			var reach := _landmark_reach(mark)
			check(not t.inside_walls(mark.pos, -(reach + Track.LANDMARK_BAND.x - 0.01)) \
				and t.inside_walls(mark.pos, -(reach + Track.LANDMARK_BAND.y + 0.01)),
				"%s: a %s out of its band beyond the walls" % [id, mark.kind])
		for kind: String in kinds:
			var n: int = counts.get(kind, 0)
			check(n >= 1 and n <= int(kinds[kind][0]), "%s: %d %s, of %d at most" % [id, n, kind, kinds[kind][0]])
		for a in marks.size():
			for b in range(a + 1, marks.size()):
				if marks[a].group == marks[b].group:
					continue
				var gap: float = marks[a].pos.distance_to(marks[b].pos) - _landmark_reach(marks[a]) \
					- _landmark_reach(marks[b])
				check(gap >= Track.LANDMARK_GAP - 0.01, "%s: a %s and a %s %.0f px apart" % [id, marks[a].kind,
					marks[b].kind, gap])
		t.free()


## No scenery covers a railway line: the trains run its whole length, across the map, and would drive through
## it. Measured on the railways as built, and on each prop's footprint: a box turned across the line reaches
## farther towards it than half its size, which let the corners of sheds and drums onto the sleepers.
func test_scenery_keeps_off_the_railways() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		for tr in t.trains:
			for prop in t.props:
				var reach := float(prop.size) * 0.5
				if Track.PROP_SHAPES.get(prop.kind, [""])[0] == "box":
					var tex: Texture2D = Art.tex(prop.kind)
					var half: Vector2 = tex.get_size() * (prop.size / maxf(tex.get_size().x, tex.get_size().y)) * 0.5
					var x := Vector2.from_angle(prop.turn)
					reach = absf(tr.along.dot(x)) * half.x + absf(tr.along.dot(x.orthogonal())) * half.y
				var gap := absf((prop.pos - tr.centre).dot(tr.along)) - reach
				check(gap >= Track.RAILWAY_HALF_WIDTH, "%s: %s %.1f px from the railway line" % [id, prop.kind, gap])
		t.free()


## No scenery stands on a wall as drawn, or within DECOR_WALL_GAP of it. Placed against the walls' planned line, a
## shed on Greenfield and the start grandstand on Castle Keep stood across the drawn wall, which strays from that
## line, and tyre stacks on Frostbite kept only 2 px from its wider snow bank. Each prop's footprint is its
## sprite's box when it stands up as a box, else a disc.
func test_scenery_keeps_clear_of_the_walls() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		for prop in t.props:
			var tex: Texture2D = Art.tex(prop.kind)
			var half: Vector2 = tex.get_size() * (prop.size / maxf(tex.get_size().x, tex.get_size().y)) * 0.5
			var box: bool = Track.PROP_SHAPES.get(prop.kind, [""])[0] == "box"
			var gap := INF
			for i in range(0, t._wall_segments.size(), 2):
				var a: Vector2 = (t._wall_segments[i] - prop.pos).rotated(-prop.turn)
				var b: Vector2 = (t._wall_segments[i + 1] - prop.pos).rotated(-prop.turn)
				gap = minf(gap, _box_gap(a, b, half) if box else Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, b).length() - prop.size * 0.5)
			check(gap > t.wall_width() / 2.0 + Track.DECOR_WALL_GAP - 0.01, "%s: %s at (%.0f, %.0f) is %.1f px from a wall's centre line" % [id, prop.kind, prop.pos.x, prop.pos.y, gap])
		t.free()


## Distance between the segment a-b and the box of half size `half` about the origin; 0 if they meet.
func _box_gap(a: Vector2, b: Vector2, half: Vector2) -> float:
	var corners := [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]
	var gap := INF
	for k in 4:
		var c: Vector2 = corners[k]
		if Geometry2D.segment_intersects_segment(a, b, c, corners[(k + 1) % 4]) != null:
			return 0.0
		gap = minf(gap, c.distance_to(Geometry2D.get_closest_point_to_segment(c, a, b)))
	for p: Vector2 in [a, b]:
		var out := (p.abs() - half).max(Vector2.ZERO)
		if out == Vector2.ZERO:
			return 0.0
		gap = minf(gap, out.length())
	return gap


## Landmarks lie as they would: a building along the road nearest it, solar panels all facing the sun, and the rest
## about upright, so that the light drawn into them still falls from the top-left. A temple or a fountain in the
## sky stands on its cloud.
func test_landmarks_lie_as_they_would() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		for mark in _landmarks(t):
			var turn: float = mark.turn
			if mark.kind in Track.BUILT_LANDMARKS:
				var tex: Texture2D = Art.tex(mark.kind)
				var long_side := turn + (PI / 2.0 if tex.get_height() > tex.get_width() else 0.0)
				var road := t.tangent_at(t.offset_of(mark.pos)).angle()
				var off := absf(wrapf(long_side - road, -PI / 2.0, PI / 2.0))
				check(off < 0.001, "%s: a %s's long side %.2f rad off the road" % [id, mark.kind, off])
			elif mark.kind in Track.SUN_LANDMARKS:
				check(turn == 0.0, "%s: a %s turned %.2f rad from the sun" % [id, mark.kind, turn])
			else:
				check(absf(turn) <= Track.LANDMARK_TILT, "%s: a %s turned %.2f rad" % [id, mark.kind, turn])
			if Track.LANDMARK_BASES.has(mark.kind):
				var base: String = Track.LANDMARK_BASES[mark.kind]
				var on := t.props.filter(func(p: Dictionary) -> bool: return p.kind == base and p.pos == mark.pos)
				check(on.size() == 1, "%s: a %s without its %s" % [id, mark.kind, base])
		t.free()


## The landmarks among a track's scenery: every kind of any world's (Track.LANDMARKS).
func _landmarks(t: Track) -> Array:
	var kinds := {}
	for world: String in Track.LANDMARKS:
		kinds.merge(Track.LANDMARKS[world])
	return t.props.filter(func(prop: Dictionary) -> bool: return kinds.has(prop.kind))


## How far a landmark reaches from its middle: to the farthest corner of what it stands on, its base
## (Track.LANDMARK_BASES) or itself.
func _landmark_reach(mark: Dictionary) -> float:
	var foot: String = Track.LANDMARK_BASES.get(mark.kind, mark.kind)
	return _prop_reach({"kind": foot, "size": float(Art.PROP_SIZE[foot])})


## How far a prop's sprite reaches from its middle, to its farthest corner.
func _prop_reach(prop: Dictionary) -> float:
	var tex: Texture2D = Art.tex(prop.kind)
	return (tex.get_size() * (prop.size / maxf(tex.get_size().x, tex.get_size().y)) * 0.5).length()


## Distance from `p` to the nearest wall, measured on the walls' collision polygons.
func _distance_to_walls(t: Track, p: Vector2) -> float:
	var best := INF
	for body in t.get_children():
		if not body is StaticBody2D:
			continue
		for shape in body.get_children():
			if not shape is CollisionPolygon2D:
				continue
			var loop: PackedVector2Array = shape.polygon
			for k in loop.size():
				best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, loop[k], loop[(k + 1) % loop.size()])))
	return best


## Rockets stop at the drawn walls all the way round. Checked against the nearest stretch of road instead, they
## flew on through the inside walls of bends, where the walls swing in.
func test_rockets_stop_at_walls() -> void:
	for id in ["castle_keep", "kitchen_chaos", "clockwork", "frostbite", "enchanted_wood"]:
		_rockets_at_walls(id)


func _rockets_at_walls(id: String) -> void:
	var r := _race(id)
	var t := r.track
	var n := t.centre.size()
	var fired := 0
	var through := 0
	for side in [1.0, -1.0]:
		var runs: Array[Dictionary] = t._wall_runs(side)
		for i in range(0, n, 4):
			var c: Vector2 = t.centre[i]
			var u: Vector2 = t.normals[i] * side
			var wall := INF
			for run in runs:
				var pts: PackedVector2Array = run.points
				for k in (pts.size() if run.closed else pts.size() - 1):
					var hit = Geometry2D.segment_intersects_segment(c, c + u * 400.0, pts[k], pts[(k + 1) % pts.size()])
					if hit != null:
						wall = minf(wall, c.distance_to(hit))
			if wall == INF:
				continue
			var w := Weapon.new()
			w.race = r
			w.shooter = r.cars[0]
			w.position = c + u * (wall - 5.0)
			w.vel = u * 430.0
			fired += 1
			for tick in 8:
				w.step(1.0 / 60.0)
				if w.dead:
					break
			if not w.dead or (w.position - c).dot(u) > wall + 9.0:
				through += 1
			w.free()
	check(fired > 100, "%s: only %d rockets fired" % [id, fired])
	check(through == 0, "%s: %d of %d rockets went through a wall" % [id, through, fired])
	_drop(r)


func test_sky_roads_have_no_runoff() -> void:
	for id in ["neon_skyway", "cloud_causeway"]:
		var t := Track.new()
		t.build(Track.load_file(id))
		check(t.runoff == 0.0, "%s has runoff in the sky" % id)
		t.free()


## Unpaved sections run across the runoff out to the walls, and are not off the track there.
func test_sections_reach_the_walls() -> void:
	var t := Track.new()
	var data := Track.load_file("red_mesa")
	data.routes = []   # measure the runoff of the unpaved section away from a fork
	t.build(data)
	var section: Dictionary = t.sections[0]
	var o: float = (section.from + section.to) * 0.5
	var lat := t.edge_reach(o, 1.0) - 6.0
	check(lat > t.half_width_at(o) + t.verge + 10.0, "no runoff beside red_mesa's dirt section")
	check(t.surface_at(t.point_at(o) + t.right_at(o) * lat, o, lat) == section.surface, "section stops short of the wall")
	check(not t.off_track(o, lat), "unpaved section counts as off the track")
	t.free()


func test_dirt_slides_then_pavement_grips() -> void:
	var c := Car.new()
	c.surface = "dirt"
	c.offroad = 0.75
	check(c.surface_handling().speed > 0.95, "off-road capable car loses too much dirt speed")
	c.velocity = Vector2(100, -180)
	c._drive(0.1)
	var dirt_slide := absf(c.velocity.x)
	c.velocity = Vector2(100, -180)
	c.surface = "asphalt"
	c._drive(0.1)
	check(dirt_slide > absf(c.velocity.x) * 1.25, "dirt and pavement have too little grip difference")
	c.free()


const BRAKING_BOARD := preload("res://src/race/braking_boards.gd")


func test_braking_boards_form_complete_approaches() -> void:
	for id in ["greenfield", "frostbite", "scissor_junction"]:
		var track := Track.new()
		track.build(Track.load_file(id))
		var boards := track.elevation.level(5.0).get_children().filter(func(n): return n.get_script() == BRAKING_BOARD)
		check(boards.size() in [3, 6], "%s has an incomplete braking sequence" % id)
		for i in boards.size():
			var board: Node2D = boards[i]
			check(board.stripes == 3 - i % 3, "%s boards count down in the wrong order" % id)
			check(not track.inside_walls(board.position, -BRAKING_BOARD.HALF_DIAGONAL), "%s board in runoff" % id)
			check(not track.on_water(board.position, BRAKING_BOARD.HALF_DIAGONAL), "%s board over water" % id)
			check(not track.on_railway(board.position, BRAKING_BOARD.HALF_DIAGONAL), "%s board on railway" % id)
		track.free()


func test_windsocks_follow_local_crosswind() -> void:
	for id in ["cloud_causeway", "storm_spire", "neon_skyway"]:
		var track := Track.new()
		track.build(Track.load_file(id))
		var socks: Array = track.scenery._socks
		check(socks.size() >= 3, "%s has too few visible wind stations" % id)
		var clock := PI / 2.6
		for sign_wanted in [1.0, -1.0]:
			track.tick(clock)
			for sock: Sprite2D in socks:
				check(sock.flip_h == (sign_wanted < 0.0) and sock.scale.x > 1.4,
					"%s sleeve faces the wrong way or hangs slack in a gust" % id)
			clock = PI / 1.3
		track.free()


func test_world_physics_changes_are_track_specific() -> void:
	var t := Track.new()
	t.build(Track.load_file("storm_spire"))
	var c := Car.new()
	c.track = t
	c.offset = t.length * 0.2
	t.time = PI / 2.6
	c.surface = "asphalt"
	c.velocity = Vector2.ZERO
	c._drive(0.1)
	check(c.velocity.length() > 3.0, "storm crosswind did not move the car")
	t.data.crosswind = 0.0
	c.velocity = Vector2.ZERO
	c._drive(0.1)
	check(c.velocity.length() < 0.01, "still air moved the car")
	c.launch(210.0)
	var normal := c.air_total
	c.airborne = 0.0
	t.data.jump_scale = 1.4
	c.launch(210.0)
	check(c.air_total > normal * 1.3, "low gravity did not extend jumps")
	c.free()
	t.free()


## Scenery at a height is drawn in perspective about the camera centre: it leans away from the middle of the
## screen, further the taller it is; nothing moves on the ground or at the centre.
func test_elevation_perspective() -> void:
	var c := Vector2(500, 300)
	var p := Vector2(800, 300)
	check(Elevation.project(p, 0.0, c).is_equal_approx(p), "the ground moves")
	check(Elevation.project(c, 40.0, c).is_equal_approx(c), "the camera centre moves")
	var low := Elevation.project(p, 10.0, c)
	var high := Elevation.project(p, 40.0, c)
	check(low.x > p.x and high.x > low.x, "taller scenery does not lean further from the camera")
	check(Elevation.project(p, -300.0, c).x < p.x, "scenery below the ground does not drift behind")
	var e := Elevation.new()
	var node := e.level(40.0)
	e.set_camera(c)
	check((node.transform * p).is_equal_approx(high), "a level's transform is not the projection")
	check(e.level(40.2) == node, "nearby heights do not share a level")
	check(node.z_index > 0 and e.level(-300.0).z_index == 0, "levels above the ground do not draw over cars")
	e.free()


func test_road_relief_matches_its_gradient_and_projection() -> void:
	var relief := RoadRelief.new([[0, 0, 150, 100, 35], [30, 40, 100, 120, 18]])
	check(is_equal_approx(relief.height_at(Vector2(30, 40)), 18.0 + 35.0 * pow(0.8, 3)), "overlapping hills do not add")
	for p: Vector2 in [Vector2(8, 15), Vector2(-61, -22), Vector2(75, 40), Vector2(-150, 0), Vector2(300, 0)]:
		var dx := relief.height_at(p + Vector2.RIGHT) - relief.height_at(p - Vector2.RIGHT)
		var dy := relief.height_at(p + Vector2.DOWN) - relief.height_at(p - Vector2.DOWN)
		check(relief.gradient_at(p).distance_to(Vector2(dx, dy) * 0.5) < 0.002, "tyre slope differs from drawn height at %s" % p)
		check(relief.unproject(relief.project(p)).distance_to(p) < 0.1, "camera does not recover ground position at %s" % p)
	var direction := Vector2(0.6, 0.8)
	var summit := Vector2(15, 20)
	var curvature := (relief.gradient_at(summit + direction) - relief.gradient_at(summit - direction)).dot(direction) * 0.5
	check(absf(relief.vertical_acceleration(summit, direction * 100.0) - curvature * 10000.0) < 0.2,
		"crest acceleration differs from the change in grade along the car's velocity")


## A scene switch detaches the race before Godot frees it at the end of the frame.
func test_road_relief_view_stops_sampling_after_scene_exit() -> void:
	var view := RoadReliefView.new(RoadRelief.new([[0, 0, 50, 50, 10]]))
	add_child(view)
	remove_child(view)
	check(not RenderingServer.frame_pre_draw.is_connected(view._sync_camera), "detached race still samples its old camera")
	add_child(view)
	check(RenderingServer.frame_pre_draw.is_connected(view._sync_camera), "reattached race did not resume projection")
	view.free()


func test_each_circuit_has_drivable_relief() -> void:
	var ranges := {}
	for id: String in Catalog.all_tracks():
		var data := Track.load_file(id)
		var t := Track.new()
		t._build_curve(data.points)
		var relief := RoadRelief.new(data.get("hills", []))
		var low := INF
		var high := -INF
		for i in 480:
			var p := t.point_at(t.length * i / 480.0)
			var height := relief.height_at(p)
			low = minf(low, height)
			high = maxf(high, height)
			var slope := relief.gradient_at(p)
			check(absf(RaceProjection.height_offset(slope.y).y) < 0.85, "%s road folds over in the tilted view" % id)
		ranges[id] = high - low
		check(high - low > 8.0, "%s has no appreciable hill on its racing line" % id)
		t.free()
	check(ranges.frostbite > 2.0 * ranges.beach_bay, "Alpine Pass is too similar in relief to Beach Bay")


func test_grades_affect_speed_in_both_directions() -> void:
	var t := Track.new()
	var hill := RoadRelief.new([[0, 0, 170, 130, 42]])
	var car := Car.new()
	car.track = t
	car.position = Vector2(-65, 0)
	car.controls.throttle = 1.0
	for initial: float in [120.0, car.max_speed]:
		var speeds: Array[float] = []
		for direction: float in [1.0, 0.0, -1.0]:
			t.road_relief = RoadRelief.new() if direction == 0.0 else hill
			car.heading = -PI / 2.0 if direction < 0.0 else PI / 2.0
			car.velocity = car.forward() * initial
			car._drive(1.0 / 60.0)
			speeds.append(car.speed())
		check(speeds[0] < speeds[1] and speeds[1] < speeds[2], "uphill, level and downhill speeds at %.0f: %s" % [initial, speeds])
	car.controls.clear()
	car.velocity = Vector2.ZERO
	car._drive(1.0 / 60.0)
	check(car.velocity.is_zero_approx(), "a parked car rolled away")
	car.free()
	t.free()


## A full run queues earlier races for deletion in the same frame. Give
## moving test cars their own walls and racers until the frame ends.
func _isolated_physics_space() -> SubViewport:
	var space := SubViewport.new()
	space.world_2d = World2D.new()
	add_child(space)
	return space


func test_fast_crest_lifts_and_lands_slow_car_stays_planted() -> void:
	const DT := 1.0 / 60.0
	var space := _isolated_physics_space()
	var r := _race("greenfield", space)
	r.state = "racing"
	r.track.ramps.clear()
	r.track.pads.clear()
	var car := r.cars[0]
	var summit := r.track.offset_of(Vector2(1150, 390))
	var peak := r.track.point_at(summit)
	r.track.road_relief = RoadRelief.new([[peak.x, peak.y, 145, 220, 48]])
	for pace: float in [80.0, 380.0]:
		var start := summit - 95.0
		car.place_at(r.track.point_at(start), r.track.heading_at(start), start)
		car.max_speed = pace
		car.velocity = car.forward() * pace
		car.controls.throttle = 1.0
		var lifted := false
		var clearance := 0.0
		for tick in 240:
			car.step(DT)
			if car.airborne > 0.0:
				lifted = true
				clearance = maxf(clearance, car.visual_height())
				check(car.collision_layer == 0, "crest flight still blocks other cars")
			if car.offset > summit + 140.0 and car.airborne <= 0.0:
				break
		check(lifted == (pace > 300.0), "wrong crest contact at %.0f" % pace)
		if lifted:
			check(clearance > 1.0, "fast crest never separated the tyres from the surface")
		check(car.airborne <= 0.0 and car.collision_layer != 0, "car did not regain ground contact")
		check(is_zero_approx(car.drift_boost), "ordinary crest paid a ramp landing boost")
	space.free()


## Touchdown on the trailing edge of a feature is the only grounded tick on it.
func test_crest_touchdown_triggers_pad_and_ramp() -> void:
	const DT := 1.0 / 60.0
	var space := _isolated_physics_space()
	var r := _race("greenfield", space)
	var car := r.cars[0]
	var pad: Dictionary = r.track.pads[0]
	var landing := float(pad.to) - 2.0
	r.track.ramps = [{"from": landing - 18.0, "to": landing + 2.0, "lanes": Vector2(-1, 1)}]
	car.place_at(r.track.point_at(landing - 4.0) + r.track.right_at(landing) * pad.lat,
		r.track.heading_at(landing), landing - 4.0)
	car.velocity = car.forward() * 240.0
	car._over_crest = true
	car._altitude = r.track.road_relief.height_at(car.position) + 0.05
	car._vertical_speed = -130.0
	car.airborne = DT
	car._set_layers()
	car.step(DT)
	check(car.boost_timer == Track.PAD_BOOST, "missed boost pad on the touchdown tick")
	check(not car._over_crest and car.airborne > DT and car.air_total > DT, "missed ramp on the touchdown tick")
	space.free()


func test_crest_water_touchdown_applies_one_impact() -> void:
	const DT := 1.0 / 60.0
	var space := _isolated_physics_space()
	var r := _race("red_mesa", space)
	var car := r.cars[0]
	var gap: Dictionary = r.track.gaps[0]
	var landing := float(gap.from + gap.to) * 0.5
	car.place_at(r.track.point_at(landing), r.track.heading_at(landing), landing)
	car.armour = 3.0
	car._over_crest = true
	car._altitude = r.track.road_relief.height_at(car.position) + 0.05
	car._vertical_speed = -30.0
	car.airborne = DT
	car._set_layers()
	car.step(DT)
	check(car.surface == "gap" and is_equal_approx(car.damage, 200.0 / car.armour),
		"a single water landing should inflict one impact")
	space.free()


## At minimum zoom, this pack fits vertically only when the camera accounts for foreshortening.
func test_camera_frames_tilted_ground() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(640, 360)
	add_child(viewport)
	var cam := RaceCamera.new()
	viewport.add_child(cam)
	cam.make_current()
	var lead := Car.new()
	lead.global_position = Vector2(0, -335)
	lead.race_distance = 100.0
	var lag := Car.new()
	lag.global_position = Vector2(0, 335)
	cam.targets = [lead, lag]
	var dropped := cam.frame_targets(0.0, true)
	check(dropped.is_empty(), "vertical spread that fits the tilted ground was dropped")
	check(cam.global_position.is_zero_approx(), "camera not centred on the framed pack")
	cam.force_update_scroll()
	var xf := viewport.get_canvas_transform()
	var view := cam.visible_rect()
	check((xf * view.position).length() < 0.01 and (xf * view.end).distance_to(Vector2(viewport.size)) < 0.01,
		"visible_rect does not match the rendered frame")
	lag.global_position.y = 470
	check(lag in cam.frame_targets(0.0, true), "car outside the farthest frame was kept")
	viewport.free()
	lead.free()
	lag.free()


## Big props need more room than one grid cell: two grandstands 64 px apart still overlap.
func test_crowding_check_reaches_past_one_cell() -> void:
	var t := Track.new()
	var grid := {}
	t._note_prop(grid, Vector2(63.9, 0), 90.0)
	check(t._crowded(grid, Vector2(128, 0), 90.0), "a grandstand 64 px from another counts as clear")
	check(not t._crowded(grid, Vector2(140, 0), 90.0), "a grandstand 76 px from another counts as crowded")
	t.free()


## Most scenery stands near the track, outside the walls, without overlapping; buildings and trees stand up,
## and the start straight and sharp bends get grandstands and tyre stacks.
func test_scenery_stands_near_the_track() -> void:
	var t := Track.new()
	t.build(Track.load_file("greenfield"))
	var near := 0
	var kinds := {}
	for prop in t.props:
		kinds[prop.kind] = true
		var o := t.offset_of(prop.pos)
		var lat := t.lateral_of(prop.pos, o)
		check(absf(lat) > t.edge_reach(o, lat), "%s inside the walls" % prop.kind)
		if absf(lat) - t.edge_reach(o, lat) < 120.0:
			near += 1
		if prop.kind in ["house", "tree", "pine"]:
			check(prop.height > prop.size * 0.4, "%s is flat" % prop.kind)
	check(near > t.props.size() * 0.5, "only %d of %d props near the track" % [near, t.props.size()])
	check(kinds.has("stand") and kinds.has("tyres"), "no grandstands or tyre stacks")
	for i in t.props.size():
		for j in range(i + 1, t.props.size()):
			var a: Dictionary = t.props[i]
			var b: Dictionary = t.props[j]
			if a.pos.distance_to(b.pos) < (a.size + b.size) * Track.DECOR_SPACING - 0.01:
				check(false, "%s and %s overlap" % [a.kind, b.kind])
	check(t.elevation.level_count() >= 8, "scenery has no height")
	t.free()


## Every kind of scenery a track lists is drawn from its own sprite. Art.tex falls back to a plain disc for a kind
## without one, which is how Beach Bay's palms came to be green discs.
func test_every_kind_of_scenery_has_a_sprite() -> void:
	for id in Catalog.all_tracks():
		var kinds: Array = Track.load_file(id).get("decor", {}).get("props", [])
		for kind: String in kinds:
			var found := Art.DIRS.any(func(d: String) -> bool: return ResourceLoader.exists(d + kind + ".png"))
			check(found, "%s: no sprite for its %s scenery" % [id, kind])


## Scenery stands where it would: most trees in groves, every building in a hamlet with another beside it,
## grandstands only by the track, and the same on every build.
func test_scenery_gathers_where_it_would() -> void:
	for id in ["greenfield", "castle_keep", "frostbite"]:
		var t := Track.new()
		t.build(Track.load_file(id))
		var again := Track.new()
		again.build(Track.load_file(id))
		check(t.props == again.props, "%s: the scenery changed between builds" % id)
		var trees := 0
		var in_groves := 0
		for p in t.props:
			var o := t.offset_of(p.pos)
			var beyond := absf(t.lateral_of(p.pos, o)) - t.edge_reach(o, t.lateral_of(p.pos, o))
			if p.kind == "stand":
				check(beyond < 60.0, "%s: a grandstand %.0f px beyond the walls, too far to watch from" % [id, beyond])
			if p.kind in ["tree", "pine", "snowpine"]:
				trees += 1
				if _has_neighbour(t, p, Track.PLANT_KINDS, 1.2):
					in_groves += 1
			if p.kind in Track.BUILDING_KINDS:
				check(_has_neighbour(t, p, Track.BUILDING_KINDS, 1.5), "%s: a %s at %s stands alone" % [id, p.kind,
					p.pos.round()])
		check(in_groves > trees * 0.7, "%s: only %d of %d trees grow near another plant" % [id, in_groves, trees])
		t.free()
		again.free()


## Whether another prop of one of `kinds` stands within `reach` times their summed sizes of `p`.
func _has_neighbour(t: Track, p: Dictionary, kinds: Array, reach: float) -> bool:
	for q in t.props:
		if q != p and q.kind in kinds and q.pos.distance_to(p.pos) < (p.size + q.size) * reach:
			return true
	return false


## No house, tree or rock stands on a landmark: on a crag, a keep or a lava pool, out to its farthest corner.
func test_scenery_keeps_off_the_landmarks() -> void:
	for id in ["frostbite", "inferno_caldera", "castle_keep", "enchanted_wood"]:
		var t := Track.new()
		t.build(Track.load_file(id))
		var marks := _landmarks(t)
		check(not marks.is_empty(), "%s: no landmarks to keep off" % id)
		var on := 0
		for p in t.props:
			if Track.LANDMARKS[t.data.theme].has(p.kind):
				continue
			for mark in marks:
				if p.pos.distance_to(mark.pos) < _prop_reach(mark):
					on += 1
		check(on == 0, "%s: %d props stand on a landmark" % [id, on])
		t.free()


## Each world uses its ground-cover sheets. Cover stays off the road and verge, out of the water and off
## railways. Stand-up objects must fit entirely, while flat details can run under the road edge.
func test_ground_cover_lies_off_the_road() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		add_child(t)   # where the cover is laid
		var c := t.cover
		var bad := 0
		for i in c.spots.size():
			var p := c.spots[i]
			var r := c.reaches[i]
			var o := t.offset_of(p)
			if absf(t.lateral_of(p, o)) - r < t.half_width_at(o) + t.verge or t.on_water(p, r) or t.on_railway(p, r):
				bad += 1
		check(bad == 0, "%s: %d of %d things lie on the road, in water or on a railway" % [id, bad, c.spots.size()])
		var theme: String = t.data.get("theme", "")
		var listed: Array = GroundCover.COVER.get(theme, GroundCover.COVER.get(t.ground_look.surface, []))
		if t.ground_look.texture == null:
			check(c.spots.is_empty(), "%s: %d things lie in the sky" % [id, c.spots.size()])
		else:
			check(not listed.is_empty(), "%s: nothing listed to lie on its ground" % id)
			for e: Dictionary in listed:
				check(int(c.sheets.get(e.sheet, 0)) > 0, "%s: nothing from %s" % [id, e.sheet])
		if id == "lunar_loop":
			var craters := int(c.sheets.get("cover_craters", 0))
			check(craters >= 20, "the moon has %d big craters" % craters)
			check(t.ground_look.texture != null, "the moon's ground is a plain colour")
		t.free()


## The ground-cover sheets hold no stray pure colours. Shrinking their art in 8 bits leaves the faintest pixels of
## an edge pure magenta or pure blue, and reducing those together with the pixels that show once gave a weed a
## magenta dot and turned cornflowers pure blue.
func test_ground_cover_sheets_hold_no_stray_pure_colours() -> void:
	for f in DirAccess.get_files_at("res://assets/sprites"):
		if not (f.begins_with("cover_") and f.ends_with(".png")):
			continue
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/sprites/" + f))
		var stray := 0
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a8 == 0 or (c.r8 == c.g8 and c.g8 == c.b8):
					continue   # unseen, or black, white or grey
				if c.r8 in [0, 255] and c.g8 in [0, 255] and c.b8 in [0, 255]:
					stray += 1
		check(stray == 0, "%s: %d pixels of a pure primary or secondary colour" % [f, stray])


## A track lays the same ground, and the same things on it, every time it is built.
func test_ground_is_the_same_each_time() -> void:
	var a := Track.new()
	a.build(Track.load_file("greenfield"))
	add_child(a)
	var b := Track.new()
	b.build(Track.load_file("greenfield"))
	add_child(b)
	check(not a.cover.spots.is_empty(), "greenfield lays no ground cover")
	check(a.cover.spots == b.cover.spots, "greenfield lays its ground cover differently each time")
	var differ := 0
	var relief_differs := 0
	var most_lift := 0.0
	for i in 30:
		for j in 30:
			var p := a.bounds.position + a.bounds.size * Vector2(i / 30.0, j / 30.0)
			if a.terrain.damp_at(p) != b.terrain.damp_at(p):
				differ += 1
			var drawn := a.terrain.ground_position(p)
			if not drawn.is_equal_approx(b.terrain.ground_position(p)):
				relief_differs += 1
			most_lift = maxf(most_lift, p.y - drawn.y)
	check(differ == 0, "greenfield's lie of the land differs at %d of 900 spots" % differ)
	check(relief_differs == 0, "greenfield's relief differs at %d of 900 spots" % relief_differs)
	check(most_lift > 10.0, "greenfield has no visible rises")
	a.free()
	b.free()


## The ground cover only shows in the scene tree, so it is laid there: a track built away from the tree (as most
## tests build one) lays none until it joins, and then the same as a track built in the tree.
func test_ground_cover_is_laid_in_the_tree() -> void:
	var away := Track.new()
	away.build(Track.load_file("greenfield"))
	check(away.cover.spots.is_empty(), "a track away from the scene tree lays its ground cover")
	add_child(away)
	check(not away.cover.spots.is_empty(), "a track that joins the scene tree lays no ground cover")
	var inside := Track.new()
	add_child(inside)
	inside.build(Track.load_file("greenfield"))
	check(inside.cover.spots == away.cover.spots, "a track built in the scene tree lays other ground cover")
	away.free()
	inside.free()


## The road wears where the cars drive on it: no stain, crack, repair, stone or rut lies on the water a car jumps,
## the sea, or a railway.
func test_road_wear_keeps_off_water_and_railways() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var w := t.wear
		var points := PackedVector2Array(w.spots)
		points.append_array(w._lines)
		points.append_array(w._ruts)
		points.append_array(w._patch_tris)
		var bad := 0
		for p in points:
			if t.on_water(p, 1.0) or t.on_railway(p, 1.0):
				bad += 1
		check(bad == 0, "%s: %d of %d points of the road's wear lie on water or a railway" % [id, bad, points.size()])
		t.free()


## The edges of a dirt or snow road fray into the ground beside them, but keep clear of a railway, and of a patch,
## whose outline the cars drive on as drawn. A fray reaches up to 15 px from its spot on the edge.
func test_road_edges_fray_clear_of_railways_and_patches() -> void:
	var frayed := 0
	for id in Catalog.all_tracks():
		var t := Track.new()
		var data := Track.load_file(id)
		data.erase("env_course")   # exercise paved-edge dressing on each terrain
		t.build(data)
		var bad := 0
		for p in t.dressing.frayed:
			if t.on_railway(p, 15.0):
				bad += 1
			for patch: Dictionary in t.patches:
				if patch.level == 0 and p.distance_to(patch.pos) < patch.radius * (1.0 + Track.PATCH_RAG) + 15.0:
					bad += 1
		check(bad == 0, "%s: %d of %d frays of the road's edge lie on a railway or a patch" % [id, bad, t.dressing.frayed.size()])
		frayed += t.dressing.frayed.size()
		t.free()
	check(frayed > 0, "no road's edge frays anywhere")


## A dirt road in the sky has no ground beside it to fray into, and still builds.
func test_a_dirt_road_in_the_sky_does_not_fray() -> void:
	var d := Track.load_file("cloud_causeway")
	d.erase("env_course")
	d.road = "dirt"
	var t := Track.new()
	t.build(d)
	check(t.dressing.frayed.is_empty(), "a dirt road in the sky frays at %d spots" % t.dressing.frayed.size())
	t.free()


## A track wears the same way each time it is built, from its own random stream.
func test_road_wear_is_the_same_each_time() -> void:
	for id in ["greenfield", "enchanted_wood"]:
		var a := Track.new()
		a.build(Track.load_file(id))
		var b := Track.new()
		b.build(Track.load_file(id))
		var same := a.wear.spots == b.wear.spots and a.wear._lines == b.wear._lines and a.wear._ruts == b.wear._ruts \
			and a.wear._patch_tris == b.wear._patch_tris
		check(same, "%s wears differently each time" % id)
		a.free()
		b.free()


## Each road wears as it would: asphalt is mended in patches and cracks, concrete has cracked and worn slabs,
## and rubber and oil lie on both; a dirt road has puddles and stones instead, and a snow road ice and stones.
func test_each_road_wears_as_it_would() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var w := t.wear
		var paved: bool = t.road_surface in TyreMarks.PAVED
		if paved:
			check((w.cracks > 0) == t.environment.is_empty(),
				"%s: pavement cracks on the wrong course style" % id)
			check(int(w.sheets.get("cover_roadwear", 0)) > 0, "%s: no rubber or oil on its %s" % [id, t.road_surface])
		else:
			check(w.cracks == 0, "%s: %d cracks in its %s" % [id, w.cracks, t.road_surface])
			var wet := "cover_snowcover" if t.road_surface == "packed_snow" else "cover_puddles"
			check(int(w.sheets.get(wet, 0)) > 0, "%s: nothing from %s on its %s" % [id, wet, t.road_surface])
			check(int(w.sheets.get("cover_stones", 0)) > 0, "%s: no stones on its %s" % [id, t.road_surface])
		var slabs: SheetQuads = w._quads.get("cover_slabwear")
		var concrete_slabs := t.road_surface == "concrete" and t.environment.is_empty()
		check((slabs != null) == concrete_slabs, "%s: slab wear on the wrong surface" % id)
		if slabs != null:
			for point in slabs._verts:
				var o := t.offset_of(point)
				var lat := t.lateral_of(point, o)
				check(t.surface_at(point, o, lat) == "concrete" and not t.on_water(point, 0.0) and not t.on_railway(point, 0.0),
					"%s: a worn slab extends off the concrete at %s" % [id, point])
		if t.road_surface == "asphalt" and t.environment.is_empty():
			check(w.repairs > 0, "%s: its asphalt is never mended" % id)
		else:
			check(w.repairs == 0, "%s: %d asphalt repairs in its %s" % [id, w.repairs, t.road_surface])
		t.free()


## Where cars ran wide out of a bend, their ruts cross the verge into the runoff and come back short of the
## walls, and only grass (as drawn) is torn up: the toy box's grass is a tabletop.
func test_cars_run_wide_inside_the_walls() -> void:
	var ruts := 0
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var w := t.wear
		var points := PackedVector2Array(w._ruts)
		points.append_array(w.spots)
		var out := 0
		for p in points:
			if not t.inside_walls(p, t.wall_width() / 2.0):
				out += 1
		check(out == 0, "%s: %d of %d ruts and things lie under or beyond the walls" % [id, out, points.size()])
		if t.ground_look.get("surface", "") != "grass":
			check(not w.sheets.has("cover_earth"), "%s: turf torn up from ground that is not grass" % id)
		ruts += w._ruts.size()
		t.free()
	check(ruts > 0, "no car ran wide anywhere")


## The animals and the people on the ground, and the flags' poles, keep to their own land, clear of the road and its
## walls (as planned and as drawn, which strays from the plan), the water, the railways and the scenery, even
## running from a car: one visits each patch in turn for half a minute. None stands on the scenery's sprite as it stands on the ground, nor does any pixel of its own sprite lie
## on it (looked at every second). What flutters near the ground keeps out of the scenery that stands taller than
## it flies, wings and all.
func test_animals_keep_to_their_land() -> void:
	var car := Node2D.new()
	add_child(car)
	var sprites := {}
	var frames := {}
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		t.cars = [car]
		var patches: Array = t.life._groups.filter(func(g) -> bool: return not g.how in [Life.How.FLOCK,
			Life.How.SOAR, Life.How.FLUTTER])
		var flutters: Array = t.life._groups.filter(func(g) -> bool: return g.how == Life.How.FLUTTER)
		var near := {}   # group -> the scenery it could reach
		for g in patches + flutters:
			near[g] = t.props.filter(func(prop: Dictionary) -> bool: return g.centre.distance_to(prop.pos) \
				< g.reach * 1.5 + _prop_reach(prop) + 10.0)
		var bad := 0
		var partly := 0
		var flown := 0
		for k in 300:
			if not patches.is_empty():
				car.global_position = patches[k % patches.size()].centre + Vector2(10.0, 0.0)
			t.life.advance(0.1)
			for g in patches:
				for a in g.agents:
					if t.inside_walls(a.pos, -t.wall_width() / 2.0) or t.on_water(a.pos, 1.0) or t.on_railway(a.pos, 1.0) \
							or _drawn_wall_distance(t, a.pos, t.wall_width()) < t.wall_width() / 2.0:
						bad += 1
					for prop: Dictionary in near[g]:
						if _on_sprite(prop, a.pos, sprites):
							bad += 1
						elif k % 10 == 0 and _overlaps(g, a, prop, sprites, frames):
							partly += 1
			for g in flutters:
				for a in g.agents:
					for prop: Dictionary in near[g]:
						if prop.height > g.height and (_on_sprite(prop, a.pos, sprites) \
								or k % 10 == 0 and _overlaps(g, a, prop, sprites, frames)):
							flown += 1
		check(bad == 0, "%s: %d times an animal or a person stood on the road, the water, a railway or the scenery" \
			% [id, bad])
		check(partly == 0, "%s: %d times an animal or a person stood partly on the scenery" % [id, partly])
		check(flown == 0, "%s: %d times something flew into scenery standing taller than it flies" % [id, flown])
		t.free()
	car.free()


## How far `p` lies from the centre line of the nearest wall as drawn (Track._wall_segments), looking `reach` about
## it; INF if no wall is that near.
func _drawn_wall_distance(t: Track, p: Vector2, reach: float) -> float:
	var best := INF
	var cell := Track.WALL_GRID_CELL
	for cx in range(floori((p.x - reach) / cell), floori((p.x + reach) / cell) + 1):
		for cy in range(floori((p.y - reach) / cell), floori((p.y + reach) / cell) + 1):
			for idx: int in t._wall_cells.get(Vector2i(cx, cy), []):
				var on := Geometry2D.get_closest_point_to_segment(p, t._wall_segments[idx], t._wall_segments[idx + 1])
				best = minf(best, p.distance_to(on))
	return best


## Whether any pixel of a life agent's sprite, as drawn (Life._sprite), lies on a piece of scenery's sprite as it
## stands on the ground. `frames` keeps each frame's pixels.
func _overlaps(g, a, prop: Dictionary, sprites: Dictionary, frames: Dictionary) -> bool:
	if a.pos.distance_to(prop.pos) > _prop_reach(prop) + 30.0:
		return false
	var key := "%s/%d/%d" % [g.e.sheet, a.col, a.frame]
	if not frames.has(key):
		var img: Image = g.texture.get_image()
		if img.is_compressed():
			img.decompress()
		var cell: Rect2 = g.cells[a.col * SheetQuads.GRID.y + a.frame]
		var corner: Vector2 = g.pivot if g.pivot.is_finite() else -cell.size * 0.5
		var pixels := PackedVector2Array()
		for y in int(cell.size.y):
			for x in int(cell.size.x):
				if img.get_pixel(int(cell.position.x) + x, int(cell.position.y) + y).a > 0.5:
					pixels.append(corner + Vector2(x + 0.5, y + 0.5))
		frames[key] = pixels
	var turn: float = a.dir.angle() + PI / 2.0
	for px: Vector2 in frames[key]:
		if _on_sprite(prop, a.pos + px.rotated(turn), sprites):
			return true
	return false


## Whether `p` lies on a piece of scenery's sprite as it stands on the ground (Track._place_prop): on a pixel of it
## that is not see-through. `sprites` keeps each kind's image.
func _on_sprite(prop: Dictionary, p: Vector2, sprites: Dictionary) -> bool:
	if not sprites.has(prop.kind):
		var img := Art.tex(prop.kind).get_image()
		if img.is_compressed():
			img.decompress()
		sprites[prop.kind] = img
	var img: Image = sprites[prop.kind]
	var k: float = prop.size / maxf(img.get_width(), img.get_height())
	var at: Vector2 = (p - prop.pos).rotated(-prop.turn) / k + Vector2(img.get_size()) * 0.5
	if at.x < 0.0 or at.y < 0.0 or at.x >= img.get_width() or at.y >= img.get_height():
		return false
	return img.get_pixelv(Vector2i(at.floor())).a > 0.5


## Birds draw at their height among the scenery's levels, hidden by what stands taller (the enchanted wood's great
## trees over its bats). On a bridge track, they also draw over the deck and the cars on it.
func test_birds_fly_among_the_scenery() -> void:
	for id in ["enchanted_wood", "pretzel_flyover"]:
		var t := Track.new()
		t.build(Track.load_file(id))
		var birds: Array = t.life._layers.filter(func(layer) -> bool: return layer.groups.size() == 1 \
			and layer.groups[0].how in [Life.How.FLOCK, Life.How.SOAR])
		check(not birds.is_empty(), "%s: no birds" % id)
		if not t.bridges.is_empty():
			var below := t.elevation.level(Track.BRIDGE_CLEARANCE)
			check(_z_index(below) < Track.DECK_Z, "%s: low scenery drawn over the deck" % id)
		for layer in birds:
			var height: float = layer.groups[0].height
			if not t.bridges.is_empty():
				check(_z_index(layer) > Track.DECK_Z + 1, "%s: birds drawn under the cars on its bridge" % id)
			# Exercise both sides of the bird layer even when the track has no prop at these heights.
			t.elevation.level(height - 1.0)
			t.elevation.level(height + 1.0)
			for level: Node2D in t.elevation.get_children():
				var h: float = level.get_meta("height")
				if h == height:
					continue
				check(_draws_over(layer, level) == (h < height), "%s: birds at %.0f drawn %s the scenery at %.0f" \
					% [id, height, "under" if h < height else "over", h])
		t.free()


## Each world has the life that belongs to it (Life.LIFE): every kind listed, but those that keep to scenery the
## track does not have (hens with no farm). Where people come to watch (Life.PEOPLED) they are there too
## (Life.PEOPLE): a crowd and two of the world's flags at the start, a marshal at every marshal post, photographers
## and more crowds at the sharp bends, and the teams in the paddock, as far as the track has those, nobody standing
## on anybody else. The moon and the neon skyway have none.
func test_each_world_has_its_life() -> void:
	var peopled := 0
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var theme: String = t.data.get("theme", "")
		var world: String = theme if Life.LIFE.has(theme) else t.ground_look.surface
		var listed: Array = Life.LIFE.get(world, []).duplicate()
		if world in Life.PEOPLED:
			listed.append_array(Life.PEOPLE)
			peopled += 1
		var kinds := t.life.kinds()
		for e: Dictionary in listed:
			var near: Array = [e.each] if e.has("each") else e.get("near", [])
			var can := near.is_empty() or t.props.any(func(p: Dictionary) -> bool: return p.kind in near)
			if e.get("where", "") == "bends":
				can = can and not t.life._bends.is_empty()
			var col: int = Life._start_flag(theme, world) if e.sheet == "life_flags" and e.get("where", "") == "start" \
				else e.col
			var key := "%s/%d" % [e.sheet, col]
			check(kinds.has(key) == can, "%s: %d groups of %s" % [id, int(kinds.get(key, 0)), key])
		if world in Life.PEOPLED:
			var posts := t.props.filter(func(p: Dictionary) -> bool: return p.kind == "marshal").size()
			var marshals := t.life._groups.filter(func(g) -> bool: return g.how == Life.How.POST and g.e.col == 1).size()
			check(marshals == posts, "%s: %d marshals for %d marshal posts" % [id, marshals, posts])
			var flags := t.life._groups.filter(func(g) -> bool: return g.how == Life.How.FLAG \
				and g.e.get("where", "") == "start").size()
			check(flags == 2, "%s: %d flags at the start" % [id, flags])
			var crowds := t.life._groups.filter(func(g) -> bool: return g.how == Life.How.CROWD \
				and g.e.where == "start").size()
			check(crowds == 2, "%s: %d crowds at the start" % [id, crowds])
			var people := PackedVector2Array()
			for g in t.life._groups:
				if g.how in [Life.How.CROWD, Life.How.POST, Life.How.FLAG]:
					for a in g.agents:
						people.append(a.pos)
			var close := 0
			for i in people.size():
				for j in range(i + 1, people.size()):
					if people[i].distance_to(people[j]) < Life.PERSON_GAP * 0.75:
						close += 1
			check(close == 0, "%s: %d times two people (or flags) stand on each other" % [id, close])
		if not world in Life.PEOPLED:
			for key: String in kinds:
				check(not key.begins_with("life_people") and not key.begins_with("life_crew") \
					and not key.begins_with("life_flags"), "%s: %s where nobody comes to watch" % [id, key])
		if id in ["lunar_loop", "neon_skyway"]:
			check(kinds.is_empty(), "%s: life where there is none" % id)
		t.free()
	check(peopled > 0, "nobody comes to watch anywhere")


## A track's life is laid the same each time, and moves the same, on its own random stream.
func test_life_is_the_same_each_time() -> void:
	var a := Track.new()
	a.build(Track.load_file("greenfield"))
	var b := Track.new()
	b.build(Track.load_file("greenfield"))
	check(a.life.on_ground() == b.life.on_ground(), "greenfield's animals stand elsewhere each time")
	for k in 50:
		a.life.advance(0.1)
		b.life.advance(0.1)
	check(a.life.on_ground() == b.life.on_ground(), "greenfield's animals move differently each time")
	a.free()
	b.free()


## An animal runs from a car that comes close, and settles once it has gone.
func test_animals_take_fright_at_a_car() -> void:
	var t := Track.new()
	t.build(Track.load_file("greenfield"))
	var car := Node2D.new()
	add_child(car)
	t.cars = [car]
	var herd = t.life._groups.filter(func(g) -> bool: return g.how == Life.How.HERD)[0]
	var sheep = herd.agents[0]
	var out: Vector2 = (sheep.pos - herd.centre).normalized() if sheep.pos != herd.centre else Vector2.RIGHT
	car.global_position = sheep.pos + out * 20.0
	var was: float = sheep.pos.distance_to(car.global_position)
	for k in 5:
		t.life.advance(0.1)
	check(sheep.fear > 0.0, "a sheep does not take fright at a car beside it")
	check(sheep.pos.distance_to(car.global_position) > was + 4.0, "a sheep does not run from a car beside it")
	car.global_position = Vector2(1e6, 1e6)
	for k in 40:
		t.life.advance(0.1)
	check(sheep.fear <= 0.0, "a sheep keeps running with no car near")
	car.free()
	t.free()


## The crowd by the start cheers a car coming past and settles once it has gone; a marshal waves the flag at a car
## near the post and stands still when none is.
func test_the_crowd_cheers_the_cars() -> void:
	var t := Track.new()
	t.build(Track.load_file("greenfield"))
	var car := Node2D.new()
	add_child(car)
	t.cars = [car]
	car.global_position = Vector2(1e6, 1e6)
	var crowd = t.life._groups.filter(func(g) -> bool: return g.how == Life.How.CROWD and g.e.where == "start")[0]
	var marshal = t.life._groups.filter(func(g) -> bool: return g.how == Life.How.POST and g.e.col == 1)[0].agents[0]
	for k in 30:
		t.life.advance(0.1)
	var still: int = crowd.agents.filter(func(a) -> bool: return a.frame == 0).size()
	check(still * 4 >= crowd.agents.size() * 3, "%d of %d spectators cheer with no car near" \
		% [crowd.agents.size() - still, crowd.agents.size()])
	check(marshal.frame == 0, "a marshal waves the flag with no car near")
	car.global_position = crowd.centre
	var moved := {}
	for k in 10:
		t.life.advance(0.1)
		for a in crowd.agents:
			if a.frame != 0:
				moved[a] = true
	check(moved.size() == crowd.agents.size(), "%d of %d spectators do not cheer a car going past them" \
		% [crowd.agents.size() - moved.size(), crowd.agents.size()])
	car.global_position = marshal.pos + Vector2(20.0, 0.0)
	t.life.advance(0.1)
	check(marshal.frame != 0, "a marshal does not wave the flag at a car beside the post")
	car.free()
	t.free()


## A marshal stands beside the post, never on the road. A post on the road's centre line has no side to stand
## behind, and gets no marshal rather than a search for that side that never ends.
func test_a_post_on_the_road_gets_no_marshal() -> void:
	var t := Track.new()
	t.build(Track.load_file("greenfield"))
	var post: Dictionary = t.props.filter(func(p: Dictionary) -> bool: return p.kind == "marshal")[0].duplicate()
	post.pos = t.point_at(t.offset_of(post.pos))
	check(post.pos == t.point_at(t.offset_of(post.pos)), "the post is not on the centre line")
	var g = t.life._groups.filter(func(g) -> bool: return g.how == Life.How.POST and g.e.col == 1)[0]
	check(not t.life._post(g, post).is_finite(), "a marshal stands on the road")
	t.free()


## A world with more than one kind of ground shows each where the land grows it: its damp and its dry ground each
## over a share of the land, damp ground along a creek, and dry, worn ground round rocks, buildings and the paddock.
## Every mesh of the ground under a creek's banks, the sea's wet sand and a verge frayed into the ground is drawn by
## the same lie of the land, so it never shows another ground than the ground beside it.
func test_the_ground_shows_the_lie_of_the_land() -> void:
	var worn_sum := 0.0
	var worn_n := 0
	var land_sum := 0.0
	var land_n := 0
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var kinds := t.terrain.kinds
		if kinds.is_empty():
			if t.is_table_course():
				var material: ShaderMaterial = t.ground_look.material
				check(material != null and material.shader == preload("res://src/race/course_surface.gdshader"),
					"%s: tabletop material was not applied" % id)
			else:
				check(t.ground_look.material == null, "%s: a ground of one kind drawn by a lie of the land" % id)
			t.free()
			continue
		var shares := {"damp": 0.0, "dry": 0.0, "": 0.0}
		for i in 40:
			for j in 40:
				var p := t.bounds.position + t.bounds.size * Vector2((i + 0.5) / 40.0, (j + 0.5) / 40.0)
				shares[t.terrain.ground_at(p)] += 1.0 / 1600.0
				land_sum += t.terrain.damp_at(p)
				land_n += 1
		for which in ["damp", "dry"]:
			if kinds[which] != "":
				check(shares[which] > 0.03 and shares[which] < 0.5, "%s: %s ground over %.2f of the land" % [id, which, shares[which]])
		for creek in t.creeks:
			var damp := 0
			for p in creek.course:
				if t.terrain.damp_at(p) > Terrain.DAMP:
					damp += 1
			check(damp >= creek.course.size() * 0.9, "%s: %d of %d points of its creek lie damp" % [id, damp, creek.course.size()])
		for prop in t.props:
			if prop.kind in Terrain.WORN:
				worn_sum += t.terrain.damp_at(prop.pos)
				worn_n += 1
		var ground: Texture2D = t.ground_look.texture
		var drawn: Array = []
		for water: Node in t.creeks + ([t.sea] if t.sea != null else []):
			drawn.append_array(water.get_children().filter(func(m: Node) -> bool: return m is MeshInstance2D and m.texture == ground))
		var fray: Variant = t.dressing._paints.get("ground")
		var stray := drawn.filter(func(m: MeshInstance2D) -> bool: return m.material != t.ground_look.material).size()
		check(stray == 0, "%s: %d of %d meshes of its ground drawn without the lie of the land" % [id, stray, drawn.size()])
		check(fray == null or fray.material == t.ground_look.material, "%s: its frayed verge shows another ground" % id)
		t.free()
	check(worn_n > 0 and worn_sum / worn_n < land_sum / land_n - 0.1,
		"the ground round rocks and buildings lies no drier (%.2f) than the land (%.2f)" % [worn_sum / maxi(worn_n, 1), land_sum / land_n])


## Local off-road ridges fade out at the course. The larger authored hills also keep water level.
func test_terrain_relief_preserves_the_course_and_waterways() -> void:
	for id in ["red_mesa", "beach_bay"]:
		var t := Track.new()
		t.build(Track.load_file(id))
		var level := PackedVector2Array()
		for i in 48:
			var o := float(i) / 48.0 * t.length
			var at := t.point_at(o)
			level.append(at)
			for side in [-1.0, 1.0]:
				level.append(at + t.right_at(o) * side * t.edge_reach(o, side))
		for route in t.alternate_routes:
			for i in 12:
				var at := route.start.lerp(route.end, float(i) / 12.0)
				level.append(at + route.direction.orthogonal() * route.half_width)
		for creek in t.creeks:
			for i in range(0, creek.course.size() - 1, 4):
				var across := creek.course[i].direction_to(creek.course[i + 1]).orthogonal()
				var bank := creek.half_widths[i] + creek.banks[i]
				check(absf(t.road_relief.height_at(creek.course[i])) < 0.5, "%s: creek climbs a course hill" % id)
				level.append(creek.course[i] + across * bank)
				level.append(creek.course[i] - across * bank)
		for train in t.trains:
			for i in range(-10, 11):
				level.append(train.centre + train.dir * (float(train.reach) * i / 10.0))
		if t.sea != null:
			for p in t.sea.waterline(t.bounds.grow(350.0), 36.0):
				check(is_zero_approx(t.road_relief.height_at(p)), "%s: sea climbs a course hill" % id)
				level.append(p - t.sea.towards * t.sea.shore_width(p))
				level.append(p + t.sea.towards * 100.0)
		for fixture in t.course_fixtures:
			level.append(fixture.pos)
		var moved := 0
		for p in level:
			if not t.terrain.ground_position(p).is_equal_approx(p):
				moved += 1
		check(moved == 0, "%s: relief moved %d of %d level points" % [id, moved, level.size()])
		t.free()


func test_terrain_relief_leaves_the_table_flat() -> void:
	var t := Track.new()
	t.build(Track.load_file("tabletop_toys"))
	var moved := 0
	for i in 20:
		for j in 20:
			var p := t.bounds.position + t.bounds.size * Vector2(i / 20.0, j / 20.0)
			if not t.terrain.ground_position(p).is_equal_approx(p):
				moved += 1
	check(moved == 0, "relief lifted %d tabletop points" % moved)
	t.free()


## Every kind of scenery a track lists is somewhere on it, and the rare ones (a water tank, a landing craft) no
## more often than they would be: a listed kind that never fits, or a rare thing everywhere, is a placement bug.
func test_every_listed_kind_of_scenery_stands_somewhere() -> void:
	for id in ["greenfield", "castle_keep", "frostbite", "beach_bay", "red_mesa", "enchanted_wood", "storm_spire",
			"inferno_caldera", "lunar_loop", "clockwork", "sunset_harbor", "pretzel_flyover", "scissor_junction"]:
		var t := Track.new()
		t.build(Track.load_file(id))
		var counts := {}
		for p in t.props:
			counts[p.kind] = int(counts.get(p.kind, 0)) + 1
		for kind: String in Track.load_file(id).decor.props:
			check(counts.has(kind), "%s: lists %s but has none" % [id, kind])
		t.free()
	for case in [["kitchen_chaos", "teacup"], ["tabletop_toys", "blocks"]]:
		var t := Track.new()
		t.build(Track.load_file(case[0]))
		check((t.props + t.course_fixtures).any(func(p: Dictionary) -> bool: return p.kind == case[1]), "%s: no %s" % case)
		t.free()
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		for kind: String in Track.SCATTERED:
			var most: int = Track.SCATTERED[kind][1]
			var n := t.props.filter(func(p: Dictionary) -> bool: return p.kind == kind).size()
			check(most == 0 or n <= most, "%s: %d of %s, at most %d" % [id, n, kind, most])
		t.free()


## A circuit's paddock lines the road by the start, behind the walls: the teams' transporters, each with its
## gazebo in front, and the rest stand within reach of the line, set back from the wall of the start's own stretch of road (measured along it, since
## another stretch may pass near the start). Marshal posts stand round the lap, just beyond the walls, and not two
## in one place.
func test_paddock_and_marshals_stand_where_they_work() -> void:
	for id in ["greenfield", "red_mesa", "pretzel_flyover", "beach_bay"]:
		var t := Track.new()
		t.build(Track.load_file(id))
		var trucks := 0
		var marshals: Array[float] = []
		for p in t.props:
			var o := t.offset_of(p.pos)
			var lat := t.lateral_of(p.pos, o)
			var beyond := absf(lat) - t.edge_reach(o, lat)
			if p.kind in Track.PADDOCK_KINDS:
				var by := _by_the_start(t, p.pos)
				check(absf(by.x) < Track.PADDOCK_REACH + p.size, "%s: a %s %.0f px from the start" % [id, p.kind,
					by.x])
				check(by.y > Track.PADDOCK_BACK.x * 0.7 and by.y < Track.PADDOCK_BACK.y + p.size, "%s: a %s %.0f px "
					% [id, p.kind, by.y] + "beyond the walls by the start")
				if p.kind == "transporter":
					trucks += 1
					check(_has_neighbour(t, p, ["gazebo"], 0.6), "%s: a transporter with no gazebo at %s" % [id,
						p.pos.round()])
			if p.kind == "marshal":
				check(beyond < 60.0, "%s: a marshal post %.0f px beyond the walls" % [id, beyond])
				marshals.append(o)
		check(trucks >= 3, "%s: only %d transporters in the paddock" % [id, trucks])
		var posts := floori(t.length / Track.MARSHAL_SPACING)
		check(marshals.size() >= posts * 0.6, "%s: %d marshal posts on a lap of %.0f" % [id, marshals.size(),
			t.length])
		marshals.sort()
		for i in marshals.size():
			var apart := fposmod(marshals[(i + 1) % marshals.size()] - marshals[i], t.length)
			check(marshals.size() < 2 or apart > Track.MARSHAL_SPACING * 0.5, "%s: marshal posts %.0f px apart"
				% [id, apart])
		t.free()
	var moon := Track.new()
	moon.build(Track.load_file("lunar_loop"))
	check(not moon.props.any(func(p: Dictionary) -> bool: return p.kind in Track.PADDOCK_KINDS or p.kind == "marshal"),
		"lunar_loop: a paddock or marshal post on the moon")
	moon.free()


## Where `pos` lies by the start's own stretch of road: the offset from the start line of its nearest point
## within reach of the paddock, and how far beyond that stretch's wall on that side.
func _by_the_start(t: Track, pos: Vector2) -> Vector2:
	var best := Vector2(0.0, INF)
	var o := -Track.PADDOCK_REACH * 1.5
	while o <= Track.PADDOCK_REACH * 1.5:
		var at := fposmod(o, t.length)
		var lat := (pos - t.point_at(at)).dot(t.right_at(at))
		var along := (pos - t.point_at(at)).dot(t.tangent_at(at))
		if absf(along) < 4.0 and absf(lat) - t.edge_reach(at, lat) < best.y:
			best = Vector2(o, absf(lat) - t.edge_reach(at, lat))
		o += 2.0
	return best


## A coastal track's sea keeps off the land: its water, wet sand or quay come near no wall and no railway (which
## runs right across the map), it runs along the track in view of it, and it is the same on every build.
func test_the_sea_keeps_off_the_land() -> void:
	for id in ["beach_bay", "sunset_harbor"]:
		var t := Track.new()
		t.build(Track.load_file(id))
		check(t.sea != null, "%s: no sea" % id)
		if t.sea == null:
			t.free()
			continue
		var beach := float(t.data.coast.beach)
		var on := 0
		var near := 0
		var samples := t.centre.size()
		for i in samples:
			var o := float(i) / samples * t.length
			for side: float in [-1.0, 1.0]:
				var wall := t.point_at(o) + t.right_at(o) * side * t.edge_reach(o, side)
				if t.sea.covers(wall, Track.DECOR_CLEARANCE):
					on += 1
				elif t.sea.covers(wall, beach + Sea.COVES + 40.0):
					near += 1
		check(on == 0, "%s: the sea reaches the walls at %d points" % [id, on])
		check(near > samples / 20, "%s: the sea is in view of the track at only %d points" % [id, near])
		for tr in t.trains:
			var wet := 0
			for k in range(-400, 401):
				if t.sea.covers(t.point_at(tr.at) + t.right_at(tr.at) * k * 10.0, Track.RAILWAY_HALF_WIDTH):
					wet += 1
			check(wet == 0, "%s: the sea reaches the railway at %d points" % [id, wet])
		var again := Track.new()
		again.build(Track.load_file(id))
		check(again.sea.waterline(t.bounds.grow(500.0), 40.0) == t.sea.waterline(t.bounds.grow(500.0), 40.0),
			"%s: the shore changed between builds" % id)
		again.free()
		t.free()


## The shore's land envelope accounts for the wall width configured on the track.
func test_the_shore_leaves_room_for_thicker_walls() -> void:
	var t := Track.new()
	t.build(Track.load_file("beach_bay"))
	var standard: PackedFloat32Array = t.sea._land(t)
	t.data["wall"] = "hedge"
	var thick: PackedFloat32Array = t.sea._land(t)
	check(thick.size() == standard.size() and thick != standard, "coast ignores thicker walls")
	t.free()


## The things of a shore stand where they would: on a beach, parasols on the dry sand with loungers beside them;
## along a quay, boats moored alongside it and a container yard just behind it; boats afloat, clear of the shore.
## Nothing else stands on the water, the wet sand or the quay.
func test_shore_things_stand_where_they_would() -> void:
	for id in ["beach_bay", "sunset_harbor"]:
		var t := Track.new()
		t.build(Track.load_file(id))
		var counts := {}
		var moored := 0
		var yard := 0
		for p in t.props:
			counts[p.kind] = int(counts.get(p.kind, 0)) + 1
			if p.kind == "boat":
				var out := t._reach_along("boat", p.size, p.turn, t.sea.towards)
				check(t.sea.afloat(p.pos, out, t._reach_along("boat", p.size, p.turn, t.sea.across)),
					"%s: a boat aground at %s" % [id, p.pos.round()])
				if t.sea.covers(p.pos, out + 4.0 + t.sea.shore_width(p.pos)):
					moored += 1
				continue
			var foot: float = p.size * Track.FOOT
			if Track.PROP_SHAPES.get(p.kind, [""])[0] == "box":
				var tex: Texture2D = Art.tex(p.kind)
				foot = (tex.get_size() * (p.size / maxf(tex.get_size().x, tex.get_size().y)) * 0.5).length()
			check(not t.sea.covers(p.pos, foot), "%s: a %s on the shore at %s" % [id, p.kind, p.pos.round()])
			if p.kind == "loungers":
				check(_has_neighbour(t, p, ["parasol"], 0.8), "%s: loungers with no parasol at %s" % [id,
					p.pos.round()])
			if p.kind == "parasol":
				check(_has_neighbour(t, p, ["loungers"], 0.8), "%s: a parasol with no loungers at %s" % [id,
					p.pos.round()])
			if p.kind == "container" and t.sea.covers(p.pos, 100.0):
				yard += 1
		check(int(counts.get("boat", 0)) >= 3, "%s: only %d boats" % [id, counts.get("boat", 0)])
		if t.sea.quay:
			check(moored >= 8, "%s: only %d boats moored along the quay" % [id, moored])
			check(yard >= 12, "%s: only %d containers in the yard behind the quay" % [id, yard])
		else:
			check(int(counts.get("parasol", 0)) >= 8, "%s: only %d parasols on the beach" % [id,
				counts.get("parasol", 0)])
		t.free()


## The sea as drawn, measured on its own meshes rather than on Sea.covers: no scenery but boats meets its water,
## its wet sand and the frayed top of it, or its quay, and Sea.covers takes in all of it. Past the ends of the
## shore there is no sea.
func test_scenery_keeps_off_the_sea_as_drawn() -> void:
	for id in ["beach_bay", "sunset_harbor"]:
		var t := Track.new()
		t.build(Track.load_file(id))
		var tris: Array[PackedVector2Array] = []
		var boxes: Array[Rect2] = []
		for child in t.sea.get_children():
			if child is MeshInstance2D:
				var verts: PackedVector2Array = (child as MeshInstance2D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				for k in range(0, verts.size(), 3):
					var tri := PackedVector2Array([verts[k], verts[k + 1], verts[k + 2]])
					tris.append(tri)
					boxes.append(Rect2(tri[0], Vector2.ZERO).expand(tri[1]).expand(tri[2]))
		var on := 0
		for p in t.props:
			if p.kind == "boat":
				continue
			var foot: float = p.size * Track.FOOT
			if Track.PROP_SHAPES.get(p.kind, [""])[0] == "box":
				var tex: Texture2D = Art.tex(p.kind)
				foot = (tex.get_size() * (p.size / maxf(tex.get_size().x, tex.get_size().y)) * 0.5).length()
			var near := Rect2(p.pos - Vector2(foot, foot), Vector2(foot, foot) * 2.0)
			for n in tris.size():
				if boxes[n].intersects(near) and _disc_meets_triangle(p.pos, foot, tris[n]):
					on += 1
					break
		check(on == 0, "%s: %d props stand on the sea as drawn" % [id, on])
		# Sea.covers takes in at least what is drawn: small discs up the shore from the waterline, at its points and
		# between them, that meet a drawn triangle are covered.
		var missed := 0
		var points := t.sea.waterline(t.bounds.grow(300.0), Sea.STEP)
		for k in points.size() - 1:
			for at: Vector2 in [points[k], (points[k] + points[k + 1]) / 2.0]:
				for up in range(0, 30):
					var q: Vector2 = at - t.sea.towards * float(up)
					var near := Rect2(q - Vector2.ONE, Vector2.ONE * 2.0)
					for n in tris.size():
						if boxes[n].intersects(near) and _disc_meets_triangle(q, 1.0, tris[n]):
							if not t.sea.covers(q, 1.0):
								missed += 1
							break
		check(missed == 0, "%s: %d small discs meet the drawn shore but are not covered" % [id, missed])
		var past := t.sea.waterline(Rect2(-1e6, -1e6, 2e6, 2e6), Sea.STEP)
		for end in [past[0] - t.sea.across * Sea.STEP * 2.0, past[past.size() - 1] + t.sea.across * Sea.STEP * 2.0]:
			var out: Vector2 = end + t.sea.towards * 60.0
			check(not t.sea.covers(out, 4.0) and not t.sea.afloat(out, 4.0, 4.0), "%s: sea past the end of the shore"
				% id)
		t.free()


## Whether the disc of `radius` round `p` meets the triangle `tri`.
func _disc_meets_triangle(p: Vector2, radius: float, tri: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(p, tri):
		return true
	for e in 3:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, tri[e], tri[(e + 1) % 3])) < radius:
			return true
	return false


## Each track's walls are drawn from their own texture: Art.tex falls back to a plain colour for a missing one.
func test_walls_are_drawn_from_their_own_texture() -> void:
	for id in Catalog.all_tracks():
		var wall: String = Track.load_file(id).get("wall", "tyrewall")
		check(ResourceLoader.exists("res://assets/tiles/%s.png" % wall), "%s: no %s texture" % [id, wall])


## Kerbs run through the bends of a paved road, in the colours of its world, never along a straight, and a line is
## painted along its edges; neon worlds light their edges instead, and a dirt or snow road has neither. A straight,
## here, turns less than STRAIGHT radians per unit throughout, whatever Track.KERB_TURN is set to.
func test_kerbs_run_through_the_bends() -> void:
	const STRAIGHT := 0.002
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var theme: String = t.data.get("theme", "")
		var kerb: String = Track.KERBS.get(theme, "kerb")
		check(ResourceLoader.exists("res://assets/tiles/%s.png" % kerb), "%s: no %s texture" % [id, kerb])
		var kerbs: Array[Line2D] = []
		var painted := 0
		var lit := 0
		for child in t.get_children():
			var line := child as Line2D
			if line == null or line.z_index != 0:
				continue   # the gate's boom, over the road, is not a kerb
			if line.texture == Art.tex(kerb):
				kerbs.append(line)
			elif line.default_color == Track.EDGE_LINE:
				painted += 1
			elif line.default_color == Track.NEON_EDGE:
				lit += 1
		if not t.environment.is_empty():
			check(kerbs.is_empty() and painted == 0 and lit == 0, "%s: racing stripes on a natural course" % id)
		elif theme in Track.NEON_EDGES:
			check(lit > 0 and kerbs.is_empty() and painted == 0, "%s: %d lit edges, %d kerbs, %d painted lines" % [id,
				lit, kerbs.size(), painted])
		elif t.road_surface in Track.UNPAVED_ROADS:
			check(kerbs.is_empty() and painted == 0, "%s: a %s road with %d kerbs and %d painted lines" % [id,
				t.road_surface, kerbs.size(), painted])
		else:
			check(painted > 0 and not kerbs.is_empty(), "%s: %d painted lines, %d kerbs" % [id, painted, kerbs.size()])
		var n := t.centre.size()
		var step := t.length / n
		var straight := 0
		for line in kerbs:
			for q in line.points:
				var i := roundi(t.offset_of(q) / step)
				var bent := false
				for j in range(i - ceili((Track.KERB_LEAD + 2.0 * step) / step), i + ceili((Track.KERB_LEAD + 2.0 * step) / step) + 1):
					var bend := t.normals[(j - 3 + 2 * n) % n].angle_to(t.normals[(j + 3 + 2 * n) % n]) / (6.0 * step)
					bent = bent or absf(bend) >= STRAIGHT
				if not bent:
					straight += 1
		check(straight == 0, "%s: kerbs along a straight at %d points" % [id, straight])
		t.free()


## A kerb or an edge line runs on unbroken across the sample the road's loop starts from (_edge_cuts). No track's
## loop starts in a bend with its road paved all the way round, where the kerbs are walked from a point outside them,
## so one that does is made for the test: Cloud Palace started at its sharpest corner.
func test_edge_lines_run_on_round_the_loop() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		for cut in _edge_cuts(t):
			check(false, "%s: %s" % [id, cut])
		t.free()
	var d := Track.load_file("cloud_causeway")
	d.erase("env_course")   # exercise the paved edge renderer on a closed bend
	var points: Array = d.points
	var sharpest := 0
	var turn := 0.0
	for i in points.size():
		var a := Vector2(points[i - 1][0], points[i - 1][1])
		var b := Vector2(points[i][0], points[i][1])
		var c := Vector2(points[(i + 1) % points.size()][0], points[(i + 1) % points.size()][1])
		if absf((b - a).angle_to(c - b)) > turn:
			turn = absf((b - a).angle_to(c - b))
			sharpest = i
	d.points = points.slice(sharpest) + points.slice(0, sharpest)
	var t := Track.new()
	t.build(d)
	var n := t.centre.size()
	var bend := t.normals[n - 3].angle_to(t.normals[3]) / (6.0 * t.length / n)
	check(t.sections.is_empty() and t.crossings.is_empty() and absf(bend) >= Track.KERB_TURN,
		"Cloud Palace started at its sharpest corner should start in a bend, paved all the way round")
	for cut in _edge_cuts(t):
		check(false, "Cloud Palace started at its sharpest corner: %s" % cut)
	t.free()
	# Started six points on, Greenfield Ring has a kerb only two samples long, where a section cuts a bend short:
	# its two ends are neighbours, but it is not cut.
	d = Track.load_file("greenfield")
	d.points = d.points.slice(6) + d.points.slice(0, 6)
	t = Track.new()
	t.build(d)
	var shortest := 1 << 30
	for child in t.get_children():
		var line := child as Line2D
		if line != null and line.texture == Art.tex("kerb"):
			shortest = mini(shortest, line.points.size())
	check(shortest == 2, "Greenfield Ring started six points on should have a kerb two samples long")
	for cut in _edge_cuts(t):
		check(false, "Greenfield Ring started six points on: %s" % cut)
	t.free()


## A wall's shadow falls on the ground beside it, under every wall: the top of the wall next to it is in the sun.
## (The slices of a wall above the ground draw over everything on it, from the height levels.)
func test_wall_shadows_lie_under_every_wall() -> void:
	var overlapping := 0
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var wall := Art.tex(t.data.get("wall", "tyrewall"))
		var first_wall := -1
		var last_shadow := -1
		var shadows := 0
		var drawn := _in_draw_order(t)
		for i in drawn.size():
			var line := drawn[i] as Line2D
			if line == null or t.elevation.is_ancestor_of(line):
				continue
			if line.default_color == Track.WALL_SHADOW:
				last_shadow = i
				shadows += 1
			elif line.texture == wall and first_wall < 0:
				first_wall = i
		if shadows > 1:
			overlapping += 1
		check(last_shadow < first_wall or shadows == 0, "%s: a wall's shadow drawn over a wall" % id)
		t.free()
	check(overlapping > 0, "no track has more than one wall run to cast shadows")


## A wall stands up as the scenery does: its foot on the ground in shadow, then slices up to its height in the
## height levels, lit at the top, and its shadow as long as it is tall. A hedge, a snow bank or a cloud bank is drawn
## wider than the rest. A neon world's wall is a line of light on the ground, with no slices.
func test_walls_stand_as_tall_as_they_are() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var wall: String = t.data.get("wall", "tyrewall")
		var tex := Art.tex(wall)
		var neon: bool = t.data.get("theme", "") in Track.NEON_EDGES
		var height: float = Track.WALL_HEIGHTS.get(wall, Track.WALL_HEIGHTS.tyrewall)
		var width: float = Track.WALL_WIDTHS.get(wall, Track.WALL_WIDTH)
		var tops := {}
		var feet := 0
		var shadows := 0
		for node in _in_draw_order(t):
			var line := node as Line2D
			if line == null:
				continue
			if line.default_color == Track.WALL_SHADOW:
				shadows += 1
				check(line.position.is_equal_approx(Track.SUN_SHADOW * height), "%s: a shadow %s for a wall %.0f tall" % [id, line.position, height])
			if line.texture != tex or line.width != width:
				continue
			var level: Node = line.get_parent()
			if t.elevation.is_ancestor_of(line):
				var h: float = level.get_meta("height")
				tops[h] = maxf(float(tops.get(h, 0.0)), line.default_color.v)
			elif line.default_color.v < 1.0:
				feet += 1
		if not t.environment.is_empty():
			check(feet == 0 and shadows == 0 and tops.is_empty(), "%s: fence drawn over the terrain bank" % id)
			t.free()
			continue
		if neon:
			check(tops.is_empty() and shadows == 0, "%s: a neon wall stands up or casts a shadow" % id)
			t.free()
			continue
		check(feet > 0 and feet == shadows, "%s: %d feet for %d shadows" % [id, feet, shadows])
		var highest := -1.0
		for h: float in tops:
			highest = maxf(highest, h)
		check(is_equal_approx(highest, roundf(height)), "%s: the wall's top at %.0f, not %.0f" % [id, highest, height])
		check(is_equal_approx(float(tops.get(highest, 0.0)), 1.0), "%s: the top of the wall is not lit" % id)
		t.free()


func test_course_fixtures_have_playable_footprints() -> void:
	var environmental := 0
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		if t.environment.is_empty():
			check(t.course_fixtures.is_empty(), "%s: solid scenery on a paved circuit" % id)
			t.free()
			continue
		environmental += 1
		check(t.course_fixtures.size() >= 8, "%s: only %d objects define the course" % [id, t.course_fixtures.size()])
		var bodies: Array[Node] = t.get_children().filter(func(n): return n is StaticBody2D)
		for fixture in t.course_fixtures:
			for outline: PackedVector2Array in fixture.outlines:
				var edge := (outline[0] + outline[1]) * 0.5
				var normal := (outline[0] - outline[1]).normalized().orthogonal() * 3.0
				check(t.blocks_shot(edge - normal, edge + normal), "%s: rockets pass through %s" % [id, fixture.kind])
				var solid := bodies.any(func(body): return body.get_children().any(
					func(shape): return shape is CollisionPolygon2D and shape.polygon == outline))
				check(solid, "%s: %s has no car collision shape" % [id, fixture.kind])
				for p in outline:
					var o := t.offset_of(p)
					check(p.distance_to(t.point_at(o)) >= t.half_width_at(o) + 7.0,
						"%s: %s blocks the driving lane" % [id, fixture.kind])
		t.free()
	check(environmental * 2 > Catalog.all_tracks().size(), "environmental courses are not the majority")


func test_table_grip_extends_across_the_open_surface() -> void:
	for id in ["kitchen_chaos", "tabletop_toys"]:
		var t := Track.new()
		t.build(Track.load_file(id))
		var at := t.length * 0.09
		var lat := t.half_width_at(at) + t.verge + 5.0
		var point := t.point_at(at) + t.right_at(at) * lat
		check(t.edge_reach(at, lat) > lat, "%s: no open tabletop at the test spot" % id)
		check(t.surface_at(point, at, lat) == t.road_surface and not t.off_track(at, lat, point),
			"%s: grip changes on a visually continuous tabletop" % id)
		t.free()


## The nodes under `root` in the order they are drawn, all at one z_index: each before its children, and those
## before its next sibling.
func _in_draw_order(root: Node) -> Array[Node]:
	var nodes: Array[Node] = []
	for child in root.get_children():
		nodes.append(child)
		nodes.append_array(_in_draw_order(child))
	return nodes


## Where the kerbs and edge lines of a track are cut, as a line running on is not: two of the same kind end at
## neighbouring samples of one edge, or one ends on the sample before its own start (a loop left open; a line two
## samples long ends on the sample after it). At a crossing the lines of its two roads end close together too, but
## at samples far apart.
func _edge_cuts(t: Track) -> Array[String]:
	var cuts: Array[String] = []
	var n := t.centre.size()
	var edges := {}   # side -> where each sample's edge line runs, as Track._paved_edge lays it
	for side in [1, -1]:
		var at := PackedVector2Array()
		for i in n:
			at.append(t.centre[i] + t.normals[i] * side * (t.half_width_at(float(i) * t.length / n) - 2.0))
		edges[side] = at
	var kerb := Art.tex(Track.KERBS.get(t.data.get("theme", ""), "kerb"))
	var ends := {}   # kind of line -> the edge samples its open lines end at: Vector2i(sample, side)
	for child in t.get_children():
		var line := child as Line2D
		if line == null or line.z_index != 0 or line.closed:
			continue
		var kind := ""
		if line.texture == kerb:
			kind = "kerb"
		elif line.default_color in [Track.EDGE_LINE, Track.NEON_EDGE]:
			kind = "edge line"
		else:
			continue
		for p in [line.points[0], line.points[-1]]:
			var best := Vector2i(-1, 0)
			var nearest := 0.5
			for side: int in edges:
				for i in n:
					if p.distance_to(edges[side][i]) < nearest:
						nearest = p.distance_to(edges[side][i])
						best = Vector2i(i, side)
			if best.x < 0:
				cuts.append("a %s ends off the road's edge at %s" % [kind, p.round()])
			ends[kind] = ends.get(kind, []) + [best]
	for kind: String in ends:
		var at: Array = ends[kind]
		for a in at.size():
			for b in range(a + 1, at.size()):
				# The ends of one line are a (its start) and b = a + 1 (its end), as they were appended.
				var neighbours := [1] if a % 2 == 0 and b == a + 1 else [1, n - 1]
				if at[a].x >= 0 and at[a].y == at[b].y and posmod(at[a].x - at[b].x, n) in neighbours:
					cuts.append("a %s cut at sample %d" % [kind, at[a].x])
	return cuts


## The water a car jumps is a creek that runs on across the land from its gap, until it runs off the map or rises
## from a spring, and the same on every build.
func test_creek_runs_across_the_land() -> void:
	var t := Track.new()
	t.build(Track.load_file("red_mesa"))
	var again := Track.new()
	again.build(Track.load_file("red_mesa"))
	check(t.creeks.size() == 1 and t.creeks[0].course.size() > 40, "red_mesa's gap has no creek running from it")
	if t.creeks.size() == 1:
		var c := t.creeks[0]
		check(c.course == again.creeks[0].course, "the creek changed between builds")
		var g: Dictionary = t.gaps[0]
		var mid: float = (g.from + g.to) / 2.0
		var span: float = g.to - g.from
		check(c.course[c.crossing].distance_to(t.point_at(mid)) < 0.5, "the creek misses its gap")
		check(absf(c.half_widths[c.crossing] * 2.0 - span) < span * 0.15, "the creek is not as wide as its gap")
		var far := t.bounds.grow(Creek.OFF_MAP - Creek.STEP)
		for end: Vector2 in [c.course[0], c.course[c.course.size() - 1]]:
			var spring := c.pools.any(func(pool: Dictionary) -> bool: return pool.pos.distance_to(end) < 0.5)
			check(spring or not far.has_point(end), "the creek stops at %s, neither off the map nor at a spring"
				% end.round())
		var wrong := _creek_trespasses(t)
		check(wrong.is_empty(), "red_mesa: %s" % ", ".join(wrong))
	t.free()
	again.free()


## Wherever a gap lies, its creek keeps clear of every road, railway and other creek, and of itself: Red Mesa's
## gap moved round the lap, and joined by a second one. The straight run out of a gap once crossed a railway or
## road beside it, the course could cross itself where its points lay two grid cells apart, and a second gap's
## water stayed a strip with no creek.
func test_creeks_keep_clear_wherever_their_gaps_are() -> void:
	var base := Track.load_file("red_mesa")
	base.routes = []   # these synthetic gaps may move into the middle of the fork
	var layouts: Array = [[0.07, 0.45]]
	for k in 18:
		layouts.append([0.025 + 0.055 * k])
	for at_list: Array in layouts:
		var d: Dictionary = base.duplicate(true)
		var features: Array = d.features.filter(func(f: Dictionary) -> bool: return f.type != "gap")
		for at: float in at_list:
			features.append({"type": "gap", "at": at, "len": 58})
		d.features = features
		var t := Track.new()
		t.build(d)
		check(t.creeks.size() == t.gaps.size(), "gaps at %s: %d creeks for %d gaps" % [at_list, t.creeks.size(),
			t.gaps.size()])
		var wrong := _creek_trespasses(t)
		check(wrong.is_empty(), "gaps at %s: %s" % [at_list, ", ".join(wrong)])
		t.free()


## What the creeks of `t` and their banks run into: a road (but its own, which it crosses in its gap), a railway,
## another creek, or itself. One line per kind of fault, with how many points of the courses commit it.
func _creek_trespasses(t: Track) -> Array[String]:
	var roads := 0
	var rails := 0
	var others := 0
	var itself := 0
	for ci in t.creeks.size():
		var c := t.creeks[ci]
		var g: Dictionary = t.gaps[ci]
		var mid: float = (g.from + g.to) / 2.0
		var span: float = g.to - g.from
		var exit := maxf(t.edge_reach(mid, 1.0), t.edge_reach(mid, -1.0)) + span / 2.0 + Creek.BANK.y + Creek.CLEAR
		for i in c.course.size():
			var p := c.course[i]
			var reach := c.half_widths[i] + c.banks[i]
			if t.on_railway(p, reach):
				rails += 1
			var o := t.offset_of(p)
			var own := absf(float(i - c.crossing)) * Creek.STEP <= exit + Creek.STEP \
				and absf(wrapf(o - mid, -t.length / 2.0, t.length / 2.0)) < span
			if not own and t.inside_walls(p, -reach):
				roads += 1
			for j in range(i + 1, c.course.size()):
				var apart := (c.half_widths[i] + c.half_widths[j]) * 1.2
				if float(j - i) * Creek.STEP > apart * 2.0 and p.distance_to(c.course[j]) < apart:
					itself += 1
			for cj in range(ci + 1, t.creeks.size()):
				var other := t.creeks[cj]
				for j in other.course.size():
					if p.distance_to(other.course[j]) < reach + other.half_widths[j] + other.banks[j]:
						others += 1
		for pool in c.pools:
			var r: float = pool.radius + Creek.BANK.y
			if t.inside_walls(pool.pos, -r):
				roads += 1
			if t.on_railway(pool.pos, r):
				rails += 1
	var out: Array[String] = []
	for fault in [[roads, "run into a road"], [rails, "run onto a railway"], [others, "run into another creek"],
			[itself, "run into their own course"]]:
		if fault[0] > 0:
			out.append("%d points of the creeks %s" % fault)
	return out


## Scenery keeps off a creek and its banks, but plants grow along them. A box stands wholly on dry ground; a plant
## or a rock needs only its foot there, as its crown or edge may hang over a bank. With Red Mesa's gap moved by
## the start, a grandstand pushed clear of a wall once stood with a corner on the bank.
func test_scenery_keeps_off_the_creek() -> void:
	var moved := Track.load_file("red_mesa").duplicate(true)
	for f: Dictionary in moved.features:
		if f.type == "gap":
			f.at = 0.015
			f.skip = 0
	for d: Dictionary in [Track.load_file("red_mesa"), moved]:
		var t := Track.new()
		t.build(d)
		var on := 0
		var along := 0
		var reeds := 0
		for p in t.props:
			if p.kind == "reeds":
				reeds += 1
				check(t.on_water(p.pos, 2.0), "reeds at %s, away from the water" % p.pos.round())
				continue
			var foot: float = p.size * Track.FOOT
			if Track.PROP_SHAPES.get(p.kind, [""])[0] == "box":
				var tex: Texture2D = Art.tex(p.kind)
				foot = (tex.get_size() * (p.size / maxf(tex.get_size().x, tex.get_size().y)) * 0.5).length()
			if t.on_water(p.pos, foot):
				on += 1
			elif p.kind in ["bush", "tree"] and t.on_water(p.pos, p.size):
				along += 1
		var gap: float = t.gaps[0].from / t.length
		check(on == 0, "gap at %.3f: %d props stand in the creek or on its banks" % [gap, on])
		check(along >= 20, "gap at %.3f: only %d plants grow along the creek" % [gap, along])
		check(reeds >= 10, "gap at %.3f: only %d reeds grow at the water's edge" % [gap, reeds])
		t.free()


## Cars and rockets can use the uncovered lane of a timed boom. Its single warning lamp is on the shoulder.
func test_gate_leaves_a_passing_lane() -> void:
	var t := Track.new()
	var data := Track.load_file("greenfield")
	data.features = [{"type": "gate", "at": 0.4, "side": "right", "phase": 3.0}]
	t.build(data)
	t.tick(0.1)
	var g: Dictionary = t.gates[0]
	var approach: Vector2 = t.tangent_at(g.at) * 11.0
	var across := t.right_at(g.at) * t.half_width_at(g.at) * 0.6
	var middle := t.point_at(g.at)
	check(g.shut and g.lights.size() == 1, "half-road gate failed to close")
	check(t.blocks_shot(middle + across - approach, middle + across + approach), "shot through boom")
	check(not t.blocks_shot(middle - across - approach, middle - across + approach), "shot blocked in passing lane")
	check(t.gate_lane_ahead(g.at - 90, 100, 0.2) < 0.0 and t.stop_ahead(g.at - 90, 100) < 0.0,
		"driver failed to take the passing lane")
	t.free()


## A jump over a gap spans both lanes. Side ramps leave the other lane open for cars to stay grounded.
func test_ramp_lanes() -> void:
	var t := Track.new()
	var data := Track.load_file("greenfield")
	data.features = [{"type": "ramp", "at": 0.15}, {"type": "ramp", "at": 0.35, "side": "left"},
		{"type": "ramp", "at": 0.55, "side": "right"}]
	t.build(data)
	for i in t.ramps.size():
		var r: Dictionary = t.ramps[i]
		var o: float = (r.from + r.to) * 0.5
		var lane := t.half_width_at(o) * 0.5
		check(t.ramp_at(o, -lane) == (i != 2), "left lane launch on ramp %d" % i)
		check(t.ramp_at(o, lane) == (i != 1), "right lane launch on ramp %d" % i)
		check(not t.ramp_at(o, lane * 2.1), "off-road launch on ramp %d" % i)
	t.free()


## An authored supply stays in its lane on the ground, clear of cross traffic and bridge decks.
func test_authored_supply_lines() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var pickups: Node2D = preload("res://src/race/pickups.gd").new()
		pickups.setup(t)
		var lines: Array = t.data.get("supply_lines", [])
		check(not lines.is_empty(), "%s has no authored supply lines" % id)
		var count := 0
		for line: Dictionary in lines:
			check(line.at >= 0.0 and line.at < 1.0, "%s: supply line outside the lap" % id)
			var offset: float = t.length * line.at
			for lane: float in line.lanes:
				var pos := t.point_at(offset) + t.right_at(offset) * lane * t.half_width_at(offset)
				check(t.half_width_at(offset) * (1.0 - absf(lane)) >= 9.0, "%s: beacon outside the road" % id)
				check(count < pickups.boxes.size() and pos.distance_to(pickups.boxes[count].pos) < 1.0,
					"%s: beacon %d moved from its authored line" % [id, count])
				check(not _on_other_road(t, pos, offset), "%s: beacon in cross traffic" % id)
				var lateral := t.lateral_of(pos, offset)
				check(not t.ramp_at(offset, lateral) and not t.is_gap(offset, lateral) and not t.pad_at(pos, 0),
					"%s: beacon on a ramp, gap or boost pad at %.3f" % [id, line.at])
				count += 1
		check(pickups.boxes.size() == count, "%s: expected %d supply beacons" % [id, count])
		for box in pickups.boxes:
			var o := t.offset_of(box.pos)
			var deck := false
			for d in [-pickups.BRIDGE_CLEARANCE, 0.0, pickups.BRIDGE_CLEARANCE]:
				deck = deck or t.level_at(fposmod(o + d, t.length)) > 0
			check(not deck and not t.near_overpass(o), "%s: beacon on or under a bridge at %.0f" % [id, o])
		pickups.free()
		t.free()


func test_driver_seeks_a_live_box_on_its_own_approach() -> void:
	var p := preload("res://src/race/pickups.gd").new()
	p.boxes.assign([
		{"offset": 998.0, "lane": 0.5, "cooldown": 3.0, "item": "rocket"},
		{"offset": 10.0, "lane": -0.6, "cooldown": 0.0, "item": "mine"},
		{"offset": 10.0, "lane": 0.4, "cooldown": 0.0, "item": "mine"},
		{"offset": 50.0, "lane": 0.6, "cooldown": 0.0, "item": "homing"}])
	var stock := Catalog.START_AMMO.duplicate()
	check(is_equal_approx(p.resupply_lane(990, 1000, 100, 0.55, stock), 0.6), "missed forward ammo past a closer mine")
	stock.homing = Catalog.ITEMS.homing.max
	check(is_equal_approx(p.resupply_lane(990, 1000, 100, 0.55, stock), 0.4), "missed usable box across lap seam")
	p.boxes[2].cooldown = 3.0
	check(is_equal_approx(p.resupply_lane(990, 1000, 100, 0.55, stock), -0.6), "aimed at spent box")
	check(is_equal_approx(p.resupply_lane(20, 1000, 15, -0.2, stock), -0.2), "aimed behind or beyond approach")
	p.free()


func test_supply_pickups_respawn_and_respect_capacity() -> void:
	var r := _race("greenfield")
	var car: Car = r.cars[0]
	var pickup: Node2D = r.pickups
	var box: Dictionary = pickup.boxes[0]
	var payload: String = box.item
	pickup.boxes[1].pos = box.pos
	car.global_position = box.pos
	var before: Dictionary = car.driver.ammo.duplicate()
	pickup.tick(0.0, [car])
	var gained := 0
	for item in pickup.ITEMS:
		gained += car.driver.ammo[item] - before[item]
	check(gained == 1, "pickup did not grant exactly one item")
	check(car.driver.ammo[payload] == before[payload] + 1, "pickup did not grant the displayed payload")
	check(box.cooldown > 0.0, "pickup did not enter cooldown")
	var once: Dictionary = car.driver.ammo.duplicate()
	pickup.tick(1.0, [car])
	check(car.driver.ammo == once, "pickup granted another item during cooldown")
	pickup.tick(pickup.RESPAWN, [car])
	check(car.driver.ammo == once, "pickup granted another item while parked on it")
	car.global_position += Vector2(100, 100)
	pickup.tick(0.0, [car])
	check(box.cooldown == 0.0, "pickup did not respawn")
	check(box.item != payload, "respawn did not rotate the displayed payload")
	car.driver.ammo[box.item] = Catalog.ITEMS[box.item].max
	once = car.driver.ammo.duplicate()
	pickup.boxes[1].pos += Vector2(100, 0)
	car.global_position = box.pos
	pickup.tick(0.0, [car])
	check(box.cooldown == 0.0 and car.driver.ammo == once, "full payload slot consumed a pickup")
	_drop(r)


## A lost controller pauses the race; the other players (any device) can still use the pause menu, and
## RESUME waits until the controller is back.
func test_pause_menu_with_lost_controller() -> void:
	var h := _human("joy:7")    # no such pad: lost
	var r := _race("greenfield")
	var hud: CanvasLayer = preload("res://src/race/hud.gd").new()
	hud.race = r
	add_child(hud)
	r.state = "racing"
	Devices._prev = {}
	Devices._now = {}
	hud._pause_input()
	check(get_tree().paused, "race not paused for a lost controller")
	Devices._now = {"kb_a": {"down": true}}
	hud._pause_input()
	check(hud._pause_index == 1, "other players cannot use the menu while a pad is lost")
	Devices._prev = Devices._now
	Devices._now = {"kb_a": {"back": true}}
	hud._pause_input()
	check(get_tree().paused, "resumed while the pad is still lost")
	h.device = "kb_b"           # the player came back on another device
	Devices._prev = {}
	hud._pause_input()
	check(not get_tree().paused, "cannot resume once every controller is back")
	get_tree().paused = false
	Devices._prev = {}
	Devices._now = {}
	hud.free()
	_drop(r)


func test_losing_focus_pauses_until_a_player_resumes() -> void:
	var race := Race.new()
	var hud: CanvasLayer = preload("res://src/race/hud.gd").new()
	hud.race = race
	add_child(hud)
	hud.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(get_tree().paused, "leaving the app did not pause the countdown")
	check(hud._pause_device == "", "focus loss assigned the pause menu to a device")
	hud.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check(get_tree().paused, "returning to the app resumed the countdown")
	hud._choose(0)
	check(not get_tree().paused, "explicit resume did not unpause the countdown")
	hud._pause("kb_a")
	hud.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(hud._pause_device == "kb_a", "focus loss stole a player's pause menu")
	hud._choose(0)
	race.state = "done"
	hud.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not get_tree().paused, "focus loss paused a completed race")
	get_tree().paused = false
	hud.free()
	race.free()


## Every corner panel stays inside the view and clear of the other panels at 16:9, 16:10, 4:3 and a wide
## window, and the panel marker is the same P-number the car tag and the offscreen arrow use.
func test_hud_panels_stay_inside_and_apart() -> void:
	var hud_script := preload("res://src/race/hud.gd")
	var hud: CanvasLayer = hud_script.new()
	add_child(hud)
	for view in [Vector2(640, 360), Vector2(640, 400), Vector2(640, 480), Vector2(800, 360)]:
		var rects: Array[Rect2] = []
		for slot in 8:
			var r := Rect2(hud._panel_position(slot, view), hud_script.PANEL)
			check(Rect2(Vector2.ZERO, view).encloses(r), "slot %d panel leaves a %dx%d view" % [slot, int(view.x), int(view.y)])
			for i in rects.size():
				check(not rects[i].intersects(r), "slot %d panel overlaps slot %d at %dx%d" % [slot, i, int(view.x), int(view.y)])
			rects.append(r)
	var d := _human("kb_a")
	check(d.label() == "P1", "a seated player is not labelled with their P-number")
	# Two-digit ammo counts must clear the next icon instead of being overlapped by it.
	for count in ["0", "12"]:
		var step: float = hud_script._ammo_advance(count)
		check(step >= 11.0 + UI.text_width(count, UI.S), "ammo count %s runs into the next icon" % count)
	check(hud_script._ammo_advance("12") > hud_script._ammo_advance("0"), "two-digit ammo does not advance further")
	Game.humans.clear()
	hud.free()


## Engine loops go quiet while the game is paused (the race stops updating them).
func test_engines_quiet_when_paused() -> void:
	var car := Node.new()
	Sfx.engine_start(car)
	if not Sfx._engines.has(car):
		print("skip test_engines_quiet_when_paused: no engine sound")
		car.free()
		return
	get_tree().paused = true
	Sfx._process(0.0)
	check(Sfx._engines[car].stream_paused, "engine keeps running in the pause menu")
	get_tree().paused = false
	Sfx.engines_stop()
	car.free()


## The Android Back gesture (injected as the touch player's "back") must not sell an item in the shop.
func test_back_gesture_does_not_sell() -> void:
	var d := _human("touch")
	Game.start_season(0)
	var shop: Control = load("res://src/ui/shop.gd").new()
	add_child(shop)
	var p: Dictionary = shop.panels[0]
	p.sel = 1                     # ROCKETS
	var rockets: int = d.ammo.rocket
	var money := d.money
	Devices._prev = {}
	Devices._now = {"touch": {"back": true}}
	shop._input_screen()
	check(d.ammo.rocket == rockets and d.money == money, "Back gesture sold a rocket")
	Devices._now = {}
	shop.free()


## B is back everywhere else (ESC or Q on the WASD keys, BACKSPACE or K on the arrows) and used to sell one of
## the highlighted ammunition. Now LEFT sells one and RIGHT buys one; B only steps back out of READY.
func test_shop_sells_on_left_not_on_back() -> void:
	var d := _human("kb_a")
	Game.start_season(0)
	d.money = 2000
	var shop: Control = load("res://src/ui/shop.gd").new()
	add_child(shop)
	shop.t = 1.0
	var p: Dictionary = shop.panels[0]
	var rows: Array = shop._rows_for(d)
	p.sel = rows.map(func(row): return row.id).find("item:rocket")
	var price: int = Catalog.ITEMS.rocket.price
	var rockets: int = d.ammo.rocket
	var money := d.money
	_shop_press(shop, "back")
	check(d.ammo.rocket == rockets and d.money == money, "B sold a rocket")
	_shop_press(shop, "left")
	check(d.ammo.rocket == rockets - 1 and d.money == money + int(price / 2), "LEFT did not sell one rocket")
	_shop_press(shop, "right")
	check(d.ammo.rocket == rockets and d.money == money + int(price / 2) - price, "RIGHT did not buy one rocket")
	p.sel = rows.map(func(row): return row.id).find("part:engine")
	var engine: int = d.parts.engine
	money = d.money
	_shop_press(shop, "left")
	_shop_press(shop, "right")
	check(d.parts.engine == engine and d.money == money, "LEFT or RIGHT changed a part")
	p.sel = rows.map(func(row): return row.id).find("item:rocket")
	d.ammo.rocket = 0
	_shop_press(shop, "left")
	check(d.ammo.rocket == 0 and d.money == money and p.msg == "NONE TO SELL", "LEFT on an empty line did not say NONE TO SELL")
	p.ready = true
	_shop_press(shop, "back")
	check(not p.ready, "B did not step back out of READY")
	Devices._prev = {}
	Devices._now = {}
	shop.free()


func _shop_press(shop: Control, action: String) -> void:
	Devices._prev = {}
	Devices._now = {"kb_a": {action: true}}
	shop._input_screen()


## Cars show their grid position before the start, not "0TH".
func test_grid_places() -> void:
	var r := _race("greenfield")
	check(r.cars.all(func(c): return c.place == r.cars.find(c) + 1), "place not set on the grid")
	_drop(r)


# --- Cars and the garage ----------------------------------------------------------

## Over a hundred original cars, unique names, every class, 20 to start with, prices rising by class, and a
## sprite for every body.
func test_roster() -> void:
	var ids := Cars.ids()
	check(ids.size() >= 100, "only %d cars" % ids.size())
	var names := {}
	for id in ids:
		names[Cars.get_car(id).name] = true
	check(names.size() == ids.size(), "duplicate names")
	check(Cars.starters().size() == 20, "%d starter cars" % Cars.starters().size())
	for i in Cars.CLASS_ORDER.size() - 1:
		var lo := Cars.of_classes([Cars.CLASS_ORDER[i]]).map(func(id): return Cars.get_car(id).price)
		var hi := Cars.of_classes([Cars.CLASS_ORDER[i + 1]]).map(func(id): return Cars.get_car(id).price)
		check(not lo.is_empty() and not hi.is_empty(), "empty class")
		check(lo.max() < hi.min(), "class %s overlaps the next in price" % Cars.CLASS_ORDER[i])
	for b in Cars.BODIES:
		check(ResourceLoader.exists("res://assets/sprites/car_%s.png" % b), "no sprite for " + b)
	check(Cars.has(Catalog.DEFAULT_CAR) and Cars.get_car(Catalog.DEFAULT_CAR).start, "default car not a starter")


## A car model projects its vertices through one matrix; for any pose and tilt it must put every point exactly where
## projecting it step by step does (this breaks if the projection ever stops being linear in height).
func test_car_projection_is_one_matrix() -> void:
	var model := CarModel.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var worst := 0.0
	for k in 40:
		var grade := Vector2(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4))
		model.pose(rng.randf_range(-PI, PI), rng.randf_range(0.0, 16.0), grade, Vector2(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4)))
		var tilt := Basis(Vector3(rng.randf(), rng.randf(), rng.randf()).normalized(), rng.randf_range(-0.5, 0.5))
		var heading := Transform2D(rng.randf_range(-PI, PI), Vector2.ZERO)
		var to_screen := model._screen_transform(tilt, heading)
		for j in 20:
			var v := Vector3(rng.randf_range(-12.0, 12.0), rng.randf_range(0.0, 14.0), rng.randf_range(-22.0, 22.0))
			worst = maxf(worst, (to_screen * v - model._project(v, tilt, heading)).length())
	check(worst < 0.001, "the projection matrix is off by %.5f px" % worst)
	model.free()

## Every body has one race model: a profile for the everyday bodies, parts for the one-offs. The parts use known
## kinds, colours and options, the bodies fit the starting grid, and their liveries are real ones.
func test_car_shapes() -> void:
	const KINDS := ["box", "round", "dome", "panel", "wheel"]
	const NUMBER := [TYPE_FLOAT, TYPE_INT]
	for body in Cars.BODIES:
		var b: Dictionary = Cars.BODIES[body]
		check(CarShapes.SHAPES.has(body) != CarModel.PROFILES.has(body), body + " needs a profile or a shape, not both")
		check(b.size.x <= 20 and b.size.y <= 40, "%s is too big for the starting grid: %s" % [body, b.size])
		for livery in b.get("liveries", []):
			check(livery in Cars.LIVERIES, "%s has an unknown livery %s" % [body, livery])
	for body in CarShapes.SHAPES:
		var parts: Array = CarShapes.SHAPES[body].parts
		check(Cars.BODIES.has(body) and not parts.is_empty(), "shape %s has no body or no parts" % body)
		for part: Array in parts:
			var ok: bool = part.size() in [8, 9] and part[0] in KINDS
			ok = ok and part.slice(1, 7).all(func(v): return typeof(v) in NUMBER) and part[3] > 0 and part[4] > 0
			ok = ok and (part[7] in CarShapes.COLOURS or part[7] in CarShapes.PAINTS)
			var options: Dictionary = part[8] if part.size() == 9 else {}
			for key in options:
				var v: Variant = options[key]
				match key:
					"top", "nose", "tail":
						ok = ok and typeof(v) in NUMBER
					"in":
						ok = ok and v is Array and v.size() == 2
					"cap":
						ok = ok and (v in CarShapes.COLOURS or v in CarShapes.PAINTS)
					"livery", "round":
						ok = ok and v is bool
					"mirror":
						ok = ok and v is bool and part[1] != 0
					_:
						ok = false
			check(ok, "%s has a bad part %s" % [body, part])


## The garage starts with the starters, keeps what is won across loads and ignores a damaged file.
func test_garage_save_and_load() -> void:
	check(Garage.count() == 20, "fresh garage has %d cars" % Garage.count())
	var id: String = Garage.locked()[0]
	check(Garage.unlock(id), "unlock failed")
	check(not Garage.unlock(id), "unlocked twice")
	Garage.set_last_pick(1, id)
	Garage.reset(_test_garage)
	check(Garage.is_unlocked(id) and Garage.count() == 21, "unlock lost on reload")
	check(Garage.last_pick(1) == id, "last pick lost")
	var cfg := ConfigFile.new()
	cfg.set_value("garage", "unlocked", 5)
	cfg.set_value("garage", "last", "nope")
	cfg.save(_test_garage)
	Garage.reset(_test_garage)
	check(Garage.count() == 20 and Garage.last_pick(1) == "", "damaged garage file not ignored")


func _finish(order: Array[Driver]) -> void:
	Game.last_order = order
	Game.finish_race(order)


## A player on the podium wins a car a computer driver they beat was racing.
func test_podium_wins_a_beaten_car() -> void:
	var h := _human("kb_a")
	Game.start_season(0)
	var order := Game.grid_order()
	order.erase(h)
	order.push_front(h)
	var behind := order.slice(1).map(func(d): return d.model).filter(func(id): return not Garage.is_unlocked(id))
	check(not behind.is_empty(), "test needs a locked car in the field")
	_finish(order)
	check(Game.new_unlocks.size() == 1, "%d cars won" % Game.new_unlocks.size())
	if Game.new_unlocks.size() == 1:
		var u: Dictionary = Game.new_unlocks[0]
		check(u.driver == h and u.id in behind and Garage.is_unlocked(u.id), "wrong car won: %s" % u)


## No car off the podium, and none in a quick race.
func test_no_car_off_podium_or_in_quick_race() -> void:
	var h := _human("kb_a")
	Game.start_season(0)
	var order := Game.grid_order()
	order.erase(h)
	order.insert(3, h)
	_finish(order)
	check(Game.new_unlocks.is_empty(), "4th place won a car")
	Game.start_quick("greenfield")
	order = Game.grid_order()
	order.erase(h)
	order.push_front(h)
	_finish(order)
	check(Game.new_unlocks.is_empty() and Garage.count() == 20, "quick race won a car")


## The series champion also wins a prize car from the class above the series.
func test_champion_wins_prize_car() -> void:
	var h := _human("kb_a")
	Game.start_season(0)
	Game.round_index = Game.series_length() - 1
	h.points = 100
	var order := Game.grid_order()
	order.erase(h)
	order.push_front(h)
	_finish(order)
	var prize := Game.new_unlocks.filter(func(u): return u.why.ends_with("CHAMPION"))
	check(prize.size() == 1 and Cars.get_car(prize[0].id).class == Catalog.SERIES[0].prize_car, "no prize car: %s" % [Game.new_unlocks])


## Drivers level on points are split by countback: more wins first, then more second places and so on. The sort
## used to leave their order to chance, so it could differ between the table, the grid and the title.
func test_cup_ties_go_to_more_wins() -> void:
	_human("kb_a")
	Game.start_season(0)
	var b: Driver = Game.field[1]
	var a: Driver = Game.field[3]   # after b in the field, which settled the tie before
	var rest: Array[Driver] = Game.field.filter(func(d): return d != a and d != b)
	var first: Array[Driver] = [a, b]
	first.append_array(rest)
	_finish(first)
	Game.round_index += 1
	var second: Array[Driver] = [rest[0], rest[1], b, rest[2], a]
	second.append_array(rest.slice(3))
	_finish(second)
	check(a.points == b.points, "test setup: %d and %d points" % [a.points, b.points])
	var table := Game.standings()
	check(table.find(a) < table.find(b), "a win (1st and 5th) lost a tie to 2nd and 3rd")
	var grid := Game.grid_order()
	check(grid.find(a) > grid.find(b), "the grid does not start the cup leader behind")


## With the same places in a different order, the better place in the latest race decides.
func test_cup_ties_go_to_the_latest_race_on_equal_countback() -> void:
	_human("kb_a")
	Game.start_season(0)
	var a: Driver = Game.field[1]
	var b: Driver = Game.field[3]
	var rest: Array[Driver] = Game.field.filter(func(d): return d != a and d != b)
	var first: Array[Driver] = [a, b]
	first.append_array(rest)
	_finish(first)
	Game.round_index += 1
	var second: Array[Driver] = [b, a]
	second.append_array(rest)
	_finish(second)
	var table := Game.standings()
	check(table.find(b) < table.find(a), "the winner of the latest race lost a full countback tie")
	check(table == Game.standings(), "the standings changed between two calls")


## The title, and with it the prize car, follows the same rule: a human level on points with a computer driver is
## champion with more wins, and is not champion with fewer, though humans come first in the field.
func test_cup_title_tie_decides_the_prize_car() -> void:
	for human_wins in [true, false]:
		Game.humans.clear()
		var h := _human("kb_a")
		Game.start_season(0)
		Game.round_index = Game.series_length() - 1
		var ai: Driver = Game.field[1]
		var winner := h if human_wins else ai
		var loser := ai if human_wins else h
		# Before the final: the one with a win has 13 points (1st, 6th, out), the other 14 (2nd, 3rd, out).
		winner.places = [1, 6, 0]
		winner.points = 13
		loser.places = [2, 3, 0]
		loser.points = 14
		for d in Game.field:
			if d != h and d != ai:
				d.places = [0, 0, 0]
		var rest: Array[Driver] = Game.field.filter(func(d): return d != h and d != ai)
		var final: Array[Driver] = [rest[0], rest[1], winner, loser]
		final.append_array(rest.slice(2))
		_finish(final)
		check(h.points == ai.points, "test setup: %d and %d points" % [h.points, ai.points])
		check(Game.standings()[0] == winner, "the title went to %s" % Game.standings()[0].name)
		var prize := Game.new_unlocks.filter(func(u): return u.why.ends_with("CHAMPION"))
		check(prize.size() == (1 if human_wins else 0), "prize cars with human_wins=%s: %s" % [human_wins, prize])


## A season limits the starting car to the series' class; a quick race offers the whole garage.
func test_car_choices() -> void:
	_human("kb_a")
	var screen := load("res://src/ui/cars.gd")
	Game.start_season(0)
	var list: Array = screen.choices()
	check(not list.is_empty() and list.all(func(id): return Cars.get_car(id).class == "D" and Garage.is_unlocked(id)), "rookie choices: %s" % [list])
	Game.start_season(2)
	check(screen.choices().any(func(id): return Cars.get_car(id).class == "B"), "ace offers no class B car")
	Game.start_quick("greenfield")
	check(screen.choices().size() == Garage.count(), "quick race does not offer the whole garage")


## Computer drivers race cars of the series' classes; a quick race matches the best car the players picked.
func test_ai_car_classes() -> void:
	var h := _human("kb_a")
	Game.start_season(2)
	for d in Game.field:
		if not d.human:
			check(Cars.get_car(d.model).class in Catalog.SERIES[2].ai, "ace rival in class %s" % Cars.get_car(d.model).class)
	Game.start_quick("greenfield")
	h.model = Cars.of_classes(["S"])[0]
	Game.fit_quick_field()
	check(h.model == Cars.of_classes(["S"])[0], "player's pick lost")
	check(Game.series == 3 and Game.field.all(func(d): return d.human or Cars.get_car(d.model).class in Catalog.SERIES[3].ai), "quick field not matched to an S car")


## Changing car in the shop costs the new price less 60 % of the old car's, and only garage cars are offered.
func test_shop_changes_car() -> void:
	var d := _human("kb_a")
	Game.start_season(0)
	var shop = load("res://src/ui/shop.gd")
	var list: Array = shop.for_sale(d)
	check(not (d.model in list) and list.all(func(id): return Garage.is_unlocked(id)), "shop offers a car not in the garage")
	var target: String = list.filter(func(id): return Cars.get_car(id).class == "C")[0]
	var want: int = Cars.get_car(target).price - int(Cars.get_car(d.model).price * Catalog.TRADE_IN)
	check(shop.car_price(d, target) == want, "trade-in price %d, want %d" % [shop.car_price(d, target), want])
	var s: Control = shop.new()
	add_child(s)
	d.money = want
	d.damage = 30.0
	s._buy_car(s.panels[0], target)
	check(d.model == target and d.money == 0 and d.damage == 0.0, "car not bought")
	s.free()


## In a collision the heavier car is pushed less, and the lighter one takes more damage.
func test_mass_in_collisions() -> void:
	var r := _race("greenfield")
	var a: Car = r.cars[0]
	var b: Car = r.cars[1]
	var results := []
	for masses in [[1.5, 0.65], [0.65, 1.5]]:
		a.mass = masses[0]
		b.mass = masses[1]
		a.damage = 0.0
		b.damage = 0.0
		a.velocity = Vector2(0, -260)
		b.velocity = Vector2.ZERO
		a._hit_car(b, Vector2(0, 1))
		results.append({"a_lost": 260.0 + a.velocity.y, "b_got": -b.velocity.y, "a_dmg": a.damage, "b_dmg": b.damage})
	check(results[0].b_got > results[1].b_got, "light car not pushed further by a heavy one")
	check(results[0].a_lost < results[1].a_lost, "heavy rammer slowed as much as a light one")
	check(results[0].b_dmg > results[1].b_dmg and results[0].a_dmg < results[1].a_dmg, "damage not shared by mass: %s" % [results])
	_drop(r)


# --- Drifting --------------------------------------------------------------------

func _drifter(speed: float) -> Car:
	var c := Car.new()
	c.velocity = Vector2(0, -speed)
	c.controls.throttle = 1.0
	c.controls.drift = true
	c.controls.steer = 1.0
	return c


func _drive_for(c: Car, secs: float) -> void:
	for i in int(secs * 60.0):
		c._drive(1.0 / 60.0)


func test_normal_steering_needs_a_slower_entry_for_tight_turns() -> void:
	var turns: Array[float] = []
	for speed in [90.0, 300.0]:
		var c := _drifter(speed)
		c.controls.drift = false
		c.controls.throttle = speed / c.max_speed
		_drive_for(c, 0.75)
		turns.append(rad_to_deg(Vector2.UP.angle_to(c.velocity)))
		c.free()
	check(turns[0] > 100.0, "slow steering lost its tight turn: %.1f degrees" % turns[0])
	check(turns[1] < 65.0, "full-speed steering took a tight turn: %.1f degrees" % turns[1])


func test_full_steering_drift_takes_a_tight_bend_without_doubling_back() -> void:
	var c := _drifter(300.0)
	_drive_for(c, 0.75)
	var turn := rad_to_deg(Vector2.UP.angle_to(c.velocity))
	var nose := rad_to_deg(Vector2.UP.angle_to(c.forward()))
	check(turn > 80.0 and turn < 105.0, "tight drift missed the right-angle exit: %.1f degrees" % turn)
	check(nose > turn and nose < 140.0, "tight drift over-rotated the nose: %.1f degrees" % nose)
	check(c.drift_dir == 1 and c.speed() > 295.0, "the tight drift did not carry speed")
	c.free()


## Holding drift while steering at speed slides the car into the turn; the longer the slide, the higher the
## spark tier, and letting go cashes the tier in as a boost.
func test_drift_charges_and_pays_a_boost() -> void:
	var c := _drifter(220.0)
	c._drive(1.0 / 60.0)
	check(c.drift_dir == 1, "no drift to the right when holding drift and steering right at speed")
	_drive_for(c, 1.6)
	check(c.drift_tier() == 2, "1.6 s of tight drift should reach tier 2, got %d" % c.drift_tier())
	check(c.speed() > Car.DRIFT_KEEP_SPEED, "drift bled off too much speed: %.0f" % c.speed())
	c.controls.drift = false
	c._drive(1.0 / 60.0)
	check(c.drift_dir == 0, "drift did not end on release")
	check(is_equal_approx(c.drift_boost, Car.DRIFT_BOOSTS[1]), "release did not pay the tier 2 boost: %.2f" % c.drift_boost)
	check(c.drift_boosts == 1, "drift boost not counted")
	c.free()


## A drift released in mid-air still pays on landing after a new press or braking.
func test_drift_released_in_the_air_pays_on_landing() -> void:
	var r := _race("greenfield")   # landing needs a car with a track and sprites
	var c: Car = r.cars[0]
	c.place_at(c.global_position, 0.0)
	c.velocity = Vector2(0, -220.0)
	c.controls.throttle = 1.0
	c.controls.drift = true
	c.controls.steer = 1.0
	_drive_for(c, 1.6)
	check(c.drift_tier() >= 1, "no spark tier before the jump")
	c.airborne = 0.2
	c.controls.drift = false
	c._drive(1.0 / 60.0)
	c.controls.drift = true
	c.controls.brake = 1.0
	c.controls.throttle = 0.0
	c.airborne = 1.0 / 60.0
	c._drive(1.0 / 60.0)
	c._drive(1.0 / 60.0)
	check(c.drift_dir == 0 and c.drift_boost > 0.0, "a drift let go in the air paid nothing on landing")
	_drop(r)


## A drift boost earned while a turbo runs waits for the turbo instead of running out under it.
func test_drift_boost_waits_for_a_turbo() -> void:
	var c := Car.new()
	c.boost_timer = 0.5
	c.drift_boost = 0.45
	for i in 30:
		c._count_down(1.0 / 60.0)
	check(is_equal_approx(c.drift_boost, 0.45), "drift boost ran out under the turbo: %.2f left" % c.drift_boost)
	for i in 12:
		c._count_down(1.0 / 60.0)
	check(c.boost_timer == 0.0 and c.drift_boost < 0.45 and c.drift_boost > 0.0, "drift boost did not follow the turbo")
	c.free()


## Braking, a hard wall hit or a short drift give nothing.
func test_drift_without_reward() -> void:
	var c := _drifter(220.0)
	_drive_for(c, 1.0)
	c.controls.brake = 1.0
	c._drive(1.0 / 60.0)
	check(c.drift_dir == 0 and c.drift_boost == 0.0, "braking out of a drift still paid a boost")
	c.free()
	c = _drifter(220.0)
	_drive_for(c, 1.0)
	c._hit_wall(-c.velocity.normalized())
	check(c.drift_dir == 0 and c.drift_boost == 0.0, "hard wall hit kept the drift or paid a boost")
	c.free()
	c = _drifter(220.0)
	_drive_for(c, 0.3)
	c.controls.drift = false
	c._drive(1.0 / 60.0)
	check(c.drift_dir == 0 and c.drift_boost == 0.0, "drift shorter than the first tier paid a boost")
	c.free()


func test_drift_needs_speed_and_steering() -> void:
	var c := _drifter(60.0)
	c._drive(1.0 / 60.0)
	check(c.drift_dir == 0, "drift started at walking pace")
	c.free()
	c = _drifter(220.0)
	c.controls.steer = 0.0
	c._drive(1.0 / 60.0)
	check(c.drift_dir == 0, "drift started without steering")
	c.free()


## A brief turn-in followed by neutral steering carries the car around a sweeping bend at full speed.
func test_drift_carries_speed_around_a_sweeper() -> void:
	var c := _drifter(300.0)
	var dt := 1.0 / 60.0
	c._drive(dt)
	c.controls.steer = 0.0
	var distance := c.velocity * dt
	for i in 68:
		c._drive(dt)
		distance += c.velocity * dt
	check(distance.distance_to(Vector2(220.0, -220.0)) < 24.0,
		"neutral drift missed the exit of a 220 px radius bend: %s" % distance)
	check(c.velocity.length() >= 297.0, "the slide scrubbed speed on pavement: %.1f" % c.velocity.length())
	check(c.velocity.angle_to(c.forward()) > deg_to_rad(24.0), "the nose did not point into the slide")
	check(c.drift_tier() >= 1, "the sweeping bend did not earn a boost")
	c.free()


func test_drift_release_accelerates_immediately() -> void:
	var c := _drifter(300.0)
	_drive_for(c, 1.0)
	var exit_speed := c.velocity.length()
	c.controls.steer = 0.0
	c.controls.drift = false
	_drive_for(c, 1.0 / 60.0)
	check(c.velocity.length() > exit_speed + 6.0, "release did not accelerate on the first tick")
	c.free()


func test_cancelled_drift_requires_a_new_press() -> void:
	var c := _drifter(220.0)
	_drive_for(c, 1.0)
	c._hit_wall(-c.velocity.normalized())
	c.velocity = c.forward() * 220.0
	_drive_for(c, 0.3)
	check(c.drift_dir == 0, "the same held press restarted a cancelled drift")
	c.controls.drift = false
	c._drive(1.0 / 60.0)
	c.controls.drift = true
	c._drive(1.0 / 60.0)
	check(c.drift_dir == 1, "a fresh press did not restart the drift")
	c.free()


## In a drift the car always turns its own way: steering out widens the arc, steering in tightens it.
func test_drift_steering_widens_and_tightens() -> void:
	var turns := []
	for steer in [-1.0, 1.0]:
		var c := _drifter(220.0)
		c._drive(1.0 / 60.0)
		c.controls.steer = steer
		var entry := c.velocity
		_drive_for(c, 0.25)
		turns.append(entry.angle_to(c.velocity))
		c.free()
	check(turns[0] > 0.0, "counter-steering turned the drift the other way")
	check(turns[1] > turns[0] * 3.0, "steering into the drift does not tighten it enough: %s" % [turns])


func test_drift_boost_beats_top_speed() -> void:
	var plain := Car.new()
	var boosted := Car.new()
	for c in [plain, boosted]:
		c.velocity = Vector2(0, -c.max_speed)
		c.controls.throttle = 1.0
	boosted.drift_boost = 1.0
	_drive_for(plain, 0.5)
	_drive_for(boosted, 0.5)
	check(boosted.speed() > plain.speed() * 1.08, "drift boost does not raise the speed")
	plain.free()
	boosted.free()


## Pads use the classic kart layout with one button per action: A gas, B brake, RB drift, LB item,
## X fire and Y mine. The triggers and the right-stick press do nothing in a race.
func test_controller_shoulders_and_weapons() -> void:
	var out := Controls.new()
	# Keep the gas and steering held while trying each action as in a real drift.
	_move_joy(JOY_AXIS_LEFT_X, -0.8)
	_press_joy(JOY_BUTTON_A, true)
	var bindings := {
		JOY_BUTTON_RIGHT_SHOULDER: "drift", JOY_BUTTON_LEFT_SHOULDER: "item", JOY_BUTTON_RIGHT_STICK: "",
		JOY_BUTTON_X: "fire_front", JOY_BUTTON_Y: "fire_rear",
	}
	for button in bindings:
		_press_joy(button, true)
		Devices.read("joy:7", out)
		check(is_equal_approx(out.throttle, 1.0) and out.steer < -0.5 and is_zero_approx(out.brake),
			"button %s did not work alongside gas and steering" % button)
		for action in ["drift", "item", "fire_front", "fire_rear"]:
			check(out.get(action) == (action == bindings[button]), "button %s incorrectly mapped for %s" % [button, action])
		_press_joy(button, false)
	_press_joy(JOY_BUTTON_A, false)

	_press_joy(JOY_BUTTON_B, true)
	Devices.read("joy:7", out)
	check(is_zero_approx(out.throttle) and is_equal_approx(out.brake, 1.0), "B does not brake on its own")
	_press_joy(JOY_BUTTON_B, false)

	for axis in [JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_TRIGGER_LEFT]:
		_move_joy(axis, 1.0)
		Devices.read("joy:7", out)
		check(is_zero_approx(out.throttle) and is_zero_approx(out.brake), "trigger axis %d still drives the car" % axis)
		_move_joy(axis, 0.0)
	_move_joy(JOY_AXIS_LEFT_X, 0.0)


func _press_joy(button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 7
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _move_joy(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 7
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## The two keyboard layouts drift on different shift keys.
func test_drift_shift_keys() -> void:
	var out := Controls.new()
	var e := InputEventKey.new()
	e.physical_keycode = KEY_SHIFT
	e.keycode = KEY_SHIFT
	e.location = KEY_LOCATION_RIGHT
	e.pressed = true
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	Devices.read("kb_b", out)
	check(out.drift, "right shift does not drift for the arrow keys layout")
	Devices.read("kb_a", out)
	check(not out.drift, "right shift drifts for the WASD layout")
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	Devices.read("kb_b", out)
	check(not out.drift, "drift stuck after releasing shift")


func test_touch_drift_button() -> void:
	var t: CanvasLayer = preload("res://src/race/touch_controls.gd").new()
	add_child(t)
	t._layout()
	var drift: Dictionary = t._buttons.filter(func(b): return b.role == "drift")[0]
	for b in t._buttons:
		if b != drift:
			check(b.pos.distance_to(drift.pos) > b.r + drift.r + 12.0, "DRIFT button crowds %s" % b.role)
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = drift.pos
	e.pressed = true
	t._input(e)
	check(Devices.touch.drift, "DRIFT button not held")
	e.pressed = false
	t._input(e)
	check(not Devices.touch.drift, "DRIFT still held after release")
	t.free()
	Devices.touch.clear()


## Off-road cars lose less on rough ground, but nothing on ice.
func test_offroad() -> void:
	var r := _race("greenfield")
	var c: Car = r.cars[0]
	c.surface = "sand"
	c.offroad = 0.0
	var road := c.surface_handling()
	c.offroad = 1.0
	var rough := c.surface_handling()
	check(rough.speed > road.speed and rough.grip > road.grip and rough.drag < road.drag, "off-road no help on sand")
	c.surface = "ice"
	check(c.surface_handling().grip == Track.SURFACES.ice.grip, "off-road helps on ice")
	_drop(r)


# --- Alternate roads and elevated jumps -----------------------------------------

func test_each_course_has_a_driveable_alternate_road() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		check(not t.alternate_routes.is_empty(), "%s has no alternate road" % id)
		var markings := t._patch_layer.get_children().filter(func(node: Node): return node is RouteDressing)
		check(markings.size() == t.alternate_routes.size(), "%s has unmarked branches" % id)
		for i in markings.size():
			var marking: RouteDressing = markings[i]
			var branch := t.alternate_routes[i]
			var lead := fposmod(branch.entry - marking.approach_offset, t.length)
			check(is_finite(marking.approach_offset) and lead >= 51.0 and lead <= 145.0,
				"%s: no usable advance marker before the fork" % id)
		for route in t.alternate_routes:
			check(route.exit > route.entry and route.length > 0.0, "%s: invalid forks" % id)
			check(not t._crosses_wall(route.start, route.end), "%s: wall across the branch" % id)
			var mid := route.start.lerp(route.end, 0.5)
			var o := t.offset_of(mid)
			check(t.route_at(mid, o) == route, "%s: the middle of the branch is not driveable" % id)
			check(t.surface_at(mid, o, t.lateral_of(mid, o), 0, route) == route.surface,
				"%s: the branch does not have its authored surface" % id)
			check(t.level_at(route.entry) == 0 and t.level_at(route.exit) == 0,
				"%s: branch meets an elevated road" % id)
			if not route.gate.is_empty():
				var g := route.gate
				check(not t._inside_main_walls(g.centre, -g.half), "%s: boom reaches the main road" % id)
		t.free()


func test_alternate_road_progress_is_reversible() -> void:
	var r := _race("greenfield")
	var t := r.track
	var car: Car = r.cars[0]
	var route: AlternateRoute = t.alternate_routes[0]
	car.place_at(route.start, t.heading_at(route.entry), route.entry)
	car.race_distance = route.entry + t.length
	for i in 101:
		car.global_position = route.start.lerp(route.end, i / 100.0)
		car._track_progress()
		check(is_equal_approx(car.race_distance, t.length + car.offset), "progress on the branch changed laps")
	check(absf(car.race_distance - (t.length + route.exit)) < 1.0, "branch did not count its full distance")
	for i in 101:
		car.global_position = route.end.lerp(route.start, i / 100.0)
		car._track_progress()
	check(absf(car.race_distance - (t.length + route.entry)) < 1.0, "reversing gave progress")
	_drop(r)


func test_timed_route_closes_its_own_entrance() -> void:
	var t := Track.new()
	t.build(Track.load_file("castle_keep"))
	var route: AlternateRoute = t.alternate_routes[0]
	var g := route.gate
	var marking: RouteDressing = g.turnoff
	var approach := route.direction * 15.0
	t.time = -g.phase
	t.tick(0.0)
	check(t.route_entry_open(route, 0.5), "branch should be open")
	check(marking.gate_state == RouteDressing.GateState.OPEN, "turnoff should show an open branch")
	check(not t.blocks_shot(g.centre - approach, g.centre + approach), "open boom blocks the branch")
	t.tick(g.open - 0.5)
	check(not g.shut and marking.gate_state == RouteDressing.GateState.CLOSING,
		"turnoff should warn before the boom closes")
	t.tick(0.6)
	check(not t.route_entry_open(route, 0.0), "branch should be shut")
	check(marking.gate_state == RouteDressing.GateState.CLOSED, "turnoff should show a closed branch")
	check(is_equal_approx(t.route_stop_ahead(route, g.centre - 6.0 * approach, 160.0), 90.0),
		"driver on the branch cannot see the closed boom")
	check(t.blocks_shot(g.centre - approach, g.centre + approach), "shut boom does not block the branch")
	var until_open: float = g.closed
	t.tick(until_open)
	check(t.route_entry_open(route, 0.5), "branch did not reopen")
	check(marking.gate_state == RouteDressing.GateState.OPEN, "turnoff did not clear after reopening")
	t.free()


func test_main_road_supplies_offer_an_alternative_to_the_shortcut() -> void:
	for id in ["greenfield", "red_mesa", "castle_keep", "inferno_caldera", "enchanted_wood", "sunset_harbor"]:
		var t := Track.new()
		t.build(Track.load_file(id))
		var route := t.alternate_routes[0]
		var supply := preload("res://src/race/pickups.gd").new()
		supply.setup(t)
		var rows := supply.boxes.filter(func(box: Dictionary) -> bool:
			return box.offset > route.entry + 100.0 and box.offset < route.exit - 100.0)
		check(not rows.is_empty(), "%s: no supplies on the longer road" % id)
		for box in rows:
			var lane: float = box.lane * t.half_width_at(box.offset)
			check(not route.contains(box.pos, 20.0), "%s: can collect the main-road box from the branch" % id)
			check(t.surface_at(box.pos, box.offset, lane) == t.road_surface and not t.ramp_at(box.offset, lane),
				"%s: long-road supplies conflict with a surface transition or ramp" % id)
		supply.free()
		t.free()


func test_jump_can_clear_or_fall_to_an_earlier_road() -> void:
	for id in ["lunar_loop", "scissor_junction", "pretzel_flyover"]:
		var r := _race(id)
		var t := r.track
		var car: Car = r.cars[0]
		check(t.drop_jumps.size() == 1, "%s lacks its elevated jump" % id)
		var jump := t.drop_jumps[0]
		var takeoff: float = jump.from - 17.0
		car.place_at(t.point_at(takeoff), t.heading_at(takeoff), takeoff)
		car.race_distance = takeoff + t.length
		car.velocity = car.forward() * 255.0
		car.launch(255.0)
		for step in 100:
			car.step(1.0 / 60.0)
		check(jump.drops == 0 and car.race_distance > t.length + jump.to,
			"%s: a centred jump at race speed did not clear the deck" % id)
		var lip: float = jump.from - 2.0
		car.place_at(t.point_at(lip), t.heading_at(lip), lip)
		car.race_distance = 2.0 * t.length + lip
		car.velocity = car.forward() * 75.0
		for step in 12:
			car.step(1.0 / 60.0)
		check(jump.drops == 1 and car.level == 0, "%s: running off the lip did not land below" % id)
		check(absf(car.offset - jump.below) < 80.0, "%s: car did not land on the earlier arm" % id)
		check(absf(car.race_distance - (2.0 * t.length + car.offset)) < 1.0,
			"%s: falling changes the lap count or gives progress" % id)
		var outside: float = jump.to + 20.0
		var beyond_rail := t.right_at(outside) * (t.half_width_at(outside) + 38.0)
		car.place_at(t.point_at(outside) + beyond_rail, t.heading_at(outside), outside)
		car.race_distance = t.length + outside
		car._land()
		check(jump.drops == 2 and car.level == 0, "%s: a sideways miss left the car outside the deck" % id)
		_drop(r)


func test_pretzel_jump_clears_at_damaged_car_speed() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var jump := t.drop_jumps[0]
	var car: Car = r.cars[0]
	var approach: float = jump.from - 25.0
	car.place_at(t.point_at(approach), t.heading_at(approach), approach)
	car.race_distance = approach
	# The stalled car reached the ramp at about 150 px/s with near-terminal damage.
	car.max_speed = 212.0
	car.damage = 99.0
	car.velocity = car.forward() * 150.0
	car.controls.throttle = 1.0
	for step in 60:
		car.step(1.0 / 60.0)
	check(jump.drops == 0 and car.race_distance > jump.to,
		"a lined-up damaged car could not clear the flyover at full throttle")
	_drop(r)


# --- Crossings ------------------------------------------------------------------

## Pretzel retains an at-grade crossing alongside its two elevated crossings.
func test_crossings_found() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var want: int = 1 if id == "pretzel_flyover" else 0
		check(t.crossings.size() == want, "%s has %d crossings" % [id, t.crossings.size()])
		t.free()


## A crossing must close a long enough loop either way round: a car follows its own road by looking TRACK_WINDOW
## along it, and must not find the other road from anywhere near the crossing. A track that crosses itself sooner
## is reported when it is built. Before, a loop shorter than four road widths was not even taken for a crossing
## (walls ran across the other road), and a slightly longer one put cars on the other road.
func test_crossing_loops_are_long_enough() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		for c in t.crossings + t.overpasses:
			var loop: float = c.b - c.a
			check(minf(loop, t.length - loop) >= t._shortest_crossing_loop(), "%s: crossing loop of %.0f px" % [id, loop])
		t.free()
	for k in [0.12, 0.3]:
		# Scissor Junction shrunk: its small loop is 214 and 536 px.
		var points := []
		for p in Track.load_file("scissor_junction").points:
			points.append([p[0] * k, p[1] * k])
		expect_error("crosses itself")
		var t := Track.new()
		t.build({"id": "small_scissor", "points": points})
		# The loop reported is the crossing's own, measured from where the roads meet.
		for c in t.crossings:
			expect_error("after a loop of only %.0f px" % minf(c.b - c.a, t.length - c.b + c.a))
			var again := Track.new()
			again.build({"id": "small_scissor", "points": points})
			again.free()
		t.free()


## No wall across either road of a crossing, but the walls are still there away from it.
func test_crossing_roads_open() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var c: Dictionary = t.crossings[0]
	var segs := t._wall_segments
	check(segs.size() > 400, "walls missing (%d points)" % segs.size())
	for at in [c.a, c.b]:
		var from := t.point_at(at - 150.0)
		var to := t.point_at(at + 150.0)
		for i in range(0, segs.size(), 2):
			if Geometry2D.segment_intersects_segment(from, to, segs[i], segs[i + 1]) != null:
				check(false, "wall across the road at offset %.0f: %s-%s" % [at, segs[i], segs[i + 1]])
				break
	_drop(r)


## Around a crossing the walls hug the verge, so the runoff of one road never opens onto the other.
func test_crossing_walls_hug_the_verge() -> void:
	var t := Track.new()
	t.build(Track.load_file("pretzel_flyover"))
	var c: Dictionary = t.crossings[0]
	for at in [c.a, c.b]:
		for d in [-t.crossing_clearance(), 0.0, t.crossing_clearance()]:
			var o: float = at + d
			for side in [1.0, -1.0]:
				var beyond: float = t.edge_reach(o, side) - t.half_width_at(o) - t.verge
				check(beyond <= Track.WALL_GAP + 0.01, "wall %.0f beyond the verge at %.0f" % [beyond, o])
	var far: float = c.a + (c.b - c.a) * 0.5
	check(t.edge_reach(far, 1.0) > t.half_width_at(far) + t.verge + 20.0 or t.edge_reach(far, -1.0) > t.half_width_at(far) + t.verge + 20.0, "no runoff away from the crossing")
	t.free()


## A car driving through the crossing stays on its own road (the global closest point would jump to the other).
func test_car_keeps_its_road_in_crossing() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var car: Car = r.cars[0]
	var c: Dictionary = t.crossings[0]
	for lane in [-24.0, 0.0, 24.0]:
		var o: float = c.a - 60.0
		car.place_at(t.point_at(o), t.heading_at(o), o)
		car.race_distance = o
		while o < c.a + 60.0:
			o += 4.0
			car.global_position = t.point_at(o) + t.right_at(o) * lane
			car._track_progress()
			if absf(car.offset - o) > 2.0:
				break
		check(absf(car.offset - o) < 2.0, "lane %.0f: offset %.0f, expected %.0f (other road at %.0f)" % [lane, car.offset, o, c.b])
		check(absf(car.race_distance - o) < 2.0, "lane %.0f: race distance %.0f, expected %.0f" % [lane, car.race_distance, o])
	_drop(r)


## A car that turns onto the other road follows it from there, and the switch adds no distance.
func test_switch_road_adds_no_distance() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var car: Car = r.cars[0]
	var c: Dictionary = t.crossings[0]
	car.place_at(t.point_at(c.a), t.heading_at(c.a), c.a)
	car.race_distance = 1000.0
	var o: float = c.b
	while o < c.b + 120.0:
		o += 4.0
		car.global_position = t.point_at(o)
		car._track_progress()
	check(absf(car.offset - o) < 2.0, "not following the other road: offset %.0f, expected %.0f" % [car.offset, o])
	check(car.race_distance < 1000.0 + 120.0, "switch gave distance: %.0f" % car.race_distance)
	_drop(r)


## The other road of a crossing is road, not verge or runoff, for a car on this one: no off-track slowdown.
func test_crossing_surface() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var c: Dictionary = t.crossings[0]
	var p := t.point_at(c.b + 50.0)
	var lat := t.lateral_of(p, c.a)
	check(absf(lat) > t.half_width_at(c.a), "test point is on road A anyway (lat %.0f)" % lat)
	check(t.surface_at(p, c.a, lat) == t.road_surface, "other road is %s" % t.surface_at(p, c.a, lat))
	# Further along the other road, beyond road A's verge: still on the track.
	var d := 50.0
	while absf(lat) < t.half_width_at(c.a) + t.verge + 10.0 and d < 300.0:
		d += 10.0
		p = t.point_at(c.b + d)
		lat = t.lateral_of(p, c.a)
	check(t.off_track(c.a, lat), "test point %.0f along the other road is not beyond road A's verge" % d)
	check(not t.off_track(c.a, lat, p), "other road counts as off the track")
	_drop(r)


## Wrecked and caught-up cars are never put back in a crossing, where the cross traffic would hit them.
func test_no_respawn_in_crossing() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var c: Dictionary = t.crossings[0]
	for at in [c.a, c.b]:
		check(not t.respawn_clear(at), "respawn allowed in the crossing at %.0f" % at)
		var back := t.safe_respawn(at + 10.0)
		check(t._signed_gap(back, at) < -t.crossing_clearance(), "respawn at %.0f is in the crossing at %.0f" % [back, at])
	_drop(r)


## The warning lamps flash for the road that has traffic coming on the other one, and careful drivers slow.
func test_crossing_warning() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var c: Dictionary = t.crossings[0]
	for car in r.cars:
		car.place_at(t.point_at(c.a - 1500.0), t.heading_at(c.a - 1500.0), c.a - 1500.0)
	var other: Car = r.cars[1]
	other.place_at(t.point_at(c.b - 120.0), t.heading_at(c.b - 120.0), c.b - 120.0)
	t._tick_crossings()
	check(c.busy_b and not c.busy_a, "busy flags a=%s b=%s" % [c.busy_a, c.busy_b])
	check(t.busy_crossing_ahead(c.a - 100.0, 200.0) > 0.0, "no warning for road A")
	check(t.busy_crossing_ahead(c.b - 100.0, 200.0) < 0.0, "warning for the road that has the traffic")
	check(c.lamps.size() == 2, "%d warning lamps" % c.lamps.size())
	for lamp in c.lamps:
		var p: Vector2 = (lamp.node as Polygon2D).polygon[0] + Vector2(0, 7)
		check(not t.inside_walls(p), "warning lamp inside the walls at %s" % p)
	_drop(r)


# --- Bridges --------------------------------------------------------------------

func _overpass(r: Race) -> Array:
	var ov: Dictionary = r.track.overpasses[0]
	var low: float = ov.b if ov.upper == ov.a else ov.a
	return [ov.upper, low]


## Pretzel has a continuous flyover, a jump and an at-grade crossing.
func test_overpass_found() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	check(t.overpasses.size() == 2 and t.crossings.size() == 1, "%d overpasses, %d crossings" % [t.overpasses.size(), t.crossings.size()])
	var p := _overpass(r)
	check(t.level_at(p[0]) == 1 and t.level_at(p[1]) == 0, "levels %d/%d" % [t.level_at(p[0]), t.level_at(p[1])])
	check(not t.near_crossing(p[0]) and not t.near_crossing(p[1]), "overpass treated as a crossing")
	_drop(r)


## Cars on the bridge only meet the rails and other bridge cars; in the air they only meet the rails.
func test_bridge_layers() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var p := _overpass(r)
	var up: Car = r.cars[0]
	var down: Car = r.cars[1]
	up.place_at(t.point_at(p[0]), t.heading_at(p[0]), p[0])
	down.place_at(t.point_at(p[1]), t.heading_at(p[1]), p[1])
	var bw := 1 << (Car.BRIDGE_WALL_LAYER - 1)
	var bc := 1 << (Car.BRIDGE_CAR_LAYER - 1)
	check(up.level == 1 and up.collision_layer == bc and up.collision_mask == bw | bc, "bridge car layers %d/%d" % [up.collision_layer, up.collision_mask])
	check(down.level == 0 and down.collision_layer == 1 << (Car.CAR_LAYER - 1), "ground car on the bridge layer")
	check(up.z_index > Track.DECK_Z and down.z_index < Track.DECK_Z, "drawing order z %d/%d" % [up.z_index, down.z_index])
	up.launch(300.0)
	check(up.collision_layer == 0 and up.collision_mask == bw, "airborne bridge car layers %d/%d" % [up.collision_layer, up.collision_mask])
	up._land()
	check(up.collision_layer == bc, "landed bridge car not back on the bridge layer")
	# Driving off the end of the bridge brings the car back to the ground layers.
	var o: float = t.bridges[0].to + 30.0
	up.global_position = t.point_at(o)
	up.offset = o - 4.0
	up._track_progress()
	check(up.level == 0 and up.collision_layer == 1 << (Car.CAR_LAYER - 1), "car still on the bridge level after it")
	_drop(r)


## Neither road of the overpass has a wall across it on its own level. (The walls of the road below do run
## under the bridge; bridge cars do not collide with them, see test_bridge_layers.)
func test_overpass_roads_open() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var p := _overpass(r)
	var rails: PackedVector2Array = t.bridges[0].rail_segments
	check(rails.size() > 100, "bridge rails missing")
	var cases := [[p[1], t._wall_segments, "ground wall across the road under the bridge"],
		[p[0], rails, "rail across the bridge"]]
	for cs in cases:
		var at: float = cs[0]
		var segs: PackedVector2Array = cs[1]
		var from := t.point_at(at - 150.0)
		var to := t.point_at(at + 150.0)
		for i in range(0, segs.size(), 2):
			if Geometry2D.segment_intersects_segment(from, to, segs[i], segs[i + 1]) != null:
				check(false, "%s at %.0f" % [cs[2], at])
				break
	_drop(r)


## Along a bridge the ground walls stop (the rails take over), and around its ends they hug the verge, where
## the rails start, so there is no runoff to drive round the end of a rail.
func test_bridge_rails_meet_the_walls() -> void:
	var t := Track.new()
	t.build(Track.load_file("pretzel_flyover"))
	var b: Dictionary = t.bridges[0]
	for at in [b.from, b.to]:
		for side in [1.0, -1.0]:
			var beyond: float = t.edge_reach(at, side) - t.half_width_at(at) - t.verge
			check(beyond <= Track.WALL_GAP + 0.01, "wall %.0f beyond the verge at the bridge end %.0f" % [beyond, at])
			check(absf(t.bridge_rail(b, at) - t.edge_reach(at, side)) < 0.5, "rail and wall apart at the bridge end %.0f" % at)
	var mid: float = (b.from + b.to) * 0.5
	var c := t.point_at(mid)
	var across := t.right_at(mid) * (t.half_width_at(mid) + t.verge + 40.0)
	check(not t._crosses_wall(c - across, c + across), "ground wall along the bridge")
	t.free()


## Shots meet the walls of their own level: on the bridge the rails, not the walls of the road below; on the
## ground the walls, passing under the rails. A rocket fired on the bridge comes down past its end.
func test_bridge_shots() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var p := _overpass(r)
	# Straight out across the rail, on a stretch of bridge away from the road below.
	var b: Dictionary = t.bridges[0]
	var span: float = b.to - b.from
	var m: float = b.from + span * 0.25
	if absf(m - p[0]) < 150.0:
		m = b.from + span * 0.75
	var c := t.point_at(m)
	var out := c + t.right_at(m) * (t.bridge_rail(b, m) + 12.0)
	check(t.blocks_shot(c, out, 1), "bridge shot through the rail")
	check(not t.blocks_shot(c, out, 0), "ground shot stopped by the rail overhead")
	# Across the road below, right under the bridge: its ground walls are there, the bridge shot flies over them.
	var low := t.point_at(p[1])
	var side := t.right_at(p[1]) * (t.edge_reach(p[1], 1.0) + 30.0)
	check(t.blocks_shot(low, low + side, 0), "ground shot through the wall of the road below")
	check(not t.blocks_shot(t.point_at(p[0]), t.point_at(p[0]) + t.tangent_at(p[0]) * 40.0, 1), "bridge shot along the deck blocked")
	var shooter: Car = r.cars[0]
	var o: float = t.bridges[0].to - 60.0
	shooter.place_at(t.point_at(o), t.heading_at(o), o)
	var w := Weapon.new()
	r.add_child(w)
	w.setup("rocket", shooter, r)
	check(w.level == 1 and w.z_index > Track.DECK_Z, "rocket fired on the bridge not on its level")
	for tick in 30:
		w.step(1.0 / 60.0)
		if w.dead or w.level == 0:
			break
	check(w.level == 0, "rocket still over the bridge past its end (dead %s)" % w.dead)
	w.queue_free()
	_drop(r)


## A blast on the bridge does not reach the road below, and oil on the bridge is only on the bridge.
func test_bridge_blasts_and_oil() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var p := _overpass(r)
	var down: Car = r.cars[1]
	down.place_at(t.point_at(p[1]), t.heading_at(p[1]), p[1])
	down.damage = 0.0
	r.explode(down.global_position, 30.0, 30.0, null, false, 1)
	check(down.damage == 0.0, "bridge blast hurt the car below (%.0f)" % down.damage)
	r.explode(down.global_position, 30.0, 30.0, null, false, 0)
	check(down.damage > 0.0, "ground blast missed the car on the ground")
	var pos := t.point_at(p[0])
	t.add_patch("oil", pos, 15.0, 14.0, 1)
	check(t.surface_at(pos, p[1], t.lateral_of(pos, p[1]), 0) != "oil", "bridge oil under the bridge")
	check(t.surface_at(pos, p[0], t.lateral_of(pos, p[0]), 1) == "oil", "no oil on the bridge")
	_drop(r)


## A car under the bridge keeps its own road (the global closest point may be the bridge).
func test_car_keeps_its_road_under_bridge() -> void:
	var r := _race("pretzel_flyover")
	var t := r.track
	var p := _overpass(r)
	var car: Car = r.cars[0]
	for start in [p[0], p[1]]:
		for lane in [-24.0, 24.0]:
			var o: float = start - 60.0
			car.place_at(t.point_at(o), t.heading_at(o), o)
			while o < start + 60.0:
				o += 4.0
				car.global_position = t.point_at(o) + t.right_at(o) * lane
				car._track_progress()
			check(absf(car.offset - o) < 2.0, "pass %.0f lane %.0f: offset %.0f, expected %.0f" % [start, lane, car.offset, o])
	_drop(r)


# --- Boost pads -----------------------------------------------------------------

## Every track has two boost pads. Driving over a pad gives a short boost; next to it gives none. Pads on a bridge
## only work on the bridge.
func test_boost_pads() -> void:
	for id in Catalog.all_tracks():
		var track := Track.new()
		track.build(Track.load_file(id))
		check(track.pads.size() == 2, "%s has %d boost pads" % [id, track.pads.size()])
		track.free()
	var r := _race("greenfield")
	var t := r.track
	var car: Car = r.cars[0]
	var pad: Dictionary = t.pads[0]
	var o: float = (pad.from + pad.to) / 2.0
	var n := t.right_at(o)
	car.place_at(t.point_at(o) + n * (pad.lat + 2.0 * Track.PAD_HALF_WIDTH), t.heading_at(o), o)
	car.boost_timer = 0.0
	car._track_progress()
	check(car.boost_timer == 0.0, "boost beside the pad")
	car.global_position = t.point_at(o) + n * pad.lat
	car._track_progress()
	check(is_equal_approx(car.boost_timer, Track.PAD_BOOST), "no boost on the pad (%.2f)" % car.boost_timer)
	_drop(r)
	r = _race("pretzel_flyover")
	t = r.track
	var up: Dictionary = t.pads.filter(func(p: Dictionary) -> bool: return p.level > 0)[0]
	o = (up.from + up.to) / 2.0
	check(t.pad_at(up.centre, 1) and not t.pad_at(up.centre, 0), "bridge pad works below the bridge or not on it")
	_drop(r)


## A pad counts and sounds its boost each time a car drives onto it, also when it only tops up a boost already
## running (before, only a boost started from none counted or made a sound). Driving the length of the pad is one
## pass, so counts once.
func test_boost_pads_count_every_pass() -> void:
	var r := _race("greenfield")
	var t := r.track
	var car: Car = r.cars[0]
	var pad: Dictionary = t.pads[0]
	var sounds := [0]
	var listen := func(_car: Car, kind: String) -> void:
		if kind == "boost":
			sounds[0] += 1
	car.fired.connect(listen)
	for running: float in [0.0, 0.5]:
		var o: float = pad.from - 40.0
		car.place_at(t.point_at(o) + t.right_at(o) * pad.lat, t.heading_at(o), o)
		car.boost_timer = running
		var hits := t.pad_hits
		sounds[0] = 0
		while o < pad.to + 40.0:
			o += 4.0
			car.global_position = t.point_at(o) + t.right_at(o) * pad.lat
			car._track_progress()
		check(t.pad_hits == hits + 1, "boost already %.1f s: %d pad hits counted" % [running, t.pad_hits - hits])
		check(sounds[0] == 1, "boost already %.1f s: %d boost sounds" % [running, sounds[0]])
		check(is_equal_approx(car.boost_timer, Track.PAD_BOOST), "boost already %.1f s: not topped up" % running)
	# Put straight from one pad onto the other, as a respawn or a catch-up move can: that counts too.
	for k in 2:
		var on: Dictionary = t.pads[k]
		var o: float = (on.from + on.to) / 2.0
		car.place_at(t.point_at(o) + t.right_at(o) * on.lat, t.heading_at(o), o)
		var hits := t.pad_hits
		sounds[0] = 0
		car._track_progress()
		check(t.pad_hits == hits + 1 and sounds[0] == 1, "put on pad %d: %d hits, %d sounds" % [k, t.pad_hits - hits, sounds[0]])
	_drop(r)


## A pad is on the level of its middle, and one that runs off the end of a bridge is a mistake in the track data,
## reported when the track is built: its ends are on different levels. The pad used to take the level of its start.
func test_boost_pad_across_a_bridge_end() -> void:
	var data := Track.load_file("pretzel_flyover")
	var bridge: Dictionary = data.features.filter(func(f: Dictionary) -> bool: return f.type == "bridge")[0]
	data.features.append({"type": "boost", "at": bridge.at, "skip": 10.0, "lat": 0})
	expect_error("boost pad")
	var t := Track.new()
	t.build(data)
	var pad: Dictionary = t.pads[-1]
	check(pad.level == 1, "a pad mostly on the bridge is on level %d" % pad.level)
	t.free()


## Oil dropped on a pad shows on top of it: drawn under the pad, it still made cars slide there. On a bridge too.
func test_oil_shows_on_boost_pads() -> void:
	for id in ["greenfield", "pretzel_flyover"]:
		var t := Track.new()
		t.build(Track.load_file(id))
		for pad in t.pads:
			var o: float = (pad.from + pad.to) / 2.0
			t.add_patch("oil", t.point_at(o) + t.right_at(o) * pad.lat, 15.0, 14.0, pad.level)
			var oil: Sprite2D = t.patches[-1].node
			check(_draws_over(oil, pad.node), "%s: oil drawn under the pad at %.0f (level %d)" % [id, pad.from, pad.level])
		t.free()


## Whether `top` is drawn over `bottom` on the same canvas: a higher z index, or the same one and later in the
## scene tree.
func _draws_over(top: CanvasItem, bottom: CanvasItem) -> bool:
	var zt := _z_index(top)
	var zb := _z_index(bottom)
	if zt != zb:
		return zt > zb
	var a := _tree_path(top)
	var b := _tree_path(bottom)
	for i in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return a[i] > b[i]
	return a.size() > b.size()   # a child is drawn after its parent


func _z_index(item: CanvasItem) -> int:
	var z := item.z_index
	var node: CanvasItem = item
	while node.z_as_relative and node.get_parent() is CanvasItem:
		node = node.get_parent()
		z += node.z_index
	return z


## The child indices from the top of the tree down to `node`.
func _tree_path(node: Node) -> Array[int]:
	var path: Array[int] = []
	while node.get_parent() != null:
		path.push_front(node.get_index())
		node = node.get_parent()
	return path


## A pad boosts exactly where it is drawn. Measured in the road's own frame, the inside of a tight bend is
## squeezed, and up to half of a plate drawn there gave no boost.
func test_boost_pads_boost_where_drawn() -> void:
	for id in Catalog.all_tracks():
		var r := _race(id)
		var t := r.track
		var car: Car = r.cars[0]
		for pad in t.pads:
			var plate: PackedVector2Array = pad.node.polygon
			var c: Vector2 = (plate[0] + plate[2]) / 2.0
			var mid: float = (pad.from + pad.to) / 2.0
			var wrong := 0
			for x in range(-27, 28, 3):
				for y in range(-27, 28, 3):
					var p := c + Vector2(x, y)
					if _distance_to_outline(p, plate) < 1.0:
						continue
					car.place_at(p, t.heading_at(mid), t.offset_near(p, mid))
					car.boost_timer = 0.0
					car._track_progress()
					if (car.boost_timer > 0.0) != Geometry2D.is_point_in_polygon(p, plate):
						wrong += 1
			check(wrong == 0, "%s pad at %.0f: %d of 361 points boost where it is not drawn, or the other way" % [id, mid, wrong])
		_drop(r)


func _distance_to_outline(p: Vector2, outline: PackedVector2Array) -> float:
	var best := INF
	for k in outline.size():
		var q := Geometry2D.get_closest_point_to_segment(p, outline[k], outline[(k + 1) % outline.size()])
		best = minf(best, p.distance_to(q))
	return best


## Every pad lies wholly on plain paved road, so the boost goes with what the driver sees: clear of the road edge,
## jumps, unpaved sections and surface patches. A pad at ground level also stays off the other road of a crossing
## (whose cars would drive over it without a boost) and out from under a bridge (whose deck would hide it).
func test_boost_pads_lie_on_clear_road() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		for pad in t.pads:
			var at := "%s pad at %.0f" % [id, pad.from]
			var mid: float = (pad.from + pad.to) / 2.0
			var along := Vector2.from_angle(pad.turn)
			for k in 9:
				for side: float in [-1.0, 0.0, 1.0]:
					var p: Vector2 = pad.centre + along * Track.PAD_LENGTH * (k / 8.0 - 0.5) + along.orthogonal() * side * Track.PAD_HALF_WIDTH
					var o := t.offset_near(p, mid)
					var lat := t.lateral_of(p, o)
					var room := t.half_width_at(o) - absf(lat)
					check(room >= 3.0, "%s: %.1f px from the road edge" % [at, room])
					check(t.level_at(o) == pad.level, "%s: partly on another level" % at)
					var surface := t.surface_at(p, o, lat, pad.level)
					check(surface == t.road_surface and not t.ramp_at(o, lat), "%s: on %s or a ramp" % [at, surface])
					if pad.level == 0:
						check(not _on_other_road(t, p, o), "%s: on the other road at a crossing or bridge" % at)
		t.free()


## Is `p`, beside the road at offset `own`, on the other road (or its verge) where the track meets itself?
func _on_other_road(t: Track, p: Vector2, own: float) -> bool:
	for m in t.crossings + t.overpasses:
		var da := absf(t._signed_gap(own, m.a))
		var db := absf(t._signed_gap(own, m.b))
		if minf(da, db) > t._crossing_reach():
			continue
		var other := t.offset_near(p, m.b if da < db else m.a)
		if t.point_at(other).distance_to(p) < t.half_width_at(other) + t.verge:
			return true
	return false


# --- Where surfaces meet ----------------------------------------------------------

## The look of where surfaces meet comes from the track's own random stream: building a track again lays exactly
## the same pieces, and a track with unpaved stretches gets plenty.
func test_surface_dressing_is_the_same_every_build() -> void:
	var a := Track.new()
	a.build(Track.load_file("red_mesa"))
	var b := Track.new()
	b.build(Track.load_file("red_mesa"))
	check(a.dressing.pieces > 500, "red_mesa's stretches got only %d pieces of dressing" % a.dressing.pieces)
	check(a.dressing.pieces == b.dressing.pieces,
		"the dressing changed between builds: %d pieces, then %d" % [a.dressing.pieces, b.dressing.pieces])
	var ma := a.dressing.get_children()
	var mb := b.dressing.get_children()
	check(ma.size() == mb.size(), "the dressing has %d layers, then %d" % [ma.size(), mb.size()])
	for i in mini(ma.size(), mb.size()):
		var va: PackedVector2Array = (ma[i] as MeshInstance2D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var vb: PackedVector2Array = (mb[i] as MeshInstance2D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		check(va == vb, "layer %d of the dressing changed between builds" % i)
	a.free()
	b.free()


## Nothing laid where surfaces meet covers a boost pad, which must stay plain to see.
func test_surface_dressing_keeps_off_boost_pads() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var on := 0
		for layer in t.dressing.get_children():
			for v: Vector2 in (layer as MeshInstance2D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				if t.pad_at(v, 0):
					on += 1
		check(on == 0, "%s: %d corners of the dressing lie on a boost pad" % [id, on])
		t.free()


## The dressing stays inside the walls: up to half the drawn wall's width past its planned line lies under the
## wall, but a clump beyond that would lie outside the circuit.
func test_surface_dressing_stays_inside_the_walls() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var out := 0
		for v in _dressing_corners(t):
			if not t.inside_walls(v, -Track.WALL_WIDTH / 2.0):
				out += 1
		check(out == 0, "%s: %d corners of the dressing lie outside the walls" % [id, out])
		t.free()


## Nor does it lie on the water of a gap.
func test_surface_dressing_keeps_off_the_water() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var wet := 0
		for g: Dictionary in t.gaps:
			var mid: float = (g.from + g.to) / 2.0
			for v in _dressing_corners(t):
				if v.distance_to(t.point_at(mid)) > 200.0:
					continue
				var o := t.offset_near(v, mid)
				var lat := t.lateral_of(v, o)
				if o >= g.from and o <= g.to and absf(lat) <= t.half_width_at(o) + t.verge + Track.GAP_WATER:
					wet += 1
				elif t.on_water(v, 0.0):
					wet += 1
		check(wet == 0, "%s: %d corners of the dressing lie on the water of a gap or its creek" % [id, wet])
		t.free()


func _dressing_corners(t: Track) -> PackedVector2Array:
	var out := PackedVector2Array()
	for layer in t.dressing.get_children():
		out.append_array((layer as MeshInstance2D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	return out


## A patch from the track file has a ragged outline, and cars drive on the patch exactly where it is drawn: just
## inside the outline is the patch, just outside it is whatever the patch lies on.
func test_patches_are_driven_as_drawn() -> void:
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var fixed := t.patches.filter(func(p: Dictionary) -> bool: return p.ttl < 0.0)
		for p: Dictionary in fixed:
			if fixed.any(func(q: Dictionary) -> bool: return q != p and q.pos.distance_to(p.pos) < (q.radius + p.radius) * 1.2):
				continue   # overlapping patches: one covers the other
			var wrong := 0
			for k in 24:
				var angle := TAU * k / 24.0
				var reach := t.patch_reach(p, angle)
				var inside: Vector2 = p.pos + Vector2.from_angle(angle) * (reach - 1.5)
				var outside: Vector2 = p.pos + Vector2.from_angle(angle) * (reach + 1.5)
				var i := t.patches.find(p)
				t.patches.remove_at(i)
				var under := _surface_here(t, outside)
				t.patches.insert(i, p)
				if _surface_here(t, inside) != p.surface or _surface_here(t, outside) != under:
					wrong += 1
			check(wrong == 0, "%s: the %s patch at %s is driven on differently from its outline in %d of 24 directions"
				% [id, p.surface, p.pos.round(), wrong])
		t.free()


func _surface_here(t: Track, pos: Vector2) -> String:
	var o := t.offset_of(pos)
	return t.surface_at(pos, o, t.lateral_of(pos, o), 0)


# --- Quitting -------------------------------------------------------------------

## Quitting while the music played made Godot report it as leaked at exit ("2 ObjectDB instances were leaked",
## "resources still in use": the title music and its playback). Starts the game as the player does and quits it.
func test_quitting_leaks_nothing() -> void:
	var out := []
	var code := OS.execute(OS.get_executable_path(),
		["--headless", "--path", ProjectSettings.globalize_path("res://"), "--quit-after", "120"], out, true)
	check(code == 0, "the game exited with code %d" % code)
	for line in "".join(out).split("\n"):
		if "leaked at exit" in line or "still in use at exit" in line:
			check(false, "on quitting: %s" % line.strip_edges())


# --- Effects --------------------------------------------------------------------

## With the EFFECTS option off, a race builds with particles, tyre marks and scenery life
## switched off, which is what a low-power device wants. The default is on.
func test_effects_option_turns_effects_off() -> void:
	check(Game.settings.get("effects", true), "effects should default to on")
	Game.settings.effects = false
	Game.humans.clear()
	Game.start_quick("greenfield")
	var r := Race.new()
	add_child(r)   # not headless: the setting is what decides
	check(not r.effects_enabled, "a race built with effects off still has them on")
	check(not r.particles.active, "particles stayed active")
	check(not r.track.life.active, "scenery life stayed active")
	_drop(r)
	Game.settings.effects = true


# --- Lap timing -----------------------------------------------------------------

## The lap-time formatter: two decimals, and a dash before any lap is set.
func test_lap_time_format() -> void:
	check(UI.time(0.0) == "--.--", "no lap time should read as --.--, got %s" % UI.time(0.0))
	check(UI.time(23.456) == "23.46", "23.456 should read as 23.46, got %s" % UI.time(23.456))
	check(UI.time(9.5) == "9.50", "9.5 should read as 9.50, got %s" % UI.time(9.5))


## A new best is the first lap or a faster one, never a slower one or a cleared one.
func test_new_best_lap_detection() -> void:
	check(not Car.is_new_best(0.0, 0.0), "no lap is not a new best")
	check(Car.is_new_best(0.0, 22.1), "the first lap is a new best")
	check(Car.is_new_best(22.1, 21.9), "a faster lap is a new best")
	check(not Car.is_new_best(22.1, 22.1), "an equal lap is not a new best")
	check(not Car.is_new_best(22.1, 23.0), "a slower lap is not a new best")
	check(not Car.is_new_best(22.1, 0.0), "a cleared lap is not a new best")


# --- Minimap --------------------------------------------------------------------

## The minimap projects the whole circuit inside its box, keeps the aspect ratio, and puts the
## track's middle at the box's middle. It is only a look, but a wrong projection would draw cars
## off the map, so the maths is pinned here.
func test_results_remember_who_finished() -> void:
	var race := Race.new()
	race.headless = true
	var winner := Car.new()
	winner.driver = Driver.new()
	winner.finished = true
	var stopped := Car.new()
	stopped.driver = Driver.new()
	stopped.best_lap = 31.25
	race.cars.assign([winner, stopped])
	race.finish_order.append(winner)
	race._end()
	check(winner.driver.last_finished, "finisher was marked as unfinished")
	check(not stopped.driver.last_finished, "a timed lap was mistaken for a finish")

	stopped.finished = true
	race.finish_order.append(stopped)
	race._end()
	check(stopped.driver.last_finished, "DNF was carried into the next result")
	race.free()
	winner.free()
	stopped.free()


func test_minimap_projects_the_circuit_into_its_box() -> void:
	var bounds := Rect2(-100, -50, 1000, 500)
	var box := Rect2(10, 20, 80, 60)
	for p: Vector2 in [Vector2(-100, -50), Vector2(900, -50), Vector2(-100, 450), Vector2(900, 450), Vector2(400, 200)]:
		var q := Minimap.project_into(p, bounds, box)
		check(box.grow(0.01).has_point(q), "a world point %s projected outside the box: %s" % [p, q])
	var centre := Minimap.project_into(Vector2(400, 200), bounds, box)
	check(centre.is_equal_approx(box.get_center()), "the middle projected to %s, not the box's middle" % centre)
	var a := Minimap.project_into(Vector2(-100, -50), bounds, box)
	var b := Minimap.project_into(Vector2(900, -50), bounds, box)
	var c := Minimap.project_into(Vector2(-100, 450), bounds, box)
	check(is_equal_approx(absf(b.x - a.x) / absf(c.y - a.y), bounds.size.x / bounds.size.y), "the aspect ratio changed")


## Every circuit's centre line fits in the map, whatever its shape, and the start is on it.
func test_minimap_fits_every_circuit() -> void:
	var box := Minimap.box_for(Vector2(640, 360), false)
	for id in Catalog.all_tracks():
		var t := Track.new()
		t.build(Track.load_file(id))
		var m := Minimap.new()
		m.setup(t)
		check(m.outline.size() >= 8, "%s: the minimap outline has only %d points" % [id, m.outline.size()])
		check(m.bounds.has_point(t.point_at(0.0)), "%s: the start is outside the minimap bounds" % id)
		var outside := 0
		for i in t.centre.size():
			if not box.grow(0.01).has_point(m.project(t.centre[i], box)):
				outside += 1
		check(outside == 0, "%s: %d of %d centre samples projected outside the map" % [id, outside, t.centre.size()])
		t.free()


func test_strip_rim_textures_map_along_the_bank() -> void:
	for id in ["frostbite", "giant_garden", "cloud_causeway", "inferno_caldera", "clockwork", "storm_spire"]:
		var t := Track.new()
		t.build(Track.load_file(id))
		var rim_tex := Art.tex(t.environment.rim)
		check(CourseEnvironment.is_strip_texture(rim_tex), "%s: expected strip rim texture" % id)
		var found := 0
		for child in t.get_children():
			var mi := child as MeshInstance2D
			if mi == null or mi.texture != rim_tex or mi.mesh == null:
				continue
			found += 1
			var arrays := mi.mesh.surface_get_arrays(0)
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			check(not uvs.is_empty(), "%s: strip rim mesh has no UVs" % id)
			for uv in uvs:
				check(uv.y >= 0.0 and uv.y <= 1.0, "%s: strip rim UV.y %.2f tiled vertically" % [id, uv.y])
		check(found > 0, "%s: no strip rim mesh built" % id)
		t.free()


func test_help_fits_above_the_back_row() -> void:
	var help_script := preload("res://src/ui/help.gd")
	for view in [Vector2(640, 360), Vector2(640, 400), Vector2(800, 360), Vector2(1280, 720)]:
		var l: Dictionary = help_script._layout(view)
		var p: Rect2 = l.panel
		check(Rect2(Vector2.ZERO, view).encloses(p), "help panel leaves a %dx%d view" % [int(view.x), int(view.y)])
		# menu(["BACK"], 0, size.y - 25.0) draws a 16 px row there.
		check(p.end.y <= view.y - 29.0, "help panel runs into the BACK row at %dx%d" % [int(view.x), int(view.y)])
		var ys: PackedFloat32Array = l.ys
		check(ys.size() == help_script.LINES.size(), "help layout dropped lines")
		check(ys[ys.size() - 1] + 3.0 <= p.end.y, "the last help line falls outside the panel")
		for i in ys.size():
			var text: String = help_script.LINES[i][0]
			check(l.x + UI.text_width(text, UI.S) <= p.end.x - 4.0,
				"help line %d does not fit the panel: %s" % [i, text])
## A press-room fine can empty a purse but never push it below zero: a negative balance made even a
## $0 trade-down car unaffordable in the shop.
func test_press_fine_stops_at_zero() -> void:
	var d := _human("kb_a")
	d.money = 250
	Press._pay(d, -400)
	check(d.money == 0, "a fine left a negative balance of %d" % d.money)
	d.money = 250
	Press._pay(d, 300)
	check(d.money == 550, "a reward was not added")
	Game.humans.clear()


## The press screen shows the amount actually charged, not the fine the question asked for: a fine
## larger than the purse is floored at zero and must read as the smaller charge.
func test_press_fine_cannot_overdraw_cash() -> void:
	var driver := _human("kb_a")
	for balance in [125, 550]:
		var press := Press.new()
		press.player = driver
		press.q = Press.QUESTIONS.rough[0]
		press.t = 1.0
		press._tapped = 0
		driver.money = balance
		press._input_screen()
		check(press.answered == 0, "the press room did not record the answer")
		check(driver.money == maxi(0, balance - 400), "the fine charged the wrong amount")
		check(press._cash_change == driver.money - balance, "displayed amount differs from the charge")
		press.free()
	Game.humans.clear()


## An injected press (Android Back, touch) is gone after its couple of frames, including the device
## itself, so it cannot keep offering touch input on a machine without a touchscreen.
func test_injected_press_is_forgotten() -> void:
	var keep: Dictionary = Devices._injected.duplicate(true)
	Devices._injected.clear()
	Devices.inject("touch", "back")
	check(Devices._injected.has("touch"), "the injected press was dropped at once")
	Devices._process(0.0)
	check(Devices.pressed("touch", "back"), "the injected press was not visible")
	Devices._process(0.0)
	check(Devices.pressed("touch", "back"), "the injected press lasted one frame only")
	Devices._process(0.0)
	check(not Devices.pressed("touch", "back"), "the injected press never ended")
	check(Devices._injected.is_empty(), "an expired injected press was kept")
	if not DisplayServer.is_touchscreen_available():
		check(not ("touch" in Devices.list()), "touch stayed available without a touchscreen")
	Devices._injected = keep


## A ramp touchdown is judged at the position the car reaches this tick, so a jump that clears a gap
## and touches down on the far bank does not splash against the water it has just left.
func test_a_ramp_lands_after_this_ticks_movement() -> void:
	const DT := 1.0 / 60.0
	var space := _isolated_physics_space()
	var r := _race("red_mesa", space)
	var car := r.cars[0]
	var gap: Dictionary = r.track.gaps[0]
	var edge := float(gap.to) - 2.0
	car.place_at(r.track.point_at(edge), r.track.heading_at(edge), edge)
	car.armour = 1.0
	car.velocity = car.forward() * 240.0
	car.controls.throttle = 1.0
	car.airborne = DT
	car.air_total = 0.6
	car._set_layers()
	car.step(DT)
	check(car.airborne <= 0.0, "the ramp flight did not end")
	check(car.surface != "gap" and car.damage == 0.0, "a ramp landing on the far bank splashed in the gap")
	space.free()


## The car that drove into the other one is credited before the impulse, which unequal masses can
## shift enough to blame the rammed car instead.
func test_the_rammer_is_credited_before_the_impulse() -> void:
	var r := _race("greenfield")
	var a: Car = r.cars[0]
	var b: Car = r.cars[1]
	a.driver.ram = false
	b.driver.ram = false
	a.mass = 0.2
	b.mass = 5.0
	a.armour = 1.0
	b.armour = 1.0
	a.damage = 0.0
	b.damage = 0.0
	a.velocity = Vector2(0, -260)
	b.velocity = Vector2.ZERO
	a._hit_car(b, Vector2(0, 1))
	var base := (260.0 - 60.0) * 0.06
	var mine := base * 0.6 * sqrt(b.mass / a.mass)
	var theirs := base * 1.0 * sqrt(a.mass / b.mass)
	check(is_equal_approx(a.damage, mine), "the rammer took %.3f, expected %.3f" % [a.damage, mine])
	check(is_equal_approx(b.damage, theirs), "the rammed car took %.3f, expected %.3f" % [b.damage, theirs])
	_drop(r)
