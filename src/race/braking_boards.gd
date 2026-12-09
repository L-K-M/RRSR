extends Node2D
## Countdown stripes give drivers a repeatable braking reference on the approach to a sharp corner.

const APPROACH := [180.0, 120.0, 60.0]
const HALF_DIAGONAL := 14.0
var stripes := 0
var paint := Color("e9e2c6")
var ink := Color("383c39")


static func install(track: Track, grid: Dictionary) -> void:
	var theme: String = track.data.get("theme", "")
	# These are boards planted on a racecourse, or snow poles on the mountain.
	if theme not in ["", "alps", "harbor", "beach", "storm", "clockwork"]:
		return
	var corners: Array[float] = []
	for apex in track.sharp_bends():
		if absf(track._signed_gap(0.0, apex.x)) < 360.0:
			continue
		if corners.any(func(other: float) -> bool: return absf(track._signed_gap(apex.x, other)) < 450.0):
			continue
		var spots := PackedVector2Array()
		for distance: float in APPROACH:
			var o := fposmod(apex.x - distance, track.length)
			var reach := track.edge_reach(o, apex.y) + track.wall_width() * 0.5 + HALF_DIAGONAL
			var p := track.point_at(o) + track.right_at(o) * apex.y * reach
			if track.near_crossing(o) or track.near_overpass(o) or track.inside_walls(p, -HALF_DIAGONAL):
				break
			if track.on_water(p, HALF_DIAGONAL) or track.on_railway(p, HALF_DIAGONAL):
				break
			if track._crowded(grid, p, HALF_DIAGONAL / Track.DECOR_SPACING):
				break
			spots.append(p)
		# An isolated last stripe could tell a driver to brake for the wrong corner.
		if spots.size() != APPROACH.size():
			continue
		for i in spots.size():
			var board := new()
			board.position = spots[i]
			board.rotation = track.heading_at(apex.x - APPROACH[i])
			board.stripes = spots.size() - i
			if theme == "alps":
				board.paint = Color("e18048")
				board.ink = Color("302c32")
			track.elevation.level(5.0).add_child(board)
			track._note_prop(grid, spots[i], HALF_DIAGONAL / Track.DECOR_SPACING)
		corners.append(apex.x)
		if corners.size() == 2:
			break


func _draw() -> void:
	# A pair of stakes, a dark timber back and the striped face angled towards the approaching field.
	for x in [-7.0, 7.0]:
		draw_rect(Rect2(x - 1, -6, 2, 14), Color("71664f"))
	draw_rect(Rect2(-11, -6, 22, 12), ink)
	draw_rect(Rect2(-10, -5, 20, 9), paint)
	for i in stripes:
		var x := 5.0 * (i - (stripes - 1) * 0.5)
		draw_line(Vector2(x + 1.5, -4), Vector2(x - 1.5, 3), ink, 2.5)
