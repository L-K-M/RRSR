class_name Art
## Textures by name. Uses the processed art in res://assets/ when it is there and draws a simple placeholder
## otherwise, so the game always runs (and tests never depend on generated art).

const DIRS := ["res://assets/tiles/", "res://assets/sprites/", "res://assets/ui/"]
## Size in world pixels of the longest side of each decoration.
const PROP_SIZE := {"tree": 40, "pine": 34, "palm": 40, "cactus": 22, "bush": 20, "rock": 22, "tyres": 16,
	"drums": 16, "cones": 14, "stand": 90, "house": 64, "shed": 56, "snowpine": 34}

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


static func car(chassis: String) -> Texture2D:
	return tex("car_" + chassis)


## A car texture repainted on the CPU (menus draw textures directly, without the paint shader).
static func painted_car(chassis: String, c: Color) -> Texture2D:
	var key := "_paint_%s_%s" % [chassis, c.to_html()]
	if _cache.has(key):
		return _cache[key]
	var img := car(chassis).get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			var red := minf(p.h, 1.0 - p.h)
			if p.a > 0.0 and red < 0.05 and p.s > 0.45:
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


static func _car_img(name: String) -> Image:
	var long := 30 if name == "car_coupe" else (34 if name == "car_gt" else 26)
	var w := 18 if name == "car_gt" else 16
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
