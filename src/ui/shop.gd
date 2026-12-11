extends Screen
## The shop: every player shops at the same time in their own panel with their own controller.
## A buys the highlighted line; on an ammunition line RIGHT buys one more and LEFT sells one back at half price;
## READY when done. B only steps back out of READY: it used to sell, and ESC, Q, BACKSPACE and K are B too.
## CHANGE CAR opens a browser over the garage: any unlocked car, with the old one traded in.

var _next_track_name := ""
var panels: Array[Dictionary] = []   ## {driver, sel, ready, msg, msg_t, browse, bsel}

const COMPACT_ROWS := 6   ## at least this many rows show in a compact panel; taller panels show more


func _enter() -> void:
	Sfx.music("title")
	var next_id: String = Catalog.SERIES[Game.series].tracks[(Game.round_index + 1) % Game.series_length()]
	_next_track_name = Track.load_file(next_id).get("name", "").to_upper()
	for h in Game.humans:
		if h.out and not Game.can_buy_licence(h):
			continue
		panels.append({"driver": h, "sel": 0, "ready": false, "msg": "", "msg_t": 0.0, "browse": false, "bsel": 0})
	if panels.is_empty():
		_done()


func _rows_for(d: Driver) -> Array[Dictionary]:
	var r: Array[Dictionary] = []
	if d.out:
		r.append({"id": "licence", "label": "NEW LICENCE", "price": Catalog.LICENCE_PRICE})
		r.append({"id": "ready", "label": "DONE", "price": 0})
		return r
	var repair := int(ceil(d.damage)) * Catalog.REPAIR_PER_POINT
	r.append({"id": "repair", "label": "REPAIR %d%%" % int(ceil(d.damage)), "price": repair})
	for k in Catalog.ITEM_ORDER:
		var it: Dictionary = Catalog.ITEMS[k]
		r.append({"id": "item:" + k, "label": "%s %d" % [it.name, d.ammo[k]], "price": it.price if d.ammo[k] < it.max else -1})
	for k in Catalog.PART_ORDER:
		var p: Dictionary = Catalog.PARTS[k]
		var lvl: int = d.parts[k]
		r.append({"id": "part:" + k, "label": "%s %s" % [p.name, "*".repeat(lvl) + ".".repeat(3 - lvl)], "price": p.prices[lvl] if lvl < 3 else -1})
	r.append({"id": "ram", "label": "RAM PLATES", "price": -1 if d.ram else Catalog.RAM_PRICE})
	r.append({"id": "car", "label": "CHANGE CAR (%d)" % for_sale(d).size(), "price": 0})
	r.append({"id": "ready", "label": "READY", "price": 0})
	return r


## Cars this player could switch to: the garage without their current car, by class and price.
static func for_sale(d: Driver) -> Array[String]:
	return Cars.sorted(Garage.unlocked().filter(func(id): return id != d.model))


## What the switch costs: the new car's price less the trade-in for the old one (never below zero).
static func car_price(d: Driver, id: String) -> int:
	return maxi(0, Cars.get_car(id).price - int(Cars.get_car(d.model).price * Catalog.TRADE_IN))


func _input_screen() -> void:
	for p in panels:
		p.msg_t = maxf(0.0, p.msg_t - get_process_delta_time())
		var d: Driver = p.driver
		var rows := _rows_for(d)
		if p.browse:
			_browse_input(p)
			continue
		if p.ready:
			if Devices.just_pressed(d.device, "back"):
				p.ready = false
			continue
		if Devices.just_pressed(d.device, "up"):
			p.sel = (p.sel + rows.size() - 1) % rows.size()
			Sfx.play("move", -6.0)
		if Devices.just_pressed(d.device, "down"):
			p.sel = (p.sel + 1) % rows.size()
			Sfx.play("move", -6.0)
		p.sel = mini(p.sel, rows.size() - 1)
		var ammo := _is_ammo(rows[p.sel])
		if Devices.just_pressed(d.device, "accept") and t > 0.4:
			_buy(p, rows[p.sel])
		elif ammo and Devices.just_pressed(d.device, "right") and t > 0.4:
			_buy(p, rows[p.sel])
		elif ammo and Devices.just_pressed(d.device, "left"):
			_sell(p, rows[p.sel])
		elif Devices.just_pressed(d.device, "start"):
			p.ready = true
	if panels.all(func(p): return p.ready):
		_done()


