class_name Catalog
## Prices, car models, parts, items, prizes and series. All original numbers, tuned by play.

const CHASSIS := {
	"hatch": {"name": "HATCH", "price": 0, "speed": 300.0, "accel": 250.0, "grip": 7.0, "steer": 3.3, "armour": 1.0, "size": Vector2(16, 26)},
	"coupe": {"name": "COUPE", "price": 6000, "speed": 335.0, "accel": 285.0, "grip": 7.6, "steer": 3.4, "armour": 1.15, "size": Vector2(16, 30)},
	"gt": {"name": "GT", "price": 15000, "speed": 372.0, "accel": 325.0, "grip": 8.2, "steer": 3.5, "armour": 1.3, "size": Vector2(18, 34)},
}
const CHASSIS_ORDER := ["hatch", "coupe", "gt"]

## Upgrades: price of each level (level 0 is stock). Effects in Car.apply_setup().
const PARTS := {
	"engine": {"name": "ENGINE", "prices": [1200, 2800, 5500], "info": "TOP SPEED"},
	"turbo": {"name": "TURBO", "prices": [1000, 2400, 4800], "info": "ACCELERATION"},
	"tyres": {"name": "TYRES", "prices": [800, 1900, 3800], "info": "GRIP"},
	"armour": {"name": "ARMOUR", "prices": [900, 2200, 4400], "info": "LESS DAMAGE"},
}
const PART_ORDER := ["engine", "turbo", "tyres", "armour"]

const ITEMS := {
	"rocket": {"name": "ROCKETS", "price": 140, "max": 12, "info": "FIRE FORWARD"},
	"mine": {"name": "MINES", "price": 110, "max": 10, "info": "DROP BEHIND"},
	"homing": {"name": "SEEKERS", "price": 380, "max": 6, "info": "HOMING ROCKETS"},
	"oil": {"name": "OIL", "price": 90, "max": 6, "info": "SLICK BEHIND"},
	"boost": {"name": "BOOST", "price": 260, "max": 5, "info": "SHORT TURBO"},
}
const ITEM_ORDER := ["rocket", "mine", "homing", "oil", "boost"]
const RAM_PRICE := 2600
const REPAIR_PER_POINT := 22   ## money per % of damage
const LICENCE_PRICE := 5000
const START_MONEY := 1500
const START_AMMO := {"rocket": 4, "mine": 3, "homing": 0, "oil": 0, "boost": 1}

const PRIZES := [2200, 1500, 1050, 750, 520, 360, 240, 150]
const POINTS := [10, 8, 6, 5, 4, 3, 2, 1]
const FASTEST_LAP_BONUS := 400   ## times the series prize factor
const MOST_HITS_BONUS := 300     ## most rivals wrecked, no bonus on a tie

const SERIES := [
	{"name": "ROOKIE", "tracks": ["greenfield", "red_mesa", "frostbite"], "prize": 1.0, "skill": 0.86},
	{"name": "PRO", "tracks": ["red_mesa", "frostbite", "greenfield"], "prize": 1.7, "skill": 0.93},
	{"name": "ACE", "tracks": ["frostbite", "greenfield", "red_mesa"], "prize": 2.5, "skill": 1.0},
]

const PLAYER_COLORS := [Color("d8323c"), Color("2f6fe0"), Color("f2c230"), Color("3cb34a")]
const AI_COLORS := [Color("f08a24"), Color("8e44c8"), Color("2ec4c4"), Color("e8e8e8"), Color("e85aa8"), Color("6b6b6b"), Color("8a5a2b"), Color("b0e040")]
const AI_NAMES := [
	"DASH MERCER", "ROSA QUILL", "OTTO KLANK", "VIC VORTEX", "JUNO BLAZE", "HANK PISTON",
	"MIKA RALLO", "TESS TORQUE", "BRUNO GASKET", "LOLA SPROCKET", "IKE THROTTLE", "NINA VOLT",
]
