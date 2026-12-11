class_name Press
extends Screen
## The press room: after a race a reporter, the steward or a sponsor stops one player with a question.
## Three answers; each earns a bonus, nothing, or a fine. All characters and lines are original.

const PEOPLE := {
	"reporter": {"name": "MAVIS GRIDLEY", "role": "SPEEDWEEK MAGAZINE", "color": Color("e8a03c")},
	"steward": {"name": "COMMISSIONER HOLT", "role": "RACE STEWARD", "color": Color("7aa0d8")},
	"sponsor": {"name": "BIG SAL ORTEGA", "role": "SAL'S SPARK PLUGS", "color": Color("d85a8a")},
}

## situation -> list of {who, q, answers: [[text, money], ...]}
const QUESTIONS := {
	"win": [
		{"who": "reporter", "q": "A WIN! WHO DO YOU WANT TO THANK?", "a": [["MY MECHANICS. THEY NEVER SLEEP.", 300], ["MYSELF, MOSTLY.", -150], ["THE OTHER DRIVERS, FOR BEING SO SLOW.", 0]]},
		{"who": "sponsor", "q": "KID, WEAR OUR CAP ON THE PODIUM NEXT TIME?", "a": [["DEAL. FREE ADVERTISING.", 500], ["ONLY IF IT'S A NICER CAP.", 100], ["I DON'T DO HATS.", -200]]},
	],
	"podium": [
		{"who": "reporter", "q": "SO CLOSE TO THE WIN. WHAT HAPPENED?", "a": [["I WAS SAVING THE CAR FOR NEXT TIME.", 150], ["THE LEADER CHEATED. PRINT THAT.", -250], ["NOTHING. I'LL TAKE THE TROPHY.", 50]]},
	],
	"last": [
		{"who": "reporter", "q": "LAST PLACE. ANY EXCUSES FOR OUR READERS?", "a": [["THE SUN WAS IN MY EYES. ALL RACE.", -50], ["I'LL BE BACK, AND FASTER.", 150], ["I WAS TESTING THE BRAKES.", 0]]},
		{"who": "sponsor", "q": "OUR LOGO WAS ON THAT CAR. IN LAST PLACE.", "a": [["IT WAS VERY VISIBLE TO EVERYONE AHEAD.", -200], ["SORRY, SAL. NEXT TIME, PODIUM.", 100], ["MAYBE MAKE THE LOGO SMALLER?", -300]]},
	],
	"rough": [
		{"who": "steward", "q": "YOU WRECKED %d CARS OUT THERE. EXPLAIN.", "a": [["THEY DROVE INTO MY ROCKETS, SIR.", -400], ["IT'S A COMBAT RACE. IT SAYS SO ON THE POSTER.", -150], ["I APOLOGISE AND WILL PAY FOR THE PAINT.", -100]]},
		{"who": "reporter", "q": "THE CROWD LOVED THE FIREWORKS. ANY REGRETS?", "a": [["ONLY THAT I RAN OUT OF ROCKETS.", 250], ["I'M A PACIFIST, REALLY.", 0], ["THE STEWARD WAS NOT AMUSED.", 100]]},
	],
	"wrecked": [
		{"who": "reporter", "q": "YOUR CAR BLEW UP TODAY. HOW DO YOU FEEL?", "a": [["LIKE BUYING MORE ARMOUR.", 100], ["IT WAS A STRATEGIC EXPLOSION.", -50], ["ASK THE DRIVER WHO DID IT.", 50]]},
	],
	"any": [
		{"who": "reporter", "q": "WHAT'S YOUR SECRET ON THE HAIRPINS?", "a": [["BRAKE EARLY, LEAVE EARLY.", 150], ["I CLOSE MY EYES.", -100], ["A GOOD LUCK SOCK.", 50]]},
		{"who": "sponsor", "q": "WANT A SPONSOR STICKER? PAYS A LITTLE.", "a": [["YES PLEASE.", 300], ["HOW LITTLE?", 100], ["MY CAR, MY PAINT.", 0]]},
		{"who": "steward", "q": "YOUR EXHAUST IS TOO LOUD. ANYTHING TO SAY?", "a": [["IT'S THE SOUND OF SPEED.", -150], ["I'LL FIT A QUIETER ONE, COMMISSIONER.", 0], ["PARDON? I CAN'T HEAR YOU.", -250]]},
	],
}

