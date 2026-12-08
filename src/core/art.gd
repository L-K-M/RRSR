class_name Art
## Textures by name. Uses the processed art in res://assets/ when it is there and draws a simple placeholder
## otherwise, so the game always runs (and tests never depend on generated art).

const DIRS := ["res://assets/tiles/", "res://assets/sprites/", "res://assets/ui/"]
## Size in world pixels of the longest side of each decoration.
const PROP_SIZE := {"tree": 40, "pine": 34, "palm": 42, "cactus": 22, "bush": 20, "rock": 22, "tyres": 16,
	"drums": 16, "cones": 14, "stand": 90, "house": 64, "shed": 56, "snowpine": 34, "haybale": 20, "logs": 28,
	"stump": 12, "deadtree": 38, "scrub": 18, "flowers": 18, "boulder": 36, "reeds": 18, "parasol": 22,
	"loungers": 18, "beachhut": 30, "gazebo": 24, "transporter": 64, "toilets": 22, "crates": 16, "container": 40,
	"boat": 30, "pallets": 16, "tanker": 40, "watertank": 28, "marshal": 16, "barn": 60, "cabin": 44,
	"toadstool": 30, "crystals": 26, "lavarock": 26, "fumarole": 30, "lander": 30, "dish": 34, "cogs": 36,
	"pipes": 40, "fallentree": 56, "snowrock": 30, "blocks": 32, "teacup": 34,
	# Landmarks (Track.LANDMARKS), drawn at the size their sprites are made at, in the scale of their world: a plate
	# on the kitchen counter is bigger than a castle keep, and the church in the miniature garden smaller than a shed.
	"crag": 120, "chapel": 80, "temple": 84, "fountain": 52, "lavapool": 120, "vent": 80, "spires": 56,
	"keep": 100, "ruin": 64, "tower": 48, "greattree": 120, "stones": 96, "fairyring": 84, "stumphouse": 64,
	"board": 260, "plate": 220, "toaster": 200, "fruitbowl": 200, "blockcastle": 240, "ball": 110, "ringtower": 100,
	"top": 80, "church": 44, "windmill": 40, "geartrain": 120, "clockface": 110, "boiler": 80, "spire": 72,
	"weatherstation": 52, "skypad": 100, "beacon": 48, "habitat": 100, "solar": 80, "cloudisle": 225,
	"cloudisle_small": 150}

static var _cache := {}
static var _paint_shader: Shader


static func tex(name: String) -> Texture2D:
	if _cache.has(name):
		return _cache[name]
	var t: Texture2D = null
	for d in DIRS:
		var p: String = d + name + ".png"
		if ResourceLoader.exists(p):
			t = load(p)
			break
	if t == null:
		t = _placeholder(name)
	_cache[name] = t
	return t


## The texture of a car model: its body sprite with the model's livery painted over the red body panels.
## Still red where the paint shader (or painted_car) puts the driver's colour.
static func car(model: String) -> Texture2D:
	var key := "_car_" + model
	if _cache.has(key):
		return _cache[key]
	var c := Cars.get_car(model)
	var img := _rgba(tex("car_" + c.body))
	_livery(img, c.livery, c.livery_color)
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


static func _rgba(t: Texture2D) -> Image:
	var img := t.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img


static func _is_paint(p: Color) -> bool:
	return p.a > 0.0 and minf(p.h, 1.0 - p.h) < 0.05 and p.s > 0.45


## Patterns over the paint only (glass, tyres and lights stay), sized to the sprite.
static func _livery(img: Image, kind: String, col: Color) -> void:
	if kind == "plain":
		return
	var w := img.get_width()
	var h := img.get_height()
	var cx := (w - 1) / 2.0
	for y in h:
		for x in w:
			var p := img.get_pixel(x, y)
			if not _is_paint(p):
				continue
			var on := false
			var dx := absf(x - cx)
			match kind:
				"centre": on = dx < 1.0
				"twin": on = dx >= 1.5 and dx < 2.5
				"sides": on = dx >= w * 0.5 - 4.0 and dx < w * 0.5 - 3.0
				"nose": on = y >= h * 0.12 and y < h * 0.12 + 2
				"chequer": on = y >= int(h * 0.62) and y < int(h * 0.62) + 2 and (x + y) % 2 == 0
				"sash": on = absf((x - cx) - (y - h * 0.5) * 0.5) < 1.0
				"roundel": on = Vector2(x - cx, y - h * 0.45).length() < minf(w * 0.18, 3.2)
			if on:
				# Keep the sprite's shading on the stripe.
				img.set_pixel(x, y, Color(col.r * (0.55 + 0.45 * p.v), col.g * (0.55 + 0.45 * p.v), col.b * (0.55 + 0.45 * p.v), p.a))