func _browse_input(p: Dictionary) -> void:
	var d: Driver = p.driver
	var list := for_sale(d)
	if list.is_empty() or Devices.just_pressed(d.device, "back"):
		p.browse = false
		return
	if Devices.just_pressed(d.device, "left") or Devices.just_pressed(d.device, "up"):
		p.bsel = posmod(p.bsel - 1, list.size())
		Sfx.play("move", -6.0)
	elif Devices.just_pressed(d.device, "right") or Devices.just_pressed(d.device, "down"):
		p.bsel = posmod(p.bsel + 1, list.size())
		Sfx.play("move", -6.0)
	elif Devices.just_pressed(d.device, "accept"):
		_buy_car(p, list[mini(p.bsel, list.size() - 1)])


func _buy_car(p: Dictionary, id: String) -> void:
	var d: Driver = p.driver
	var price := car_price(d, id)
	if d.money < price:
		_say(p, "NOT ENOUGH MONEY")
		return
	d.money -= price
	d.model = id
	d.damage = 0.0
	p.browse = false
	Devices.rumble(d.device, 0.2, 0.0, 0.08)
	_say(p, "BOUGHT")


func _on_tap(pos: Vector2) -> void:
	for i in panels.size():
		var p: Dictionary = panels[i]
		if p.driver.device != "touch":
			continue
		var r := _panel_rect(i)
		if not r.has_point(pos):
			continue
		if p.browse:
			# Top of the panel: back to the list; left and right thirds: browse; middle: buy.
			var list := for_sale(p.driver)
			if pos.y < r.position.y + 36 or list.is_empty():
				p.browse = false
			elif pos.x < r.position.x + r.size.x / 3.0:
				p.bsel = posmod(p.bsel - 1, list.size())
			elif pos.x > r.end.x - r.size.x / 3.0:
				p.bsel = posmod(p.bsel + 1, list.size())
			else:
				_buy_car(p, list[mini(p.bsel, list.size() - 1)])
			return
		var rows := _rows_for(p.driver)
		var compact := _compact(r)
		var row_h := 12.0 if compact else 15.0
		var visible := _visible_rows(r, rows)
		var first := _first_visible_row(p, rows, visible)
		var local_row := floori((pos.y - r.position.y - (38.0 if compact else 40.0)) / row_h)
		if local_row < 0 or local_row >= mini(rows.size() - first, visible):
			return
		var row := first + local_row
		if p.ready:
			p.ready = false
		elif row == p.sel:
			_buy(p, rows[row])
		else:
			p.sel = row


func _buy(p: Dictionary, row: Dictionary) -> void:
	var d: Driver = p.driver
	var id: String = row.id
	if id == "ready":
		p.ready = true
		return
	if id == "car":
		if for_sale(d).is_empty():
			_say(p, "NO OTHER CARS YET")
		else:
			p.browse = true
			p.bsel = 0
		return
	var price: int = row.price
	if price < 0:
		_say(p, "SOLD OUT" if id.begins_with("item") else "ALREADY MAXED")
		return
	if price == 0 and id == "repair":
		_say(p, "NO DAMAGE")
		return
	if d.money < price:
		_say(p, "NOT ENOUGH MONEY")
		return
	d.money -= price
	if id == "repair":
		d.damage = 0.0
	elif id == "licence":
		d.out = false
		d.licence = 1
		d.licence_bought = true
	elif id == "ram":
		d.ram = true
	elif id.begins_with("item:"):
		d.ammo[id.substr(5)] += 1
	elif id.begins_with("part:"):
		d.parts[id.substr(5)] += 1
	Devices.rumble(d.device, 0.2, 0.0, 0.08)
	_say(p, "BOUGHT")


func _sell(p: Dictionary, row: Dictionary) -> void:
	var d: Driver = p.driver
	var k: String = row.id.substr(5)
	if d.ammo[k] <= 0:
		_say(p, "NONE TO SELL")
		return
	d.ammo[k] -= 1
	d.money += int(Catalog.ITEMS[k].price / 2)
	_say(p, "SOLD")


## Ammunition lines count up and down with RIGHT and LEFT; the selected one shows it as "ROCKETS <4>".
static func _is_ammo(row: Dictionary) -> bool:
	return String(row.id).begins_with("item:")


func _say(p: Dictionary, s: String) -> void:
	Sfx.play("buy" if s in ["BOUGHT", "SOLD"] else ("select" if s == "READY" else "error"), -4.0)
	p.msg = s
	p.msg_t = 1.2


func _done() -> void:
	set_process(false)
	if Game.next_round():
		Game.goto("race/race")
	else:
		Game.goto("ui/podium")


func _panel_rect(i: int) -> Rect2:
	return player_panel_rect(i, maxi(panels.size(), 1), 40.0, get_viewport_rect().size.y - 20.0)


