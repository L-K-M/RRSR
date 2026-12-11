class_name Terrain
extends RefCounted
## The lie of the land a world's ground is drawn by. Where a world has more than one kind of ground (KINDS), its
## damp hollows grow one and its dry rises another: lush grass where the rain gathers and thin dry grass on a rise,
## a clay pan in a desert hollow and wind-scoured gravel on the rises, drifted snow crust and scree, old lava in the
## hollows of hell and ash over its rises, the dark lunar plains in the moon's basins. Between them lies the world's
## plain ground.
##
## How damp each spot lies is a field over the ground: noise for the rises and hollows, then pulled damper round
## water and in the shade of trees, and drier round rocks, buildings and the paddock, where the soil is thin or worn
## (settle). The ground shader (ground.gdshader) draws each pixel from one of the textures, with a fine grain making
## each boundary ragged; damp_at tells the scenery what the field says without the grain.

const CELL := 24.0           ## world pixels per value of the field
const RISE := 700.0          ## typical breadth of a rise or a hollow
const SPREAD := 1.2          ## how far the noise spreads round the middle
const DAMP := 0.65           ## damper than this: the damp ground
const DRY := 0.35            ## drier than this: the dry ground
const GRAIN := 0.07          ## how far the fine grain moves a boundary, in the field's units
const GRAIN_SIZE := 256      ## texels in the grain, one per world pixel
const GRAIN_FEATURE := 40.0  ## world pixels across the grain's biggest lobes
## A world's other grounds, by its theme or else by its ground's surface: "damp" for the hollows and "dry" for the
## rises ("" for none). They are drawn in the world's tint, as its plain ground is, but for those listed in "own",
## which keep their own colours (hell's glowing lava); "shade": whether the ground under trees is damp ground.
const KINDS := {
	"beach": {"damp": "dunegrass", "dry": "", "own": [], "shade": false},
	"hell": {"damp": "lavafield", "dry": "ash", "own": ["damp"], "shade": false},
	"moon": {"damp": "mare", "dry": "", "own": [], "shade": false},
	"grass": {"damp": "grass_lush", "dry": "grass_dry", "own": [], "shade": true},
	"sand": {"damp": "hardpan", "dry": "gravel", "own": [], "shade": false},
	"snow": {"damp": "snow_crust", "dry": "scree", "own": [], "shade": false},
}
const WATER_REACH := 60.0    ## how far past a creek's banks the ground lies damp
const SHADE_REACH := 1.1     ## the damp under a tree, as a share of its size
const WORN_REACH := 1.4      ## the dry, worn ground round a rock, a building or a paddock's truck, as a share of
                             ## its size
const WORN := Track.BUILDING_KINDS + Track.PADDOCK_KINDS + Track.ROCK_KINDS + ["stand", "marshal"]
const SHADE := ["tree", "pine", "snowpine", "palm", "toadstool", "bush"]

var rect := Rect2()            ## the ground the field covers, in world pixels
var material: ShaderMaterial   ## the ground's, or null where it is plain: one texture, or a colour
var kinds := {}                ## this world's KINDS entry, or empty

var _size := Vector2i.ZERO
var _field := PackedByteArray()   ## how damp each cell lies, 0 to 255, row by row
var _texture: ImageTexture
var _relief: TerrainRelief


## The field for `track`'s ground over `area`, drawn from `surface` (its texture `ground`, or null for a plain
## colour) at `scale` texels per world pixel in `tint`.
func _init(track: Track, area: Rect2, surface: String, ground: Texture2D, scale: float, tint: Color) -> void:
	kinds = KINDS.get(track.data.get("theme", ""), KINDS.get(surface, {}))
	if ground == null or kinds.is_empty():
		kinds = {}
		return
	rect = area
	_size = Vector2i(ceili(area.size.x / CELL), ceili(area.size.y / CELL))
	var noise := FastNoiseLite.new()
	noise.seed = int(track.data.get("decor", {}).get("seed", 1))
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.frequency = CELL / RISE
	# Noise images map -1..1 onto 0..255; spread it round the middle so that the hollows and rises show.
	var img := noise.get_image(_size.x, _size.y, false, false, false)
	img.adjust_bcs(1.0, SPREAD, 1.0)
	_field = img.get_data()
	_texture = ImageTexture.create_from_image(_image())
	material = ShaderMaterial.new()
	material.shader = preload("res://src/race/ground.gdshader")
	material.set_shader_parameter("field", _texture)
	material.set_shader_parameter("field_rect", Vector4(area.position.x, area.position.y, _size.x * CELL, _size.y * CELL))
	material.set_shader_parameter("grain", _grain(noise.seed))
	material.set_shader_parameter("grain_reach", GRAIN)
	material.set_shader_parameter("grain_span", float(GRAIN_SIZE))
	material.set_shader_parameter("tex_scale", scale)
	# The others are drawn in the plain ground's tint times their own: an "own" one undoes the world's tint.
	var undo := Vector4(1.0 / maxf(tint.r, 0.01), 1.0 / maxf(tint.g, 0.01), 1.0 / maxf(tint.b, 0.01), 1.0)
	for which in ["damp", "dry"]:
		var name: String = kinds[which]
		material.set_shader_parameter(which + "_tex", Art.tex(name) if name != "" else ground)
		material.set_shader_parameter(which + "_tint", undo if which in kinds.own else Vector4.ONE)
	material.set_shader_parameter("damp_at", DAMP if kinds.damp != "" else 2.0)
	material.set_shader_parameter("dry_at", DRY if kinds.dry != "" else -1.0)


