extends Screen
## The shop: every player shops at the same time in their own panel with their own controller.
## A buys the highlighted line; B sells one of an item back at half price; READY when done.

var panels: Array[Dictionary] = []   ## {driver, sel, ready, msg, msg_t}


func _enter() -> void:
	Sfx.music("title")
	for h in Game.humans:
		if h.out and not Game.can_buy_licence(h):
			continue
		panels.append({"driver": h, "sel": 0, "ready": false, "msg": "", "msg_t": 0.0})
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
	var idx := Catalog.CHASSIS_ORDER.find(d.chassis)
	if idx < Catalog.CHASSIS_ORDER.size() - 1:
		var next: String = Catalog.CHASSIS_ORDER[idx + 1]
		var trade := int(Catalog.CHASSIS[d.chassis].price * 0.6)
		r.append({"id": "car:" + next, "label": "NEW %s" % Catalog.CHASSIS[next].name, "price": Catalog.CHASSIS[next].price - trade})
	r.append({"id": "ready", "label": "READY", "price": 0})
	return r


func _input_screen() -> void:
	for p in panels:
		p.msg_t = maxf(0.0, p.msg_t - get_process_delta_time())
		var d: Driver = p.driver
		var rows := _rows_for(d)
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
		if Devices.just_pressed(d.device, "accept") and t > 0.4:
			_buy(p, rows[p.sel])
		elif Devices.just_pressed(d.device, "back") and d.device != "touch":
			# Not for touch: its "back" is the Android Back gesture, which must not sell anything.
			_sell(p, rows[p.sel])
		elif Devices.just_pressed(d.device, "start"):
			p.ready = true
	if panels.all(func(p): return p.ready):
		_done()


func _on_tap(pos: Vector2) -> void:
	for i in panels.size():
		var p: Dictionary = panels[i]
		if p.driver.device != "touch":
			continue
		var r := _panel_rect(i)
		if not r.has_point(pos):
			continue
		var row := int((pos.y - r.position.y - 40) / 15.0)
		var rows := _rows_for(p.driver)
		if row < 0 or row >= rows.size():
			return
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
	elif id.begins_with("car:"):
		d.chassis = id.substr(4)
		d.damage = 0.0
	Devices.rumble(d.device, 0.2, 0.0, 0.08)
	_say(p, "BOUGHT")


func _sell(p: Dictionary, row: Dictionary) -> void:
	var d: Driver = p.driver
	var id: String = row.id
	if id.begins_with("item:"):
		var k := id.substr(5)
		if d.ammo[k] > 0:
			d.ammo[k] -= 1
			d.money += int(Catalog.ITEMS[k].price / 2)
			_say(p, "SOLD")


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
	var size := get_viewport_rect().size
	var n := maxi(panels.size(), 1)
	var w := minf((size.x - 10.0 * (n + 1)) / n, 230.0)
	var total := w * n + 10.0 * (n - 1)
	return Rect2((size.x - total) / 2.0 + i * (w + 10.0), 40, w, size.y - 60)


func _draw_screen(size: Vector2) -> void:
	title("SHOP - NEXT: %s" % Track.load_file(Catalog.SERIES[Game.series].tracks[(Game.round_index + 1) % Game.series_length()]).get("name", "").to_upper(), 24)
	for i in panels.size():
		var p: Dictionary = panels[i]
		var d: Driver = p.driver
		var r := _panel_rect(i)
		panel(r, d.color)
		UI.text(self, r.position + Vector2(8, 14), "%s  %s" % [d.label(), Catalog.CHASSIS[d.chassis].name], UI.S, d.color)
		UI.text(self, r.position + Vector2(0, 14), UI.money(d.money) + "  ", UI.S, UI.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x)
		UI.text(self, r.position + Vector2(8, 28), Devices.label(d.device), UI.S, UI.DIM)
		var rows := _rows_for(d)
		var y := r.position.y + 40
		for j in rows.size():
			var row: Dictionary = rows[j]
			var on: bool = j == p.sel and not p.ready
			if on:
				draw_rect(Rect2(r.position.x + 4, y, r.size.x - 8, 14), Color(1, 0.85, 0.3, 0.22))
			var price_s := "" if row.price == 0 else ("-" if row.price < 0 else UI.money(row.price))
			var can: bool = row.price >= 0 and d.money >= row.price
			var icon := _icon(row.id, d)
			if icon != null:
				draw_texture_rect(icon, Rect2(r.position.x + 7, y + 2, 10, 10), false)
			UI.text(self, Vector2(r.position.x + 21, y + 11), row.label, UI.S, UI.INK if can or row.id == "ready" else UI.DIM)
			UI.text(self, Vector2(r.position.x, y + 11), price_s + "  ", UI.S, UI.GOLD if can else UI.DIM, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x)
			y += 15
		if not Devices.is_connected_device(d.device):
			UI.text(self, Vector2(r.position.x, r.end.y - 22), "CONNECT A CONTROLLER", UI.S, UI.BAD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		elif p.ready:
			UI.text(self, Vector2(r.position.x, r.end.y - 22), "READY (B: BACK)", UI.S, UI.GOLD, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		elif p.msg_t > 0.0:
			UI.text(self, Vector2(r.position.x, r.end.y - 22), p.msg, UI.S, UI.INK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		else:
			var info := _info(rows[p.sel])
			UI.text(self, Vector2(r.position.x, r.end.y - 22), info, UI.S, UI.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	centre("A / SPACE / ENTER: BUY   B / Q / BACKSPACE: SELL ONE   START / TAB / P: READY", size.y - 10, UI.DIM)


func _icon(id: String, d: Driver) -> Texture2D:
	if id.begins_with("item:"):
		return Art.tex("icon_" + id.substr(5))
	if id.begins_with("part:"):
		return Art.tex("icon_" + id.substr(5))
	if id.begins_with("car:"):
		return Art.painted_car(id.substr(4), d.color)
	match id:
		"ram": return Art.tex("icon_ram")
		"repair": return Art.tex("icon_repair")
	return null


func _info(row: Dictionary) -> String:
	var id: String = row.id
	if id.begins_with("item:"):
		return Catalog.ITEMS[id.substr(5)].info
	if id.begins_with("part:"):
		return Catalog.PARTS[id.substr(5)].info
	if id.begins_with("car:"):
		return "TRADE-IN INCLUDED"
	match id:
		"ram": return "DOUBLE CRASH DAMAGE DEALT"
		"repair": return "FIX ALL DAMAGE"
		"licence": return "BACK IN THE SEASON"
	return ""