## Two rows of panels (five or more players) use the compact layout: the full one needs about 270 px of height,
## more than a panel in two rows gets even on a 4:3 screen.
func _compact(_r: Rect2) -> bool:
	return panels.size() > 4


## How many rows of the list fit: all of them in the full layout, as many as the panel's height allows in the
## compact one.
func _visible_rows(r: Rect2, rows: Array) -> int:
	if not _compact(r):
		return rows.size()
	return maxi(COMPACT_ROWS, int((r.size.y - 38.0 - 24.0) / 12.0))


func _first_visible_row(p: Dictionary, rows: Array, visible: int) -> int:
	return clampi(p.sel - 2, 0, maxi(rows.size() - visible, 0))


func _draw_screen(size: Vector2) -> void:
	title("SHOP - NEXT: " + _next_track_name, 24)
	for i in panels.size():
		var p: Dictionary = panels[i]
		var d: Driver = p.driver
		var r := _panel_rect(i)
		panel(r, d.color)
		var compact := _compact(r)
		if compact:
			UI.text(self, r.position + Vector2(8, 14), d.label(), UI.S, d.color)
		else:
			UI.text(self, r.position + Vector2(8, 14), "%s  %s" % [d.label(), Cars.get_car(d.model).name], UI.S, d.color)
		UI.text(self, r.position + Vector2(0, 14), UI.money(d.money) + "  ", UI.S, UI.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x)
		if compact:
			UI.text(self, r.position + Vector2(8, 28), Cars.get_car(d.model).name, UI.S, UI.DIM)
		else:
			UI.text(self, r.position + Vector2(8, 28), Devices.label(d.device), UI.S, UI.DIM)
		if p.browse:
			_draw_browse(p, r)
			continue
		var rows := _rows_for(d)
		var row_h := 12.0 if compact else 15.0
		var visible := _visible_rows(r, rows)
		var first := _first_visible_row(p, rows, visible)
		var last := mini(first + visible, rows.size())
		var y := r.position.y + (38.0 if compact else 40.0)
		for j in range(first, last):
			var row: Dictionary = rows[j]
			var on: bool = j == p.sel and not p.ready
			if on:
				draw_rect(Rect2(r.position.x + 4, y, r.size.x - 8, 11 if compact else 14), Color(1, 0.85, 0.3, 0.22))
			var price_s := "" if row.price == 0 else ("-" if row.price < 0 else UI.money(row.price))
			var can: bool = row.price >= 0 and d.money >= row.price
			var icon := _icon(row.id, d)
			if icon != null:
				draw_texture_rect(icon, Rect2(r.position.x + 7, y + (0 if compact else 2), 10, 10), false)
			var baseline := y + (9.0 if compact else 11.0)
			var label: String = row.label
			if on and _is_ammo(row):
				var k: String = row.id.substr(5)
				label = "%s <%d>" % [Catalog.ITEMS[k].name, d.ammo[k]]
			UI.text(self, Vector2(r.position.x + 21, baseline), label, UI.S, UI.INK if can or row.id == "ready" else UI.DIM)
			UI.text(self, Vector2(r.position.x, baseline), price_s + "  ", UI.S, UI.GOLD if can else UI.DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x)
			y += row_h
		if compact:
			scroll_marks(r, first > 0, last < rows.size(), r.position.y + 38.0, y)
		var foot_y := r.end.y - (8.0 if compact else 22.0)
		if not Devices.is_connected_device(d.device):
			UI.text(self, Vector2(r.position.x, foot_y), "CONNECT A CONTROLLER", UI.S, UI.BAD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		elif p.ready:
			UI.text(self, Vector2(r.position.x, foot_y), "READY (B: BACK)", UI.S, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		elif p.msg_t > 0.0:
			UI.text(self, Vector2(r.position.x, foot_y), p.msg, UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		else:
			var info := _info(rows[p.sel], d)
			if compact and rows[p.sel].id == "ram":
				info = "DOUBLE DAMAGE DEALT"
			elif compact and rows[p.sel].id == "car":
				info = "ANY GARAGE CAR"
			UI.text(self, Vector2(r.position.x, foot_y), info, UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	centre(_footer(), size.y - 10, UI.DIM)


func _draw_browse(p: Dictionary, r: Rect2) -> void:
	var d: Driver = p.driver
	var list := for_sale(d)
	if list.is_empty():
		return
	var id: String = list[mini(p.bsel, list.size() - 1)]
	var c := Cars.get_car(id)
	var compact := _compact(r)
	var price := car_price(d, id)
	if compact:
		var box := Vector2(48, 58)
		CarCard.sprite(self, id, d.color, r.position + Vector2(34, 58), CarCard.fit(id, box, 2))
		CarCard.mini_stats(self, r.position + Vector2(66, 24), r.size.x - 74, id, d.model)
		UI.text(self, r.position + Vector2(5, 62), "<", UI.S, UI.GOLD)
		UI.text(self, r.position + Vector2(54, 62), ">", UI.S, UI.GOLD)
		UI.text(self, Vector2(r.position.x, r.position.y + 101), c.name, UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		UI.text(self, Vector2(r.position.x, r.position.y + 112), CarCard.kind(id).replace("  ", " "), UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		UI.text(self, Vector2(r.position.x, r.position.y + 123), "TRADE-IN %s" % UI.money(price), UI.S, UI.GOLD if d.money >= price else UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	else:
		var box := Vector2(r.size.x - 40, 70)
		CarCard.sprite(self, id, d.color, r.position + Vector2(r.size.x / 2.0, 40 + box.y / 2.0), CarCard.fit(id, box, 3))
		UI.text(self, r.position + Vector2(6, 80), "<", UI.M, UI.GOLD)
		UI.text(self, r.position + Vector2(0, 80), "> ", UI.M, UI.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x)
		UI.text(self, Vector2(r.position.x, r.position.y + 124), c.name, UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		UI.text(self, Vector2(r.position.x, r.position.y + 137), CarCard.kind(id), UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		UI.text(self, Vector2(r.position.x, r.position.y + 150), "%s WITH TRADE-IN" % UI.money(price), UI.S, UI.GOLD if d.money >= price else UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		CarCard.stats(self, r.position + Vector2(8, 158), r.size.x - 16, id, d.model)
	var foot_y := r.end.y - (8.0 if compact else 22.0)
	if p.msg_t > 0.0:
		UI.text(self, Vector2(r.position.x, foot_y), p.msg, UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	else:
		var keys := "%d/%d  A BUY  B BACK" if compact else "%d/%d  A: BUY  B: BACK"
		if d.device == "touch":
			# The panel is the control: its sides browse, its middle buys, its top goes back.
			keys = "%d/%d  TAP < >  MIDDLE BUYS" if compact else "%d/%d   TAP < > TO BROWSE, THE MIDDLE TO BUY, THE TOP TO GO BACK"
		UI.text(self, Vector2(r.position.x, foot_y), keys % [mini(p.bsel, list.size() - 1) + 1, list.size()], UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func _icon(id: String, d: Driver) -> Texture2D:
	if id.begins_with("item:"):
		return Art.tex("icon_" + id.substr(5))
	if id.begins_with("part:"):
		return Art.tex("icon_" + id.substr(5))
	if id == "car":
		return Art.painted_car(d.model, d.color)
	match id:
		"ram": return Art.tex("icon_ram")
		"repair": return Art.tex("icon_repair")
	return null


## The legend under the panels: how to buy, for the devices that are actually shopping.
func _footer() -> String:
	if panels.any(func(p): return p.driver.device == "touch"):
		return "TOUCH: TAP A ROW, THEN TAP IT AGAIN TO BUY   TAP READY WHEN DONE"
	return "A / SPACE / ENTER: BUY   LEFT / RIGHT: SELL / BUY AMMO   START / TAB / P: READY"


## What buying the next level of a part changes, as a percentage of what the car has now.
static func part_gain(part: String, level: int) -> int:
	var step: float = Catalog.PARTS[part].gain
	var now := 1.0 + step * level
	var next := 1.0 + step * (level + 1)
	# Armour is the one part whose stat is a cost: more armour means less damage taken.
	if Catalog.PARTS[part].get("cost", false):
		return roundi((now / next - 1.0) * 100.0)
	return roundi((next / now - 1.0) * 100.0)


## The line under a player's list that says what the highlighted row does.
static func _info(row: Dictionary, d: Driver) -> String:
	var id: String = row.id
	if id.begins_with("item:"):
		return Catalog.ITEMS[id.substr(5)].info
	if id.begins_with("part:"):
		var part := id.substr(5)
		var what: String = Catalog.PARTS[part].info
		var level: int = d.parts[part]
		if level >= Catalog.PARTS[part].prices.size():
			return "%s MAXED" % what
		var gain := part_gain(part, level)
		return "%s %s%d%%" % [what, "+" if gain >= 0 else "", gain]
	if id == "car":
		return "ANY CAR IN THE GARAGE"
	match id:
		"ram": return "DOUBLE CRASH DAMAGE DEALT"
		"repair": return "FIX ALL DAMAGE"
		"licence": return "BACK IN THE SEASON"
	return ""
