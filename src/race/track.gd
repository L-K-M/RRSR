class_name Track
extends Node2D
## Builds a circuit from a data file: centre line (closed Catmull-Rom spline through control points), road,
## kerbs, verge, walls and collision, start line, ramps and gaps, surface patches and decoration.
## Also answers questions for cars and AI: where is offset X, how far along is this point, what surface is here.
##
## The centre line may cross itself (a figure of eight). Where it does, the walls and kerbs of each stretch are
## cut so both roads stay open, and cars follow their own stretch with offset_near() instead of the global
## closest point, which would jump to the other road in the middle of the crossing.
##
## A bridge feature raises a stretch of road to level 1. Where a bridge passes over the other road of a crossing
## the roads do not meet (an overpass): each level has its own walls and car collision layer, the deck is drawn
## over the road below, and weapons, explosions and oil only touch cars on their own level.

const BEND := 0.45
const BEND_SPAN := 120.0
const STEP := 8.0
## How far along the road offset_near() looks from the previous offset; far less than the loop of any crossing.
const TRACK_WINDOW := 160.0
const GRID_ROW_SPACING := 44.0   ## longer than the longest car, so grid rows do not overlap
## Room beyond the verge to drive off the road before the wall. Off the road (and off unpaved sections) the
## car is slow: OFF_TRACK_SPEED of its top speed, more for off-road cars.
const RUNOFF := 64.0
const NO_RUNOFF_THEMES := ["heaven", "sci_fi"]   ## roads in the sky: the wall stays at the verge
const WALL_GAP := 3.0           ## wall distance outside the verge where there is no runoff
const WALL_SLOPE := 0.7         ## how quickly a wall may swing in or out along the track
const WALL_CELL_BUFFER := 24.0  ## a wall stays this much nearer its own road than any other part of the track
const WALL_GRID_CELL := 64.0    ## cell size of the grid that finds the wall segments near a shot or a prop
const WALL_WIDTH := 8.0         ## the drawn wall line
const GAP_WATER := 6.0          ## how far past the verge the water of a gap is drawn
const FEATURE_GUARD := 70.0     ## walls hug the verge this far around gaps, gates and level crossings
const TRAIN_HIT := 300.0        ## how hard a train hits, on the scale Car.bumped uses for wall hits
const SIDE_SECTION_GROW := 0.25  ## a one-sided section grows to full cover over this share of its length
## Scenery. Shapes and heights (a share of the prop's size) for props that stand up; the rest lie flat (flowers,
## a fumarole, a boat on the water).
const PROP_SHAPES := {"house": ["box", 0.5], "shed": ["box", 0.45], "stand": ["box", 0.3], "tyres": ["box", 0.7],
	"drums": ["box", 0.8], "cactus": ["box", 0.9], "pine": ["cone", 1.0], "snowpine": ["cone", 1.0],
	"cones": ["cone", 0.8], "rock": ["lump", 0.4], "bush": ["lump", 0.45], "tree": ["crown", 0.85],
	"palm": ["crown", 1.0], "haybale": ["box", 0.5], "logs": ["box", 0.3], "stump": ["lump", 0.3],
	"deadtree": ["crown", 0.8], "scrub": ["lump", 0.35], "boulder": ["lump", 0.5], "reeds": ["cone", 0.7],
	"parasol": ["crown", 0.7], "loungers": ["box", 0.1], "beachhut": ["box", 0.6], "gazebo": ["cone", 0.5],
	"transporter": ["box", 0.45], "toilets": ["box", 1.0], "crates": ["box", 0.6], "container": ["box", 0.5],
	"pallets": ["box", 0.45], "tanker": ["box", 0.4], "watertank": ["crown", 1.1], "marshal": ["box", 0.6],
	"barn": ["box", 0.6], "cabin": ["box", 0.5], "toadstool": ["crown", 0.8], "crystals": ["cone", 0.8],
	"lavarock": ["lump", 0.45], "lander": ["box", 0.6], "dish": ["crown", 0.6], "cogs": ["box", 0.15],
	"pipes": ["box", 0.25], "fallentree": ["lump", 0.25], "snowrock": ["lump", 0.5], "blocks": ["box", 0.5],
	"teacup": ["box", 0.45],
	# Landmarks (LANDMARKS). A lava pool, a fairy ring, a clock face and a cloud island lie flat. Round things stand
	# as low boxes: as a lump or a cone, a ball, a stack of rings or a temple would show only a shrunken top over a
	# dark heap of its lower slices.
	"crag": ["box", 0.18], "chapel": ["box", 0.5], "temple": ["box", 0.3], "fountain": ["box", 0.12],
	"vent": ["cone", 0.45], "spires": ["cone", 1.0], "keep": ["box", 0.6], "ruin": ["box", 0.3], "tower": ["box", 1.0],
	"greattree": ["crown", 0.9], "stones": ["box", 0.4], "stumphouse": ["box", 0.45], "board": ["box", 0.05],
	"plate": ["box", 0.04], "toaster": ["box", 0.6], "fruitbowl": ["box", 0.25], "blockcastle": ["box", 0.35],
	"ball": ["box", 0.3], "ringtower": ["box", 0.35], "top": ["box", 0.2], "church": ["box", 0.6],
	"windmill": ["crown", 1.0], "geartrain": ["box", 0.2], "boiler": ["box", 0.5], "spire": ["cone", 1.2],
	"weatherstation": ["box", 0.6], "skypad": ["box", 0.1], "beacon": ["box", 0.2], "habitat": ["box", 0.3],
	"solar": ["box", 0.12]}
const PROP_SLICE := 3.0          ## height between stacked slices
const PROP_MAX_SLICES := 12
const PROP_BASE_SHADE := 0.42    ## the lowest slice; the top is fully lit
const SUN_SHADOW := Vector2(0.35, 0.5)  ## shadow offset per unit of height
const DECOR_DENSITY := 1.4       ## times each track's decor count
const DECOR_NEAR_SHARE := 0.75   ## share of the groves, outcrops and lone plants placed near the walls
const DECOR_NEAR_BAND := 280.0   ## how far beyond the walls "near" reaches
const DECOR_CLEARANCE := 12.0    ## gap between a wall and the nearest scenery
const DECOR_WALL_GAP := 4.0      ## the least gap left to the wall as drawn, which strays from its planned line
const DECOR_PUSH := 4.0          ## trackside dressing too near a drawn wall moves out this far at a time,
const DECOR_PUSHES := 8          ## at most this many times, or is left out
const RAILWAY_HALF_WIDTH := 13.0  ## the sleepers either side of a railway line, which no scenery covers
const DECOR_CELL := 64.0
## What a kind of scenery is decides where it stands (_build_decor). Grandstands and tyre stacks stand only where
## they serve the race (_build_trackside), the paddock by the start and marshal posts round the lap
## (_build_paddock), and reeds at the water's edge (_build_reeds).
const TREE_KINDS := ["tree", "pine", "snowpine", "palm", "cactus", "deadtree", "toadstool"]
const UNDERGROWTH_KINDS := ["bush", "scrub", "flowers"]   ## round the edges of groves
const PLANT_KINDS := ["tree", "pine", "snowpine", "palm", "cactus", "deadtree", "toadstool", "bush", "scrub",
	"flowers"]
const ROCK_KINDS := ["rock", "boulder", "snowrock", "lavarock", "crystals"]   ## all but plain rock, an outcrop's heart
const BUILDING_KINDS := ["house", "shed", "barn", "cabin", "beachhut"]
const CLUTTER_KINDS := ["drums", "cones", "crates", "pallets"]   ## the teams' things
## Things that lie about the land (_build_scattered): how many of a kind lie together at most, and how many a
## track has at most however often it lists them (0: its whole share). A ranch has a water tank or two, not twenty.
const SCATTERED := {
	"haybale": [3, 0], "logs": [2, 0], "stump": [3, 0], "fallentree": [1, 0], "fumarole": [2, 8],
	"cogs": [2, 0], "pipes": [2, 0], "container": [3, 0], "blocks": [3, 0],
	"watertank": [1, 2], "lander": [1, 1], "dish": [2, 3], "teacup": [1, 2],
}
## Each world's landmarks (_build_landmarks), the biggest first: the things its land is known by, by kind, as how
## many stand at most and how many of them stand together. The beach and the harbour have their shore instead.
const LANDMARKS := {
	"alps": {"crag": [4, 2], "chapel": [2, 1]},
	"heaven": {"temple": [3, 1], "fountain": [3, 1]},
	"hell": {"lavapool": [4, 1], "vent": [6, 2], "spires": [6, 3]},
	"castle": {"keep": [1, 1], "ruin": [2, 1], "tower": [4, 1]},
	"fantasy": {"greattree": [3, 1], "stones": [1, 1], "fairyring": [3, 1], "stumphouse": [2, 1]},
	"tiny": {"board": [2, 1], "plate": [3, 1], "toaster": [1, 1], "fruitbowl": [2, 1]},
	"toys": {"blockcastle": [1, 1], "ball": [3, 1], "ringtower": [3, 1], "top": [3, 1]},
	"giant": {"windmill": [3, 1], "church": [2, 1]},
	"clockwork": {"geartrain": [3, 1], "clockface": [2, 1], "boiler": [3, 1]},
	"storm": {"spire": [1, 1], "weatherstation": [2, 1]},
	"sci_fi": {"skypad": [3, 1], "beacon": [6, 1]},
	"moon": {"habitat": [2, 1], "solar": [4, 2]},
}
## Landmarks that are built stand along the road, and those that face the sun all face it. The rest lie within
## LANDMARK_TILT of upright, so that the light drawn into their sprites still falls from the top-left.
const BUILT_LANDMARKS := ["keep", "chapel", "church", "boiler", "weatherstation", "blockcastle", "habitat"]
const SUN_LANDMARKS := ["solar"]
const LANDMARK_TILT := 0.35
## Landmarks that stand on something of their own, which decides where they fit: in the sky, on a cloud.
const LANDMARK_BASES := {"temple": "cloudisle", "fountain": "cloudisle_small"}
const LANDMARK_BAND := Vector2(24.0, 200.0)  ## how far beyond the walls a landmark's edge stands, in view of the road
const LANDMARK_GAP := 140.0                 ## between the edges of two landmarks, but for those standing together
const LANDMARK_TRIES := 80                  ## spots tried for each group
const PADDOCK_KINDS := ["transporter", "gazebo", "toilets", "tanker"]
## Of each kind of tree, the share standing alone (else 0.15).
const LONE_SHARE := {"cactus": 0.6, "palm": 0.25, "deadtree": 0.7, "toadstool": 0.3}
const GROVE_RADIUS := Vector2(28.0, 80.0)   ## a grove's spread, from a copse to a wood
const GROVE_BAND := 200.0                   ## how far beyond the walls a grove's middle may lie, in view of the cars
const MOST_BUILDINGS := 18                  ## in the country, a few hamlets, not a town
const MOST_CLUTTER := 24                    ## in the country, drums and cones: a few teams' worth
const MOST_SCATTERED := 20                  ## in the country, a few of each
const PADDOCK_REACH := 300.0                ## the paddock lines the road this far either side of the start
const PADDOCK_BACK := Vector2(70.0, 110.0)  ## and stands this far beyond the walls: gazebos, then the trucks
const PADDOCK_FILL := 0.8                   ## the share of its places taken
const PADDOCK_GAP := 18.0                   ## between the trucks parked in the paddock
const PADDOCK_STEP := 4.0                   ## how finely the paddock's rows are measured out along the road
const MARSHAL_SPACING := 620.0              ## between marshal posts round the lap
const REEDS := 0.35                         ## the chance of reeds at each bank, every few steps along a creek
const SHORE_SPACING := 20.0                 ## between the places along a shore where things may stand
const PARASOLS := 0.5                       ## the chance of a parasol with loungers at a place on a beach
const BOATS_OUT := Vector2i(3, 6)           ## boats out at sea, fewest and most
const MOORED := 0.6                         ## the chance of a boat moored at a berth along a quay
const YARD_ROWS := Vector2i(2, 3)           ## the rows of a block in a container yard behind a quay
const YARD_COLUMNS := Vector2i(3, 6)        ## and how many containers end to end in each row
const YARD_GAP := 4.0                       ## between the containers in a yard
const HAMLET_GAP := 10.0                    ## between the buildings along a hamlet's lane
const BANK_PLANTS := 0.5                    ## the chance of a plant on each bank, every few steps along a creek
const BANK_PLANTS_REACH := 300.0            ## how far past the track's bounds they grow, as far as cameras see
const FOOT := 0.3                           ## a plant's or rock's foot, as a share of its size (_footing)
const DECOR_SPACING := 0.4       ## props keep this share of their summed sizes apart
const TYRE_STACK_TURN := 0.004   ## bends sharper than this (radians per unit) get tyre stacks outside
const KERB_TURN := 0.003         ## bends sharper than this (radians per unit) have kerbs through them
const KERB_LEAD := 40.0          ## and the kerbs begin this far before them and run on as far after
const KERBS := {"alps": "kerb_blue", "heaven": "kerb_blue", "harbor": "kerb_yellow", "clockwork": "kerb_yellow"}
const NEON_EDGES := ["sci_fi", "moon", "storm"]   ## worlds whose road edges are lit lines instead of kerbs
const NEON_EDGE := Color("68efff")
const NEON_WALL := Color("4666a4")
## How tall each wall stands, in world pixels (a car's length is about four and a half metres, or 30 px): a tyre
## wall or a snow bank about a metre, a stone wall or a ranch fence one and a half, a hedge two, and toy bricks a
## third of a toy car's length. It stands in slices that lean away from the middle of the screen, as the scenery
## does, and casts a shadow as long. A neon world's wall is a line of light on the ground.
const WALL_HEIGHTS := {"tyrewall": 7.0, "barrier": 7.0, "stonewall": 10.0, "snowbank": 7.0, "hedge": 14.0,
	"basalt": 10.0, "girder": 10.0, "cloudbank": 10.0, "sandbags": 7.0, "ranchfence": 10.0, "picketfence": 7.0,
	"toybricks": 10.0}
## Walls drawn wider than WALL_WIDTH: a hedge, a snow bank and a cloud bank are soft and thick, and a car that runs
## into one sinks into it a little.
const WALL_WIDTHS := {"hedge": 12.0, "snowbank": 12.0, "cloudbank": 12.0}
const WALL_SHADOW := Color(0.05, 0.04, 0.03, 0.3)
const EDGE_LINE := Color("e9e6da")   ## the line painted along each edge of a paved road
const UNPAVED_ROADS := ["dirt", "packed_snow"]
const TYRE_STACK_SPACING := 260.0
const OFF_TRACK_SPEED := 0.62
const OFF_TRACK_SPEED_OFFROAD := 0.8
const OFF_TRACK_DRAG := 130.0
const OFF_TRACK_DRAG_OFFROAD := 70.0
const PATCH_RAG := 0.135         ## the most a ragged patch outline strays from its radius, as a share of it
## rough: off-road cars (Car.offroad) lose less speed and grip there.
const SURFACES := {
	"asphalt": {"grip": 1.0, "drag": 40.0, "speed": 1.0},
	"concrete": {"grip": 1.0, "drag": 40.0, "speed": 1.0},
	"dirt": {"grip": 0.38, "drag": 45.0, "speed": 0.99, "rough": true},
	"grass": {"grip": 0.7, "drag": 150.0, "speed": 0.68, "rough": true},
	"sand": {"grip": 0.34, "drag": 55.0, "speed": 0.98, "rough": true},
	"snow": {"grip": 0.55, "drag": 90.0, "speed": 0.8, "rough": true},
	"packed_snow": {"grip": 0.72, "drag": 50.0, "speed": 0.95, "rough": true},
	"ice": {"grip": 0.16, "drag": 18.0, "speed": 0.97},
	"water": {"grip": 0.5, "drag": 280.0, "speed": 0.45, "rough": true},
	"oil": {"grip": 0.1, "drag": 18.0, "speed": 1.0},
	"gap": {"grip": 0.0, "drag": 0.0, "speed": 0.0},
}

var data := {}
var id := ""
var display_name := ""
var _start_lamps: Array[Node2D] = []
var _red_lights := -1   ## -1 dark, zero green, otherwise the number of red lenses lit
var curve := Curve2D.new()
var length := 0.0
var half_width := 36.0
var width_profile: Array = []
var verge := 22.0
var road_surface := "asphalt"
var verge_surface := "grass"
var crosswind: float:
	get: return float(data.get("crosswind", 0.0))
var runoff := RUNOFF
var environment: Dictionary = {}
var course_fixtures: Array[Dictionary] = []  ## boundary props with solid footprints
var _fixture_shapes: Dictionary = {}         ## opaque outlines, in source sprite pixels
var wall_margins: Array[PackedFloat32Array] = []   ## per centre sample, right then left: wall distance from the road edge
var _wall_segments := PackedVector2Array()   ## pairs of points: the drawn walls, as shots must meet them
var _wall_cells := {}                         ## grid cell -> indices into _wall_segments
var road_relief := RoadRelief.new()
var ground_surface := "grass"
var centre := PackedVector2Array()
var normals := PackedVector2Array()
var bounds := Rect2()
var patches: Array[Dictionary] = []    ## {surface, pos, radius, ttl}
var sections: Array[Dictionary] = []   ## full-width surface stretches along the centre line
var alternate_routes: Array[AlternateRoute] = []
var _route_gates: Array[Dictionary] = []
var ramps: Array[Dictionary] = []      ## {from, to, lanes}: lateral bounds in shares of road half-width
var gaps: Array[Dictionary] = []       ## {from, to}
var gates: Array[Dictionary] = []    ## {at, open, closed, phase, shut, body, shape, bar, lights}
var trains: Array[Dictionary] = []   ## {at, period, phase, speed, cars, reach, head, node, lights, hit}
var crossings: Array[Dictionary] = []  ## {pos, a, b, busy_a, busy_b, lamps}: the centre line passes `pos` at offsets a < b
var pads: Array[Dictionary] = []      ## {from, to, lat, level, centre, turn, node}: boost pads
var drop_jumps: Array[Dictionary] = []   ## {from, to, below}: opening in an elevated road over an earlier arm
var bridges: Array[Dictionary] = []   ## {from, to, rail_segments}: raised road (level 1)
var overpasses: Array[Dictionary] = []  ## {pos, a, b, upper}: crossings where a bridge passes over the other road
var _rail_segments := PackedVector2Array()   ## pairs of points: every bridge rail, which only bridge shots meet
var cars: Array = []                 ## set by the race; trains need to know who is on the crossing
var time := 0.0
var train_hits := 0                  ## for tests
var gate_blocks := 0                 ## ticks a closed gate held somebody up (tests)
var crossing_meets := 0              ## ticks with traffic coming on both roads of a crossing (tests)
var pad_hits := 0                    ## times a car drove onto a pad (tests)
var elevation: Elevation            ## scenery at a height, in perspective about the camera
var scenery: Node2D                 ## what lies under a road in the sky (themed_scenery.gd)
var creeks: Array[Creek] = []       ## the water each gap jumps, running on across the land (creek.gd)
var sea: Sea = null                   ## the sea beside a coastal track (its "coast"), or none
var marks: Array[TyreMarks] = []    ## tyre marks on the ground, then on the bridge decks if any (tyre_marks.gd)
var props: Array[Dictionary] = []   ## placed decoration: {kind, pos, size, height, turn}, and a landmark's group
var ground_look := {}               ## how the ground is drawn: {texture (null for a plain colour), tint, scale,
                                    ## material (null for one texture), surface (the texture's name)}
