class_name Catalog
## Prices, car models, parts, items, prizes and series. All original numbers, tuned by play.

## The cars themselves are in Cars (src/data/cars.gd); which ones a player has is in Garage.
const TRADE_IN := 0.6   ## share of the old car's price paid back when buying another

## Upgrades: price of each level (level 0 is stock). Effects in Car.apply_setup().
## gain: what each level adds to the stat, as a share of the car's stock value (Car.setup). cost: the stat the
## info line names is a cost, which falls as the part's own number rises (armour: the damage taken).
const PARTS := {
	"engine": {"name": "ENGINE", "prices": [1200, 2800, 5500], "info": "TOP SPEED", "gain": 0.06},
	"turbo": {"name": "TURBO", "prices": [1000, 2400, 4800], "info": "ACCELERATION", "gain": 0.11},
	"tyres": {"name": "TYRES", "prices": [800, 1900, 3800], "info": "GRIP", "gain": 0.08},
	"armour": {"name": "ARMOUR", "prices": [900, 2200, 4400], "info": "DAMAGE TAKEN", "gain": 0.15, "cost": true},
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

const PRIZES := [2200, 1500, 1050, 750, 520, 360, 240, 150, 100]
const POINTS := [10, 8, 6, 5, 4, 3, 2, 1, 0]
const FASTEST_LAP_BONUS := 400   ## times the series prize factor
const MOST_HITS_BONUS := 300     ## most rivals wrecked, no bonus on a tie

## start: the best class a player may start the season in; ai: classes the computer drivers race in (repeats
## weight the pick); prize_car: class of the car the series champion wins.
const SERIES := [
	{"name": "HORIZON", "tracks": ["greenfield", "beach_bay", "frostbite", "red_mesa"], "prize": 1.0, "skill": 0.86, "start": "D", "ai": ["D", "D", "C"], "prize_car": "B"},
	{"name": "MYTHIC", "tracks": ["enchanted_wood", "castle_keep", "cloud_causeway", "inferno_caldera"], "prize": 1.7, "skill": 0.93, "start": "C", "ai": ["C", "C", "B"], "prize_car": "A"},
	{"name": "WILD SCALE", "tracks": ["kitchen_chaos", "tabletop_toys", "giant_garden", "clockwork"], "prize": 2.5, "skill": 0.97, "start": "B", "ai": ["B", "A", "A"], "prize_car": "S"},
	{"name": "HYPERSPACE", "tracks": ["sunset_harbor", "lunar_loop", "storm_spire", "neon_skyway"], "prize": 3.2, "skill": 1.0, "start": "A", "ai": ["A", "A", "S"], "prize_car": "S"},
]


## Circuits raced only in a quick race: each cup is a set of four tracks in themed worlds.
const QUICK_RACE_TRACKS := ["scissor_junction", "pretzel_flyover", "wrecking_yard"]


## Every circuit: the cups' in order, then the quick-race-only ones.
static func all_tracks() -> Array:
	var tracks: Array = []
	for cup in SERIES:
		tracks.append_array(cup.tracks)
	tracks.append_array(QUICK_RACE_TRACKS)
	return tracks

const DEFAULT_CAR := "doorstop"

const PLAYER_COLORS := [
	Color("ff3030"), Color("3060ff"), Color("ffcc22"), Color("30c050"),
	Color("9930ff"), Color("20c8d8"), Color("e84090"), Color("f0f0e8"),
]
## Muted computer colours: the saturated player colours above stay recognizable beside them.
const AI_COLORS := [Color("b85c18"), Color("a88628"), Color("667828"), Color("3c7860"), Color("397078"), Color("8a5570"), Color("6f4630"), Color("606878"), Color("35415f")]
const AI_NAMES := [
	"DASH MERCER", "ROSA QUILL", "OTTO KLANK", "VIC VORTEX", "JUNO BLAZE", "HANK PISTON",
	"MIKA RALLO", "TESS TORQUE", "BRUNO GASKET", "LOLA SPROCKET", "IKE THROTTLE", "NINA VOLT",
]
