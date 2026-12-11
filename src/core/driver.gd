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

var money := Catalog.START_MONEY
var points := 0
var wins := 0              ## races won this season (the first count-back for level points)
var podiums := 0           ## top-three finishes this season (the second count-back)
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
var last_prize := 0
var last_bonus := 0         ## fastest lap and most hits
var last_hits := 0
var last_wrecks := 0
var best_lap := 0.0


func label() -> String:
	return "P%d" % (slot + 1) if human else name.get_slice(" ", 0)


func car_value() -> int:
	var v: int = Cars.get_car(model).price
	for p in parts:
		for i in parts[p]:
			v += Catalog.PARTS[p].prices[i] / 2
	return v