var terrain: Terrain                ## the lie of the land, which the ground is drawn by (terrain.gd)
var cover: GroundCover              ## what lies on the ground (ground_cover.gd)
var wall_lines: Array[PackedVector2Array] = []   ## the walls as drawn on the ground, each a line of points
var dressing: SurfaceDressing       ## where the surfaces meet (surface_dressing.gd)
var wear: RoadWear                  ## how the road has worn under earlier races (road_wear.gd)
var life: Life                      ## what lives round the track, and moves (life.gd)
var _largest_prop := 0.0            ## while placing decoration: the biggest prop so far

var _patch_layer: Node2D


static func load_file(track_id: String) -> Dictionary:
	var f := FileAccess.open("res://src/data/tracks/%s.json" % track_id, FileAccess.READ)
	if f == null:
		push_error("no track %s" % track_id)
		return {}
	return JSON.parse_string(f.get_as_text())


func build(d: Dictionary) -> void:
	data = d
	road_relief = RoadRelief.new(d.get("hills", []))
	environment = d.get("env_course", {})
	id = d.get("id", "")
	display_name = d.get("name", id)
	half_width = float(d.get("width", 72)) / 2.0
	width_profile = d.get("width_profile", [[0.0, 1.0], [0.16, 1.18], [0.32, 0.8], [0.5, 1.18], [0.68, 0.82], [0.84, 1.12], [1.0, 1.0]])
	verge = float(d.get("verge", 22))
	road_surface = d.get("road", "asphalt")
	verge_surface = d.get("verge_surface", d.get("ground", "grass"))
	ground_surface = d.get("ground", "grass")
	runoff = float(d.get("runoff", 0.0 if d.get("theme", "") in NO_RUNOFF_THEMES else RUNOFF))
	_build_curve(d.points)
	_sample()
	_find_crossings()
	for section in d.get("sections", []):
		var sec := {"surface": section.surface, "from": float(section.from) * length, "to": float(section.to) * length,
			"side": 0.0, "cover": clampf(float(section.get("cover", 0.5)), 0.1, 1.0), "placed": str(section.get("side", ""))}
		sec.side = _section_side(sec, sec.placed)
		sections.append(sec)
	for p in d.get("patches", []):
		var pos: Vector2
		if p.has("pos"):
			pos = Vector2(p.pos[0], p.pos[1])
		else:
			var po := float(p.at) * length
			var t := tangent_at(po)
			pos = point_at(po) + Vector2(-t.y, t.x) * float(p.get("lat", 0))
		# Surface patches from the data file lie on the ground (level 0).
		patches.append({"surface": p.surface, "pos": pos, "radius": float(p.radius), "ttl": -1.0, "level": 0})
	for f in d.get("features", []):
		var o: float = float(f.at) * length + float(f.get("skip", 0))
		match f.type:
			"ramp":
				var lanes := Vector2(-1, 1)
				match f.get("side", ""):
					"left":
						lanes.y = 0.0
					"right":
						lanes.x = 0.0
				ramps.append({"from": o, "to": o + 20.0, "lanes": lanes})
			"gap":
				gaps.append({"from": o, "to": o + float(f.get("len", 56))})
			"gate":
				var side: int = {"left": -1, "right": 1}.get(f.get("side", ""), 0)
				gates.append({"at": o, "side": side, "open": float(f.get("open", 3.0)), "closed": float(f.get("closed", 2.0)),
					"phase": float(f.get("phase", 0.0)), "shut": false})
			"train":
				trains.append({"at": o, "period": float(f.get("period", 9.0)), "phase": float(f.get("phase", 0.0)),
					"speed": float(f.get("speed", 260.0)), "cars": int(f.get("cars", 3)), "head": -INF, "hit": {}})
			"bridge":
				bridges.append({"from": o, "to": o + float(f.get("len", 400)),
					"jump_length": float(f.get("jump", 0.0))})
			"boost":
				pads.append({"from": o - PAD_LENGTH / 2.0, "to": o + PAD_LENGTH / 2.0, "lat": float(f.get("lat", 0)), "level": 0})
	for pad in pads:
		_place_pad(pad)
	_split_overpasses()
	_build_drop_jumps()
	for spec: Dictionary in data.get("routes", []):
		alternate_routes.append(AlternateRoute.new(self, spec))
	_compute_wall_margins()
	var main_wall_runs := _wall_runs(1.0) + _wall_runs(-1.0)
	var route_wall_runs := _route_wall_runs()
	# Index the same wall paths the builder will draw and use for collision.
	_wall_segments = PackedVector2Array()
	_wall_cells = {}
	for run in main_wall_runs + route_wall_runs:
		_index_wall(run.points, run.closed)
	var ground := _build_ground()
	# On the ground, under everything else: the road crosses each creek at its gap. Each keeps clear of the ones
	# laid before it.
	var laid := {}
	for g in gaps:
		var creek := Creek.new()
		creek.build(self, g, creeks.size(), laid)
		add_child(creek)
		creeks.append(creek)
	if d.has("coast"):
		sea = Sea.new()
		sea.build(self, d.coast)
		add_child(sea)
	elevation = (Elevation.new() if bridges.is_empty()
		else Elevation.new(BRIDGE_CLEARANCE, DECK_Z + 2))
	add_child(elevation)
	scenery = preload("res://src/race/themed_scenery.gd").new()
	scenery.setup(self)
	add_child(scenery)
	_build_route_roads()
	_build_road()
	_build_features()
	_build_pads(0)   # before the patch layer, so oil dropped on a pad shows on it
	_patch_layer = Node2D.new()
	add_child(_patch_layer)
	# How the road has worn, under the patches and the dressing that lie on it.
	wear = RoadWear.new()
	var road_survey := TyreMarks.Survey.new(self, 0)
	wear.build(self, road_survey)
	_patch_layer.add_child(wear)
	_build_patches()
	for route in alternate_routes:
		var turnoff := RouteDressing.new()
		turnoff.build(self, route)
		_patch_layer.add_child(turnoff)
		if not route.gate.is_empty():
			route.gate["turnoff"] = turnoff
	_tick_gates()
	# Over the unpaved stretches and patches it dresses, under the oil dropped during the race.
	dressing = SurfaceDressing.new()
	dressing.build(self)
	_patch_layer.add_child(dressing)
	marks.append(_tyre_marks(0, road_survey))
	_patch_layer.add_child(marks[0])   # over the dressing, under the oil dropped during the race
	_build_walls(main_wall_runs, route_wall_runs)
	_build_pads(1)   # on the bridge decks, which _build_walls lays
	_build_start()
	terrain.add_relief(self, ground)
	_build_decor()
	if crosswind != 0.0:
		scenery.build_windsocks(self)
	terrain.settle(self)
	cover.build(self, ground_look.surface)
	# On the land round the walls, over the scenery's feet; what flies goes in the height levels.
	life = Life.new()
	life.build(self)
	add_child(life)
	if not bridges.is_empty():
		# Over the decks, under the oil and the cars on them (DECK_Z + 1).
		marks.append(_tyre_marks(1))
		marks[1].z_index = DECK_Z
		add_child(marks[1])


func _build_curve(points: Array) -> void:
	var pts: Array[Vector2] = []
	for p in points:
		pts.append(Vector2(p[0], p[1]))
	var n := pts.size()
	curve.bake_interval = 4.0
	for i in n + 1:
		var p := pts[i % n]
		var t := (pts[(i + 1) % n] - pts[(i - 1 + n) % n]) / 6.0
		curve.add_point(p, -t, t)
	length = curve.get_baked_length()


func _sample() -> void:
	var count := int(length / STEP)
	centre.resize(count)
	normals.resize(count)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in count:
		var o := i * length / count
		var p := curve.sample_baked(o)
		var t := (curve.sample_baked(fposmod(o + 2.0, length)) - curve.sample_baked(fposmod(o - 2.0, length))).normalized()
		centre[i] = p
		normals[i] = Vector2(-t.y, t.x)
		lo = lo.min(p)
		hi = hi.max(p)
	bounds = Rect2(lo, hi - lo).grow(half_width * 1.5 + verge + 260.0)


## Where the centre line crosses itself. Segment pairs closer than a few road widths along the track are
## neighbours, not a crossing. A crossing that closes too short a loop (_shortest_crossing_loop) is a mistake in the
## track data, reported here: a car in it could be put on the other road, and a very short one is not even taken
## for a crossing.
func _find_crossings() -> void:
	var n := centre.size()
	var step := length / n
	var cell := 64.0
	var grid := {}
	for i in n:
		var a := centre[i]
		var b := centre[(i + 1) % n]
		var lo := a.min(b)
		var hi := a.max(b)
		for cx in range(floori(lo.x / cell), floori(hi.x / cell) + 1):
			for cy in range(floori(lo.y / cell), floori(hi.y / cell) + 1):
				var key := Vector2i(cx, cy)
				if not grid.has(key):
					grid[key] = []
				grid[key].append(i)
	var min_sep := (_widest() + verge) * 4.0
	var shortest := _shortest_crossing_loop()
	var tight: Array[Vector2] = []
	for key in grid:
		var segs: Array = grid[key]
		for x in segs.size():
			for y in range(x + 1, segs.size()):
				var i: int = mini(segs[x], segs[y])
				var j: int = maxi(segs[x], segs[y])
				if j - i <= 1 or i + n - j <= 1:
					continue   # next to each other: they share an end
				var hit: Variant = Geometry2D.segment_intersects_segment(centre[i], centre[(i + 1) % n], centre[j], centre[(j + 1) % n])
				if hit == null:
					continue
				var p: Vector2 = hit
				var a := (i + centre[i].distance_to(p) / step) * step
				var b := (j + centre[j].distance_to(p) / step) * step
				var loop := minf(b - a, length - (b - a))
				if loop < shortest and not tight.any(func(q: Vector2) -> bool: return q.distance_to(p) < 8.0):
					tight.append(p)
					push_error("%s: the road crosses itself at (%.0f, %.0f) after a loop of only %.0f px; it needs %.0f, or cars there can lose their road" % [id, p.x, p.y, loop, shortest])
				if loop < min_sep:
					continue
				if crossings.any(func(c: Dictionary) -> bool: return c.pos.distance_to(p) < 8.0):
					continue
				crossings.append({"pos": p, "a": a, "b": b, "busy_a": false, "busy_b": false, "lamps": []})
	crossings.sort_custom(func(c1: Dictionary, c2: Dictionary) -> bool: return c1.a < c2.a)


## Crossings where exactly one pass is on a bridge are overpasses, not crossings: the roads never meet there.
func _split_overpasses() -> void:
	for c in crossings.duplicate():
		var la := level_at(c.a)
		var lb := level_at(c.b)
		if la == lb:
			if la > 0:
				push_error("%s: two bridges cross at %s; treated as a crossing on the bridge level" % [id, c.pos])
			continue
		crossings.erase(c)
		overpasses.append({"pos": c.pos, "a": c.a, "b": c.b, "upper": c.a if la > 0 else c.b})


## The widest the road gets anywhere on the lap.
func _widest() -> float:
	var k := 1.0
	for p in width_profile:
		k = maxf(k, float(p[1]))
	return half_width * k


## How far along its own road from a crossing something can still be on, or in the way of, the other road.
func _crossing_reach() -> float:
	return (_widest() + verge) * 3.0 + 40.0


## The shortest loop a crossing may close, either way round. A car follows its own road by looking TRACK_WINDOW
## along it (offset_near), and from anywhere within reach of the crossing must not find the other road's stretch
## within reach of it.
func _shortest_crossing_loop() -> float:
	return TRACK_WINDOW + 2.0 * _crossing_reach()


## Is `p` (beside the road at offset `own`) on the other road of a crossing, or within `margin` beyond its edge?
func _near_other_road(p: Vector2, own: float, margin: float) -> bool:
	var reach := _crossing_reach()
	for c in crossings:
		var da := absf(_signed_gap(own, c.a))
		var db := absf(_signed_gap(own, c.b))
		if minf(da, db) > reach:
			continue
		var other := offset_near(p, c.b if da < db else c.a)
		if point_at(other).distance_to(p) < half_width_at(other) + margin:
			return true
	return false


# --- Queries --------------------------------------------------------------

func point_at(o: float) -> Vector2:
	return curve.sample_baked(fposmod(o, length))


func heading_at(o: float) -> float:
	var t := point_at(o + 3.0) - point_at(o - 3.0)
	return t.angle() + PI / 2.0


func tangent_at(o: float) -> Vector2:
	return (point_at(o + 3.0) - point_at(o - 3.0)).normalized()


## Smooth width variation; profile fractions describe one complete closed lap.
func half_width_at(o: float) -> float:
	if width_profile.size() < 2 or length <= 0.0:
		return half_width
	var fraction := fposmod(o, length) / length
	for i in range(1, width_profile.size()):
		var a: Array = width_profile[i - 1]
		var b: Array = width_profile[i]
		if fraction <= float(b[0]):
			var blend := clampf((fraction - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001), 0.0, 1.0)
			blend = blend * blend * (3.0 - 2.0 * blend)
			return half_width * lerpf(float(a[1]), float(b[1]), blend)
	return half_width * float(width_profile[-1][1])


## Closest offset anywhere on the track. Ambiguous at a crossing: use offset_near() to follow a car.
func offset_of(pos: Vector2) -> float:
	return curve.get_closest_offset(pos)


