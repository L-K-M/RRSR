extends Node
## Headless all-computer race on each track: every car must finish within the time limit.
## godot --headless --fixed-fps 60 res://tests/sim.tscn [-- [--stock|--mayhem] [track ...]]

const LAPS := 2
const LIMIT := 240.0

var tracks: Array = Catalog.all_tracks()
var race: Race
var current := -1
var failures := 0
var stats := {}
var quick_rules := Game.QuickRules.CLASSIC


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		match args[0]:
			"--stock": quick_rules = Game.QuickRules.STOCK
			"--mayhem": quick_rules = Game.QuickRules.MAYHEM
		if quick_rules != Game.QuickRules.CLASSIC:
			args.remove_at(0)
	if not args.is_empty():
		tracks = args
	_next()


func _next() -> void:
	if race != null:
		race.queue_free()
	current += 1
	if current >= tracks.size():
		print("SIM DONE failures=%d" % failures)
		get_tree().quit(1 if failures > 0 else 0)
		return
	Game.humans.clear()
	Game.start_quick(tracks[current], quick_rules)
	# Race each track against computer drivers as good as in the cup it belongs to (quick races use the first
	# cup's), so the faster, drifting drivers of the later cups are covered too.
	var lift := _cup_skill(tracks[current]) - float(Catalog.SERIES[0].skill)
	for d in Game.field:
		if not d.human:
			d.skill += lift
	race = Race.new()
	race.headless = true
	add_child(race)
	race.setup(tracks[current], Game.grid_order(), LAPS)
	stats = {"wrecks": 0, "splash": 0}
	race.cars.map(func(c): c.wrecked.connect(func(_a, _b): stats.wrecks += 1))


func _cup_skill(track_id: String) -> float:
	for cup in Catalog.SERIES:
		if track_id in cup.tracks:
			return float(cup.skill)
	return float(Catalog.SERIES[0].skill)


func _physics_process(_dt: float) -> void:
	if race == null:
		return
	for i in 4:
		race.step(1.0 / 60.0)
		if race.state == "done" or race.clock > LIMIT:
			_report()
			_next()
			return


func _report() -> void:
	var t: String = tracks[current]
	var finished := race.cars.filter(func(c): return c.finished).size()
	var ok := finished == race.cars.size()
	if not ok:
		failures += 1
	var times := race.finish_order.map(func(c): return "%.1f" % c.finish_time)
	var best := race.cars.map(func(c): return c.best_lap).filter(func(x): return x > 0.0)
	best.sort()
	var drifts: int = race.cars.reduce(func(n, c): return n + c.drift_boosts, 0)
	var branches: int = race.track.alternate_routes.reduce(func(n, route): return n + route.uses, 0)
	var drops: int = race.track.drop_jumps.reduce(func(n, jump): return n + jump.drops, 0)
	print(("     %s: train_hits=%d gate_block_ticks=%d crossing_meet_ticks=%d pad_boosts=%d "
		+ "drift_boosts=%d branch_entries=%d drops=%d") % [
		t, race.track.train_hits, race.track.gate_blocks, race.track.crossing_meets, race.track.pad_hits, drifts,
		branches, drops])
	print("%s %s: length=%d finished=%d/%d clock=%.1f best_lap=%s wrecks=%d times=%s" % [
		"OK  " if ok else "FAIL", t, int(race.track.length), finished, race.cars.size(), race.clock,
		"%.2f" % best[0] if not best.is_empty() else "-", stats.wrecks, ",".join(times)])
	if not ok:
		for c in race.cars:
			if not c.finished:
				print("   stuck: %s dist=%.0f lap=%d off=%.0f lat=%.0f speed=%.0f surface=%s wreck=%.1f" % [c.driver.name, c.race_distance, c.lap, c.offset, c.lateral, c.speed(), c.surface, c.wreck_timer])
