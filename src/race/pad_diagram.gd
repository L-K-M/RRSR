class_name PadDiagram
## A front view with exposed shoulder buttons. Drawn on the pause menu's canvas at its native resolution.

const SIZE := Vector2(368, 132)
const SHELL := Color("2c3249")
const EDGE := Color("737c98")
const RECESS := Color("111524")
const FACE := Color("424b65")
const GUIDE := Color("66708d")
const BODY := [
	Vector2(135, 30), Vector2(231, 30), Vector2(243, 35), Vector2(251, 45),
	Vector2(264, 95), Vector2(264, 107), Vector2(259, 118), Vector2(249, 124),
	Vector2(238, 124), Vector2(230, 119), Vector2(214, 101), Vector2(152, 101),
	Vector2(136, 119), Vector2(128, 124), Vector2(117, 124), Vector2(107, 118),
	Vector2(102, 107), Vector2(102, 95), Vector2(115, 45), Vector2(123, 35),
]


static func draw(ci: CanvasItem, at: Vector2) -> void:
	ci.draw_set_transform(at)
	var outline := PackedVector2Array(BODY)
	ci.draw_colored_polygon(outline, SHELL)
	outline.append(outline[0])
	ci.draw_polyline(outline, EDGE)

	_shoulder(ci, Vector2(126, 13), "LT")
	_shoulder(ci, Vector2(205, 13), "RT")
	_shoulder(ci, Vector2(118, 31), "LB")
	_shoulder(ci, Vector2(213, 31), "RB")
	_stick(ci, Vector2(139, 63), "")
	_stick(ci, Vector2(197, 84), "R3")
	_dpad(ci, Vector2(160, 87))
	var start := Rect2(181, 46, 13, 9)
	ci.draw_rect(start, RECESS)
	ci.draw_rect(start, EDGE, false)
	for y in [49, 51, 53]:
		ci.draw_line(Vector2(184, y), Vector2(191, y), UI.INK)

	_face_button(ci, Vector2(227, 57), "Y")
	_face_button(ci, Vector2(215, 69), "X")
	_face_button(ci, Vector2(239, 69), "B")
	_face_button(ci, Vector2(227, 81), "A")

	_callout(ci, "BRAKE", "LT / B", Vector2(4, 17), [Vector2(107, 20), Vector2(125, 20)])
	_callout(ci, "DRIFT", "LB", Vector2(4, 51), [Vector2(107, 45), Vector2(117, 38)])
	_callout(ci, "STEER", "STICK / D-PAD", Vector2(4, 91),
		[Vector2(99, 84), Vector2(117, 84), Vector2(130, 69)])
	ci.draw_polyline(PackedVector2Array([Vector2(117, 84), Vector2(129, 94), Vector2(149, 87)]), GUIDE)

	_callout(ci, "GAS", "RT / A", Vector2(278, 17), [Vector2(240, 20), Vector2(269, 20)])
	_callout(ci, "ITEM / BOOST", "RB / R3", Vector2(278, 51), [Vector2(248, 38), Vector2(269, 45)])
	UI.text(ci, Vector2(278, 85), "Y  MINE / OIL")
	UI.text(ci, Vector2(278, 101), "X  FIRE")

	ci.draw_line(Vector2(187, 46), Vector2(187, 13), GUIDE)
	UI.text(ci, Vector2(154, 9), "START PAUSE")
	ci.draw_set_transform(Vector2.ZERO)


static func _callout(ci: CanvasItem, action: String, keys: String, at: Vector2, path: Array[Vector2]) -> void:
	ci.draw_polyline(PackedVector2Array(path), GUIDE)
	UI.text(ci, at, action)
	UI.text(ci, at + Vector2(0, 13), keys, UI.S, UI.DIM)


static func _shoulder(ci: CanvasItem, at: Vector2, key: String) -> void:
	var rect := Rect2(at, Vector2(34, 14))
	ci.draw_rect(rect, RECESS)
	ci.draw_rect(rect, EDGE, false)
	UI.text(ci, at + Vector2(0, 11), key, UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x)


static func _stick(ci: CanvasItem, at: Vector2, key: String) -> void:
	ci.draw_circle(at, 11, RECESS)
	ci.draw_circle(at, 8, EDGE)
	ci.draw_circle(at, 7, FACE)
	if not key.is_empty():
		UI.text(ci, at + Vector2(-8, 4), key)


static func _face_button(ci: CanvasItem, at: Vector2, key: String) -> void:
	ci.draw_circle(at, 6, RECESS)
	ci.draw_circle(at, 5, FACE)
	UI.text(ci, at + Vector2(-4, 4), key)


static func _dpad(ci: CanvasItem, at: Vector2) -> void:
	ci.draw_rect(Rect2(at - Vector2(11, 4), Vector2(22, 8)), RECESS)
	ci.draw_rect(Rect2(at - Vector2(4, 11), Vector2(8, 22)), RECESS)
	ci.draw_rect(Rect2(at - Vector2(9, 3), Vector2(18, 6)), FACE)
	ci.draw_rect(Rect2(at - Vector2(3, 9), Vector2(6, 18)), FACE)