static var _picked := {}

var who := ""
var q := {}
var player: Driver
var sel := 0
var answered := -1
var _cash_change := 0   ## what the chosen answer actually charged or paid, after the zero floor


## Chooses (once per race) a player and a question, or {} for no interview this time.
static func pick() -> Dictionary:
	var key := "%d:%d:%d" % [Game.season_id, Game.series, Game.round_index]
	if _picked.has("key") and _picked.key == key:
		return _picked.data
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) + Game.humans.size()
	var data := {}
	# Only players who drove in this race (not those knocked out in an earlier round).
	var cands: Array = Game.humans.filter(func(h): return h in Game.last_order)
	if not cands.is_empty() and rng.randf() < 0.7:
		var p: Driver = cands[rng.randi() % cands.size()]
		var sit := "any"
		if p.last_pos == 1:
			sit = "win"
		elif p.last_pos <= 3:
			sit = "podium"
		elif p.last_pos == Game.last_order.size():
			sit = "last"
		elif p.last_wrecks > 0 and rng.randf() < 0.5:
			sit = "wrecked"
		if p.last_hits >= 2 and rng.randf() < 0.6:
			sit = "rough"
		var list: Array = QUESTIONS[sit]
		data = {"player": p, "q": list[rng.randi() % list.size()]}
	_picked = {"key": key, "data": data}
	return data


func _enter() -> void:
	var d := pick()
	if d.is_empty():
		Game.goto("ui/shop")
		return
	player = d.player
	q = d.q


func _input_screen() -> void:
	if player == null:
		return
	if answered < 0:
		var r := nav(3, sel, player.device)
		sel = r[0]
		var tap := take_tap()
		if tap >= 0:
			sel = tap
			r[1] = "accept"
		if r[1] == "accept" and t > 0.5:
			answered = sel
			_cash_change = _pay(player, int(q.a[sel][1]))
			t = 0.0
	elif t > 0.6 and (Devices.just_pressed(player.device, "accept") or take_tap() >= 0 or Devices.any_just_pressed("start") != ""):
		Game.goto("ui/shop")


## Apply an answer reward or fine. A fine can take a purse to zero but never into debt, which used to
## make even a $0 trade-in car unaffordable in the shop. Returns the amount actually applied, so the
## screen can show the charge rather than the fine the question asked for.
static func _pay(driver: Driver, delta: int) -> int:
	var before := driver.money
	driver.money = maxi(0, driver.money + delta)
	return driver.money - before


func _on_tap(_p: Vector2) -> void:
	if answered >= 0:
		_tapped = 0


func _draw_screen(size: Vector2) -> void:
	if player == null:
		return
	var person: Dictionary = PEOPLE[q.who]
	title("PRESS ROOM", 24)
	panel(Rect2(30, 44, size.x - 60, 98), person.color)
	var portrait := Art.tex("portrait_" + q.who)
	draw_texture_rect(portrait, Rect2(42, 52, 80, 80), false)
	UI.text(self, Vector2(136, 66), person.name, UI.M, person.color)
	UI.text(self, Vector2(136, 82), person.role, UI.S, UI.DIM)
	var text: String = q.q
	if "%d" in text:
		text = text % player.last_hits
	UI.text(self, Vector2(136, 106), "\"%s\"" % text, UI.S, UI.INK)
	UI.text(self, Vector2(136, 124), "TO %s (%s)" % [player.name, Devices.label(player.device)], UI.S, player.color)
	var answers: Array = q.a.map(func(a): return a[0])
	_rows = menu(answers, answered if answered >= 0 else sel, 160.0, 440.0)
	if answered >= 0:
		var m := _cash_change
		var s := "BONUS %s" % UI.money(m) if m > 0 else ("FINE %s" % UI.money(-m) if m < 0 else "NO MONEY CHANGES HANDS")
		centre(s, 230, UI.GOLD if m > 0 else (UI.BAD if m < 0 else UI.DIM), UI.M)
		centre("PRESS A TO GO TO THE SHOP", size.y - 14, UI.DIM)
