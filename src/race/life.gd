class_name Life
extends Node2D
## What lives round the track, and moves: herds grazing on the land, small animals about it, ants in lines across
## the kitchen counter and the garden, birds crossing the sky or circling high over the desert, and butterflies,
## bees, flies and fairies fluttering near the ground. Each world has its own (LIFE). Laid once with the track from
## a random stream seeded by the track, so a track always has the same; it then moves on a stream of its own, near
## the camera but for the birds in the sky, and not at all when the race shows no effects (headless tests). Only the
## look: nothing alive touches the race.
##
## An animal on the ground keeps to its own patch of land, clear of the road and its walls, the water, the railways
## and the scenery, and takes fright at a car that comes close. What flies is drawn at its height in the Elevation
## levels, so it leans as the scenery does and what stands taller hides it, and its shadow falls on the ground
## below. What flutters near the ground flies over the lower scenery and keeps out of the taller.
##
## Where cars race on a real track there are people too (PEOPLE): spectators along the fence by the start and
## outside the sharpest bends, who cheer the cars past; a marshal at each marshal post, waving a flag as they come;
## photographers at the bends; mechanics and the teams about the paddock; and flags flying in the wind.

## How a kind lives: grazing in a herd on a patch of land; about the land alone or a few together, still for a
## while and then on the move; in a line to and fro (ants); crossing the sky in a flock; circling high up on a
## rising current; fluttering round a spot near the ground; in a crowd along the fence; at a post by the road,
## watching the cars; or, a flag, flying from its pole.
enum How { HERD, ROAM, TRAIL, FLOCK, SOAR, FLUTTER, CROWD, POST, FLAG }

const LIFE_UNIT := 1000.0        ## pixels of road an entry's amount is given per
const BAND := 240.0              ## how far beyond the walls a patch of land may lie, in view of the road
const KEEP_OFF := 6.0            ## the least gap between a patch and the walls, the water or a railway
const TRIES := 30                ## spots tried for each group
const SEE := 900.0               ## only what is this near the camera moves, but for the birds in the sky, which
                                 ## cross it or drift with it: about half the view's diagonal at the race camera's
                                 ## farthest zoom, on a wide screen
const FLUTTER_LEAST := 10.0      ## the smallest loops of what flutters, out from its spot; where there is less room
                                 ## among the scenery standing taller than it flies, it is not
const FLEE := 60.0               ## a car this near frightens an animal on the ground
const FLEE_TIME := Vector2(1.0, 2.2)   ## how long it runs, in seconds: shortest and longest
const FLEE_SPEED := 4.0          ## how many times faster than it walks it runs
const STRIDE := 2.5              ## pixels an animal moves per step of its gait (frames 1 and 2)
const TRAIL_STEP := 9.0          ## between the points of an ants' trail
const TRAIL_POINTS := Vector2i(8, 18)  ## points in a trail, fewest and most
const ANT_GAP := 7.0             ## between the ants on a trail
const ANT_LANE := 1.5            ## either side of a trail, out and back
const SKY := 360.0               ## a flock flies this far past the track's bounds before it is gone a while
const FLOCK_GAP := 14.0          ## between the birds of a flock, a wingspan and more
const AWAY := Vector2(4.0, 25.0) ## how long a flock stays away, in seconds
const WINGS := [0, 1, 2, 1]      ## a wing beat: up, level, down, level
const SHADOW := Color(0.05, 0.04, 0.03, 0.26)   ## as the scenery's
const SHADOW_FADE := 260.0       ## a flying thing's shadow fades out by this height
const CHEER := 130.0             ## a car this near, beyond the road in front of them, sets a spectator cheering
const CHEER_TIME := Vector2(0.8, 2.0)   ## how long a spectator cheers, in seconds: shortest and longest
const IDLE_WAVE := 0.04          ## the chance a second that a spectator waves at nothing in particular
const STAND_OFF := 4.0           ## between the outer edge of a wall and the people along it
const PERSON_GAP := 6.0          ## between the people in a crowd
const START_SPAN := 50.0         ## along the fence either side of the start line, where its crowd stands
const BEND := 0.45               ## a bend turning this far (radians) over BEND_SPAN draws a crowd and photographers,
                                 ## the sharpest first
const BEND_SPAN := 120.0
const POLE := 12.0               ## how high a flag flies
const POLE_X := 2.0              ## from the left of a flag's cell to its pole

