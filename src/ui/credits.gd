extends Screen
## Credits and licences.

const LINES := [
	["GAME", "ORIGINAL DESIGN, CODE AND TRACKS", UI.GOLD],
	["", "BUILT WITH GODOT ENGINE (MIT LICENCE)", UI.INK],
	["ART", "GENERATED WITH CODEX IMAGE GENERATION FROM ORIGINAL", UI.GOLD],
	["", "DESCRIPTIONS, PROCESSED INTO PIXEL ART", UI.INK],
	["SOUND", "JUHANI JUNKALA - THE ESSENTIAL RETRO VIDEO GAME", UI.GOLD],
	["", "SOUND EFFECTS COLLECTION (CC0)", UI.INK],
	["MUSIC", "JUHANI JUNKALA - RETRO GAME MUSIC PACK (CC0)", UI.GOLD],
	["FONT", "DEPARTURE MONO BY HELENA ZHANG (SIL OFL 1.1)", UI.GOLD],
]


func _enter() -> void:
	Sfx.music("title")


func _input_screen() -> void:
	if t > 0.3 and (Devices.any_just_pressed("accept") != "" or Devices.any_just_pressed("back") != "" or take_tap() >= 0):
		Game.goto("ui/title")


func _on_tap(_p: Vector2) -> void:
	_tapped = 0


func _draw_screen(size: Vector2) -> void:
	title("CREDITS")
	var y := 80.0
	for l in LINES:
		if l[0] != "":
			y += 8
			UI.text(self, Vector2(60, y), l[0], UI.S, UI.DIM)
		UI.text(self, Vector2(140, y), l[1], UI.S, l[2])
		y += 14
	centre("GODOT ENGINE LICENCE AND THIRD-PARTY NOTICES: GODOTENGINE.ORG/LICENSE", size.y - 40, UI.DIM)
	centre("PRESS A TO GO BACK", size.y - 16, UI.DIM)