## A car texture repainted on the CPU (menus draw textures directly, without the paint shader).
static func painted_car(model: String, c: Color) -> Texture2D:
	var key := "_paint_%s_%s" % [model, c.to_html()]
	if _cache.has(key):
		return _cache[key]
	var img := _rgba(car(model))
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			if _is_paint(p):
				var v := clampf(p.v * (0.55 + 0.6 * c.v) + (1.0 - c.s) * 0.25, 0.0, 1.0)
				img.set_pixel(x, y, Color.from_hsv(c.h, clampf(p.s * c.s / 0.8, 0.0, 1.0), v, p.a))
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


static func paint_material(c: Color) -> ShaderMaterial:
	if _paint_shader == null:
		_paint_shader = load("res://src/core/paint.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _paint_shader
	m.set_shader_parameter("target", Vector3(c.h, c.s, c.v))
	return m


static func checker() -> Texture2D:
	if _cache.has("_checker"):
		return _cache["_checker"]
	var img := Image.create(64, 8, false, Image.FORMAT_RGBA8)
	for y in 8:
		for x in 64:
			var on := ((x / 4) + (y / 4)) % 2 == 0
			img.set_pixel(x, y, Color.WHITE if on else Color(0.08, 0.08, 0.1))
	var t := ImageTexture.create_from_image(img)
	_cache["_checker"] = t
	return t


# --- Placeholders -----------------------------------------------------------

const _GROUND := {
	"grass": [Color("3f8f2f"), Color("4fa53a"), Color("367a28")],
	"asphalt": [Color("4a4a52"), Color("55555e"), Color("3f3f46")],
	"concrete": [Color("9a9a96"), Color("a8a8a3"), Color("8c8c88")],
	"dirt": [Color("8a5d35"), Color("9a6a3e"), Color("7a502c")],
	"sand": [Color("d8b56a"), Color("e2c27a"), Color("c9a55c")],
	"snow": [Color("e8eef6"), Color("f6f9fc"), Color("cfdcec")],
	"packed_snow": [Color("cfd8e4"), Color("dbe3ec"), Color("bcc8d8")],
	"ice": [Color("a8d4ec"), Color("bfe2f4"), Color("94c4e0")],
	"water": [Color("2f7fa8"), Color("3a8fba"), Color("286f96")],
	"oil": [Color("141418"), Color("22222a"), Color("0c0c10")],
	"grass_lush": [Color("2f7a2c"), Color("3a8a33"), Color("276a25")],
	"grass_dry": [Color("8f9a4a"), Color("a3a457"), Color("7d8a40")],
	"gravel": [Color("a87a5a"), Color("8a6a55"), Color("c09a70")],
	"hardpan": [Color("d6b98c"), Color("c9a97a"), Color("8a7055")],
	"dunegrass": [Color("e2cd94"), Color("9aa074"), Color("d4bd82")],
	"snow_crust": [Color("e0e9f4"), Color("f4f8fc"), Color("c4d4e8")],
	"scree": [Color("8a8a8e"), Color("e8eef6"), Color("6e6a66")],
	"ash": [Color("55555a"), Color("46464b"), Color("6a6a70")],
	"lavafield": [Color("26242a"), Color("1c1b20"), Color("e0702a")],
	"regolith": [Color("7a8496"), Color("8a94a6"), Color("6a7486")],
	"mare": [Color("5a6274"), Color("4e5668"), Color("666e80")],
	"asphalt_patch": [Color("3a3a42"), Color("42424a"), Color("34343b")],
}


static func _placeholder(name: String) -> Texture2D:
	var img: Image
	if _GROUND.has(name):
		img = _noise(64, 64, _GROUND[name], hash(name))
	elif name.begins_with("car_"):
		img = _car_img(name)
	else:
		match name:
			"kerb":
				img = Image.create(32, 8, false, Image.FORMAT_RGBA8)
				for x in 32:
					for y in 8:
						img.set_pixel(x, y, Color("d8323c") if (x / 8) % 2 == 0 else Color.WHITE)
			"tyrewall", "barrier":
				img = Image.create(16, 8, false, Image.FORMAT_RGBA8)
				img.fill(Color(0, 0, 0, 0))
				for x in 16:
					for y in 8:
						var d := Vector2(x % 8 - 3.5, y - 3.5).length()
						if d < 4.0:
							img.set_pixel(x, y, Color(0.1, 0.1, 0.12) if d > 1.6 else Color(0.25, 0.25, 0.28))
			"ramp":
				img = Image.create(32, 16, false, Image.FORMAT_RGBA8)
				for x in 32:
					for y in 16:
						var chevron := (y + absi(x - 16) / 2) % 6 < 2
						img.set_pixel(x, y, Color("f2c230") if chevron else Color("8a5d35"))
			"rocket":
				img = _blob(6, 14, Color("dddddd"), Color("d8323c"))
			"homing":
				img = _blob(6, 14, Color("f2c230"), Color("d8323c"))
			"mine":
				img = _blob(10, 10, Color("303036"), Color("e83030"))
			"oil":
				img = _blob(32, 32, Color(0.05, 0.05, 0.07, 0.85), Color(0.15, 0.12, 0.25, 0.85))
			"puff":
				img = _blob(8, 8, Color(1, 1, 1, 0.9), Color(0.8, 0.8, 0.8, 0.9))
			"boom":
				img = _blob(24, 24, Color("ffd040"), Color("f05020"))
			"tree", "pine", "snowpine", "bush", "palm":
				img = _blob(24, 24, Color("1f5f22"), Color("3f8f2f"))
			"cactus":
				img = _blob(12, 12, Color("2f7a3a"), Color("4fa05a"))
			"rock":
				img = _blob(16, 14, Color("6b6b70"), Color("8a8a90"))
			"tyres", "drums", "cones":
				img = _blob(10, 10, Color("202024"), Color("d06020"))
			_:
				img = _blob(24, 24, Color("8a8a90"), Color("b0b0b8"))
	return ImageTexture.create_from_image(img)


static func _noise(w: int, h: int, cols: Array, seed_value: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for y in h:
		for x in w:
			var r := rng.randf()
			img.set_pixel(x, y, cols[0] if r < 0.6 else (cols[1] if r < 0.85 else cols[2]))
	return img


static func _blob(w: int, h: int, outer: Color, inner: Color) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(w - 1, h - 1) / 2.0
	for y in h:
		for x in w:
			var d := Vector2((x - c.x) / (w / 2.0), (y - c.y) / (h / 2.0)).length()
			if d <= 1.0:
				img.set_pixel(x, y, inner if d < 0.55 else outer)
	return img


## Placeholder body: a red box of the body's size with tyres and a windscreen.
static func _car_img(name: String) -> Image:
	var body: Dictionary = Cars.BODIES.get(name.substr(4), Cars.BODIES.hatch)
	var long := int(body.size.y)
	var w := int(body.size.x)
	var img := Image.create(w, long, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var red := Color("d8323c")
	for y in long:
		for x in w:
			var edge := x == 0 or x == w - 1
			var wheel := (x < 2 or x >= w - 2) and ((y >= 3 and y < 9) or (y >= long - 9 and y < long - 3))
			if wheel:
				img.set_pixel(x, y, Color(0.08, 0.08, 0.08))
			elif x >= 2 and x < w - 2:
				var c := red
				if y >= long / 3 and y < long / 3 + 5:
					c = Color("3a4660")
				if x >= w / 2 - 1 and x <= w / 2:
					c = c.lerp(Color.WHITE, 0.8)
				if y == 0 or y == long - 1 or x == 2 or x == w - 3:
					c = c.darkened(0.5)
				img.set_pixel(x, y, c)
			elif edge:
				pass
	return img