## Per world (by theme, or else by the surface its ground is drawn from), what lives there. Each sheet
## (assets/sprites/<sheet>.png) holds a kind in each column and its frames down the column (SheetQuads.GRID):
## - life_grazers: sheep, cow, mountain goat, deer; grazing (head down), then two steps.
## - life_critters: rabbit, hen, crab, lizard; life_crawlers: ant, clockwork beetle, wind-up mouse, ladybird; still,
##   then two steps.
## - life_birds: crow, gull, vulture, bat; life_flyers: butterfly, bumblebee, housefly, fairy; wings up, level, down.
## Each entry gives the sheet and the kind's column (col); how it lives; amount, groups per LIFE_UNIT of road (at
## least one); group, how many in a group [fewest, most]; speed, pixels a second on the move (fluttering, how fast
## it goes round its loops); height, how tall it stands (for its shadow) or [lowest, highest] it flies; reach, how
## far from the middle of its patch or its spot it goes; still and move, [shortest, longest] seconds it keeps still
## and then moves; beat, wing beats a second; near, the scenery it keeps close to; shore, that it keeps to the
## water's edge; sideways, that it walks sideways; flit, how far a bird of a flock strays about its place in it
## (2 px).
const LIFE := {
	# Farmland: sheep and cows grazing, rabbits, hens round the farms, crows overhead.
	"grass": [
		{"sheet": "life_grazers", "col": 0, "how": How.HERD, "amount": 0.45, "group": [4, 9], "speed": 4.0,
			"height": 4.0, "reach": 34.0, "still": [2.0, 9.0], "move": [0.8, 2.5]},
		{"sheet": "life_grazers", "col": 1, "how": How.HERD, "amount": 0.3, "group": [2, 5], "speed": 3.0,
			"height": 7.0, "reach": 40.0, "still": [3.0, 12.0], "move": [1.0, 3.0]},
		{"sheet": "life_critters", "col": 0, "how": How.ROAM, "amount": 0.6, "group": [1, 3], "speed": 30.0,
			"height": 2.0, "reach": 40.0, "still": [1.0, 6.0], "move": [0.2, 0.45]},
		{"sheet": "life_critters", "col": 1, "how": How.ROAM, "amount": 0.5, "group": [3, 6], "speed": 7.0,
			"height": 2.0, "reach": 26.0, "still": [0.5, 3.0], "move": [0.4, 1.5], "near": ["barn", "house", "shed"]},
		{"sheet": "life_birds", "col": 0, "how": How.FLOCK, "amount": 0.2, "group": [3, 7], "speed": 55.0,
			"height": [40.0, 80.0], "beat": 7.0},
	],
	# The enchanted wood: deer in its clearings, rabbits, fairies round the fairy rings and great trees, and bats.
	"fantasy": [
		{"sheet": "life_grazers", "col": 3, "how": How.HERD, "amount": 0.35, "group": [2, 5], "speed": 5.0,
			"height": 6.0, "reach": 36.0, "still": [2.0, 8.0], "move": [0.8, 2.0]},
		{"sheet": "life_critters", "col": 0, "how": How.ROAM, "amount": 0.6, "group": [1, 3], "speed": 30.0,
			"height": 2.0, "reach": 40.0, "still": [1.0, 6.0], "move": [0.2, 0.45]},
		{"sheet": "life_flyers", "col": 3, "how": How.FLUTTER, "amount": 0.5, "group": [1, 3], "speed": 0.35,
			"height": [8.0, 18.0], "reach": 30.0, "beat": 10.0, "near": ["fairyring", "greattree", "stones"]},
		{"sheet": "life_birds", "col": 3, "how": How.FLOCK, "amount": 0.2, "group": [4, 8], "speed": 60.0,
			"height": [25.0, 50.0], "beat": 12.0, "flit": 5.0},
	],
	# The Alps: mountain goats, and crows.
	"alps": [
		{"sheet": "life_grazers", "col": 2, "how": How.HERD, "amount": 0.4, "group": [2, 6], "speed": 4.0,
			"height": 4.0, "reach": 34.0, "still": [2.0, 8.0], "move": [0.8, 2.0]},
		{"sheet": "life_birds", "col": 0, "how": How.FLOCK, "amount": 0.2, "group": [3, 6], "speed": 55.0,
			"height": [40.0, 80.0], "beat": 7.0},
	],
	# The desert: lizards basking by the rocks, darting off; vultures circling.
	"sand": [
		{"sheet": "life_critters", "col": 3, "how": How.ROAM, "amount": 0.7, "group": [1, 2], "speed": 40.0,
			"height": 1.0, "reach": 34.0, "still": [2.0, 9.0], "move": [0.2, 0.5], "near": ["rock", "boulder"]},
		{"sheet": "life_birds", "col": 2, "how": How.SOAR, "amount": 0.15, "group": [1, 3], "speed": 40.0,
			"height": [130.0, 200.0], "beat": 5.0},
	],
	# The beach: crabs scuttling at the water's edge, gulls.
	"beach": [
		{"sheet": "life_critters", "col": 2, "how": How.ROAM, "amount": 0.8, "group": [1, 3], "speed": 12.0,
			"height": 1.0, "reach": 22.0, "still": [0.5, 3.0], "move": [0.5, 2.0], "shore": true,
			"sideways": true},
		{"sheet": "life_birds", "col": 1, "how": How.FLOCK, "amount": 0.25, "group": [2, 5], "speed": 45.0,
			"height": [30.0, 80.0], "beat": 5.0},
	],
	"harbor": [
		{"sheet": "life_birds", "col": 1, "how": How.FLOCK, "amount": 0.3, "group": [2, 5], "speed": 45.0,
			"height": [30.0, 80.0], "beat": 5.0},
	],
	# Gulls between the clouds; no ground below for a shadow.
	"heaven": [
		{"sheet": "life_birds", "col": 1, "how": How.FLOCK, "amount": 0.25, "group": [2, 5], "speed": 45.0,
			"height": [30.0, 80.0], "beat": 5.0},
	],
	"hell": [
		{"sheet": "life_birds", "col": 3, "how": How.FLOCK, "amount": 0.3, "group": [4, 9], "speed": 60.0,
			"height": [25.0, 60.0], "beat": 12.0, "flit": 5.0},
	],
	# The kitchen counter: ants to and from the bread board, flies.
	"tiny": [
		{"sheet": "life_crawlers", "col": 0, "how": How.TRAIL, "amount": 0.5, "group": [1, 1], "speed": 9.0,
			"height": 0.5, "near": ["board", "plate", "fruitbowl"]},
		{"sheet": "life_flyers", "col": 2, "how": How.FLUTTER, "amount": 0.5, "group": [1, 2], "speed": 1.2,
			"height": [6.0, 14.0], "reach": 40.0, "beat": 30.0},
	],
	"toys": [
		{"sheet": "life_crawlers", "col": 2, "how": How.ROAM, "amount": 0.5, "group": [1, 2], "speed": 24.0,
			"height": 2.0, "reach": 50.0, "still": [1.0, 5.0], "move": [0.8, 2.0]},
	],
	"clockwork": [
		{"sheet": "life_crawlers", "col": 1, "how": How.ROAM, "amount": 0.6, "group": [1, 3], "speed": 6.0,
			"height": 2.0, "reach": 34.0, "still": [2.0, 6.0], "move": [1.5, 4.0]},
	],
	# The giant garden: butterflies and bees, ladybirds and ants.
	"giant": [
		{"sheet": "life_flyers", "col": 0, "how": How.FLUTTER, "amount": 0.5, "group": [1, 2], "speed": 0.3,
			"height": [10.0, 24.0], "reach": 50.0, "beat": 8.0},
		{"sheet": "life_flyers", "col": 1, "how": How.FLUTTER, "amount": 0.4, "group": [1, 3], "speed": 0.7,
			"height": [8.0, 16.0], "reach": 40.0, "beat": 24.0},
		{"sheet": "life_crawlers", "col": 3, "how": How.ROAM, "amount": 0.6, "group": [1, 2], "speed": 5.0,
			"height": 1.0, "reach": 26.0, "still": [2.0, 7.0], "move": [1.0, 3.0]},
		{"sheet": "life_crawlers", "col": 0, "how": How.TRAIL, "amount": 0.3, "group": [1, 1], "speed": 9.0,
			"height": 0.5},
	],
}

