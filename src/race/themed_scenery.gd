extends Node2D
## What lies under a world's road and scenery: craters pitting the moon's dust, or the clouds and stars far below a
## road in the sky, which drift behind it. The worlds' landmarks are scenery (Track.LANDMARKS).

const SKY_DEPTH := -500.0   ## the clouds and stars under a road in the sky, which drift behind it
const BIG_CRATER_EVERY := 4  ## one crater in this many is a big one; the rest are small

var theme := ""
var background: Array[Vector2] = []   ## moon craters on the ground, or clouds and stars far below a sky road


func setup(track: Track) -> void:
	theme = str(track.data.get("theme", ""))
	if not theme in ["heaven", "sci_fi", "moon"]:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(track.data.get("decor", {}).get("seed", 1))
	var deep := theme != "moon"
	# Far below the road the sky shrinks towards the camera centre, so it needs a wider area to fill the view.
	var area := track.bounds.grow(900.0 if deep else 300.0)
	for i in (500 if deep else 300):
		background.append(Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y)))
	if deep:
		var sky := Node2D.new()
		sky.draw.connect(_draw_sky.bind(sky))
		track.elevation.level(SKY_DEPTH).add_child(sky)


func _draw_sky(ci: CanvasItem) -> void:
	for p in background:
		if theme == "heaven":
			ci.draw_circle(p, 14, Color(0.86, 0.96, 1.0, 0.45))
			ci.draw_circle(p + Vector2(14, 2), 10, Color(0.86, 0.96, 1.0, 0.45))
		else:
			ci.draw_circle(p, 2.0, Color("a9c7e8"))


func _draw() -> void:
	if theme != "moon":
		return
	for i in background.size():
		var tex := Art.tex("crater" if i % BIG_CRATER_EVERY == 0 else "crater_small")
		draw_texture(tex, (background[i] - tex.get_size() * 0.5).round())