## Closest offset within TRACK_WINDOW of `hint` (the car's offset last tick), so a car in a crossing stays on
## its own stretch of road.
func offset_near(pos: Vector2, hint: float) -> float:
	var n := centre.size()
	var step := length / n
	var i0 := roundi(fposmod(hint, length) / step)
	var reach := ceili(TRACK_WINDOW / step)
	var best_i := i0
	var best_d := INF
	for k in range(-reach, reach + 1):
		var i := posmod(i0 + k, n)
		var d := centre[i].distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best_i = i
	# Refine on the segment before or after the closest sample.
	var best := best_i * step
	var best_seg := INF
	for k in [-1, 0]:
		var a := centre[posmod(best_i + k, n)]
		var b := centre[posmod(best_i + k + 1, n)]
		var ab := b - a
		var t := clampf((pos - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var d := (a + ab * t).distance_squared_to(pos)
		if d < best_seg:
			best_seg = d
			best = (best_i + k + t) * step
	return fposmod(best, length)


## Boost pads: a short strip on one line of the road. Driving over one gives PAD_BOOST seconds of boost.
const PAD_LENGTH := 36.0
const PAD_HALF_WIDTH := 13.0
const PAD_BOOST := 0.9


## A pad is a rigid plate, square to the road at its middle, so it boosts exactly where it is drawn: measured in
## the road's own frame (offset and lateral), the inside of a tight bend is squeezed. It is on the level of its
## middle; one that runs off the end of a bridge is a mistake in the track data.
func _place_pad(pad: Dictionary) -> void:
	var mid: float = (pad.from + pad.to) / 2.0
	pad.centre = point_at(mid) + right_at(mid) * pad.lat
	pad.turn = tangent_at(mid).angle()
	pad.level = level_at(mid)
	var along := Vector2.from_angle(pad.turn)
	for k in 9:
		var p: Vector2 = pad.centre + along * PAD_LENGTH * (k / 8.0 - 0.5)
		if level_at(offset_near(p, mid)) != pad.level:
			push_error("%s: the boost pad at %.0f runs off the end of a bridge; put it wholly on or off the bridge" % [id, mid])
			return


## Is a car at `pos` on `level` on a boost pad?
func pad_at(pos: Vector2, level: int) -> bool:
	for pad in pads:
		if pad.level != level:
			continue
		var local: Vector2 = (pos - pad.centre).rotated(-pad.turn)
		if absf(local.x) <= PAD_LENGTH / 2.0 and absf(local.y) <= PAD_HALF_WIDTH:
			return true
	return false


## The next boost pad on `level` within `ahead` of `o`, or an empty dictionary.
func pad_ahead(o: float, ahead: float, level: int) -> Dictionary:
	var best := {}
	var best_d := ahead
	for pad in pads:
		var d := fposmod(pad.from - o, length)
		if pad.level == level and d < best_d:
			best = pad
			best_d = d
	return best


## 1 on a bridge, 0 on the ground.
func level_at(o: float) -> int:
	for b in bridges:
		if _in_span(o, b.from, b.to):
			return 1
	return 0


## Is offset `o` close enough to an overpass that the other road passes over or under it?
func near_overpass(o: float) -> bool:
	var reach := _crossing_reach()
	for ov in overpasses:
		if absf(_signed_gap(o, ov.a)) < reach or absf(_signed_gap(o, ov.b)) < reach:
			return true
	return false


## Is offset `o` close enough to a crossing that a car there might be on (or turn onto) the other road?
func near_crossing(o: float) -> bool:
	var reach := _crossing_reach()
	for c in crossings:
		if absf(_signed_gap(o, c.a)) < reach or absf(_signed_gap(o, c.b)) < reach:
			return true
	return false


## The stretch of road `pos` is on, as (offset, lateral): its own (`o`, `lat`), or the other road of a crossing
## when it is further onto that one.
func _stretch_at(pos: Vector2, o: float, lat: float) -> Vector2:
	if absf(lat) <= half_width_at(o) or not near_crossing(o):
		return Vector2(o, lat)
	var g := offset_of(pos)
	var g_lat := lateral_of(pos, g)
	if absf(g_lat) - half_width_at(g) < absf(lat) - half_width_at(o):
		return Vector2(g, g_lat)
	return Vector2(o, lat)


## Unit vector to the right of the driving direction: the positive `lateral` side. (Vector2.orthogonal() points
## to the left.)
func right_at(o: float) -> Vector2:
	var t := tangent_at(o)
	return Vector2(-t.y, t.x)


## Signed distance from the centre line (positive = right of the driving direction).
func lateral_of(pos: Vector2, o: float) -> float:
	var c := point_at(o)
	var t := tangent_at(o)
	var right := Vector2(-t.y, t.x)
	return (pos - c).dot(right)


## The surface at `pos` for a car on `level` (1 on a bridge deck, which is paved from rail to rail).
func surface_at(pos: Vector2, o: float, lat: float, level := 0, route: AlternateRoute = null) -> String:
	# Gaps first: an oil slick dropped over the water must not bridge it.
	if route == null and is_gap(o, lat):
		return "gap"
	for p in patches:
		if p.level != level:
			continue
		var d2 := pos.distance_squared_to(p.pos)
		if d2 >= p.radius * p.radius * (1.0 + PATCH_RAG) * (1.0 + PATCH_RAG):
			continue
		var reach := patch_reach(p, (pos - p.pos).angle())
		if d2 < reach * reach:
			return p.surface
	if route != null and absf(lat) > half_width_at(o):
		return route.surface
	if level > 0:
		return road_surface
	# Off this stretch but maybe on the other road of a crossing.
	var at := _stretch_at(pos, o, lat)
	o = at.x
	lat = at.y
	var width := half_width_at(o)
	var section := section_at(o, lat)
	if not section.is_empty():
		return section
	if absf(lat) <= width or (is_table_course() and absf(lat) <= edge_reach(o, lat)):
		return road_surface
	if absf(lat) <= width + verge:
		return verge_surface
	return ground_surface


## The unpaved section at this spot, or "". Sections run across the road and its runoff, out to the walls.
## One-sided sections cover the road from their side's wall inwards, up to `cover` of the road width, with a
## ragged edge that may reach a little past the centre line: dirt on the inside line of a bend, say.
func section_at(o: float, lat: float) -> String:
	var reach := edge_reach(o, lat)
	if absf(lat) > reach:
		return ""
	for section in sections:
		if section.side != 0.0:
			if lat * section.side >= side_section_inner(section, o):
				return section.surface
			continue
		var edge := section_edges(section, lat, reach)
		if _in_span(o, edge.x, edge.y):
			return section.surface
	return ""


## Which side a one-sided section covers: 1 right, -1 left, 0 the whole width. "inside" and "outside" go by
## the overall turn of the road along the section.
func _section_side(section: Dictionary, side: String) -> float:
	match side:
		"right": return 1.0
		"left": return -1.0
		"inside", "outside":
			var n := centre.size()
			var a := int(section.from / length * n)
			var b := int(section.to / length * n)
			var turn := 0.0
			for i in range(a, b):
				turn += normals[i % n].angle_to(normals[(i + 1) % n])
			if absf(turn) < 0.01:
				push_error("section at %.0f has no bend to be inside of" % section.from)
			return signf(turn) * (1.0 if side == "inside" else -1.0)
		"": return 0.0
	push_error("unknown section side '%s'" % side)
	return 0.0


## Where a one-sided section starts, as a distance from the centre line towards its side (negative past the
## centre). It grows in from the wall at both ends to `cover` of the road width, with a ragged edge; outside
## the section it is INF.
func side_section_inner(section: Dictionary, o: float) -> float:
	var span: float = section.to - section.from
	var d := fposmod(o - section.from, length)
	if d > span:
		return INF
	var t := d / span
	var grow := smoothstep(0.0, SIDE_SECTION_GROW, t) * smoothstep(0.0, SIDE_SECTION_GROW, 1.0 - t)
	var w := half_width_at(o)
	var full: float = w * (1.0 - 2.0 * section.cover) + 9.0 * sin(o / 61.0 + 1.3) + 6.0 * sin(o / 23.0) + 3.0 * sin(o / 9.0)
	return lerpf(edge_reach(o, section.side), full, grow)


## Distance from the centre line to the wall on the side of `lat`.
func edge_reach(o: float, lat: float) -> float:
	var width := half_width_at(o)
	if wall_margins.is_empty():
		return width + verge + WALL_GAP
	var i := int(fposmod(o, length) / length * centre.size()) % centre.size()
	return width + wall_margins[0 if lat >= 0.0 else 1][i]


## Off the road and its verge, and not on an unpaved section: the car is slowed down. Pass the car's position
## `pos` to count the other road of a crossing as on the track.
func off_track(o: float, lat: float, pos := Vector2.INF) -> bool:
	if pos.is_finite():
		var at := _stretch_at(pos, o, lat)
		o = at.x
		lat = at.y
	var limit := edge_reach(o, lat) if is_table_course() else half_width_at(o) + verge
	return absf(lat) > limit + 2.0 and section_at(o, lat).is_empty()


func is_table_course() -> bool:
	return not environment.is_empty() and data.get("theme", "") in ["tiny", "toys"]


## Inside the walls (with `margin` to spare), measured from the nearest stretch of road. On the inside of a
## bend, where the walls swing in, this takes in a little ground beyond the drawn wall: fine for keeping
## scenery clear, but shots must use blocks_shot, which tests the drawn walls.
func inside_walls(pos: Vector2, margin := 0.0) -> bool:
	return _inside_main_walls(pos, margin) or _on_alternate(pos, AlternateRoute.SHOULDER - margin)


func _inside_main_walls(pos: Vector2, margin: float) -> bool:
	var o := offset_of(pos)
	var lat := lateral_of(pos, o)
	return absf(lat) + margin <= edge_reach(o, lat)


func section_edges(section: Dictionary, lateral: float, corridor_width := -1.0) -> Vector2:
	# A skewed, uneven boundary lets the unpaved surface spill into the verge.
	var width := corridor_width if corridor_width > 0.0 else half_width + verge
	var across := clampf(lateral / width, -1.0, 1.0)
	var stagger := 22.0 * across + 10.0 * sin(across * PI * 2.5)
	return Vector2(section.from + stagger, section.to + stagger * 0.8)


func ramp_at(o: float, lat: float) -> bool:
	for r in ramps:
		if _in_span(o, r.from, r.to):
			var lane := lat / half_width_at(o)
			if lane >= r.lanes.x and lane <= r.lanes.y:
				return true
	return false


## Whether the water of a creek or its banks, or the sea, its wet sand or its quay, come within `radius` of `p`.
func on_water(p: Vector2, radius: float) -> bool:
	if sea != null and sea.covers(p, radius):
		return true
	return creeks.any(func(c: Creek) -> bool: return c.covers(p, radius))


func is_gap(o: float, lat: float) -> bool:
	if absf(lat) > half_width_at(o) + verge + 4.0:
		return false
	for g in gaps:
		if _in_span(o, g.from, g.to):
			return true
	return false


## The open lane at a half-road boom which is down or about to close.
func gate_lane_ahead(o: float, ahead: float, preferred: float) -> float:
	var nearest := ahead
	var lane := preferred
	for g in gates:
		var distance := fposmod(g.at - o, length)
		if g.side != 0 and distance < nearest and (g.shut or _gate_closes_in(g) < 1.2):
			nearest = distance
			lane = -g.side * 0.65
	return lane


## Distance to a full-road gate or busy level crossing that needs a stop.
func stop_ahead(o: float, ahead: float) -> float:
	var best := -1.0
	for g in gates:
		var d := fposmod(g.at - o, length)
		if g.side == 0 and d < ahead and (g.shut or _gate_closes_in(g) < 1.2):
			best = d if best < 0.0 else minf(best, d)
	for tr in trains:
		var d := fposmod(tr.at - o, length)
		if d < ahead and _train_near(tr):
			best = d if best < 0.0 else minf(best, d)
	return best


func _gate_closes_in(g: Dictionary) -> float:
	var cycle: float = g.open + g.closed
	var tt := fposmod(time + g.phase, cycle)
	return g.open - tt if tt < g.open else 0.0


## A train is on the crossing or will reach it within about two seconds, and `wait` seconds more.
func _train_near(tr: Dictionary, wait := 0.0) -> bool:
	var length_px := float(tr.cars + 1) * 44.0
	var head: float = tr.head
	return head > -tr.speed * (2.2 + wait) and head - length_px < 40.0


func gap_ahead(o: float, ahead: float) -> bool:
	for g in gaps + drop_jumps:
		var d := fposmod(g.from - o, length)
		if d < ahead:
			return true
	return false


## A respawn point that doesn't leave the car stuck in front of a jump with no run-up: anything from
## 320 px before a gap to its far edge moves past the gap.
## A car is never put back in a crossing, where the cross traffic would hit it: it goes back to just before it.
func safe_respawn(o: float) -> float:
	for jump in drop_jumps:
		if _in_span(o, jump.from - 160.0, jump.to + 16.0):
			return fposmod(jump.from - 190.0, length)
	for g in gaps:
		if _in_span(o, g.from - 320.0, g.to):
			return fposmod(g.to + 36.0, length)
	var clear := crossing_clearance()
	for c in crossings:
		for at in [c.a, c.b]:
			if absf(_signed_gap(o, at)) < clear:
				return fposmod(at - clear - 8.0, length)
	return o


func _build_drop_jumps() -> void:
	for bridge in bridges:
		if bridge.jump_length <= 0.0:
			continue
		for crossing in overpasses:
			if not _in_span(crossing.upper, bridge.from, bridge.to):
				continue
			if crossing.upper != crossing.b:
				push_error("%s: jump must cross an earlier road" % id)
				continue
			var from: float = crossing.b - bridge.jump_length * 0.5
			var to: float = crossing.b + bridge.jump_length * 0.5
			var jump := {"from": from, "to": to, "below": crossing.a, "drops": 0}
			bridge["jump"] = jump
			drop_jumps.append(jump)
			ramps.append({"from": from - 20.0, "to": from, "lanes": Vector2(-1, 1)})
			break


## Aim at the centre of the takeoff before making the jump. Steering inputs
## during a flight do not change its trajectory.
func drop_jump_ahead(o: float, ahead: float) -> Dictionary:
	for jump in drop_jumps:
		if fposmod(jump.from - o, length) <= ahead:
			return jump
	return {}


func drop_jump_at(o: float) -> Dictionary:
	for jump in drop_jumps:
		if _in_span(o, jump.from, jump.to):
			return jump
	return {}


## A car can also leave through the side of the opening and miss the deck
## even though it travelled far enough to clear the gap.
func missed_jump_deck(o: float, lat: float) -> Dictionary:
	for bridge in bridges:
		if not bridge.has("jump") or not _in_span(o, bridge.jump.from, bridge.to):
			continue
		if _in_span(o, bridge.jump.from, bridge.jump.to) or absf(lat) > bridge_rail(bridge, o):
			return bridge.jump
	return {}


## Half the length of road that a crossing covers, measured along either stretch.
func crossing_clearance() -> float:
	return _widest() + verge + 30.0


## Distance along the track from `o` to the next crossing whose other road has traffic coming (its warning lamp
## flashes for this road), or -1 when there is none within `ahead`.
func busy_crossing_ahead(o: float, ahead: float) -> float:
	var best := -1.0
	for c in crossings:
		for entry in [[c.a, c.busy_b], [c.b, c.busy_a]]:
			var d := fposmod(entry[0] - o, length)
			if d < ahead and entry[1]:
				best = d if best < 0.0 else minf(best, d)
	return best


## Is offset `o` a fair place to put a car back on the road: not in or just before a gap (see safe_respawn),
## not under a closed gate, not on a level crossing with a train coming. A car held still there for `wait`
## seconds first, as on a Knockout line-up, needs that much more warning of a closing gate or a train.
func respawn_clear(o: float, wait := 0.0) -> bool:
	if safe_respawn(o) != o:
		return false
	for g in gates:
		if absf(_signed_gap(o, g.at)) < 40.0 and (g.shut or _gate_closes_in(g) < 1.0 + wait):
			return false
	for tr in trains:
		if absf(_signed_gap(o, tr.at)) < 60.0 and _train_near(tr, wait):
			return false
	return true


## Does a shot moving from `a` to `b` on `level` hit a wall, a closed gate or a train? On a bridge only its rails
## are in the way; on the ground the rails pass overhead.
func blocks_shot(a: Vector2, b: Vector2, level := 0) -> bool:
	if level > 0:
		for i in range(0, _rail_segments.size(), 2):
			if Geometry2D.segment_intersects_segment(a, b, _rail_segments[i], _rail_segments[i + 1]) != null:
				return true
		return false
	if _crosses_wall(a, b):
		return true
	for g in gates + _route_gates:
		if not g.shut or not g.has("centre"):
			continue
		var along: Vector2 = g.across.orthogonal()
		var d0: float = (a - g.centre).dot(along)
		var d1: float = (b - g.centre).dot(along)
		if (signf(d0) != signf(d1) or minf(absf(d0), absf(d1)) < 6.0) and absf((b - g.centre).dot(g.across)) < g.half:
			return true
	for tr in trains:
		if tr.head == -INF or not tr.has("centre"):
			continue
		var rel: Vector2 = b - tr.centre
		var along_track: float = rel.dot(tr.dir)
		var length_px := float(tr.cars + 1) * 44.0
		if absf(rel.dot(tr.along)) < 14.0 and along_track < tr.head + 27.0 and along_track > tr.head - length_px - 20.0:
			return true
	return false


## Signed distance along the track from `b` to `a`, in -length/2 … length/2.
func _signed_gap(a: float, b: float) -> float:
	return wrapf(a - b, -length / 2.0, length / 2.0)


func _in_span(o: float, a: float, b: float) -> bool:
	var d := fposmod(o - a, length)
	return d <= b - a


## How far a patch reaches from its centre towards `angle`. A patch from the track file has a ragged outline,
## the same for the cars on it as for the drawing; oil dropped during the race stays round.
func patch_reach(p: Dictionary, angle: float) -> float:
	if p.ttl >= 0.0:
		return p.radius
	var s: float = p.pos.x * 0.031 + p.pos.y * 0.017
	return p.radius * (1.0 + 0.07 * sin(3.0 * angle + s) + 0.04 * sin(7.0 * angle + 2.1 * s)
		+ 0.025 * sin(13.0 * angle + 3.7 * s))


## The colour the road texture is drawn in: a cold blue-grey under the night and storm skies.
func road_tint() -> Color:
	return Color("a0c5d8") if data.get("theme", "") in ["sci_fi", "moon", "storm"] else Color.WHITE


## The tyre marks on `level` (1: the bridge decks).
func marks_on(level: int) -> TyreMarks:
	return marks[mini(level, marks.size() - 1)]


func _tyre_marks(level: int, survey: TyreMarks.Survey = null) -> TyreMarks:
	var m := TyreMarks.new()
	m.build(self, level, survey)
	return m


## A temporary surface patch (oil) on `level`: oil dropped on a bridge stays on the deck.
func add_patch(surface: String, pos: Vector2, radius: float, ttl: float, level := 0) -> void:
	var p := {"surface": surface, "pos": pos, "radius": radius, "ttl": ttl, "level": level}
	var s := Sprite2D.new()
	s.z_index = DECK_Z + 1 if level > 0 else 0
	s.texture = Art.tex("oil")
	s.position = pos
	s.rotation = randf() * TAU
	var k := radius * 2.2 / s.texture.get_size().x
	s.scale = Vector2(k, k)
	_patch_layer.add_child(s)
	p["node"] = s
	patches.append(p)


## Signed fraction of the local cross-track wind, shared by the cloth and the cars.
func gust() -> float:
	return sin(time * 1.3)


func tick(dt: float) -> void:
	time += dt
	if crosswind != 0.0:
		scenery.update_windsocks(gust(), time)
	_tick_gates()
	_tick_crossings()
	_tick_trains()
	for i in range(patches.size() - 1, -1, -1):
		var p := patches[i]
		if p.ttl < 0.0:
			continue
		p.ttl -= dt
		if p.ttl < 2.0 and p.has("node"):
			(p.node as Sprite2D).modulate.a = maxf(0.0, p.ttl / 2.0)
		if p.ttl <= 0.0:
			if p.has("node"):
				(p.node as Node).queue_free()
			patches.remove_at(i)


## Grid slot `i` (0 = pole): two columns behind the start line.
## How far behind the start line grid slot `i` is (negative), in two staggered columns. The spacing is
## measured along each column's own lane: on the inside of a bend the lane is shorter than the centre line,
## and spacing by the centre line put long cars on top of each other there.
func grid_offset(i: int) -> float:
	return lineup_offset(0.0, i, 28.0)


## A line-up like the starting grid, its front car `lead` px behind offset `front`: the offset of slot `i`, not
## wrapped to the lap. lineup_slot gives the slot's position.
func lineup_offset(front: float, i: int, lead := 0.0) -> float:
	var want := lead + (i / 2) * GRID_ROW_SPACING + (i % 2) * 14.0
	var side := _grid_side(i)
	var o := front
	var walked := 0.0
	var prev := _grid_lane(o, side)
	while walked < want:
		o -= 2.0
		var p := _grid_lane(o, side)
		walked += p.distance_to(prev)
		prev = p
	return o


func grid_slot(i: int) -> Vector2:
	return _grid_lane(grid_offset(i), _grid_side(i))


func lineup_slot(front: float, i: int) -> Vector2:
	return _grid_lane(lineup_offset(front, i), _grid_side(i))


static func _grid_side(i: int) -> float:
	return 1.0 if i % 2 == 0 else -1.0


func _grid_lane(o: float, side: float) -> Vector2:
	var t := tangent_at(o)
	return point_at(o) + Vector2(-t.y, t.x) * side * half_width_at(o) * 0.45


# --- Building -------------------------------------------------------------

func _textured_strip(left: PackedVector2Array, right: PackedVector2Array, tex: Texture2D, closed := true) -> MeshInstance2D:
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var size := tex.get_size()
	var n := left.size()
	var last := n if closed else n - 1
	for i in last:
		var j := (i + 1) % n
		for v in [left[i], right[i], left[j], left[j], right[i], right[j]]:
			verts.append(v)
			uvs.append(v / size)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance2D.new()
	mi.mesh = mesh
	mi.texture = tex
	mi.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	return mi


func _offset_loop(side: float, margin: float, prune := true) -> PackedVector2Array:
	## Centre line pushed sideways by `dist`; drops points that fold back on tight inner corners.
	var out := PackedVector2Array()
	var n := centre.size()
	for i in n:
		var o := float(i) * length / n
		var q := centre[i] + normals[i] * side * (half_width_at(o) + margin)
		if prune and out.size() > 0:
			var t := centre[(i + 1) % n] - centre[i]
			if (q - out[out.size() - 1]).dot(t) <= 0.0:
				continue
		out.append(q)
	return out


## Where the walls go. Each wall stands `runoff` beyond the verge, except:
## - around gaps, gates and level crossings it hugs the verge, so nobody drives round them, and around the
##   crossings of the road with itself, where it opens for the other road (see _wall_runs);
## - along a bridge there is none: the bridge has its own rails, and near its ends the wall hugs the verge so the
##   rails meet it;
## - on the inside of tight bends it stays short of the bend's centre;
## - near another part of the track it stops short of the half-way line, so a car never gets closer to the
##   other road's centre line than to its own and lap counting cannot jump across.
## Walls then swing in and out no faster than WALL_SLOPE.
func _compute_wall_margins() -> void:
	var n := centre.size()
	var step := length / n
	var cell := 64.0
	var grid := {}
	for j in n:
		var key := Vector2i(floori(centre[j].x / cell), floori(centre[j].y / cell))
		if not grid.has(key):
			grid[key] = PackedInt32Array()
		grid[key].append(j)
	var guards: Array[Vector2] = []
	for route in alternate_routes:
		guards.append(Vector2(route.entry - FEATURE_GUARD, route.exit + FEATURE_GUARD))
	for g in gaps:
		guards.append(Vector2(g.from - FEATURE_GUARD, g.to + FEATURE_GUARD))
	for g in gates:
		guards.append(Vector2(g.at - FEATURE_GUARD, g.at + FEATURE_GUARD))
	for t in trains:
		guards.append(Vector2(t.at - FEATURE_GUARD, t.at + FEATURE_GUARD))
	var clear := crossing_clearance()
	for c in crossings:
		for at in [c.a, c.b]:
			guards.append(Vector2(at - clear - FEATURE_GUARD, at + clear + FEATURE_GUARD))
	for b in bridges:
		guards.append(Vector2(b.from - FEATURE_GUARD, b.to + FEATURE_GUARD))
	var least := verge + WALL_GAP
	wall_margins = []
	for side in [1.0, -1.0]:
		var m := PackedFloat32Array()
		m.resize(n)
		for i in n:
			var o := i * step
			var w := half_width_at(o)
			var most := least + runoff
			if not environment.is_empty() and absf(_signed_gap(o, 0.0)) > 320.0:
				var phase := TAU * i / n
				var scallop := 0.13 * sin(phase * 7.0 + side) + 0.1 * sin(phase * 13.0 - side)
				most = least + runoff * (0.77 + scallop)
			for g in guards:
				if _in_span(o, g.x, g.y):
					most = least
			# Inside of a bend: keep the wall short of the bend's centre.
			var turn := normals[(i - 1 + n) % n].angle_to(normals[(i + 1) % n]) / (2.0 * step)
			if signf(turn) == side and absf(turn) > 0.0001:
				most = minf(most, maxf(least, 0.8 / absf(turn) - w))
			m[i] = maxf(least, _wall_room(i, side, w, most, grid, cell, step))
		# Limit how fast the wall swings, both ways round the loop (twice, so the seam settles too).
		for rep in 2:
			for i in n:
				m[i] = minf(m[i], m[(i - 1 + n) % n] + WALL_SLOPE * step)
			for i in range(n - 1, -1, -1):
				m[i] = minf(m[i], m[(i + 1) % n] + WALL_SLOPE * step)
		wall_margins.append(m)


## How far beyond the road edge (up to `most`) the wall at sample `i` may stand before it gets as close to
## another part of the track as to its own road.
func _wall_room(i: int, side: float, w: float, most: float, grid: Dictionary, cell: float, step: float) -> float:
	var n := centre.size()
	var u := normals[i] * side
	var reach := w + most + WALL_CELL_BUFFER
	var lo := centre[i] - Vector2(reach, reach) * 2.0
	var hi := centre[i] + Vector2(reach, reach) * 2.0
	var best := w + most
	for cx in range(floori(lo.x / cell), floori(hi.x / cell) + 1):
		for cy in range(floori(lo.y / cell), floori(hi.y / cell) + 1):
			for j in grid.get(Vector2i(cx, cy), PackedInt32Array()):
				var along := absi(i - j)
				along = mini(along, n - along)
				# Solve |c_i + u s - c_j| >= s + buffer for the largest s.
				var d := centre[i] - centre[j]
				var k := WALL_CELL_BUFFER - d.dot(u)
				if k <= 0.0:
					continue
				var s := (d.length_squared() - WALL_CELL_BUFFER * WALL_CELL_BUFFER) / (2.0 * k)
				if along * step <= 2.0 * maxf(s, 0.0) + 40.0:
					continue   # the same stretch of road, not another part of the track
				best = minf(best, s)
	return best - w


## A ground wall as runs of points ({points, closed}): one closed loop, or open runs that stop a little inside
## the other road's verge at a crossing, so its corners close up, and along bridges, which have their own rails.
func _wall_runs(side: float) -> Array[Dictionary]:
	var n := centre.size()
	var m: PackedFloat32Array = wall_margins[0 if side > 0.0 else 1]
	var points := PackedVector2Array()
	var keep: Array[bool] = []
	points.resize(n)
	keep.resize(n)
	for i in n:
		var o := float(i) * length / n
		points[i] = centre[i] + normals[i] * side * (half_width_at(o) + m[i])
		keep[i] = (level_at(o) == 0 and not _on_alternate(points[i], AlternateRoute.SHOULDER - 2.0)
			and (crossings.is_empty() or not _near_other_road(points[i], o, verge - 2.0)))
	var runs := _runs(points, keep)
	for run in runs:
		run["side"] = side
	return runs


## Splits a line of one point per centre sample into runs at the samples not kept, dropping points that fold
## back on tight inner corners. All kept: one closed loop.
func _runs(points: PackedVector2Array, keep: Array[bool]) -> Array[Dictionary]:
	var n := points.size()
	var cut := keep.find(false)
	var runs: Array[Dictionary] = []
	var run := PackedVector2Array()
	for k in n:
		var i := (maxi(cut, 0) + 1 + k) % n if cut >= 0 else k
		if not keep[i]:
			if run.size() >= 2:
				runs.append({"points": run, "closed": false})
			run = PackedVector2Array()
			continue
		if run.size() > 0 and (points[i] - run[run.size() - 1]).dot(centre[(i + 1) % n] - centre[i]) <= 0.0:
			continue
		run.append(points[i])
	if cut < 0:
		return [{"points": run, "closed": true}]
	if run.size() >= 2:
		runs.append({"points": run, "closed": false})
	return runs


func _build_ground() -> Polygon2D:
	var theme: String = data.get("theme", "")
	var palettes := {"heaven": Color("a7d8f5"), "hell": Color("8e382b"), "fantasy": Color("af7bc9"),
		"tiny": Color("dfbb8e"), "toys": Color("d9b788"), "clockwork": Color("b2916c"),
		"sci_fi": Color("313b76"), "storm": Color("6b6d9a"), "harbor": Color("e2aa7d")}
	var drawn := "concrete" if theme == "toys" else ("regolith" if theme == "moon" else ground_surface)
	ground_look = {"texture": Art.tex(drawn), "tint": palettes.get(theme, Color.WHITE),
		"scale": 2.4 if theme in ["tiny", "toys"] else (0.4 if theme == "giant" else 1.0), "material": null,
		"surface": drawn}
	var g := Polygon2D.new()
	# Much bigger than the circuit so a zoomed-out camera never sees past the edge of the world.
	var r := bounds.grow(1600.0)
	g.polygon = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	if theme in ["heaven", "sci_fi"]:
		ground_look.texture = null
		g.color = Color("8fc5eb") if theme == "heaven" else Color("11152f")
	else:
		g.texture = ground_look.texture
		g.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		g.texture_scale = Vector2.ONE * ground_look.scale
		g.modulate = ground_look.tint
	terrain = Terrain.new(self, r, drawn, ground_look.texture, ground_look.scale, ground_look.tint)
	ground_look.material = terrain.material
	g.material = terrain.material
	if is_table_course():
		var material := ShaderMaterial.new()
		material.shader = preload("res://src/race/course_surface.gdshader")
		material.set_shader_parameter("material_kind", 1 if theme == "tiny" else 0)
		g.texture = null
		g.modulate = Color.WHITE
		g.material = material
		ground_look.material = material
	add_child(g)
	# What lies on the ground, laid once the scenery stands, under all the rest.
	cover = GroundCover.new()
	add_child(cover)
	return g


## A one-sided section: a strip from its ragged inner edge out to the wall.
func _build_side_section(section: Dictionary) -> void:
	var span: float = section.to - section.from
	var count := maxi(2, ceili(span / STEP))
	var inner := PackedVector2Array()
	var outer := PackedVector2Array()
	var side: float = section.side
	for i in count + 1:
		var o: float = section.from + span * i / count
		inner.append(point_at(o) + right_at(o) * side * minf(side_section_inner(section, o), edge_reach(o, side)))
		outer.append(point_at(o) + right_at(o) * side * edge_reach(o, side))
	_patch_layer.add_child(_textured_strip(inner, outer, Art.tex(section.surface), false))


func _on_alternate(pos: Vector2, margin: float) -> bool:
	for route in alternate_routes:
		if route.contains(pos, margin):
			return true
	return false


## Capture a branch only beyond the edge of the main lane and close to the
## corresponding part of the lap. Once on it, only its forks lead back out.
func route_at(pos: Vector2, main_offset: float) -> AlternateRoute:
	if absf(lateral_of(pos, main_offset)) <= half_width_at(main_offset):
		return null
	for route in alternate_routes:
		if (main_offset >= route.entry - 50.0 and main_offset <= route.exit + 50.0
				and route.contains(pos, AlternateRoute.SHOULDER)):
			return route
	return null


func route_entry_open(route: AlternateRoute, arrival: float) -> bool:
	return route.gate.is_empty() or (not route.gate.shut and _gate_closes_in(route.gate) > arrival)


## Once a driver commits, it brakes if the boom closes before it gets there.
func route_stop_ahead(route: AlternateRoute, pos: Vector2, ahead: float) -> float:
	if route.gate.is_empty():
		return -1.0
	var distance := route.length * route.gate_fraction - route.along(pos)
	if distance >= 0.0 and distance < ahead and not route_entry_open(route, 1.2):
		return distance
	return -1.0


func _route_wall_runs() -> Array[Dictionary]:
	var runs: Array[Dictionary] = []
	for route in alternate_routes:
		var n := Vector2(-route.direction.y, route.direction.x)
		var count := ceili(route.length / STEP)
		for side in [-1.0, 1.0]:
			var run := PackedVector2Array()
			for i in count + 1:
				var p: Vector2 = (route.start.lerp(route.end, float(i) / count)
					+ n * side * (route.half_width + AlternateRoute.SHOULDER))
				if not _inside_main_walls(p, 2.0):
					run.append(p)
				else:
					if run.size() > 1:
						runs.append({"points": run, "closed": false, "side": side})
					run = PackedVector2Array()
			if run.size() > 1:
				runs.append({"points": run, "closed": false, "side": side})
	return runs


func _build_route_roads() -> void:
	for route in alternate_routes:
		var n := Vector2(-route.direction.y, route.direction.x)
		var side := n * (route.half_width + AlternateRoute.SHOULDER)
		var edge_l := PackedVector2Array([route.start + side, route.end + side])
		var edge_r := PackedVector2Array([route.start - side, route.end - side])
		if environment.is_empty():
			var road := _textured_strip(edge_l, edge_r, Art.tex(route.surface), false)
			if data.get("theme", "") == "sci_fi":
				# The service deck uses the same panel joints but the skyway's dark alloy.
				road.modulate = Color("627c98")
			elif route.surface == road_surface:
				road.modulate = road_tint()
			add_child(road)
		else:
			if data.get("theme", "") == "heaven":
				add_child(_textured_strip(edge_l, edge_r, Art.tex("snow_crust"), false))
			CourseEnvironment.draw_branch(self, route)
		if not route.gate.is_empty():
			var at: Vector2 = route.start.lerp(route.end, route.gate_fraction)
			_build_boom(route.gate, at, n, side.length(), 0)
			_route_gates.append(route.gate)


func _build_road() -> void:
	if not environment.is_empty():
		var theme: String = data.get("theme", "")
		if theme == "heaven":
			_ground_road_strips(_offset_loop(1.0, verge + WALL_GAP, false),
				_offset_loop(-1.0, verge + WALL_GAP, false), "snow_crust", Color("ccdfeb"))
		var surface: String = environment.surface
		if not surface.is_empty():
			CourseEnvironment.draw_trail(self, surface)
		return
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in centre.size():
		var width := half_width_at(float(i) * length / centre.size())
		outer.append(centre[i] + normals[i] * (width + verge))
		inner.append(centre[i] - normals[i] * (width + verge))
	if verge_surface != ground_surface:
		var lo := PackedVector2Array()
		var li := PackedVector2Array()
		for i in centre.size():
			var width := half_width_at(float(i) * length / centre.size())
			lo.append(centre[i] + normals[i] * width)
			li.append(centre[i] - normals[i] * width)
		_ground_road_strips(outer, lo, verge_surface, Color.WHITE)
		_ground_road_strips(li, inner, verge_surface, Color.WHITE)
	var l := PackedVector2Array()
	var r := PackedVector2Array()
	for i in centre.size():
		var width := half_width_at(float(i) * length / centre.size())
		l.append(centre[i] + normals[i] * width)
		r.append(centre[i] - normals[i] * width)
	_ground_road_strips(l, r, road_surface, road_tint())
	for c in crossings:
		_build_box_junction(c)
	_build_kerbs()


## Leave the lower road visible through a hole in the deck and its base mesh.
func _ground_road_strips(left: PackedVector2Array, right: PackedVector2Array, surface: String, tint: Color) -> void:
	if drop_jumps.is_empty():
		var road := _textured_strip(left, right, Art.tex(surface))
		road.modulate = tint
		add_child(road)
		return
	var l := PackedVector2Array()
	var r := PackedVector2Array()
	var n := left.size()
	var seam := roundi(float(drop_jumps[0].from + drop_jumps[0].to) * 0.5 / length * n)
	for k in n + 1:
		var i := (seam + k) % n
		if not drop_jump_at(float(i) * length / n).is_empty():
			if l.size() > 1:
				var strip := _textured_strip(l, r, Art.tex(surface), false)
				strip.modulate = tint
				add_child(strip)
			l.clear()
			r.clear()
		else:
			l.append(left[i])
			r.append(right[i])


## The sharpest bends, sharpest first: the offset of each apex, and which side (lateral sign) is its outside.
func sharp_bends() -> Array[Vector2]:
	var step := 30.0
	var n := floori(length / step)
	var turns := PackedFloat32Array()
	for i in n:
		var o := i * step
		turns.append(wrapf(tangent_at(o + BEND_SPAN * 0.5).angle() - tangent_at(o - BEND_SPAN * 0.5).angle(),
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


## Along each edge of a paved road a painted line, and kerbs through the bends on both sides, in the colours of the
## world (KERBS); neon worlds light both edges instead. A dirt or snow road has neither: it runs out into its verge.
## Both stop where the edge is unpaved (a section) and at the edge of the other road in a crossing.
func _build_kerbs() -> void:
	var theme: String = data.get("theme", "")
	var neon: bool = theme in NEON_EDGES
	if road_surface in UNPAVED_ROADS and not neon:
		return
	var n := centre.size()
	var step := length / n
	var bends := PackedByteArray()
	bends.resize(n)
	var lead := ceili(KERB_LEAD / step)
	for i in n:
		var bend := normals[(i - 3 + n) % n].angle_to(normals[(i + 3) % n]) / (6.0 * step)
		if absf(bend) >= KERB_TURN:
			for j in range(i - lead, i + lead + 1):
				bends[(j + n) % n] = 1
	var kerb := Art.tex(KERBS.get(theme, "kerb"))
	for side in [1.0, -1.0]:
		for piece in _paved_edge(side):
			if neon:
				add_child(_edge_line(piece.points, null, NEON_EDGE, 3.0, piece.closed))
				continue
			add_child(_edge_line(piece.points, null, EDGE_LINE, 2.0, piece.closed))
			var count: int = piece.at.size()
			# A closed edge is walked from a point outside its kerbs, so that none is cut where the loop starts.
			var first := 0
			while piece.closed and first < count and bends[piece.at[first]] == 1:
				first += 1
			if first == count:   # bent all the way round
				add_child(_edge_line(piece.points, kerb, Color.WHITE, 5.0, true))
				continue
			var run := PackedVector2Array()
			for k in count + 1:
				var i := (first + k) % count
				if k < count and bends[piece.at[i]] == 1:
					run.append(piece.points[i])
					continue
				if run.size() > 1:
					add_child(_edge_line(run, kerb, Color.WHITE, 5.0, false))
				run = PackedVector2Array()


## The runs of the road's edge on `side`, just inside it, where it is paved: {points, at (their sample indices),
## closed (it is paved all the way round)}. A run stops where a section leaves the edge unpaved and at the edge of
## the other road in a crossing, and goes on across the sample the loop starts from.
func _paved_edge(side: float) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	var points := PackedVector2Array()
	var at := PackedInt32Array()
	for i in centre.size():
		var o := float(i) * length / centre.size()
		var width := half_width_at(o)
		var edge_point: Vector2 = centre[i] + normals[i] * side * (width - 2.0)
		var unpaved := (not drop_jump_at(o).is_empty() or _on_alternate(edge_point, -2.0)
			or (not crossings.is_empty() and _near_other_road(edge_point, o, 2.0)))
		# A step short of a section the road is already breaking up into it (SurfaceDressing), so the paint ends there.
		for section in sections:
			if section.side != 0.0:
				if section.side == side and side_section_inner(section, o) <= width + STEP:
					unpaved = true
					break
				continue
			var edge := section_edges(section, side * width, edge_reach(o, side))
			if _in_span(o, edge.x - STEP, edge.y + STEP):
				unpaved = true
				break
		if unpaved:
			if points.size() > 1:
				pieces.append({"points": points, "at": at})
			points = PackedVector2Array()
			at = PackedInt32Array()
		else:
			points.append(centre[i] + normals[i] * side * (width - 2.0))
			at.append(i)
	if points.size() > 1:
		pieces.append({"points": points, "at": at})
	var n := centre.size()
	if pieces.size() > 1 and pieces[0].at[0] == 0 and pieces[-1].at[-1] == n - 1:
		var last: Dictionary = pieces.pop_back()
		pieces[0] = {"points": last.points + pieces[0].points, "at": last.at + pieces[0].at}
	for piece in pieces:
		piece.closed = piece.at.size() == n
	return pieces


## A line along the edge of the road: textured (a kerb) or a plain colour (a painted or a lit line).
func _edge_line(points: PackedVector2Array, tex: Texture2D, color: Color, width: float, closed: bool) -> Line2D:
	var line := Line2D.new()
	line.points = points
	line.closed = closed
	line.width = width
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.default_color = color
	if tex != null:
		line.texture = tex
		line.texture_mode = Line2D.LINE_TEXTURE_TILE
		line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	return line


## Yellow box markings (outline and both diagonals) where the two roads of a crossing overlap.
func _build_box_junction(c: Dictionary) -> void:
	var na := right_at(c.a)
	var nb := right_at(c.b)
	var det := na.x * nb.y - na.y * nb.x
	if absf(det) < 0.2:
		return
	var wa := half_width_at(c.a) - 4.0
	var wb := half_width_at(c.b) - 4.0
	var corners := PackedVector2Array()
	for s in [[1, 1], [1, -1], [-1, -1], [-1, 1]]:
		# Solve dot(x, na) = ±wa, dot(x, nb) = ±wb for the corner offset x.
		var ra: float = s[0] * wa
		var rb: float = s[1] * wb
		corners.append(c.pos + Vector2((ra * nb.y - na.y * rb) / det, (na.x * rb - ra * nb.x) / det))
	var paint := Color(0.95, 0.76, 0.19, 0.8)
	for pts in [corners, PackedVector2Array([corners[0], corners[2]]), PackedVector2Array([corners[1], corners[3]])]:
		var line := Line2D.new()
		line.points = pts
		line.closed = pts.size() > 2
		line.width = 3.0
		line.default_color = paint
		add_child(line)


func _build_walls(main_runs: Array[Dictionary], route_runs: Array[Dictionary]) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var wall: String = data.get("wall", "tyrewall")
	var wall_tex: Texture2D = Art.tex(wall)
	var neon: bool = data.get("theme", "") in NEON_EDGES
	var height: float = 0.0 if neon else WALL_HEIGHTS.get(wall, WALL_HEIGHTS.tyrewall)
	var width := wall_width()
	# A wall stands up from the ground, so it casts a shadow away from the sun as the scenery does: a snow bank on
	# snow or a hedge on grass reads by it. The shadows lie under every wall, as the top of a wall beside another is
	# still in the sun.
	var shadows := Node2D.new()
	add_child(shadows)
	for run in main_runs + route_runs:
		var points: PackedVector2Array = run.points
		wall_lines.append(points + PackedVector2Array([points[0]]) if run.closed else points)
		if run.closed:
			var cp := CollisionPolygon2D.new()
			cp.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
			cp.polygon = points
			body.add_child(cp)
		else:
			var segments := PackedVector2Array()
			for k in points.size() - 1:
				segments.append(points[k])
				segments.append(points[k + 1])
			var shape := ConcavePolygonShape2D.new()
			shape.segments = segments
			var cs := CollisionShape2D.new()
			cs.shape = shape
			body.add_child(cs)
		if not environment.is_empty():
			CourseEnvironment.draw_rim(self, run, environment.rim)
			continue
		if neon:
			add_child(_edge_line(points, null, NEON_WALL, WALL_WIDTH, run.closed))
			continue
		var shadow := _edge_line(points, null, WALL_SHADOW, width, run.closed)
		shadow.position = SUN_SHADOW * height
		shadows.add_child(shadow)
		# Its foot on the ground, then slices up to its top, shaded darker lower down as the scenery is (_raise).
		var slices := maxi(1, ceili(height / PROP_SLICE))
		var foot := _edge_line(points, wall_tex, Color(PROP_BASE_SHADE, PROP_BASE_SHADE, PROP_BASE_SHADE), width,
			run.closed)
		add_child(foot)
		for j in range(1, slices + 1):
			var t := float(j) / slices
			var shade := lerpf(PROP_BASE_SHADE, 1.0, t) if j < slices else 1.0
			elevation.level(height * t).add_child(_edge_line(points, wall_tex, Color(shade, shade, shade), width,
				run.closed))
	if not environment.is_empty():
		_build_course_fixtures(body, main_runs)
	for b in bridges:
		_build_bridge(b)


## Some rocks, furniture and machinery stand proud of the bank. Their feet
## shape the runoff and stop both cars and shots.
func _build_course_fixtures(body: StaticBody2D, runs: Array[Dictionary]) -> void:
	var layer := Node2D.new()
	add_child(layer)
	var fixtures: Array = environment.fixtures
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id + "/course fixtures")
	var grid := {}
	var table := is_table_course()
	# Hand-placed landmarks sit on the apron so they affect a racing line even
	# where the terrain bank is farther away.
	for spec: Array in environment.get("landmarks", []):
		var o := float(spec[0]) * length
		var side := float(spec[1])
		var outward := right_at(o) * side
		var reach := maxf(half_width_at(o) + 26.0, edge_reach(o, side) - 30.0)
		var point := point_at(o) + outward * reach
		_place_course_fixture(body, layer, grid, point, tangent_at(o), outward, spec[2], float(spec[3]), rng)
	for run in runs:
		var line: PackedVector2Array = run.points
		var side: float = run.side
		var left := rng.randf_range(100.0, 180.0)
		for i in range(1, line.size() - 1):
			left -= line[i].distance_to(line[i - 1])
			if left > 0.0:
				continue
			var along := line[i - 1].direction_to(line[i + 1])
			var outward := Vector2(-along.y, along.x) * side
			var spec: Array = fixtures[rng.randi_range(0, fixtures.size() - 1)]
			if not run.closed and (line[i].distance_to(line[0]) < 66.0 or line[i].distance_to(line[-1]) < 66.0):
				continue
			var size := rng.randf_range(0.84, 1.12) * float(spec[1])
			_place_course_fixture(body, layer, grid, line[i], along, outward, spec[0], size, rng)
			left = rng.randf_range(95.0, 196.0) if table else rng.randf_range(174.0, 285.0)


func _place_course_fixture(body: StaticBody2D, layer: Node2D, grid: Dictionary, edge: Vector2,
		along: Vector2, outward: Vector2, kind: String, size: float, rng: RandomNumberGenerator) -> void:
	var half := _box_half(kind, size)
	var turn := along.angle() + (PI * 0.5 if half.y > half.x else 0.0) + rng.randf_range(-0.24, 0.24)
	var o := offset_of(edge)
	if absf(_signed_gap(o, 0.0)) < 280.0:
		return
	var radius := _reach_along(kind, size, turn, outward)
	var room := edge.distance_to(point_at(o)) - half_width_at(o)
	var inset := minf(radius * 0.57, maxf(room - 13.0, 0.0))
	var pos := edge + outward * (radius * 0.83 - inset)
	if _crowded(grid, pos, size * 0.85) or on_railway(pos, radius + 4.0) or on_water(pos, size * 0.5):
		return
	var tex := Art.tex(kind)
	var size_px := tex.get_size()
	var scale := size / maxf(size_px.x, size_px.y)
	var outlines: Array[PackedVector2Array] = []
	for contour in _fixture_contours(kind, tex):
		var outline := PackedVector2Array()
		for v in contour:
			var point := pos + ((v - size_px * 0.5) * scale).rotated(turn)
			var nearest := offset_of(point)
			if point.distance_to(point_at(nearest)) < half_width_at(nearest) + 8.0 or _on_alternate(point, 5.0):
				return
			outline.append(point)
		outlines.append(outline)
	if outlines.is_empty():
		return
	for outline in outlines:
		var cp := CollisionPolygon2D.new()
		cp.polygon = outline
		body.add_child(cp)
		_index_wall(outline, true)
	_place_prop(layer, grid, kind, pos, size, turn, true)
	course_fixtures[-1]["outlines"] = outlines


## Trace what is actually opaque in the sprite. Detached pieces (like blocks
## or crates next to each other) keep the gaps between their footprints.
func _fixture_contours(kind: String, tex: Texture2D) -> Array[PackedVector2Array]:
	if not _fixture_shapes.has(kind):
		var pixels := tex.get_image()
		var mask := BitMap.new()
		mask.create_from_image_alpha(pixels, 0.6)
		var contours := mask.opaque_to_polygons(Rect2i(Vector2i.ZERO, pixels.get_size()), 2.5)
		_fixture_shapes[kind] = contours.filter(func(p): return p.size() >= 3 and not Geometry2D.triangulate_polygon(p).is_empty())
	return _fixture_shapes[kind]


## How wide this track's walls are drawn: WALL_WIDTHS for a soft wall, else WALL_WIDTH, as is a neon world's line
## of light.
func wall_width() -> float:
	if data.get("theme", "") in NEON_EDGES:
		return WALL_WIDTH
	return WALL_WIDTHS.get(data.get("wall", "tyrewall"), WALL_WIDTH)


## The deck and its cars draw between low scenery and whatever rises above the bridge.
const DECK_Z := 5
const BRIDGE_CLEARANCE := 32.0   ## height of the bridge and its traffic for drawing order
## Over this distance at each end the rails close in from the wall line to the deck edge.
const BRIDGE_TAPER := 70.0
const BRIDGE_RAIL := 8.0       ## rails this far outside the road edge, mid-span


## Distance of the bridge rails from the centre line at offset `o` of bridge `b`.
func bridge_rail(b: Dictionary, o: float) -> float:
	var into := minf(fposmod(o - b.from, length), fposmod(b.to - o, length))
	var k := smoothstep(0.0, BRIDGE_TAPER, into)
	var w := half_width_at(o)
	return lerpf(w + verge + WALL_GAP, w + BRIDGE_RAIL, k)


## Deck (concrete with the road on it), its shadow on the ground, and rails that only bridge cars hit.
func _build_bridge(b: Dictionary) -> void:
	var from: float = b.from - STEP
	var to: float = b.to + STEP
	b["rail_segments"] = PackedVector2Array()
	if b.has("jump"):
		_build_deck(b, from, b.jump.from)
		_build_deck(b, b.jump.to, to)
		for lip: float in [b.jump.from, b.jump.to]:
			var edge := right_at(lip) * half_width_at(lip)
			var stripe := _edge_line(PackedVector2Array([point_at(lip) - edge, point_at(lip) + edge]),
				Art.tex("kerb"), Color("ffd57d"), 5.0, false)
			stripe.z_index = DECK_Z + 1
			add_child(stripe)
	else:
		_build_deck(b, from, to)


func _build_deck(b: Dictionary, from: float, to: float) -> void:
	var deck_l := PackedVector2Array()
	var deck_r := PackedVector2Array()
	var road_l := PackedVector2Array()
	var road_r := PackedVector2Array()
	var rails := [PackedVector2Array(), PackedVector2Array()]
	var count := ceili((to - from) / 4.0)
	for i in count + 1:
		var o := lerpf(from, to, float(i) / count)
		var c := point_at(o)
		var n := right_at(o)
		var w := half_width_at(o)
		var rail := bridge_rail(b, clampf(o, b.from, b.to))
		deck_l.append(c + n * (rail + 4.0))
		deck_r.append(c - n * (rail + 4.0))
		road_l.append(c + n * w)
		road_r.append(c - n * w)
		rails[0].append(c + n * rail)
		rails[1].append(c - n * rail)
	var shadow := _textured_strip(deck_l, deck_r, Art.tex("concrete"), false)
	shadow.position = Vector2(8, 12)
	shadow.modulate = Color(0, 0, 0, 0.45)
	shadow.z_index = DECK_Z - 1
	add_child(shadow)
	var deck := _textured_strip(deck_l, deck_r, Art.tex("concrete"), false)
	deck.modulate = Color(0.72, 0.76, 0.86)
	deck.z_index = DECK_Z
	add_child(deck)
	var road := _textured_strip(road_l, road_r, Art.tex(road_surface), false)
	road.z_index = DECK_Z
	add_child(road)
	for edge in [deck_l, deck_r]:
		var e := Line2D.new()
		e.points = edge
		e.width = 3.0
		e.default_color = Color("23232b")
		e.z_index = DECK_Z
		add_child(e)
	var body := StaticBody2D.new()
	body.collision_layer = 1 << (Car.BRIDGE_WALL_LAYER - 1)
	body.collision_mask = 0
	add_child(body)
	var segs := PackedVector2Array()
	for pts in rails:
		for i in pts.size() - 1:
			segs.append(pts[i])
			segs.append(pts[i + 1])
		var w := Line2D.new()
		w.points = pts
		w.width = 6.0
		w.texture = Art.tex(data.get("wall", "tyrewall"))
		w.texture_mode = Line2D.LINE_TEXTURE_TILE
		w.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		w.z_index = DECK_Z
		add_child(w)
	b.rail_segments.append_array(segs)
	_rail_segments.append_array(segs)
	var shape := ConcavePolygonShape2D.new()
	shape.segments = segs
	var cs := CollisionShape2D.new()
	cs.shape = shape
	body.add_child(cs)


## Files a wall's segments in a grid so that blocks_shot and _touches_wall test only the nearby ones.
func _index_wall(points: PackedVector2Array, closed: bool) -> void:
	for k in (points.size() if closed else points.size() - 1):
		var a := points[k]
		var b := points[(k + 1) % points.size()]
		var idx := _wall_segments.size()
		_wall_segments.append(a)
		_wall_segments.append(b)
		for cell in _cells_along(a, b):
			if not _wall_cells.has(cell):
				_wall_cells[cell] = []
			_wall_cells[cell].append(idx)


static func _cells_along(a: Vector2, b: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cx in range(floori(minf(a.x, b.x) / WALL_GRID_CELL), floori(maxf(a.x, b.x) / WALL_GRID_CELL) + 1):
		for cy in range(floori(minf(a.y, b.y) / WALL_GRID_CELL), floori(maxf(a.y, b.y) / WALL_GRID_CELL) + 1):
			out.append(Vector2i(cx, cy))
	return out


func _crosses_wall(a: Vector2, b: Vector2) -> bool:
	for cell in _cells_along(a, b):
		for idx in _wall_cells.get(cell, []):
			if Geometry2D.segment_intersects_segment(a, b, _wall_segments[idx], _wall_segments[idx + 1]) != null:
				return true
	return false


## Orange chevrons pointing along the road on a dark plate, for the pads on `level`.
func _build_pads(level: int) -> void:
	for pad in pads:
		if pad.level != level:
			continue
		var z := DECK_Z if level > 0 else 0
		var t := Vector2.from_angle(pad.turn)
		var n := Vector2(-t.y, t.x)
		var c: Vector2 = pad.centre
		var hl := PAD_LENGTH / 2.0
		var hw := PAD_HALF_WIDTH
		var plate := Polygon2D.new()
		plate.polygon = PackedVector2Array([c - t * hl - n * hw, c + t * hl - n * hw, c + t * hl + n * hw, c - t * hl + n * hw])
		plate.color = Color(0.12, 0.1, 0.08, 0.85)
		plate.z_index = z
		add_child(plate)
		pad["node"] = plate
		for k in 3:
			var tip: Vector2 = c + t * (hl - 4.0 - k * 11.0)
			var chev := Polygon2D.new()
			chev.polygon = PackedVector2Array([tip, tip - t * 7.0 - n * (hw - 3.0), tip - t * 11.0 - n * (hw - 3.0),
				tip - t * 4.0, tip - t * 11.0 + n * (hw - 3.0), tip - t * 7.0 + n * (hw - 3.0)])
			chev.color = Color("ffb020")
			chev.z_index = z
			add_child(chev)


func _build_start() -> void:
	var s := Sprite2D.new()
	s.texture = Art.checker()
	s.position = point_at(0.0)
	s.rotation = heading_at(0.0)
	s.scale = Vector2(half_width_at(0.0) * 2.0 / s.texture.get_size().x, 1.0)
	add_child(s)

	var paint := Color("f2e9c5b0")
	if road_surface in ["snow", "packed_snow", "ice"]:
		paint = Color("53749bc9")
	for slot in Game.MAX_CARS:
		var o := grid_offset(slot)
		var box := Line2D.new()
		box.position = _grid_lane(o, _grid_side(slot))
		box.rotation = heading_at(o)
		var half := minf(11.0, half_width_at(o) * 0.45)
		box.points = PackedVector2Array([Vector2(-half, 2), Vector2(-half, -16),
			Vector2(half, -16), Vector2(half, 2)])
		box.width = 1.7
		box.default_color = paint
		add_child(box)
	# Flush signal strips sit either side of the stripe. Runoff stays driveable.
	for side: float in [-1.0, 1.0]:
		var lamp := Node2D.new()
		lamp.position = s.position + right_at(0.0) * side * (half_width_at(0.0) + 8.0)
		lamp.rotation = s.rotation
		lamp.draw.connect(_draw_start_lamp.bind(lamp))
		add_child(lamp)
		_start_lamps.append(lamp)


func set_start_lights(count: int) -> void:
	if count == _red_lights:
		return
	_red_lights = count
	for lamp in _start_lamps:
		lamp.queue_redraw()


func _draw_start_lamp(lamp: Node2D) -> void:
	lamp.draw_rect(Rect2(-5, -15, 10, 30), Color("77766d"))
	lamp.draw_rect(Rect2(-4, -14, 8, 28), Color("292b2b"))
	for i in 3:
		var colour := Color("514a43")
		if _red_lights == 0:
			colour = Color("71f39b")
		elif i < _red_lights:
			colour = Color("ff6155")
		lamp.draw_circle(Vector2(0, 9 - 9 * i), 3.0, colour)


func _cross_frame(o: float) -> Array:
	## Centre, along-road direction and across-road direction at offset `o`.
	var t := tangent_at(o)
	return [point_at(o), t, Vector2(-t.y, t.x)]


func _build_gate(g: Dictionary) -> void:
	var f := _cross_frame(g.at)
	var c: Vector2 = f[0]
	var n: Vector2 = f[2]
	var half := half_width_at(g.at) + verge + 6.0
	if g.side != 0:
		half *= 0.5
		c += n * half * g.side
	_build_boom(g, c, n, half, g.side)


func _build_boom(g: Dictionary, c: Vector2, n: Vector2, half: float, gate_side: int) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = c
	body.rotation = n.angle()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(half * 2.0, 8.0)
	shape.shape = rect
	shape.disabled = true
	body.add_child(shape)
	add_child(body)
	var bar := Line2D.new()
	bar.points = PackedVector2Array([c - n * half, c + n * half])
	bar.width = 6.0
	bar.texture = Art.tex("kerb")
	bar.texture_mode = Line2D.LINE_TEXTURE_TILE
	bar.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	bar.z_index = 2
	add_child(bar)
	var lights: Array = []
	for side in [-1.0, 1.0]:
		if gate_side != 0 and gate_side != side:
			continue   # a half-road boom pivots from the shoulder
		var post := Polygon2D.new()
		var p: Vector2 = c + n * (half + 6.0) * side
		post.polygon = PackedVector2Array([p + Vector2(-4, -4), p + Vector2(4, -4), p + Vector2(4, 4), p + Vector2(-4, 4)])
		post.color = Color("2c2c34")
		add_child(post)
		var lamp := Polygon2D.new()
		lamp.polygon = PackedVector2Array([p + Vector2(-2, -2), p + Vector2(2, -2), p + Vector2(2, 2), p + Vector2(-2, 2)])
		lamp.z_index = 2
		add_child(lamp)
		lights.append(lamp)
	g["body"] = body
	g["shape"] = shape
	g["bar"] = bar
	g["lights"] = lights
	g["centre"] = c
	g["across"] = n
	g["half"] = half


func _tick_gates() -> void:
	for g in gates + _route_gates:
		if not g.has("shape"):
			continue
		var cycle: float = g.open + g.closed
		var want: bool = fposmod(time + g.phase, cycle) >= g.open
		if want and not g.shut:
			# Never close on top of a car: wait until the gateway is clear.
			for car in cars:
				if car.knocked_out:
					continue
				var rel: Vector2 = car.global_position - g.centre
				var reach: float = g.half + car.size.length() * 0.5
				if absf(rel.dot(g.across.orthogonal())) < car.size.y * 0.6 + 6.0 and absf(rel.dot(g.across)) < reach:
					want = false
					break
		g.shut = want
		if want:
			for car in cars:
				if car.knocked_out:
					continue
				var rel2: Vector2 = car.global_position - g.centre
				if absf(rel2.dot(g.across)) < g.half and absf(rel2.dot(g.across.orthogonal())) < 40.0 and absf(car.speed()) < 10.0:
					gate_blocks += 1
		(g.shape as CollisionShape2D).disabled = not want
		(g.bar as Line2D).modulate = Color(1, 1, 1, 1.0) if want else Color(1, 1, 1, 0.18)
		var warn: bool = not want and _gate_closes_in(g) < 1.0
		if g.has("turnoff"):
			(g.turnoff as RouteDressing).set_gate_state(want, warn)
		for lamp in g.lights:
			(lamp as Polygon2D).color = Color("ff3030") if want or (warn and int(time * 6.0) % 2 == 0) else Color("40d050")


## Traffic counts as coming when it is in the box or less than CROSSING_WARN before it on its own road.
const CROSSING_WARN := 260.0


func _tick_crossings() -> void:
	var clear := crossing_clearance()
	for c in crossings:
		c.busy_a = false
		c.busy_b = false
		for car in cars:
			# A car on its cool-down lap passes through the others: nobody needs to stop for it.
			if not car.active() or car.finished:
				continue
			if fposmod(c.a - car.offset, length) < CROSSING_WARN or absf(_signed_gap(car.offset, c.a)) < clear:
				c.busy_a = true
			if fposmod(c.b - car.offset, length) < CROSSING_WARN or absf(_signed_gap(car.offset, c.b)) < clear:
				c.busy_b = true
		if c.busy_a and c.busy_b:
			crossing_meets += 1
		for lamp in c.lamps:
			var warn: bool = c.busy_b if lamp.road == "a" else c.busy_a
			(lamp.node as Polygon2D).color = Color("ffb020") if warn and int(time * 5.0) % 2 == 0 else Color("40401a")


## A warning lamp on the right of each approach to a crossing, outside the wall and clear of the other road.
func _build_crossing_lamps(c: Dictionary) -> void:
	for road in ["a", "b"]:
		var at: float = c[road]
		var other_at: float = c.b if road == "a" else c.a
		var back := crossing_clearance()
		var p := Vector2.ZERO
		while back < 400.0:
			var o := at - back
			p = point_at(o) + right_at(o) * (edge_reach(o, 1.0) + 11.0)
			var other := offset_near(p, other_at)
			if point_at(other).distance_to(p) > half_width_at(other) + verge + 14.0:
				break
			back += 8.0
		var post := Polygon2D.new()
		post.polygon = _diamond(p, 11.0)
		post.color = Color("2c2c34")
		post.z_index = 2
		add_child(post)
		var lamp := Polygon2D.new()
		lamp.polygon = _diamond(p, 7.0)
		lamp.color = Color("40401a")
		lamp.z_index = 2
		add_child(lamp)
		c.lamps.append({"road": road, "node": lamp})


func _diamond(p: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])


func _build_train(tr: Dictionary) -> void:
	var f := _cross_frame(tr.at)
	var c: Vector2 = f[0]
	var t: Vector2 = f[1]
	var n: Vector2 = f[2]
	var reach := bounds.size.length() * 0.6
	tr["centre"] = c
	tr["along"] = t
	tr["dir"] = n
	tr["reach"] = reach
	var sleepers := Line2D.new()
	sleepers.points = PackedVector2Array([c - n * reach, c + n * reach])
	sleepers.width = RAILWAY_HALF_WIDTH * 2.0
	sleepers.texture = _sleeper_texture()
	sleepers.texture_mode = Line2D.LINE_TEXTURE_TILE
	sleepers.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	add_child(sleepers)
	for side in [-1.0, 1.0]:
		var rail := Line2D.new()
		rail.points = PackedVector2Array([c - n * reach + t * 7.0 * side, c + n * reach + t * 7.0 * side])
		rail.width = 2.0
		rail.default_color = Color("9a9aa6")
		add_child(rail)
	var lights: Array = []
	for side in [-1.0, 1.0]:
		var lamp := Polygon2D.new()
		var p: Vector2 = c + n * (half_width_at(tr.at) + verge + 10.0) * side - t * 18.0
		lamp.polygon = PackedVector2Array([p + Vector2(-3, -3), p + Vector2(3, -3), p + Vector2(3, 3), p + Vector2(-3, 3)])
		lamp.color = Color("401010")
		lamp.z_index = 2
		add_child(lamp)
		lights.append(lamp)
	tr["lights"] = lights
	var node := Node2D.new()
	node.z_index = 3
	node.rotation = n.angle() + PI / 2.0
	node.visible = false
	for i in tr.cars + 1:
		var body := Polygon2D.new()
		var y := float(i) * 44.0
		body.polygon = PackedVector2Array([Vector2(-11, y - 20), Vector2(11, y - 20), Vector2(11, y + 20), Vector2(-11, y + 20)])
		body.color = Color("2f5d3a") if i == 0 else Color("5a5f6a")
		node.add_child(body)
		var roof := Polygon2D.new()
		roof.polygon = PackedVector2Array([Vector2(-8, y - 16), Vector2(8, y - 16), Vector2(8, y + 16), Vector2(-8, y + 16)])
		roof.color = Color("4f8a5a") if i == 0 else Color("8a909c")
		node.add_child(roof)
		if i == 0:
			var nose := Polygon2D.new()
			nose.polygon = PackedVector2Array([Vector2(-11, y - 20), Vector2(11, y - 20), Vector2(0, y - 27)])
			nose.color = Color("f2c230")
			node.add_child(nose)
	add_child(node)
	tr["node"] = node


func _sleeper_texture() -> Texture2D:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 8:
		for x in 3:
			img.set_pixel(x, y, Color("5a3f2a"))
	return ImageTexture.create_from_image(img)


func _tick_trains() -> void:
	for tr in trains:
		if not tr.has("node"):
			continue
		var length_px := float(tr.cars + 1) * 44.0
		var travel: float = tr.reach * 2.0 + length_px
		var tt := fposmod(time + tr.phase, tr.period)
		var head: float = -tr.reach + tt * tr.speed
		var running: bool = tt * tr.speed < travel
		tr.head = head if running else -INF
		if not running:
			tr.hit = {}
		var node: Node2D = tr.node
		node.visible = running
		if running:
			node.position = tr.centre + tr.dir * head
		var near := _train_near(tr)
		for lamp in tr.lights:
			(lamp as Polygon2D).color = Color("ff3030") if near and int(time * 4.0) % 2 == 0 else Color("401010")
		if not running:
			continue
		for car in cars:
			if not car.active() or car.finished or car.airborne > 0.0 or tr.hit.has(car):
				continue
			var rel: Vector2 = car.global_position - tr.centre
			var along := rel.dot(tr.dir)
			var side := rel.dot(tr.along)
			if absf(side) < 11.0 + car.size.x * 0.5 and along < head + 20.0 and along > head - length_px - 20.0:
				tr.hit[car] = true
				train_hits += 1
				car.velocity += tr.dir * 240.0
				car.take_damage(60.0, null)
				car.bumped.emit(car, TRAIN_HIT)   # the sound, rumble and camera jolt of a hard hit


func _build_features() -> void:
	for c in crossings:
		_build_crossing_lamps(c)
	for g in gates:
		_build_gate(g)
	for tr in trains:
		_build_train(tr)
	for r in ramps:
		var s := Sprite2D.new()
		s.texture = Art.tex("ramp")
		var o: float = (r.from + r.to) / 2.0
		var lanes: Vector2 = r.lanes * half_width_at(o)
		s.position = point_at(o) + right_at(o) * (lanes.x + lanes.y) * 0.5
		s.rotation = heading_at(o)
		s.z_index = DECK_Z + 1 if level_at(o) > 0 else 0
		var ts := s.texture.get_size()
		s.scale = Vector2((lanes.y - lanes.x) / ts.x, (r.to - r.from) / ts.y)
		if is_table_course():
			CourseEnvironment.add_table_ramp(self, s, o, lanes)
		add_child(s)
	for g in gaps:
		var l := PackedVector2Array()
		var r := PackedVector2Array()
		var o: float = g.from
		while o <= g.to + 0.1:
			var w := half_width_at(o) + verge + GAP_WATER
			var c := point_at(o)
			var t := tangent_at(o)
			var n := Vector2(-t.y, t.x)
			l.append(c + n * w)
			r.append(c - n * w)
			o += 4.0
		add_child(_textured_strip(l, r, Art.tex("water"), false))


func _build_patches() -> void:
	for section in sections:
		if section.side != 0.0:
			_build_side_section(section)
			continue
		var span: float = section.to - section.from
		var count := maxi(1, ceili(span / STEP))
		for band in 12:
			var left := PackedVector2Array()
			var right := PackedVector2Array()
			var a := lerpf(-1.0, 1.0, float(band) / 12.0)
			var b := lerpf(-1.0, 1.0, float(band + 1) / 12.0)
			var edge_a := section_edges(section, a, 1.0)
			var edge_b := section_edges(section, b, 1.0)
			for i in count + 1:
				var t := float(i) / count
				var oa := lerpf(edge_a.x, edge_a.y, t)
				var ob := lerpf(edge_b.x, edge_b.y, t)
				left.append(point_at(oa) + right_at(oa) * a * edge_reach(oa, a))
				right.append(point_at(ob) + right_at(ob) * b * edge_reach(ob, b))
			_patch_layer.add_child(_textured_strip(left, right, Art.tex(section.surface), false))
	for p in patches:
		var poly := Polygon2D.new()
		var pts := PackedVector2Array()
		for i in 48:
			var angle := TAU * i / 48.0
			pts.append(p.pos + Vector2.from_angle(angle) * patch_reach(p, angle))
		poly.polygon = pts
		poly.texture = Art.tex(p.surface)
		poly.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		_patch_layer.add_child(poly)


## Scenery stands where it would grow or be built: trees in groves with bushes round their edges, and a few on
## their own; rocks in outcrops round a boulder; houses and sheds in hamlets along a lane; drums and cones in
## groups by the start, where the teams work. Grandstands and tyre stacks stand only where they serve the race
## (_build_trackside). Most of it lies near the track, where the camera looks (_scenery_spot). All from the
## track's own seed.
func _build_decor() -> void:
	var dec: Dictionary = data.get("decor", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = int(dec.get("seed", 1))
	var kinds: Array = dec.get("props", ["tree"])
	var count := int(int(dec.get("count", 120)) * DECOR_DENSITY)
	var theme: String = data.get("theme", "")
	if theme in ["heaven", "sci_fi"]:
		count = 0
	elif theme in ["tiny", "toys"]:
		# On a table the scenery is what lies on it: the teams' drums and cones, and a teacup or toy blocks.
		count = mini(count, 30)
		kinds = ["drums", "cones", "teacup" if theme == "tiny" else "blocks"]
	var layer := Node2D.new()
	add_child(layer)
	var grid := {}
	for fixture in course_fixtures:
		_note_prop(grid, fixture.pos, fixture.size)
	_build_landmarks(layer, rng, grid)
	if count <= 0:
		return
	# Reeds grow where the water meets the banks; then the creeks keep everything else off their water and banks,
	# but for the plants that grow along them.
	var scale_k := float(dec.get("scale", 1.0))
	count = maxi(0, count - _build_reeds(layer, rng, grid, scale_k))
	for creek in creeks:
		for i in creek.course.size():
			_note_prop(grid, creek.course[i], (creek.half_widths[i] + creek.banks[i]) / DECOR_SPACING)
		for pool in creek.pools:
			_note_prop(grid, pool.pos, (pool.radius + Creek.BANK.y) / DECOR_SPACING)
	preload("res://src/race/braking_boards.gd").install(self, grid)
	_build_trackside(layer, kinds, rng, grid, scale_k)
	count = maxi(0, count - _build_paddock(layer, kinds, rng, grid, scale_k))
	count = maxi(0, count - _build_shore(layer, rng, grid, scale_k))
	count = maxi(0, count - _build_banks(layer, rng, grid, scale_k))
	# The rest is shared out by how often each kind of thing is listed. In the country, where mostly plants and
	# rocks are listed, buildings, clutter and scattered things beyond their caps go to the plants, or to the
	# rocks where nothing grows. Where mostly buildings and clutter are listed, as in a harbour or a works, they
	# are the place.
	var plants := kinds.filter(func(k: String) -> bool: return k in PLANT_KINDS)
	var rocks := kinds.filter(func(k: String) -> bool: return k in ROCK_KINDS)
	var buildings := kinds.filter(func(k: String) -> bool: return k in BUILDING_KINDS)
	var clutter := kinds.filter(func(k: String) -> bool: return k in CLUTTER_KINDS)
	var scattered := kinds.filter(func(k: String) -> bool: return SCATTERED.has(k))
	var listed := maxf(1.0, plants.size() + rocks.size() + buildings.size() + clutter.size() + scattered.size())
	var for_buildings := roundi(count * buildings.size() / listed)
	var for_clutter := roundi(count * clutter.size() / listed)
	var for_scattered := mini(roundi(count * scattered.size() / listed), _room_for_scattered(scattered, count))
	if buildings.size() + clutter.size() <= plants.size() + rocks.size():
		for_buildings = mini(for_buildings, MOST_BUILDINGS)
		for_clutter = mini(for_clutter, MOST_CLUTTER)
		for_scattered = mini(for_scattered, MOST_SCATTERED)
	# Shares rounded one by one can add up to more than the count: the rocks, the scattered things, then the
	# clutter give way.
	for_clutter = mini(for_clutter, count - for_buildings)
	for_scattered = mini(for_scattered, count - for_buildings - for_clutter)
	var for_rocks := mini(roundi(count * rocks.size() / listed), count - for_buildings - for_clutter - for_scattered)
	# What is left grows as plants, or lies as rocks where nothing grows, or as clutter where there are no rocks.
	var rest := count - for_buildings - for_clutter - for_scattered - for_rocks
	var for_plants := 0
	if not plants.is_empty():
		for_plants = rest
	elif not rocks.is_empty():
		for_rocks += rest
	elif not clutter.is_empty():
		for_clutter += rest
	_build_hamlets(layer, rng, grid, buildings, for_buildings, scale_k)
	_build_groves(layer, rng, grid, plants, for_plants, scale_k)
	_build_outcrops(layer, rng, grid, rocks, for_rocks, scale_k)
	_build_clutter(layer, rng, grid, clutter, for_clutter, scale_k)
	_build_scattered(layer, rng, grid, scattered, for_scattered, scale_k)


## The world's landmarks (LANDMARKS) stand before the rest of the scenery, which stands round them: one group of
## each kind, the biggest first, then more up to each kind's most, wherever there is room in view of the road.
## Each group stands apart from the others; its own members (crags, vents, solar panels) stand close together.
func _build_landmarks(layer: Node2D, rng: RandomNumberGenerator, grid: Dictionary) -> void:
	var kinds: Dictionary = LANDMARKS.get(data.get("theme", ""), {})
	var stood: Array[Dictionary] = []
	var placed := {}
	for pass_ in 2:
		for kind: String in kinds:
			var most: int = kinds[kind][0]
			for _attempt in (1 if pass_ == 0 else most):
				var left: int = most - placed.get(kind, 0)
				if left <= 0:
					break
				placed[kind] = placed.get(kind, 0) + _build_landmark_group(layer, rng, grid, kind,
					mini(int(kinds[kind][1]), left), stood)


## A group of up to `together` landmarks of `kind`: the first at a spot in view of the road where it fits, the rest
## round it. How many stood.
func _build_landmark_group(layer: Node2D, rng: RandomNumberGenerator, grid: Dictionary, kind: String,
		together: int, stood: Array[Dictionary]) -> int:
	var foot: String = LANDMARK_BASES.get(kind, kind)   # what it stands on
	var reach := _box_half(foot, float(Art.PROP_SIZE[foot])).length()
	var group := stood.size()
	for t in LANDMARK_TRIES:
		var o := rng.randf() * length
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var beyond := rng.randf_range(LANDMARK_BAND.x, LANDMARK_BAND.y)
		var p := point_at(o) + right_at(o) * side * (edge_reach(o, side) + reach + beyond)
		var turn := _landmark_turn(kind, p, rng)
		if not _landmark_fits(grid, foot, p, turn, reach, stood, group):
			continue
		_stand_landmark(layer, grid, kind, p, turn, reach, stood, group)
		var count := 1
		for k in (together - 1) * 8:
			if count >= together:
				break
			var q := p + Vector2.from_angle(rng.randf() * TAU) * reach * rng.randf_range(1.7, 2.4)
			var q_turn := turn if kind in BUILT_LANDMARKS or kind in SUN_LANDMARKS else _landmark_turn(kind, q, rng)
			if _landmark_fits(grid, foot, q, q_turn, reach, stood, group):
				_stand_landmark(layer, grid, kind, q, q_turn, reach, stood, group)
				count += 1
		return count
	return 0


## How a landmark at `p` lies: a building with its long side along the nearest road, as it was built; solar
## panels all facing the sun; anything else about upright (LANDMARK_TILT).
func _landmark_turn(kind: String, p: Vector2, rng: RandomNumberGenerator) -> float:
	if kind in BUILT_LANDMARKS:
		var tex: Texture2D = Art.tex(kind)
		var along := tangent_at(offset_of(p)).angle() + (PI / 2.0 if tex.get_height() > tex.get_width() else 0.0)
		return along + (PI if rng.randf() < 0.5 else 0.0)
	if kind in SUN_LANDMARKS:
		return 0.0
	return rng.randf_range(-LANDMARK_TILT, LANDMARK_TILT)


## Whether a landmark standing on `foot` (itself, or its base) fits at `p`: LANDMARK_BAND beyond the walls of the
## nearest road, as any scenery does (_fits), off a creek's banks as well as its water, and LANDMARK_GAP from the
## edges of the landmarks of other groups.
func _landmark_fits(grid: Dictionary, foot: String, p: Vector2, turn: float, reach: float,
		stood: Array[Dictionary], group: int) -> bool:
	if inside_walls(p, -(reach + LANDMARK_BAND.x)) or not inside_walls(p, -(reach + LANDMARK_BAND.y)):
		return false
	for other in stood:
		var gap := 0.0 if other.group == group else LANDMARK_GAP
		if p.distance_to(other.pos) < reach + float(other.reach) + gap:
			return false
	if on_water(p, reach + Creek.BANK.y):
		return false
	return _fits(grid, foot, p, float(Art.PROP_SIZE[foot]), turn)


## Stands a landmark on its base, if it has one, which the rest of the scenery keeps off out to the farthest
## corner, `reach`.
func _stand_landmark(layer: Node2D, grid: Dictionary, kind: String, p: Vector2, turn: float, reach: float,
		stood: Array[Dictionary], group: int) -> void:
	if LANDMARK_BASES.has(kind):
		_place_prop(layer, grid, LANDMARK_BASES[kind], p, float(Art.PROP_SIZE[LANDMARK_BASES[kind]]), turn)
	_place_prop(layer, grid, kind, p, float(Art.PROP_SIZE[kind]), turn)
	props[-1].group = group
	_note_prop(grid, p, reach / DECOR_SPACING)
	stood.append({"pos": p, "reach": reach, "group": group})


## Bushes and the odd tree along a creek's banks and round its springs, where the ground is wet, in view of the
## track. How many.
func _build_banks(layer: Node2D, rng: RandomNumberGenerator, grid: Dictionary, scale_k: float) -> int:
	var placed := 0
	var near := bounds.grow(BANK_PLANTS_REACH)
	for creek in creeks:
		var c := creek.course
		var i := 1
		while i < c.size() - 1:
			var across := (c[i + 1] - c[i - 1]).normalized().orthogonal()
			for side in [-1.0, 1.0]:
				if not near.has_point(c[i]) or rng.randf() > BANK_PLANTS:
					continue
				var kind := "tree" if rng.randf() < 0.2 else "bush"
				var size := float(Art.PROP_SIZE[kind]) * rng.randf_range(0.7, 1.1) * scale_k
				var away: float = creek.half_widths[i] + creek.banks[i] + size * 0.45 + rng.randf_range(0.0, 8.0)
				if _try_prop(layer, grid, kind, c[i] + across * side * away, size, rng.randf() * TAU):
					placed += 1
			i += rng.randi_range(2, 4)
		for pool in creek.pools:
			for k in rng.randi_range(3, 6):
				var kind := "tree" if rng.randf() < 0.25 else "bush"
				var size := float(Art.PROP_SIZE[kind]) * rng.randf_range(0.7, 1.1) * scale_k
				var away: float = pool.radius + Creek.BANK.y + size * 0.45 + rng.randf_range(0.0, 10.0)
				var at: Vector2 = pool.pos + Vector2.from_angle(rng.randf() * TAU) * away
				if _try_prop(layer, grid, kind, at, size, rng.randf() * TAU):
					placed += 1
	return placed


## A spot outside the walls on either side of the track, `least` to `least + band` beyond them: more often near.
func _beside_track(rng: RandomNumberGenerator, least: float, band: float) -> Vector2:
	var o := rng.randf() * length
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	return point_at(o) + right_at(o) * side * (edge_reach(o, side) + least + pow(rng.randf(), 2.0) * band)


## Where a grove, an outcrop or a lone plant lies: mostly beside the track (_beside_track), the rest anywhere on
## the map, so that the open ground the camera shows when it zooms out is not bare.
func _scenery_spot(rng: RandomNumberGenerator, least: float, band: float) -> Vector2:
	if rng.randf() < DECOR_NEAR_SHARE:
		return _beside_track(rng, least, band)
	return Vector2(rng.randf_range(bounds.position.x, bounds.end.x), rng.randf_range(bounds.position.y, bounds.end.y))


## Whether a `kind` of `size` fits at `p`, turned by `turn`: outside the walls and clear of them as drawn, off
## the railways and clear of the scenery in `grid`.
func _fits(grid: Dictionary, kind: String, p: Vector2, size: float, turn: float) -> bool:
	if inside_walls(p, -(DECOR_CLEARANCE + size * 0.5)) or _crowded(grid, p, size):
		return false
	if _prop_on_railway(kind, p, size, turn) or on_water(p, _footing(kind, size)):
		return false
	return not _touches_wall(kind, p, size, turn)


## Places a `kind` of `size` at `p`, turned by `turn`, if it fits there. Whether it did.
func _try_prop(layer: Node2D, grid: Dictionary, kind: String, p: Vector2, size: float, turn: float) -> bool:
	if not _fits(grid, kind, p, size, turn):
		return false
	_place_prop(layer, grid, kind, p, size, turn)
	return true


## One of `kinds`, of its own size give or take a fifth, at `p` turned any way. Whether it fitted.
func _try_any(layer: Node2D, rng: RandomNumberGenerator, grid: Dictionary, kinds: Array, p: Vector2,
		scale_k: float) -> bool:
	var kind: String = kinds[rng.randi() % kinds.size()]
	var size := float(Art.PROP_SIZE.get(kind, 28)) * rng.randf_range(0.8, 1.2) * scale_k
	return _try_prop(layer, grid, kind, p, size, rng.randf() * TAU)


## Trees in groves of a few to a dozen, thickest in the middle, with undergrowth (bushes, scrub, flowers) round
## the edge; some kinds of tree (cacti, dead trees, palms, toadstools) more often stand alone.
func _build_groves(layer: Node2D, rng: RandomNumberGenerator, grid: Dictionary, plants: Array, budget: int,
		scale_k: float) -> void:
	var trees := plants.filter(func(k: String) -> bool: return k in TREE_KINDS)
	var bushes := plants.filter(func(k: String) -> bool: return k in UNDERGROWTH_KINDS)
	if trees.is_empty():
		trees = bushes
	var placed := 0
	var tries := 0
	while placed < budget and tries < budget * 3:
		tries += 1
		var kind: String = trees[rng.randi() % trees.size()]
		if rng.randf() < float(LONE_SHARE.get(kind, 0.15)):
			if _try_any(layer, rng, grid, [kind], _scenery_spot(rng, DECOR_CLEARANCE, DECOR_NEAR_BAND), scale_k):
				placed += 1
			continue
		var centre := _scenery_spot(rng, DECOR_CLEARANCE + 16.0, GROVE_BAND)
		var radius := rng.randf_range(GROVE_RADIUS.x, GROVE_RADIUS.y)
		for i in int(radius / 7.0):
			var d := minf(absf(rng.randfn(0.0, 0.5)), 1.0) * radius
			var at := centre + Vector2.from_angle(rng.randf() * TAU) * d
			var pool: Array = bushes if d > radius * 0.6 and not bushes.is_empty() else [kind]
			if _try_any(layer, rng, grid, pool, at, scale_k):
				placed += 1
				if placed >= budget:
					return


## Rocks in outcrops: a big rock with a few smaller stones round it. The big one is mostly the world's own
## (`rocks` other than plain rock: a granite boulder, a snowy one, a lava rock, crystals), else a big plain rock.
func _build_outcrops(layer: Node2D, rng: RandomNumberGenerator, grid: Dictionary, rocks: Array, budget: int,
		scale_k: float) -> void:
	var hearts := rocks.filter(func(k: String) -> bool: return k != "rock")
	var stone: String = "rock" if hearts.size() < rocks.size() or hearts.is_empty() else hearts[0]
	var placed := 0
	var tries := 0
	while placed < budget and tries < budget * 4:
		tries += 1
		var centre := _scenery_spot(rng, DECOR_CLEARANCE, DECOR_NEAR_BAND)
		var heart := stone
		var big := float(Art.PROP_SIZE[stone]) * rng.randf_range(1.2, 1.6) * scale_k
		if not hearts.is_empty() and rng.randf() < 0.7:
			heart = hearts[rng.randi() % hearts.size()]
			big = float(Art.PROP_SIZE[heart]) * rng.randf_range(0.85, 1.15) * scale_k
		if not _try_prop(layer, grid, heart, centre, big, rng.randf() * TAU):
			continue
		placed += 1
		for i in rng.randi_range(2, 5):
			var size := float(Art.PROP_SIZE[stone]) * rng.randf_range(0.4, 0.85) * scale_k
			var at := centre + Vector2.from_angle(rng.randf() * TAU) * (big * 0.5 + size * 0.4 + rng.randf_range(0.0, 12.0))
			if placed < budget and _try_prop(layer, grid, stone, at, size, rng.randf() * TAU):
				placed += 1


## Houses and sheds in hamlets of two to five, in two rows facing each other across a lane that runs the way of
## the road nearby, set back from the track. A hamlet ends at the first building that would not fit, so that each
## has a neighbour; where fewer than two would fit, there is no hamlet.
func _build_hamlets(layer: Node2D, rng: RandomNumberGenerator, grid: Dictionary, buildings: Array, budget: int,
		scale_k: float) -> void:
	var placed := 0
	var tries := 0
	while placed < budget and tries < 20 + budget * 2:
		tries += 1
		var o := rng.randf() * length
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var centre := point_at(o) + right_at(o) * side * (edge_reach(o, side) + rng.randf_range(60.0, 200.0))
		var along := tangent_at(o)
		var across := along.orthogonal()
		var n := mini(rng.randi_range(2, 5), budget - placed)
		if n < 2:
			return
		var lane := rng.randf_range(6.0, 12.0)
		var ends := [0.0, 0.0]   # how far along the lane each row reaches
		var fitting: Array[Dictionary] = []
		for i in n:
			var kind: String = buildings[rng.randi() % buildings.size()]
			var size := float(Art.PROP_SIZE.get(kind, 28)) * rng.randf_range(0.9, 1.15) * scale_k
			var row := 1.0 if i % 2 == 0 else -1.0
			# Side by side along its row, HAMLET_GAP apart whatever the sizes of the neighbours.
			var x: float = 0.0 if i < 2 else ends[i % 2] + HAMLET_GAP + size * 0.5
			var at := centre + along * x + across * row * (lane + size * 0.5)
			var turn := along.angle() + (0.0 if row > 0.0 else PI)   # each faces the lane
			if not _fits(grid, kind, at, size, turn):
				break
			fitting.append({"kind": kind, "at": at, "size": size, "turn": turn})
			ends[i % 2] = x + size * 0.5
		if fitting.size() < 2:
			continue
		for b in fitting:
			if _try_prop(layer, grid, b.kind, b.at, b.size, b.turn):
				placed += 1


## How many of the `scattered` kinds a track with `count` props can have, given the most of each (SCATTERED).
static func _room_for_scattered(scattered: Array, count: int) -> int:
	var room := 0
	for kind: String in SCATTERED:
		if kind in scattered:
			var most: int = SCATTERED[kind][1]
			room += most if most > 0 else count
	return room


## Things that lie about the land in small groups of one kind, set down side by side: hay bales in a field, logs
## and stumps by a wood, a fallen tree, a water tank, fumaroles, a landing craft and its dishes, heaps of cogs and
## pipes, containers, toy blocks, a teacup.
func _build_scattered(layer: Node2D, rng: RandomNumberGenerator, grid: Dictionary, scattered: Array, budget: int,
		scale_k: float) -> void:
	var left := {}
	for kind: String in scattered:
		var most: int = SCATTERED[kind][1]
		left[kind] = most if most > 0 else budget
	var placed := 0
	var tries := 0
	while placed < budget and tries < budget * 4:
		tries += 1
		var open := scattered.filter(func(k: String) -> bool: return left[k] > 0)
		if open.is_empty():
			return
		var kind: String = open[rng.randi() % open.size()]
		var centre := _scenery_spot(rng, DECOR_CLEARANCE, DECOR_NEAR_BAND)
		var apart := float(Art.PROP_SIZE[kind]) * scale_k * 1.1
		var along := Vector2.from_angle(rng.randf() * TAU)
		var turn := along.angle() + PI / 2.0
		for i in mini(rng.randi_range(1, SCATTERED[kind][0]), mini(budget - placed, left[kind])):
			var size := float(Art.PROP_SIZE[kind]) * rng.randf_range(0.85, 1.15) * scale_k
			var at := centre + along * apart * i + along.orthogonal() * rng.randf_range(-4.0, 4.0)
			if _try_prop(layer, grid, kind, at, size, turn + rng.randf_range(-0.2, 0.2)):
				placed += 1
				left[kind] -= 1


## Reeds along a creek and round its springs, where the water meets the bank, in view of the track. Built before
## the creek keeps the rest of the scenery off its water and banks. How many.
func _build_reeds(layer: Node2D, rng: RandomNumberGenerator, grid: Dictionary, scale_k: float) -> int:
	var placed := 0
	var near := bounds.grow(BANK_PLANTS_REACH)
	for creek in creeks:
		var c := creek.course
		var i := 1
		while i < c.size() - 1:
			var across := (c[i + 1] - c[i - 1]).normalized().orthogonal()
			for side: float in [-1.0, 1.0]:
				if not near.has_point(c[i]) or rng.randf() > REEDS:
					continue
				var at := c[i] + across * side * (creek.half_widths[i] + rng.randf_range(-2.0, creek.banks[i]))
				if creek.pools.any(func(pool: Dictionary) -> bool: return at.distance_to(pool.pos) < pool.radius - 3.0):
					continue
				if _try_reeds(layer, rng, grid, at, scale_k):
					placed += 1
			i += rng.randi_range(2, 4)
		for pool in creek.pools:
			for k in rng.randi_range(2, 5):
				var at: Vector2 = pool.pos + Vector2.from_angle(rng.randf() * TAU) * (pool.radius
					+ rng.randf_range(-2.0, Creek.BANK.x))
				if near.has_point(at) and _try_reeds(layer, rng, grid, at, scale_k):
					placed += 1
	return placed


## Places reeds at `at` if they fit: outside the walls and clear of them, off the railways and clear of the other
## scenery. Unlike the rest, they may stand in the edge of the water. Whether they did.
func _try_reeds(layer: Node2D, rng: RandomNumberGenerator, grid: Dictionary, at: Vector2, scale_k: float) -> bool:
	var size := float(Art.PROP_SIZE.reeds) * rng.randf_range(0.7, 1.1) * scale_k
	var turn := rng.randf() * TAU
	if inside_walls(at, -(DECOR_CLEARANCE + size * 0.5)) or _crowded(grid, at, size):
		return false
	if _prop_on_railway("reeds", at, size, turn) or _touches_wall("reeds", at, size, turn):
		return false
	_place_prop(layer, grid, "reeds", at, size, turn)
	return true


## Where the track lists them: the paddock of a racing venue beside the start, on the side with more room
## (_paddock_places), and marshal posts round the lap, on the outside of the bend where there is one. How many.
func _build_paddock(layer: Node2D, kinds: Array, rng: RandomNumberGenerator, grid: Dictionary,
		scale_k: float) -> int:
	var placed := 0
	if kinds.any(func(k: String) -> bool: return k in PADDOCK_KINDS):
		var best: Array[Dictionary] = []
		for side: float in [1.0, -1.0]:
			var places := _paddock_places(kinds, side, rng, grid, scale_k)
			if places.size() > best.size():
				best = places
		for b in best:
			if _try_prop(layer, grid, b.kind, b.at, b.size, b.turn):
				placed += 1
	if not "marshal" in kinds:
		return placed
	var n := maxi(1, floori(length / MARSHAL_SPACING))
	var samples := centre.size()
	for k in n:
		var o := (float(k) + 0.5) * length / n
		var i := int(o / length * samples) % samples
		var bend := normals[(i - 3 + samples) % samples].angle_to(normals[(i + 3) % samples])
		var side := -signf(bend) if absf(bend) > 0.01 else (1.0 if k % 2 == 0 else -1.0)
		var size := float(Art.PROP_SIZE.marshal) * scale_k
		var turn := tangent_at(o).angle()
		var p := _trackside_spot("marshal", o, side, edge_reach(o, side) + DECOR_CLEARANCE + size * 0.6, size, turn)
		if p.is_finite() and not _crowded(grid, p, size) and not _prop_on_railway("marshal", p, size, turn) \
				and not on_water(p, _footing("marshal", size)):
			_place_prop(layer, grid, "marshal", p, size, turn)
			placed += 1
	return placed


## The places that fit in a paddock on `side` of the start: the teams' transporters parked in a row along the
## road behind the grandstands, a truck's length and a gap apart along the row however the road bends, each with
## its gazebo in front: a team has both or is not there. The first place where the toilets fit, in the front row,
## is theirs, and the last where the fuel tanker fits, in the back row. Each kind only where the track lists it;
## PADDOCK_FILL of the other places are taken.
func _paddock_places(kinds: Array, side: float, rng: RandomNumberGenerator, grid: Dictionary,
		scale_k: float) -> Array[Dictionary]:
	var pitch := float(Art.PROP_SIZE.transporter) * scale_k + PADDOCK_GAP
	var slots: Array[float] = []
	var last := Vector2.INF
	var o := -PADDOCK_REACH
	while o <= PADDOCK_REACH:
		var at := fposmod(o, length)
		var p := _paddock_spot(at, side, PADDOCK_BACK.y * scale_k)
		if not last.is_finite() or p.distance_to(last) >= pitch:
			slots.append(at)
			last = p
		o += PADDOCK_STEP
	var backwards := slots.duplicate()
	backwards.reverse()
	var places: Array[Dictionary] = []
	var used := {}
	for end in [["toilets", PADDOCK_BACK.x, slots], ["tanker", PADDOCK_BACK.y, backwards]]:
		if not end[0] in kinds:
			continue
		for at: float in end[2]:
			var place := {} if used.has(at) else _paddock_place(end[0], at, side, end[1], rng, grid, scale_k)
			if not place.is_empty():
				places.append(place)
				used[at] = true
				break
	var team := [["gazebo", PADDOCK_BACK.x], ["transporter", PADDOCK_BACK.y]].filter(
		func(member: Array) -> bool: return member[0] in kinds)
	for at in slots:
		if team.is_empty() or used.has(at) or rng.randf() > PADDOCK_FILL:
			continue
		var members: Array[Dictionary] = []
		for member in team:
			var place := _paddock_place(member[0], at, side, member[1], rng, grid, scale_k)
			if not place.is_empty():
				members.append(place)
		if members.size() == team.size():
			places.append_array(members)
	return places


## A `kind` in the paddock, `back` beyond the wall on `side` at offset `at`, parked along the road either way
## round; empty if it does not fit there.
func _paddock_place(kind: String, at: float, side: float, back: float, rng: RandomNumberGenerator,
		grid: Dictionary, scale_k: float) -> Dictionary:
	var size := float(Art.PROP_SIZE[kind]) * rng.randf_range(0.95, 1.05) * scale_k
	var p := _paddock_spot(at, side, back * scale_k)
	var turn := tangent_at(at).angle() + (PI if rng.randf() < 0.5 else 0.0)
	if not _fits(grid, kind, p, size, turn):
		return {}
	return {"kind": kind, "at": p, "size": size, "turn": turn}


## The spot `back` beyond the wall on `side` of offset `at`.
func _paddock_spot(at: float, side: float, back: float) -> Vector2:
	return point_at(at) + right_at(at) * side * (edge_reach(at, side) + back)


## The things of the shore where a track has a sea, in view of it: on a beach, parasols with loungers beside them
## on the dry sand; along a quay, boats moored end to end and a container yard behind them; and a few boats out
## at sea. How many.
func _build_shore(layer: Node2D, rng: RandomNumberGenerator, grid: Dictionary, scale_k: float) -> int:
	if sea == null:
		return 0
	var points := sea.waterline(bounds.grow(BANK_PLANTS_REACH), SHORE_SPACING)
	if points.is_empty():
		return 0
	var placed := _build_quay(layer, rng, grid, points, scale_k) if sea.quay \
		else _build_beach(layer, rng, grid, points, scale_k)
	for k in rng.randi_range(BOATS_OUT.x, BOATS_OUT.y):
		var at := points[rng.randi() % points.size()] + sea.towards * rng.randf_range(40.0, 260.0)
		var size := float(Art.PROP_SIZE.boat) * rng.randf_range(0.9, 1.15) * scale_k
		if _try_boat(layer, grid, at, size, rng.randf() * TAU):
			placed += 1
	return placed


## Parasols on the dry sand above the wet, each with a lounger or two beside it, heads up the beach: a parasol
## stands only where one of its loungers fits too.
func _build_beach(layer: Node2D, rng: RandomNumberGenerator, grid: Dictionary, points: PackedVector2Array,
		scale_k: float) -> int:
	var placed := 0
	var face := sea.towards.angle() - PI / 2.0
	var i := rng.randi() % 4
	while i < points.size():
		var w := points[i]
		i += rng.randi_range(2, 4)
		if rng.randf() > PARASOLS:
			continue
		var size := float(Art.PROP_SIZE.parasol) * rng.randf_range(0.9, 1.1) * scale_k
		var at := w - sea.towards * (sea.shore_width(w) + rng.randf_range(14.0, 50.0))
		var turn := rng.randf() * TAU
		if not _fits(grid, "parasol", at, size, turn):
			continue
		var loungers: Array[Dictionary] = []
		var sides := [1.0, -1.0] if rng.randf() < 0.4 else [1.0 if rng.randf() < 0.5 else -1.0]
		for side: float in sides:
			var lounger := float(Art.PROP_SIZE.loungers) * rng.randf_range(0.95, 1.05) * scale_k
			var by := at + sea.across * side * (size * 0.5 + lounger * 0.4 + 2.0)
			var heads := face + rng.randf_range(-0.15, 0.15)
			if _fits(grid, "loungers", by, lounger, heads):
				loungers.append({"at": by, "size": lounger, "turn": heads})
		if loungers.is_empty():
			continue
		_place_prop(layer, grid, "parasol", at, size, turn)
		placed += 1
		for l in loungers:
			_place_prop(layer, grid, "loungers", l.at, l.size, l.turn)
			placed += 1
	return placed


## Boats moored end to end along a quay, and behind the quay a container yard: blocks of rows of containers end to
## end along it, a lane between the blocks. A block is laid whole or not at all.
func _build_quay(layer: Node2D, rng: RandomNumberGenerator, grid: Dictionary, points: PackedVector2Array,
		scale_k: float) -> int:
	var placed := 0
	var along := sea.across.angle()
	var i := 0
	while i < points.size():
		if rng.randf() > MOORED:
			i += 1
			continue
		var size := float(Art.PROP_SIZE.boat) * rng.randf_range(0.9, 1.15) * scale_k
		var turn := along + (PI if rng.randf() < 0.5 else 0.0)
		var at := points[i] + sea.towards * (_reach_along("boat", size, turn, sea.towards) + 1.0)
		if _try_boat(layer, grid, at, size, turn):
			placed += 1
		i += ceili((size + 6.0) / SHORE_SPACING)
	var size := float(Art.PROP_SIZE.container) * scale_k
	var half := _box_half("container", size)
	i = rng.randi() % 6
	while i < points.size():
		var rows := rng.randi_range(YARD_ROWS.x, YARD_ROWS.y)
		var columns := rng.randi_range(YARD_COLUMNS.x, YARD_COLUMNS.y)
		var back := sea.shore_width(points[i]) + 16.0 + half.y
		var block := PackedVector2Array()
		for r in rows:
			for c in columns:
				var at := points[i] - sea.towards * (back + r * (half.y * 2.0 + YARD_GAP)) \
					+ sea.across * c * (half.x * 2.0 + YARD_GAP)
				if _fits(grid, "container", at, size, along):
					block.append(at)
		if block.size() == rows * columns:
			for at in block:
				_place_prop(layer, grid, "container", at, size, along)
				placed += 1
		i += ceili((columns * (half.x * 2.0 + YARD_GAP) + rng.randf_range(30.0, 120.0)) / SHORE_SPACING)
	return placed


## Places a boat at `at`, turned by `turn`, if it lies wholly on the water and clear of the other scenery. Whether
## it did.
func _try_boat(layer: Node2D, grid: Dictionary, at: Vector2, size: float, turn: float) -> bool:
	var out := _reach_along("boat", size, turn, sea.towards)
	if not sea.afloat(at, out, _reach_along("boat", size, turn, sea.across)) or _crowded(grid, at, size):
		return false
	_place_prop(layer, grid, "boat", at, size, turn)
	return true


## Drums and cones in small groups behind the walls, most of them near the start, where the teams work.
func _build_clutter(layer: Node2D, rng: RandomNumberGenerator, grid: Dictionary, clutter: Array, budget: int,
		scale_k: float) -> void:
	var placed := 0
	var tries := 0
	while placed < budget and tries < budget * 4:
		tries += 1
		var o := fposmod(rng.randfn(0.0, 0.12) * length, length) if rng.randf() < 0.6 else rng.randf() * length
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var centre := point_at(o) + right_at(o) * side * (edge_reach(o, side) + rng.randf_range(16.0, 70.0))
		var kind: String = clutter[rng.randi() % clutter.size()]
		var along := tangent_at(o)
		for i in rng.randi_range(2, 5):
			var size := float(Art.PROP_SIZE.get(kind, 16)) * rng.randf_range(0.9, 1.1) * scale_k
			var at := centre + along * (i - 2) * size * 1.1 + along.orthogonal() * rng.randf_range(-2.0, 2.0)
			if placed < budget and _try_prop(layer, grid, kind, at, size, rng.randf() * TAU):
				placed += 1


## Trackside dressing: grandstands along the start straight and tyre stacks round the outside of sharp bends.
func _build_trackside(layer: Node2D, kinds: Array, rng: RandomNumberGenerator, grid: Dictionary, scale_k: float) -> void:
	if "stand" in kinds:
		for spot in [[-90.0, 1.0], [-90.0, -1.0], [110.0, 1.0], [110.0, -1.0]]:
			var o := fposmod(float(spot[0]), length)
			var side: float = spot[1]
			var size := float(Art.PROP_SIZE.stand) * scale_k
			var turn := tangent_at(o).angle()
			var p := _trackside_spot("stand", o, side, edge_reach(o, side) + DECOR_CLEARANCE + size * 0.3, size, turn)
			if p.is_finite() and not _crowded(grid, p, size) and not _prop_on_railway("stand", p, size, turn) \
					and not on_water(p, _footing("stand", size)):
				_place_prop(layer, grid, "stand", p, size, turn)
	if not "tyres" in kinds:
		return
	var n := centre.size()
	var step := length / n
	var i := 0
	while i < n:
		var bend := normals[(i - 3 + n) % n].angle_to(normals[(i + 3) % n]) / (6.0 * step)
		if absf(bend) < TYRE_STACK_TURN:
			i += 1
			continue
		# The outside of the bend, where a car that misses it ends up.
		var o := float(i) * step
		var side := -signf(bend)
		for k in 3:
			var ok := o + (k - 1) * 22.0
			var size := float(Art.PROP_SIZE.tyres) * rng.randf_range(0.9, 1.15) * scale_k
			var away := edge_reach(ok, side) + DECOR_CLEARANCE + size * 0.5
			var p := point_at(ok) + right_at(ok) * side * away
			if _crowded(grid, p, size) or on_railway(p, size * 0.5):
				continue
			var turn := rng.randf() * TAU
			p = _trackside_spot("tyres", ok, side, away, size, turn)
			if p.is_finite() and not _crowded(grid, p, size) and not _prop_on_railway("tyres", p, size, turn) \
					and not on_water(p, _footing("tyres", size)):
				_place_prop(layer, grid, "tyres", p, size, turn)
		i += int(TYRE_STACK_SPACING / step)


## The first spot, from `away` beside offset `o` on `side` and moving out, where a trackside prop is clear of the
## walls as drawn; Vector2.INF if there is none within DECOR_PUSHES, or it is within the walls of another stretch
## of road.
func _trackside_spot(kind: String, o: float, side: float, away: float, size: float, turn: float) -> Vector2:
	for k in DECOR_PUSHES + 1:
		var p := point_at(o) + right_at(o) * side * (away + k * DECOR_PUSH)
		if not _touches_wall(kind, p, size, turn):
			return Vector2.INF if inside_walls(p) else p
	return Vector2.INF


## Whether a prop would stand within DECOR_WALL_GAP of a wall as drawn. Scenery is placed against the walls'
## planned line (edge_reach), but the drawn wall strays from it: it swings out within the length of a long prop,
## curves round its ends on the inside of a bend, and follows other stretches of road. The prop's footprint is its
## sprite's box when it stands up as a box, else a disc.
func _touches_wall(kind: String, p: Vector2, size: float, turn: float) -> bool:
	var half := _box_half(kind, size)
	var box: bool = PROP_SHAPES.get(kind, [""])[0] == "box"
	var gap := DECOR_WALL_GAP + wall_width() / 2.0
	var reach := (half.length() if box else size * 0.5) + gap
	var r := Vector2(reach, reach)
	for cell in _cells_along(p - r, p + r):
		for idx in _wall_cells.get(cell, []):
			var a := (_wall_segments[idx] - p).rotated(-turn)
			var b := (_wall_segments[idx + 1] - p).rotated(-turn)
			if box:
				if _segment_meets_box(a, b, half + Vector2(gap, gap)):
					return true
			elif Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, b).length() < size * 0.5 + gap:
				return true
	return false


## Whether `p` lies within `gap` of the centre line of a wall as drawn, which strays from the walls' planned line
## (_touches_wall).
func near_wall(p: Vector2, gap: float) -> bool:
	var r := Vector2(gap, gap)
	for cell in _cells_along(p - r, p + r):
		for idx in _wall_cells.get(cell, []):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, _wall_segments[idx], _wall_segments[idx + 1])) < gap:
				return true
	return false


## Whether the segment a-b meets the box of half size `half` about the origin (clipping the segment to the box).
static func _segment_meets_box(a: Vector2, b: Vector2, half: Vector2) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for axis in 2:
		if is_zero_approx(d[axis]):
			if absf(a[axis]) > half[axis]:
				return false
			continue
		var ta := (-half[axis] - a[axis]) / d[axis]
		var tb := (half[axis] - a[axis]) / d[axis]
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
		if t0 > t1:
			return false
	return true


## Too close to scenery already placed. The search reaches as many cells as the largest prop placed so far
## needs: big props must stand further apart than one cell.
func _crowded(grid: Dictionary, p: Vector2, size: float) -> bool:
	var cell := Vector2i(floori(p.x / DECOR_CELL), floori(p.y / DECOR_CELL))
	var reach := ceili((size + _largest_prop) * DECOR_SPACING / DECOR_CELL)
	for dx in range(-reach, reach + 1):
		for dy in range(-reach, reach + 1):
			for other in grid.get(cell + Vector2i(dx, dy), []):
				if p.distance_to(other.pos) < (size + float(other.size)) * DECOR_SPACING:
					return true
	return false


## Would something reaching `radius` from `pos` cover a railway line? A train runs the whole length of its line,
## across the map, and would drive through it. Uses only the crossing's offset, so it works before the trains
## are built (the creeks are laid first).
func on_railway(pos: Vector2, radius: float) -> bool:
	for tr in trains:
		if absf((pos - point_at(tr.at)).dot(tangent_at(tr.at))) < RAILWAY_HALF_WIDTH + radius:
			return true
	return false


## Whether a prop's footprint covers a railway line (on_railway). A box turned across the line reaches farther
## towards it than half its size.
func _prop_on_railway(kind: String, p: Vector2, size: float, turn: float) -> bool:
	for tr in trains:
		var across := tangent_at(tr.at)
		if absf((p - point_at(tr.at)).dot(across)) < RAILWAY_HALF_WIDTH + _reach_along(kind, size, turn, across):
			return true
	return false


## How far a prop's footprint reaches from its middle along `dir`: half its size for a round one, and for a box
## (PROP_SHAPES) its sprite's half sides, turned by `turn`.
func _reach_along(kind: String, size: float, turn: float, dir: Vector2) -> float:
	if PROP_SHAPES.get(kind, [""])[0] != "box":
		return size * 0.5
	var half := _box_half(kind, size)
	var x := Vector2.from_angle(turn)
	return absf(dir.dot(x)) * half.x + absf(dir.dot(x.orthogonal())) * half.y


## How much of a prop must stand on dry ground, as a reach from its middle: a box (PROP_SHAPES) all of it, to its
## farthest corner; a plant or a rock only its foot, as its crown or its edge may hang over a bank.
func _footing(kind: String, size: float) -> float:
	if PROP_SHAPES.get(kind, [""])[0] == "box":
		return _box_half(kind, size).length()
	return size * FOOT


## How far `p` lies outside a prop's sprite as it stands on the ground (props), negative inside it: outside its
## box, turned with it, where nothing of it shows. A round thing's corners are empty, but a square one, such as a
## gazebo's canopy, fills them.
func prop_gap(prop: Dictionary, p: Vector2) -> float:
	var d: Vector2 = p - prop.pos
	var out := d.rotated(-float(prop.turn)).abs() - _box_half(prop.kind, prop.size)
	return out.max(Vector2.ZERO).length() + minf(maxf(out.x, out.y), 0.0)


## Half the sides of a prop's sprite drawn at `size`, which its longer side spans.
func _box_half(kind: String, size: float) -> Vector2:
	var tex: Texture2D = Art.tex(kind)
	return tex.get_size() * (size / maxf(tex.get_size().x, tex.get_size().y)) * 0.5


func _place_prop(layer: Node2D, grid: Dictionary, kind: String, p: Vector2, size: float,
		turn: float, boundary := false) -> void:
	var tex: Texture2D = Art.tex(kind)
	var k := size / maxf(tex.get_size().x, tex.get_size().y)
	var shape: Array = PROP_SHAPES.get(kind, [])
	var height := size * float(shape[1]) if not shape.is_empty() else 0.0
	if height > 0.0:
		# The shadow falls away from the sun, longer for taller things.
		var shadow := Sprite2D.new()
		shadow.texture = tex
		shadow.position = terrain.ground_position(p + SUN_SHADOW * height)
		shadow.rotation = turn
		shadow.scale = Vector2(k, k)
		shadow.modulate = Color(0.05, 0.04, 0.03, 0.26)
		layer.add_child(shadow)
	var s := Sprite2D.new()
	s.texture = tex
	s.position = terrain.ground_position(p)
	s.rotation = turn
	s.scale = Vector2(k, k)
	if kind == "cactus" and data.get("theme", "") == "hell":
		s.modulate = Color(1.0, 0.34, 0.7)
	layer.add_child(s)
	if height > 0.0:
		_raise(s, String(shape[0]), height, size)
	_note_prop(grid, p, size)
	var list := course_fixtures if boundary else props
	list.append({"kind": kind, "pos": p, "size": size, "height": height, "turn": turn})


func _note_prop(grid: Dictionary, p: Vector2, size: float) -> void:
	_largest_prop = maxf(_largest_prop, size)
	var cell := Vector2i(floori(p.x / DECOR_CELL), floori(p.y / DECOR_CELL))
	if not grid.has(cell):
		grid[cell] = []
	grid[cell].append({"pos": p, "size": size})


## Give a ground sprite height: copies of it at rising levels, shaded darker lower down, with the lit top at
## `height`. box: straight walls (buildings, stacks); cone: narrowing to the top (pines, cones); lump: a low
## rounded heap (rocks, bushes); crown: a trunk under a canopy (trees, palms).
func _raise(ground: Sprite2D, shape: String, height: float, size: float) -> void:
	var slices := clampi(ceili(height / PROP_SLICE), 1, PROP_MAX_SLICES)
	var tint := ground.modulate
	ground.modulate = tint * Color(PROP_BASE_SHADE, PROP_BASE_SHADE, PROP_BASE_SHADE)
	for j in range(1, slices + 1):
		var t := float(j) / slices
		var z := height * t
		var shade := lerpf(PROP_BASE_SHADE, 1.0, t) if j < slices else 1.0
		var spread := 1.0
		match shape:
			"cone":
				spread = lerpf(1.0, 0.3, t)
			"lump":
				spread = lerpf(1.0, 0.7, t)
			"crown":
				if t < 0.5:
					var trunk := Polygon2D.new()
					trunk.polygon = _disc(size * 0.09)
					trunk.position = ground.position
					trunk.color = Color("4a3524").darkened(0.5 * (1.0 - t))
					elevation.level(z).add_child(trunk)
					continue
				spread = lerpf(0.75, 1.0, (t - 0.5) * 2.0)
		var s := Sprite2D.new()
		s.texture = ground.texture
		s.position = ground.position
		s.rotation = ground.rotation
		s.scale = ground.scale * spread
		s.modulate = tint * Color(shade, shade, shade)
		elevation.level(z).add_child(s)


static func _disc(r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for a in 8:
		out.append(Vector2.from_angle(TAU * a / 8.0) * r)
	return out


## Called every frame with the camera centre: scenery at a height is drawn in perspective from there.
func update_prop_depth(camera_position: Vector2) -> void:
	elevation.set_camera(camera_position)
	life.camera = camera_position