## Where cars race on a real track: who is about it (see the top), in every world where people would be. Each entry
## is as in LIFE, with: col -1 for a crowd of every kind in the sheet (life_people: spectators in a red shirt, a
## blue jacket, a yellow raincoat and a green shirt; arms down, waving, cheering; life_crew: a mechanic, a marshal
## with a flag, a photographer and a team member with a clipboard; still, then two poses at work; life_flags: a
## chequered flag, a team flag, a castle banner and a windsock, rippling); where, "start" for the start line or
## "bends" for the outside of the sharpest bends; count, how many groups (instead of amount), on alternate sides
## at the start; each, one group at every piece of that scenery; watch, how near a car comes, beyond the road in
## front of them, before a marshal or a photographer gets to work.
const PEOPLE := [
	{"sheet": "life_people", "col": -1, "how": How.CROWD, "where": "start", "count": 2, "group": [10, 16],
		"height": 5.0},
	{"sheet": "life_people", "col": -1, "how": How.CROWD, "where": "bends", "amount": 0.5, "group": [5, 10],
		"height": 5.0},
	{"sheet": "life_crew", "col": 1, "how": How.POST, "each": "marshal", "height": 5.0, "watch": 120.0, "beat": 4.0},
	{"sheet": "life_crew", "col": 2, "how": How.POST, "where": "bends", "amount": 0.3, "height": 5.0,
		"watch": 150.0, "beat": 2.0},
	{"sheet": "life_crew", "col": 0, "how": How.ROAM, "amount": 0.4, "group": [2, 4], "speed": 8.0, "height": 5.0,
		"reach": 34.0, "still": [2.0, 8.0], "move": [1.0, 3.0], "near": ["transporter", "gazebo"]},
	{"sheet": "life_crew", "col": 3, "how": How.ROAM, "amount": 0.3, "group": [1, 3], "speed": 9.0, "height": 5.0,
		"reach": 40.0, "still": [2.0, 6.0], "move": [1.0, 3.0], "near": ["transporter", "gazebo"]},
	{"sheet": "life_flags", "col": 0, "how": How.FLAG, "where": "start", "count": 2, "beat": 7.0},
	{"sheet": "life_flags", "col": 1, "how": How.FLAG, "amount": 0.6, "reach": 4.0, "beat": 6.0,
		"near": ["gazebo", "transporter"]},
]
## The worlds where people come to watch: those of real size with ground to stand on.
const PEOPLED := ["grass", "fantasy", "alps", "sand", "beach", "harbor"]
## A castle flies banners at its start instead of chequered flags, and on the tracks by the sea a windsock stands
## there.
const FLAGS := {"castle": 2, "beach": 3, "harbor": 3}

var active := true:              ## off when the race shows no effects (headless tests)
	set(value):
		active = value
		set_process(value)
var camera := Vector2.INF        ## the middle of the view (Track.update_prop_depth); INF: everything moves

var _track: Track
var _rng := RandomNumberGenerator.new()    ## lays the groups
var _anim := RandomNumberGenerator.new()   ## moves them
var _groups: Array[_Group] = []
var _ground: _Layer              ## what lives on the ground, and every shadow
var _layers: Array[_Layer] = []
var _far := 0.0                  ## the farthest a wall stands from the middle of its road
var _time := 0.0
var _wind := Vector2.RIGHT       ## where the flags fly
var _bends: Array[Vector2] = []  ## the sharpest bends, sharpest first: (offset of the apex, side of the outside)
var _bend_used := {}             ## how many groups of each kind stand at a bend so far: "sheet/col" -> count
static var _bodies := {}         ## how far each kind's sprites reach (_body): "sheet/col" -> pixels


func build(track: Track) -> void:
	_track = track
	_rng.seed = hash(track.id + "/life")
	_anim.seed = _rng.randi()
	for i in track.centre.size():
		var o := float(i) / track.centre.size() * track.length
		_far = maxf(_far, maxf(track.edge_reach(o, 1.0), track.edge_reach(o, -1.0)))
	_far += track.wall_width() / 2.0
	_ground = _Layer.new()
	_ground.life = self
	add_child(_ground)
	_layers.append(_ground)
	var theme: String = track.data.get("theme", "")
	var world: String = theme if LIFE.has(theme) else track.ground_look.get("surface", "")
	var listed: Array = LIFE.get(world, []).duplicate()
	if world in PEOPLED:
		_wind = Vector2.from_angle(_rng.randf() * TAU)
		_bends = _sharp_bends()
		for e: Dictionary in PEOPLE:
			if e.sheet == "life_flags" and e.get("where", "") == "start":
				e = e.duplicate()
				e.col = _start_flag(theme, world)
			listed.append(e)
	for e: Dictionary in listed:
		if e.has("each"):
			for prop in track.props:
				if prop.kind == e.each:
					var g := _lay(e, prop)
					if g != null:
						_groups.append(g)
			continue
		var groups: int = e.count if e.has("count") else maxi(1, roundi(float(e.amount) * track.length / LIFE_UNIT))
		for k in groups:
			var g := _lay(e, {}, k)
			if g != null:
				_groups.append(g)


## The kind of flag (its column in life_flags) flying at the start of a track of `theme` in `world`: chequered
## flags, but for a castle's banners and a windsock by the sea (FLAGS).
static func _start_flag(theme: String, world: String) -> int:
	return FLAGS.get(theme, FLAGS.get(world, 0))


func _process(dt: float) -> void:
	advance(dt)


