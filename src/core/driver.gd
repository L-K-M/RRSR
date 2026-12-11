class_name Driver
extends RefCounted
## A driver in the season: a human player or a computer rival. Holds money, car setup and stats.

var name := ""
var color := Color.WHITE
var human := false
var device := ""            ## humans: input device id
var slot := -1              ## humans: player number 0..MAX_HUMANS-1
var skill := 1.0            ## computer drivers: 0.8 … 1.0
var aggression := 0.5
var lane := 0.0             ## computer drivers: preferred racing-line offset
var pace := 1.0             ## computer drivers: share of top speed they keep to (COMPUTER DRIVERS: EASY)

var money := Catalog.START_MONEY
var points := 0
var places: Array[int] = []  ## place in each race of the season so far (0: not in it); settles ties on points
var licence := 3
var out := false
var licence_bought := false ## a new licence can be bought once per season
var model := Catalog.DEFAULT_CAR  ## car id (Cars)
var parts := {"engine": 0, "turbo": 0, "tyres": 0, "armour": 0}
var ram := false
var ammo := Catalog.START_AMMO.duplicate()
var damage := 0.0           ## carried between races until repaired

## Last race
var last_pos := 0
var last_finished := false
var last_prize := 0
var last_bonus := 0         ## fastest lap and most hits
var last_hits := 0
var last_wrecks := 0
var best_lap := 0.0
var last_rounds := 0         ## Knockout quick race: rounds won
var finish_time := 0.0      ## seconds the last race took this driver to finish (0: did not finish)


func label() -> String:
	return "P%d" % (slot + 1) if human else name.get_slice(" ", 0)


func car_value() -> int:
	var v: int = Cars.get_car(model).price
	for p in parts:
		for i in parts[p]:
			v += Catalog.PARTS[p].prices[i] / 2
	return v