func add_relief(track: Track, ground: Polygon2D) -> void:
	if material == null or track.is_table_course() or track.data.get("theme", "") == "harbor":
		return
	_relief = TerrainRelief.new()
	_relief.build(track, ground)
	ground.add_child(_relief)


## The drawn position of something on the ground. Placement and collisions use the original point.
func ground_position(point: Vector2) -> Vector2:
	return _relief.ground_position(point) if _relief != null else point


## How damp the land lies at `p`, from 0 to 1, without the grain: above DAMP the damp ground shows, below DRY the dry.
func damp_at(p: Vector2) -> float:
	if _field.is_empty():
		return 0.5
	var c := (p - rect.position) / CELL - Vector2(0.5, 0.5)
	var x0 := clampi(floori(c.x), 0, _size.x - 1)
	var y0 := clampi(floori(c.y), 0, _size.y - 1)
	var x1 := mini(x0 + 1, _size.x - 1)
	var y1 := mini(y0 + 1, _size.y - 1)
	var f := Vector2(clampf(c.x - x0, 0.0, 1.0), clampf(c.y - y0, 0.0, 1.0))
	var top := lerpf(_field[y0 * _size.x + x0], _field[y0 * _size.x + x1], f.x)
	var bottom := lerpf(_field[y1 * _size.x + x0], _field[y1 * _size.x + x1], f.x)
	return lerpf(top, bottom, f.y) / 255.0


## Which ground shows at `p`, without the grain: "damp", "dry" or "" for the plain ground.
func ground_at(p: Vector2) -> String:
	if kinds.is_empty():
		return ""
	var d := damp_at(p)
	if d > DAMP and kinds.damp != "":
		return "damp"
	if d < DRY and kinds.dry != "":
		return "dry"
	return ""


## Pulls the field round what stands on the land and the water across it, then shows it. Once the scenery stands.
func settle(track: Track) -> void:
	if _field.is_empty():
		return
	for creek in track.creeks:
		for i in range(0, creek.course.size(), 4):
			_pull(creek.course[i], creek.half_widths[i] + creek.banks[i] + WATER_REACH, 1.0, 0.7)
		for pool in creek.pools:
			_pull(pool.pos, pool.radius + Creek.BANK.y + WATER_REACH, 1.0, 0.8)
	for prop in track.props:
		if prop.kind in SHADE and kinds.shade:
			_pull(prop.pos, prop.size * SHADE_REACH, 1.0, 0.45)
		elif prop.kind in WORN:
			_pull(prop.pos, prop.size * WORN_REACH, 0.0, 0.5)
	_texture.update(_image())


func _image() -> Image:
	return Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_L8, _field)


## Pulls the field towards `value` round `p`: by `strength` at the middle, fading out at `radius` world pixels.
func _pull(p: Vector2, radius: float, value: float, strength: float) -> void:
	var c := (p - rect.position) / CELL
	var r := radius / CELL
	if r <= 0.0:
		return
	var to := value * 255.0
	for y in range(maxi(0, floori(c.y - r)), mini(_size.y - 1, ceili(c.y + r)) + 1):
		for x in range(maxi(0, floori(c.x - r)), mini(_size.x - 1, ceili(c.x + r)) + 1):
			var d := Vector2(x + 0.5, y + 0.5).distance_squared_to(c) / (r * r)
			if d < 1.0:
				var i := y * _size.x + x
				_field[i] = roundi(lerpf(_field[i], to, strength * (1.0 - d)))


## The fine grain that makes each boundary ragged: noise with lobes about GRAIN_FEATURE across down to single pixels,
## seamless so it repeats across the ground.
static func _grain(seed_value: int) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value + 1
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.frequency = 1.0 / GRAIN_FEATURE
	return ImageTexture.create_from_image(noise.get_seamless_image(GRAIN_SIZE, GRAIN_SIZE, false, false, 0.1, true))