## Moves everything on by `dt` seconds.
func advance(dt: float) -> void:
	_time += dt
	var cars := PackedVector2Array()
	for car: Node2D in _track.cars:
		cars.append(car.global_position)   # the track lies at the origin of the race's world
	for g in _groups:
		match g.how:
			How.HERD, How.ROAM:
				if _in_view(g.centre, g.reach):
					_walk(g, dt, cars)
			How.TRAIL:
				if _in_view(g.centre, g.reach):
					_march(g, dt)
			How.FLOCK:
				_fly(g, dt)
			How.SOAR:
				_soar(g, dt)
			How.FLUTTER:
				if _in_view(g.centre, g.reach):
					_flutter(g, dt)
			How.CROWD:
				if _in_view(g.centre, g.reach):
					_cheer(g, dt, cars)
			How.POST:
				if _in_view(g.centre, g.reach):
					_watch(g, cars)
			How.FLAG:
				if _in_view(g.centre, g.reach):
					_ripple(g)
	for layer in _layers:
		layer.queue_redraw()


## Where each animal or person on the ground stands, and each flag's pole (tests).
func on_ground() -> PackedVector2Array:
	var out := PackedVector2Array()
	for g in _groups:
		if not g.how in [How.FLOCK, How.SOAR, How.FLUTTER]:
			for a in g.agents:
				out.append(a.pos)
	return out


## The groups of each kind (tests): "sheet/col" -> how many groups.
func kinds() -> Dictionary:
	var out := {}
	for g in _groups:
		var key := "%s/%d" % [g.e.sheet, g.e.col]
		out[key] = int(out.get(key, 0)) + 1
	return out


## The entry's `index`th group of its kind (beside `by`, the scenery it stands at, for an entry laid at each), or
## null if there is no room for it.
func _lay(e: Dictionary, by: Dictionary = {}, index := 0) -> _Group:
	var g := _Group.new()
	g.e = e
	g.how = e.how
	g.texture = Art.tex(e.sheet)
	var cell := g.texture.get_size() / Vector2(SheetQuads.GRID)
	for col in SheetQuads.GRID.x:
		for row in SheetQuads.GRID.y:
			g.cells.append(Rect2(Vector2(float(col), float(row)) * cell, cell))
	g.speed = e.get("speed", 0.0)
	g.reach = e.get("reach", 30.0)
	if g.how == How.FLAG:
		g.pivot = Vector2(-POLE_X, -cell.y * 0.5)
	g.clear = _body(g)
	var size: Array = e.get("group", [1, 1])
	var count := _rng.randi_range(size[0], size[1])
	match g.how:
		How.HERD, How.ROAM:
			if _track.ground_look.get("texture") == null:
				return null
			g.centre = _patch(g, g.reach)
			if not g.centre.is_finite():
				return null
			g.height = e.height
			g.props = _props_near(g.centre, g.reach + g.clear + 1.0)
			for k in count:
				var a := _agent(g)
				a.pos = _free_spot(g)
				a.dir = Vector2.from_angle(_rng.randf() * TAU)
				a.timer = _rng.randf_range(0.0, e.still[1])
				a.side = 1.0 if _rng.randf() < 0.5 else -1.0
				g.agents.append(a)
			_ground.groups.append(g)
		How.TRAIL:
			if not _trail(g):
				return null
			g.height = e.height
			for k in floori(g.length * 2.0 / ANT_GAP):
				var a := _agent(g)
				a.walked = k * ANT_GAP + _rng.randf_range(-1.5, 1.5)
				g.agents.append(a)
			_march(g, 0.0)
			_ground.groups.append(g)
		How.FLOCK, How.SOAR, How.FLUTTER:
			g.height = roundf(_rng.randf_range(e.height[0], e.height[1]))
			if g.how == How.FLUTTER:
				g.centre = _patch(g, g.reach)
				if not g.centre.is_finite():
					return null
				# Its loops reach `reach` across and along from its spot: smaller where taller scenery stands near.
				g.reach = minf(g.reach, (_headroom(g.centre, g.height) - g.clear) / sqrt(2.0))
			else:
				var b := _track.bounds
				g.centre = b.position + b.size * Vector2(_rng.randf(), _rng.randf())
				g.heading = Vector2.from_angle(_rng.randf() * TAU)
			var spin := 1.0 if _rng.randf() < 0.5 else -1.0   # birds on one rising current circle the same way
			for k in count:
				var a := _agent(g)
				a.phase = _rng.randf()
				a.side = spin
				match g.how:
					How.FLOCK:
						a.offset = _flock_place(g.agents, count)
					How.SOAR:
						a.offset = Vector2(_rng.randf_range(45.0, 100.0), _rng.randf() * TAU)   # radius, angle
					How.FLUTTER:
						a.offset = Vector2(_rng.randf_range(0.6, 1.4), _rng.randf_range(0.6, 1.4))   # its paces
				g.agents.append(a)
			if g.how == How.FLOCK and _rng.randf() < 0.5:
				g.wait = _rng.randf_range(0.0, AWAY.y)
			var layer := _Layer.new()
			layer.life = self
			layer.groups.append(g)
			if g.how != How.FLUTTER and not _track.bridges.is_empty():
				# Birds fly higher than a bridge's deck and the cars on it, which draw over every level of the
				# scenery: where there is one, birds draw over it all.
				layer.z_index = Track.DECK_Z + 2 - Elevation.OVER_CARS_Z
			_track.elevation.level(g.height).add_child(layer)
			_layers.append(layer)
			match g.how:
				How.FLOCK:
					_fly(g, 0.0)
				How.SOAR:
					_soar(g, 0.0)
				How.FLUTTER:
					_flutter(g, 0.0)
		How.CROWD:
			if not _crowd(g, count, index):
				return null
			_ground.groups.append(g)
		How.POST:
			var at := _post(g, by)
			if not at.is_finite():
				return null
			var a := _agent(g)
			a.pos = at
			_face_road(a)
			a.phase = _rng.randf()
			g.agents.append(a)
			g.centre = at
			g.reach = 0.0
			g.height = e.height
			_ground.groups.append(g)
		How.FLAG:
			var at := _flag_spot(g, index)
			if not at.is_finite():
				return null
			var a := _agent(g)
			a.pos = at
			a.dir = _wind.rotated(-PI / 2.0)   # the flag's cloth runs to the right of its cell
			a.phase = _rng.randf()
			g.agents.append(a)
			g.centre = at
			g.reach = 0.0
			g.height = POLE
			var layer := _Layer.new()
			layer.life = self
			layer.groups.append(g)
			_track.elevation.level(POLE).add_child(layer)
			_layers.append(layer)
			_ripple(g)
	return g


## How far the group's sprites reach from where each stands, turned any way and in any frame: to the far corner of
## their farthest pixel that is not see-through; for a crowd, the most of any kind in its sheet. Each kind is
## measured once (_bodies).
func _body(g: _Group) -> float:
	var most := 0.0
	for col in SheetQuads.GRID.x:
		if int(g.e.col) >= 0 and col != int(g.e.col):
			continue
		var key := "%s/%d" % [g.e.sheet, col]
		if not _bodies.has(key):
			var img := g.texture.get_image()
			if img.is_compressed():
				img.decompress()
			var far := 0.0
			for row in SheetQuads.GRID.y:
				var cell := g.cells[col * SheetQuads.GRID.y + row]
				var corner := g.pivot if g.pivot.is_finite() else -cell.size * 0.5
				for y in int(cell.size.y):
					for x in int(cell.size.x):
						if img.get_pixel(int(cell.position.x) + x, int(cell.position.y) + y).a > 0.5:
							far = maxf(far, (corner + Vector2(x + 0.5, y + 0.5)).length() + sqrt(0.5))
			_bodies[key] = far
		most = maxf(most, _bodies[key])
	return most


## A new member of the group: of the entry's kind, or any kind in its sheet for a crowd.
func _agent(g: _Group) -> _Agent:
	var a := _Agent.new()
	a.col = int(g.e.col) if int(g.e.col) >= 0 else _rng.randi() % SheetQuads.GRID.x
	return a


## The sharpest bends, sharpest first: the offset of each apex, and which side (lateral sign) is its outside.
func _sharp_bends() -> Array[Vector2]:
	var step := 30.0
	var n := floori(_track.length / step)
	var turns := PackedFloat32Array()
	for i in n:
		var o := i * step
		turns.append(wrapf(_track.tangent_at(o + BEND_SPAN * 0.5).angle() - _track.tangent_at(o - BEND_SPAN * 0.5).angle(),
			-PI, PI))
	var found: Array[Vector2] = []
	var sharpness := {}
	for i in n:
		var t := absf(turns[i])
		if t >= BEND and t >= absf(turns[posmod(i - 1, n)]) and t > absf(turns[(i + 1) % n]):
			var apex := Vector2(i * step, -signf(turns[i]))
			found.append(apex)
			sharpness[apex] = t
	found.sort_custom(func(a: Vector2, b: Vector2) -> bool: return sharpness[a] > sharpness[b])
	return found


## The next sharp bend for a group of the entry's kind, one it has not stood at yet; Vector2.INF if none is left.
func _next_bend(e: Dictionary) -> Vector2:
	var key := "%s/%d" % [e.sheet, e.col]
	var used: int = _bend_used.get(key, 0)
	_bend_used[key] = used + 1
	return _bends[used] if used < _bends.size() else Vector2.INF


## Where a person may stand beside the road at offset `o` on `side`, `back` beyond the wall's outer edge.
func _by_wall(o: float, side: float, back: float) -> Vector2:
	var reach := _track.edge_reach(o, side) + _track.wall_width() * 0.5 + STAND_OFF + back
	return _track.point_at(o) + _track.right_at(o) * side * reach


## Whether a person of the group can stand at `p`: beyond the walls of every stretch of road, as planned and as
## drawn, off the water and the railways, their body (or a flag's cloth) clear of the walls and the scenery, and
## clear of the others: those of the group so far and everyone already standing.
func _room_for(g: _Group, p: Vector2, others: Array[_Agent]) -> bool:
	if _track.inside_walls(p, -(_track.wall_width() * 0.5 + 1.0)) or _track.on_water(p, 2.0) \
			or _track.on_railway(p, 2.0) or _in_props(p, g.clear) \
			or _track.near_wall(p, _track.wall_width() * 0.5 + g.clear):
		return false
	for a in others:
		if a.pos.distance_to(p) < PERSON_GAP * 0.75:
			return false
	return not _near_people(p, PERSON_GAP * 0.75)


## Turns a person to face the road in front of them, and notes how far its middle is.
func _face_road(a: _Agent) -> void:
	var road := _track.point_at(_track.offset_of(a.pos))
	a.dir = (road - a.pos).normalized()
	a.road = a.pos.distance_to(road)


## Spectators in a row or two along the fence, at the start line (the `index`th crowd there on alternate sides) or
## outside a sharp bend; false if there is no room.
func _crowd(g: _Group, count: int, index: int) -> bool:
	var at := Vector2(_rng.randf_range(-START_SPAN, START_SPAN), 1.0 if index % 2 == 0 else -1.0)
	if g.e.where == "bends":
		at = _next_bend(g.e)
		if not at.is_finite():
			return false
	var span := count * PERSON_GAP * 0.5
	var o := at.x - span
	while o < at.x + span:
		var p := _by_wall(o, at.y, _rng.randf_range(0.0, 1.0) + (PERSON_GAP if _rng.randf() < 0.3 else 0.0))
		if _room_for(g, p, g.agents):
			var a := _agent(g)
			a.pos = p
			_face_road(a)
			a.phase = _rng.randf()
			a.side = 1.0 if _rng.randf() < 0.6 else -1.0   # cheers with both arms up, or waves one
			g.agents.append(a)
		o += PERSON_GAP * _rng.randf_range(0.7, 1.1)
	if g.agents.size() < 2:
		return false
	g.centre = _track.point_at(at.x)
	for a in g.agents:
		g.reach = maxf(g.reach, a.pos.distance_to(g.centre))
	g.height = g.e.height
	return true


## Where a marshal or a photographer stands: right beside the marshal post `by`, along the road either way or else
## behind it, or outside a sharp bend, a little back from the wall. INF if there is no room.
func _post(g: _Group, by: Dictionary) -> Vector2:
	var none: Array[_Agent] = []
	if not by.is_empty():
		var o := _track.offset_of(by.pos)
		var along := _track.tangent_at(o)
		var back: Vector2 = (by.pos - _track.point_at(o)).normalized()
		for dir: Vector2 in [along, -along, (along + back).normalized(), (back - along).normalized(), back]:
			if dir.is_zero_approx():
				continue   # a post on the centre line has no behind
			var p: Vector2 = by.pos
			while _track.prop_gap(by, p) < g.clear + 1.0:
				p += dir
			if _room_for(g, p, none):
				return p
		return Vector2.INF
	var at := _next_bend(g.e)
	if not at.is_finite():
		return Vector2.INF
	for k in 6:
		var p := _by_wall(at.x + _rng.randf_range(-30.0, 30.0), at.y, PERSON_GAP * 2.0)
		if _room_for(g, p, none) and not _near_people(p, PERSON_GAP):
			return p
	return Vector2.INF


## Whether anyone already standing, or a flag's pole, is within `gap` of `p`.
func _near_people(p: Vector2, gap: float) -> bool:
	for g in _groups:
		if g.how in [How.CROWD, How.POST, How.FLAG]:
			for a in g.agents:
				if a.pos.distance_to(p) < gap:
					return true
	return false


## A flag's pole: behind the crowd beside the start line (the `index`th flag there on alternate sides, or on the
## other side where its own has no room), or by the scenery the entry names. INF if there is no room.
func _flag_spot(g: _Group, index: int) -> Vector2:
	var none: Array[_Agent] = []
	if g.e.get("where", "") == "start":
		var side := 1.0 if index % 2 == 0 else -1.0
		for s: float in [side, -side]:
			for k in 16:
				var p := _by_wall(float(k) * 6.0 * (1.0 if k % 2 == 0 else -1.0), s, PERSON_GAP * 2.0)
				if _room_for(g, p, none) and not _near_people(p, PERSON_GAP):
					return p
		return Vector2.INF
	return _patch(g, g.reach)


## A bird's place in a flock of `count`, FLOCK_GAP or more from the others where there is room.
func _flock_place(others: Array[_Agent], count: int) -> Vector2:
	var radius := FLOCK_GAP * sqrt(float(count))
	var p := Vector2.ZERO
	for k in 12:
		p = Vector2.from_angle(_rng.randf() * TAU) * radius * sqrt(_rng.randf())
		if others.all(func(a: _Agent) -> bool: return a.offset.distance_to(p) >= FLOCK_GAP):
			break
	return p


## A spot for a patch of land `reach` across for the group: in view of the road and clear (_clear), its middle clear
## of the scenery by the group's body, and off the other patches; round the scenery its entry names, or at the
## water's edge if it keeps to the shore. For what flutters, room for its smallest loops among the scenery standing
## taller than it flies. INF if there is none.
func _patch(g: _Group, reach: float) -> Vector2:
	var e := g.e
	var near: Array = e.get("near", [])
	var by: Array[Dictionary] = []
	for prop in _track.props:
		if prop.kind in near:
			by.append(prop)
	if not near.is_empty() and by.is_empty():
		return Vector2.INF
	var shore: bool = e.get("shore", false)
	for k in TRIES * (4 if shore else 1):
		var p: Vector2
		if not by.is_empty():
			var prop: Dictionary = by[_rng.randi() % by.size()]
			p = prop.pos + Vector2.from_angle(_rng.randf() * TAU) * (float(prop.size) * 0.5 + reach * 0.7 + 6.0)
		else:
			var o := _rng.randf() * _track.length
			var side := 1.0 if _rng.randf() < 0.5 else -1.0
			p = _track.point_at(o) + _track.right_at(o) * side * (_far + KEEP_OFF + reach + _rng.randf() * BAND)
		if not _clear(p, reach) or (shore and not _track.on_water(p, reach + 30.0)) or _taken(p, reach, g.clear):
			continue
		if g.how == How.FLUTTER and _headroom(p, g.height) < g.clear + FLUTTER_LEAST * sqrt(2.0):
			continue
		return p
	return Vector2.INF


## Whether the land within `r` of `p` is clear for an animal: beyond the walls of every stretch of road, off the
## water and the railways.
func _clear(p: Vector2, r: float) -> bool:
	var o := _track.offset_of(p)
	if p.distance_to(_track.point_at(o)) - r < _far + KEEP_OFF:
		return false
	return not _track.on_water(p, r + KEEP_OFF) and not _track.on_railway(p, r + KEEP_OFF)


## Whether a patch at `p`, `reach` across, would overlap another's (or a post, or a flag's pole), or its middle stand
## within `clear` of the scenery.
func _taken(p: Vector2, reach: float, clear: float) -> bool:
	for g in _groups:
		if g.how in [How.HERD, How.ROAM, How.TRAIL, How.FLUTTER, How.POST, How.FLAG] \
				and p.distance_to(g.centre) < reach + g.reach + 8.0:
			return true
	return _in_props(p, clear)


## The scenery whose footprint comes within `reach` of `p`.
func _props_near(p: Vector2, reach: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for prop in _track.props:
		if _track.prop_gap(prop, p) < reach:
			out.append(prop)
	return out


## How far from `p` the nearest scenery that stands taller than `height` is: INF if there is none.
func _headroom(p: Vector2, height: float) -> float:
	var room := INF
	for prop in _track.props:
		if prop.height > height:
			room = minf(room, _track.prop_gap(prop, p))
	return room


## Whether an animal of the group at `p` would stand in the scenery on its patch, or nearer it than its clearance.
func _in_scenery(g: _Group, p: Vector2) -> bool:
	for prop in g.props:
		if _track.prop_gap(prop, p) < g.clear:
			return true
	return false


## A spot on the group's patch, off its scenery.
func _free_spot(g: _Group) -> Vector2:
	for k in 12:
		var p := g.centre + Vector2.from_angle(_rng.randf() * TAU) * g.reach * 0.8 * sqrt(_rng.randf())
		if not _in_scenery(g, p):
			return p
	return g.centre


## An ants' trail: from beside the scenery the entry names (or anywhere clear), wandering off across the ground.
## False if there is no room for one.
func _trail(g: _Group) -> bool:
	for k in TRIES:
		var start := _patch(g, 6.0)
		if not start.is_finite():
			return false
		var path := PackedVector2Array([start])
		var heading := _rng.randf() * TAU
		var n := _rng.randi_range(TRAIL_POINTS.x, TRAIL_POINTS.y)
		while path.size() < n:
			heading += _rng.randf_range(-0.45, 0.45)
			var p := path[-1] + Vector2.from_angle(heading) * TRAIL_STEP
			if not _clear(p, 3.0) or _in_props(p, g.clear):
				break
			path.append(p)
		if path.size() < TRAIL_POINTS.x:
			continue
		g.path = path
		g.length = (path.size() - 1) * TRAIL_STEP
		g.centre = path[path.size() / 2]
		g.reach = g.length * 0.5 + 4.0
		return true
	return false


## Whether `p` lies within `clear` of any of the scenery.
func _in_props(p: Vector2, clear: float) -> bool:
	for prop in _track.props:
		if _track.prop_gap(prop, p) < clear:
			return true
	return false


## Grazing or roaming: each still a while, then on the move a while, and running from a car that comes close.
func _walk(g: _Group, dt: float, cars: PackedVector2Array) -> void:
	var e := g.e
	var near := PackedVector2Array()
	for c in cars:
		if c.distance_to(g.centre) < g.reach + FLEE:
			near.append(c)
	for a in g.agents:
		for c in near:
			if a.fear <= 0.0 and a.pos.distance_to(c) < FLEE:
				a.fear = _anim.randf_range(FLEE_TIME.x, FLEE_TIME.y)
				a.dir = (a.pos - c).normalized().rotated(_anim.randf_range(-0.5, 0.5))
				a.moving = true
		var speed := g.speed
		if a.fear > 0.0:
			a.fear -= dt
			speed *= FLEE_SPEED
			if a.fear <= 0.0:
				a.moving = false
				a.timer = _anim.randf_range(e.still[0], e.still[1])
		else:
			a.timer -= dt
			if a.timer <= 0.0:
				a.moving = not a.moving
				if a.moving:
					a.timer = _anim.randf_range(e.move[0], e.move[1])
					a.dir = a.dir.rotated(_anim.randf_range(-1.2, 1.2))
					if a.pos.distance_to(g.centre) > g.reach * 0.6:
						a.dir = (g.centre - a.pos).normalized().rotated(_anim.randf_range(-0.6, 0.6))
				else:
					a.timer = _anim.randf_range(e.still[0], e.still[1])
		if a.moving:
			var step := (a.dir.orthogonal() * a.side if e.get("sideways", false) else a.dir) * speed * dt
			var next := a.pos + step
			if next.distance_to(g.centre) > g.reach or _in_scenery(g, next):
				# The edge of its patch, or the scenery: it turns back.
				a.dir = (g.centre - a.pos).normalized().rotated(_anim.randf_range(-0.8, 0.8))
			else:
				a.pos = next
				a.walked += step.length()
		a.frame = 1 + int(a.walked / STRIDE) % 2 if a.moving else 0


## Ants along their trail, out on one side and back on the other.
func _march(g: _Group, dt: float) -> void:
	for a in g.agents:
		a.walked = fposmod(a.walked + g.speed * dt, g.length * 2.0)
		var back := a.walked > g.length
		var s := g.length * 2.0 - a.walked if back else a.walked
		var i := mini(int(s / TRAIL_STEP), g.path.size() - 2)
		var along := (g.path[i + 1] - g.path[i]) / TRAIL_STEP
		a.dir = -along if back else along
		a.pos = g.path[i] + along * (s - i * TRAIL_STEP) + a.dir.orthogonal() * ANT_LANE
		a.frame = 1 + int(a.walked / STRIDE) % 2


## A flock across the sky, turning a little as it goes; past the edge of the sky it is gone a while, then comes
## back from somewhere else.
func _fly(g: _Group, dt: float) -> void:
	if g.wait > 0.0:
		g.wait -= dt
		if g.wait > 0.0:
			return
		_come_back(g)
	g.heading = g.heading.rotated(sin(_time * 0.3 + g.agents[0].phase * TAU) * 0.2 * dt)
	g.centre += g.heading * g.speed * dt
	if not _track.bounds.grow(SKY).has_point(g.centre):
		g.wait = _anim.randf_range(AWAY.x, AWAY.y)
		return
	var beat: float = g.e.beat
	for a in g.agents:
		var flit: float = g.e.get("flit", 2.0)
		a.pos = g.centre + a.offset.rotated(g.heading.angle()) + Vector2(sin(_time * 1.3 * flit + a.phase * TAU),
			cos(_time * 1.1 * flit + a.phase * TAU)) * flit
		a.dir = g.heading
		# Now and then a bird glides, its wings level.
		var gliding := sin(_time * 0.8 + a.phase * TAU) > 0.4
		a.frame = 1 if gliding else WINGS[int(_time * beat + a.phase * 4.0) % WINGS.size()]


func _come_back(g: _Group) -> void:
	var b := _track.bounds.grow(SKY)
	var edge := _anim.randi() % 4
	var t := _anim.randf()
	match edge:
		0:
			g.centre = Vector2(lerpf(b.position.x, b.end.x, t), b.position.y)
		1:
			g.centre = Vector2(lerpf(b.position.x, b.end.x, t), b.end.y)
		2:
			g.centre = Vector2(b.position.x, lerpf(b.position.y, b.end.y, t))
		_:
			g.centre = Vector2(b.end.x, lerpf(b.position.y, b.end.y, t))
	g.centre = g.centre.clamp(b.position + Vector2.ONE, b.end - Vector2.ONE)
	var over := _track.bounds.position + _track.bounds.size * Vector2(_anim.randf(), _anim.randf())
	g.heading = (over - g.centre).normalized()


## Birds circling on a rising current that drifts on the wind: wings level, beating now and then.
func _soar(g: _Group, dt: float) -> void:
	g.centre += g.heading * 4.0 * dt
	var b := _track.bounds
	if not b.has_point(g.centre):
		g.heading = (b.get_center() - g.centre).normalized()
	var beat: float = g.e.beat
	for a in g.agents:
		var radius := a.offset.x
		a.offset.y += g.speed / radius * dt * a.side
		a.pos = g.centre + Vector2.from_angle(a.offset.y) * radius
		a.dir = Vector2.from_angle(a.offset.y + PI / 2.0 * a.side)
		var flapping := fposmod(_time + a.phase * 20.0, 14.0) < 1.2
		a.frame = WINGS[int(_time * beat) % WINGS.size()] if flapping else 1


## Fluttering round a spot, each on its own looping path.
func _flutter(g: _Group, dt: float) -> void:
	var beat: float = g.e.beat
	for a in g.agents:
		var t := _time * g.speed
		var was := a.pos
		a.pos = g.centre + Vector2(sin(t * a.offset.x + a.phase * TAU), sin(t * a.offset.y * 1.3 + a.phase * 9.0)) \
			* g.reach
		if dt > 0.0 and a.pos != was:
			a.dir = (a.pos - was).normalized()
		elif a.dir == Vector2.ZERO:
			a.dir = Vector2.UP
		a.frame = WINGS[int(_time * beat + a.phase * 4.0) % WINGS.size()]


## Spectators cheer a car coming by, each starting as it reaches them, and now and then one waves at nothing.
func _cheer(g: _Group, dt: float, cars: PackedVector2Array) -> void:
	var near := PackedVector2Array()
	for c in cars:
		if c.distance_to(g.centre) < g.reach + CHEER:
			near.append(c)
	for a in g.agents:
		a.timer -= dt
		for c in near:
			if a.timer <= 0.0 and a.pos.distance_to(c) < a.road + CHEER:
				a.timer = _anim.randf_range(CHEER_TIME.x, CHEER_TIME.y)
		if a.timer <= 0.0 and _anim.randf() < IDLE_WAVE * dt:
			a.timer = 1.0
		if a.timer <= 0.0:
			a.frame = 0
		elif a.side > 0.0:
			a.frame = 1 + int((_time + a.phase) * 3.0) % 2
		else:
			a.frame = int((_time + a.phase) * 3.0) % 2


## A marshal waves the flag at a car coming by; a photographer takes its picture.
func _watch(g: _Group, cars: PackedVector2Array) -> void:
	var a := g.agents[0]
	var watch: float = g.e.watch
	var busy := false
	for c in cars:
		if c.distance_to(a.pos) < a.road + watch:
			busy = true
	a.frame = 1 + int((_time + a.phase) * float(g.e.beat)) % 2 if busy else 0


## A flag ripples in the wind.
func _ripple(g: _Group) -> void:
	for a in g.agents:
		a.frame = WINGS[int(_time * float(g.e.beat) + a.phase * 4.0) % WINGS.size()]


func _in_view(p: Vector2, reach: float) -> bool:
	return not camera.is_finite() or p.distance_to(camera) < SEE + reach


func _draw_layer(layer: _Layer) -> void:
	if layer == _ground and _track.ground_look.get("texture") != null:
		for g in _groups:
			if g.wait > 0.0 or not _in_view(g.centre, g.reach + 300.0):
				continue
			var flying := g.how in [How.FLOCK, How.SOAR, How.FLUTTER]
			var shade := SHADOW
			if flying:
				shade.a *= clampf(1.0 - g.height / SHADOW_FADE, 0.0, 1.0)
			if shade.a < 0.02:
				continue
			for a in g.agents:
				_sprite(layer, g, a, a.pos + Track.SUN_SHADOW * g.height, shade)
	for g in layer.groups:
		if g.wait > 0.0 or not _in_view(g.centre, g.reach + 300.0):
			continue
		for a in g.agents:
			_sprite(layer, g, a, a.pos, Color.WHITE)
	layer.draw_set_transform(Vector2.ZERO)


func _sprite(layer: _Layer, g: _Group, a: _Agent, at: Vector2, col: Color) -> void:
	var src := g.cells[a.col * SheetQuads.GRID.y + a.frame]
	layer.draw_set_transform(at, a.dir.angle() + PI / 2.0)
	var corner := g.pivot if g.pivot.is_finite() else -src.size * 0.5
	layer.draw_texture_rect_region(g.texture, Rect2(corner, src.size), src, col)


## One group of one kind: a herd, a few small animals, a trail of ants, a flock, a few birds circling or a few
## flying insects round a spot.
class _Group:
	var e: Dictionary
	var how := 0
	var texture: Texture2D
	var cells: Array[Rect2] = []   ## the frames of every kind in its sheet, a kind's together
	var centre := Vector2.ZERO     ## the middle of its patch or its spot; a flock's middle; a rising current
	var reach := 0.0
	var height := 0.0              ## how tall it stands, or how high it flies
	var speed := 0.0
	var agents: Array[_Agent] = []
	var props: Array[Dictionary] = []   ## the scenery on its patch
	var clear := 0.0                    ## how far its sprites reach (_body), which it keeps clear of the scenery
	var path := PackedVector2Array()    ## an ants' trail
	var length := 0.0                   ## of the trail
	var heading := Vector2.RIGHT        ## where a flock is going, or a rising current drifting
	var pivot := Vector2.INF            ## where its sprites' corner lies from where they stand: INF, centred
	var wait := 0.0                     ## while a flock is gone: seconds before it comes back


## One animal or person: where it is and faces, the frame it shows, and what it is doing.
class _Agent:
	var pos := Vector2.ZERO
	var dir := Vector2.UP
	var col := 0           ## its kind: the column of its sheet
	var frame := 0
	var moving := false
	var timer := 0.0       ## seconds left keeping still or on the move
	var fear := 0.0        ## seconds left running from a car
	var walked := 0.0      ## how far it has walked, for its gait; an ant's place on its trail
	var side := 1.0        ## which way a crab goes, or a bird circles
	var phase := 0.0       ## its own place in the beat of its wings or its path
	var offset := Vector2.ZERO   ## its place in its flock; a circling bird's radius and angle; a flutter's paces
	var road := 0.0        ## how far a person stands from the middle of the road in front of them


## Draws the groups given to it, each frame; the one on the ground draws every shadow first.
class _Layer extends Node2D:
	var life: Life
	var groups: Array[_Group] = []

	func _draw() -> void:
		life._draw_layer(self)
