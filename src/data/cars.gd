class_name Cars
## The car roster in five classes (D slowest … S fastest): 27 everyday body styles with four models each, and 100
## one-off vehicles (tanks, monster trucks, animals, furniture, working vehicles, record breakers and nods to famous
## kinds of car) with one model each. Every name and design is original. Stats are worked out once from the class,
## the body and a small per-model variation, so balancing means changing the tables below.

## Class: base stats and the price band. Higher classes are faster, grip better and cost more.
const CLASSES := {
	"D": {"speed": 290.0, "accel": 240.0, "grip": 6.8, "armour": 1.0, "price": 900},
	"C": {"speed": 315.0, "accel": 268.0, "grip": 7.3, "armour": 1.08, "price": 4200},
	"B": {"speed": 340.0, "accel": 296.0, "grip": 7.8, "armour": 1.16, "price": 8800},
	"A": {"speed": 365.0, "accel": 324.0, "grip": 8.3, "armour": 1.24, "price": 15500},
	"S": {"speed": 390.0, "accel": 352.0, "grip": 8.8, "armour": 1.32, "price": 25000},
}
const CLASS_ORDER := ["D", "C", "B", "A", "S"]

## Body styles: sprite (assets/sprites/car_<id>.png), world size, and how the body changes the class stats.
## mass: pushes and is pushed in collisions (1 = average); offroad 0…1: how little rough ground slows it;
## liveries: the paint patterns that suit the body (default: all of LIVERIES).
const BODIES := {
	"hatch": {"name": "HATCHBACK", "size": Vector2(16, 26), "speed": 1.0, "accel": 1.03, "grip": 1.0, "steer": 3.4, "armour": 1.0, "mass": 1.0, "offroad": 0.2},
	"coupe": {"name": "COUPE", "size": Vector2(14, 30), "speed": 1.02, "accel": 1.0, "grip": 1.02, "steer": 3.4, "armour": 0.95, "mass": 0.95, "offroad": 0.1},
	"gt": {"name": "GT", "size": Vector2(14, 34), "speed": 1.04, "accel": 1.0, "grip": 1.05, "steer": 3.3, "armour": 1.0, "mass": 1.05, "offroad": 0.0},
	"mini": {"name": "CITY CAR", "size": Vector2(16, 22), "speed": 0.95, "accel": 1.08, "grip": 1.02, "steer": 3.8, "armour": 0.8, "mass": 0.75, "offroad": 0.15},
	"sedan": {"name": "SALOON", "size": Vector2(14, 30), "speed": 1.0, "accel": 0.98, "grip": 0.98, "steer": 3.2, "armour": 1.1, "mass": 1.1, "offroad": 0.15},
	"wagon": {"name": "ESTATE", "size": Vector2(13, 32), "speed": 0.98, "accel": 0.96, "grip": 0.97, "steer": 3.1, "armour": 1.15, "mass": 1.15, "offroad": 0.2},
	"pickup": {"name": "PICKUP", "size": Vector2(15, 32), "speed": 0.96, "accel": 0.98, "grip": 0.94, "steer": 3.0, "armour": 1.25, "mass": 1.3, "offroad": 0.5},
	"van": {"name": "VAN", "size": Vector2(15, 30), "speed": 0.93, "accel": 0.94, "grip": 0.92, "steer": 3.0, "armour": 1.3, "mass": 1.35, "offroad": 0.25},
	"muscle": {"name": "MUSCLE CAR", "size": Vector2(14, 34), "speed": 1.05, "accel": 1.06, "grip": 0.92, "steer": 3.0, "armour": 1.1, "mass": 1.2, "offroad": 0.05},
	"roadster": {"name": "ROADSTER", "size": Vector2(14, 28), "speed": 1.0, "accel": 1.03, "grip": 1.06, "steer": 3.7, "armour": 0.85, "mass": 0.85, "offroad": 0.05},
	"buggy": {"name": "BUGGY", "size": Vector2(18, 24), "speed": 0.94, "accel": 1.08, "grip": 1.0, "steer": 3.6, "armour": 0.85, "mass": 0.8, "offroad": 0.9},
	"rally": {"name": "RALLY", "size": Vector2(14, 28), "speed": 0.99, "accel": 1.05, "grip": 1.03, "steer": 3.6, "armour": 1.0, "mass": 1.0, "offroad": 0.75},
	"wedge": {"name": "WEDGE", "size": Vector2(14, 30), "speed": 1.05, "accel": 1.02, "grip": 1.03, "steer": 3.3, "armour": 0.9, "mass": 0.95, "offroad": 0.0},
	"proto": {"name": "PROTOTYPE", "size": Vector2(17, 36), "speed": 1.07, "accel": 1.01, "grip": 1.08, "steer": 3.2, "armour": 0.9, "mass": 1.0, "offroad": 0.0},
	"openwheel": {"name": "OPEN WHEELER", "size": Vector2(17, 32), "speed": 1.06, "accel": 1.08, "grip": 1.1, "steer": 3.6, "armour": 0.75, "mass": 0.8, "offroad": 0.0},
	"monster": {"name": "MONSTER TRUCK", "size": Vector2(20, 26), "speed": 0.9, "accel": 1.0, "grip": 0.9, "steer": 3.0, "armour": 1.4, "mass": 1.5, "offroad": 1.0},
	"jeep": {"name": "4X4", "size": Vector2(16, 28), "speed": 0.93, "accel": 0.98, "grip": 0.95, "steer": 3.1, "armour": 1.25, "mass": 1.3, "offroad": 0.85},
	"limo": {"name": "LIMOUSINE", "size": Vector2(12, 40), "speed": 0.98, "accel": 0.92, "grip": 0.95, "steer": 2.8, "armour": 1.2, "mass": 1.4, "offroad": 0.05},
	"interceptor": {"name": "PURSUIT", "size": Vector2(16, 32), "speed": 1.02, "accel": 1.0, "grip": 0.98, "steer": 3.2, "armour": 1.3, "mass": 1.35, "offroad": 0.15},
	"hotrod": {"name": "HOT ROD", "size": Vector2(16, 28), "speed": 1.03, "accel": 1.1, "grip": 0.92, "steer": 3.2, "armour": 0.95, "mass": 1.0, "offroad": 0.05},
	"microcar": {"name": "MICROCAR", "size": Vector2(12, 20), "speed": 0.9, "accel": 1.1, "grip": 1.0, "steer": 3.9, "armour": 0.7, "mass": 0.65, "offroad": 0.2},
	"banger": {"name": "BANGER", "size": Vector2(15, 30), "speed": 0.95, "accel": 0.98, "grip": 0.95, "steer": 3.1, "armour": 1.45, "mass": 1.4, "offroad": 0.35},
	"drift": {"name": "DRIFTER", "size": Vector2(16, 30), "speed": 1.0, "accel": 1.04, "grip": 0.85, "steer": 3.9, "armour": 0.95, "mass": 1.0, "offroad": 0.05},
	"hyper": {"name": "HYPERCAR", "size": Vector2(16, 32), "speed": 1.08, "accel": 1.06, "grip": 1.05, "steer": 3.4, "armour": 0.85, "mass": 0.95, "offroad": 0.0},
	"classic": {"name": "CLASSIC", "size": Vector2(16, 32), "speed": 0.97, "accel": 0.95, "grip": 0.95, "steer": 3.0, "armour": 1.2, "mass": 1.25, "offroad": 0.1},
	"streamliner": {"name": "STREAMLINER", "size": Vector2(11, 40), "speed": 1.12, "accel": 0.94, "grip": 0.95, "steer": 2.9, "armour": 0.8, "mass": 0.9, "offroad": 0.0},
	"cabover": {"name": "FLATBED", "size": Vector2(14, 32), "speed": 0.92, "accel": 0.95, "grip": 0.92, "steer": 3.0, "armour": 1.35, "mass": 1.45, "offroad": 0.4},
	# One-off vehicles, one model each. Their race bodies are in CarShapes.
	"tank": {"name": "BATTLE TANK", "size": Vector2(20, 34), "speed": 0.9, "accel": 0.94, "grip": 0.95, "steer": 3.0, "armour": 1.45, "mass": 1.5, "offroad": 0.85},
	"toytank": {"name": "TOY TANK", "size": Vector2(16, 24), "speed": 0.92, "accel": 1.04, "grip": 0.98, "steer": 3.5, "armour": 1.2, "mass": 1.1, "offroad": 0.6},
	"hovertank": {"name": "HOVER TANK", "size": Vector2(20, 32), "speed": 0.98, "accel": 1.0, "grip": 0.88, "steer": 3.3, "armour": 1.25, "mass": 1.3, "offroad": 1.0},
	"armoured": {"name": "ARMOURED CAR", "size": Vector2(18, 32), "speed": 0.95, "accel": 0.98, "grip": 0.94, "steer": 3.1, "armour": 1.4, "mass": 1.4, "offroad": 0.6},
	"ironclad": {"name": "LAND IRONCLAD", "size": Vector2(20, 36), "speed": 0.92, "accel": 0.96, "grip": 0.93, "steer": 3.0, "armour": 1.45, "mass": 1.5, "offroad": 0.5},
	"monsterbull": {"name": "MONSTER BULL", "size": Vector2(20, 28), "speed": 0.91, "accel": 1.0, "grip": 0.9, "steer": 3.0, "armour": 1.4, "mass": 1.5, "offroad": 1.0, "liveries": ["plain"]},
	"monsterdog": {"name": "MONSTER DOG", "size": Vector2(20, 28), "speed": 0.91, "accel": 1.0, "grip": 0.9, "steer": 3.0, "armour": 1.4, "mass": 1.5, "offroad": 1.0, "liveries": ["plain"]},
	"monsterdino": {"name": "MONSTER DINO", "size": Vector2(20, 36), "speed": 0.93, "accel": 1.02, "grip": 0.9, "steer": 3.0, "armour": 1.45, "mass": 1.5, "offroad": 1.0, "liveries": ["plain"]},
	"ghoultruck": {"name": "GHOUL TRUCK", "size": Vector2(20, 30), "speed": 0.92, "accel": 1.02, "grip": 0.9, "steer": 3.0, "armour": 1.4, "mass": 1.45, "offroad": 1.0},
	"spiketruck": {"name": "SPIKE TRUCK", "size": Vector2(20, 28), "speed": 0.9, "accel": 0.98, "grip": 0.9, "steer": 3.0, "armour": 1.45, "mass": 1.5, "offroad": 1.0},
	"monsterbus": {"name": "MONSTER BUS", "size": Vector2(20, 40), "speed": 0.92, "accel": 0.98, "grip": 0.9, "steer": 2.9, "armour": 1.45, "mass": 1.5, "offroad": 0.9},
	"monsterlimo": {"name": "MONSTER LIMO", "size": Vector2(18, 40), "speed": 0.95, "accel": 1.0, "grip": 0.9, "steer": 2.9, "armour": 1.4, "mass": 1.5, "offroad": 0.9},
	"crimefighter": {"name": "CRIMEFIGHTER", "size": Vector2(16, 38), "speed": 1.05, "accel": 1.04, "grip": 1.02, "steer": 3.2, "armour": 1.05, "mass": 1.1, "offroad": 0.05},
	"jetcruiser": {"name": "JET CRUISER", "size": Vector2(16, 40), "speed": 1.08, "accel": 1.04, "grip": 1.04, "steer": 3.1, "armour": 1.0, "mass": 1.05, "offroad": 0.0},
	"bridgejumper": {"name": "BRIDGE JUMPER", "size": Vector2(20, 32), "speed": 1.04, "accel": 1.06, "grip": 1.0, "steer": 3.2, "armour": 1.4, "mass": 1.4, "offroad": 0.6},
	"talkingcar": {"name": "TALKING CAR", "size": Vector2(16, 34), "speed": 1.06, "accel": 1.04, "grip": 1.03, "steer": 3.3, "armour": 1.15, "mass": 1.05, "offroad": 0.05},
	"timemachine": {"name": "TIME MACHINE", "size": Vector2(16, 30), "speed": 1.04, "accel": 1.05, "grip": 1.0, "steer": 3.3, "armour": 1.0, "mass": 1.0, "offroad": 0.0},
	"ghostwagon": {"name": "GHOST WAGON", "size": Vector2(16, 38), "speed": 0.98, "accel": 0.98, "grip": 0.96, "steer": 3.0, "armour": 1.2, "mass": 1.25, "offroad": 0.15},
	"spycar": {"name": "SPY CAR", "size": Vector2(15, 32), "speed": 1.06, "accel": 1.04, "grip": 1.04, "steer": 3.3, "armour": 1.15, "mass": 1.05, "offroad": 0.05, "liveries": ["plain", "centre", "twin", "nose", "roundel"]},
	"stoneage": {"name": "STONE AGE CAR", "size": Vector2(18, 30), "speed": 0.9, "accel": 0.95, "grip": 0.95, "steer": 3.1, "armour": 1.2, "mass": 1.3, "offroad": 0.7, "liveries": ["plain"]},
	"flyingtourer": {"name": "FLYING TOURER", "size": Vector2(18, 34), "speed": 1.0, "accel": 1.0, "grip": 1.0, "steer": 3.2, "armour": 0.95, "mass": 1.05, "offroad": 0.1},
	"sixwheellimo": {"name": "STATE CAR", "size": Vector2(16, 40), "speed": 1.02, "accel": 0.98, "grip": 1.0, "steer": 3.0, "armour": 1.2, "mass": 1.3, "offroad": 0.05},
	"jumpracer": {"name": "JUMP RACER", "size": Vector2(16, 32), "speed": 1.08, "accel": 1.06, "grip": 1.04, "steer": 3.4, "armour": 0.9, "mass": 0.95, "offroad": 0.05},
	"paradecar": {"name": "PARADE CAR", "size": Vector2(16, 30), "speed": 0.94, "accel": 0.96, "grip": 0.95, "steer": 3.1, "armour": 1.3, "mass": 1.3, "offroad": 0.2},
	"armchairmini": {"name": "ARMCHAIR MINI", "size": Vector2(15, 22), "speed": 0.92, "accel": 1.06, "grip": 1.02, "steer": 3.8, "armour": 0.8, "mass": 0.75, "offroad": 0.15},
	"moonrover": {"name": "MOON ROVER", "size": Vector2(18, 28), "speed": 0.92, "accel": 1.04, "grip": 0.98, "steer": 3.4, "armour": 0.9, "mass": 0.85, "offroad": 0.95, "liveries": ["plain"]},
	"wasteland": {"name": "WASTELAND V8", "size": Vector2(16, 32), "speed": 1.06, "accel": 1.06, "grip": 0.96, "steer": 3.2, "armour": 1.2, "mass": 1.2, "offroad": 0.3},
	"dreamcar": {"name": "DREAM CAR", "size": Vector2(16, 36), "speed": 1.0, "accel": 1.0, "grip": 0.98, "steer": 3.1, "armour": 1.0, "mass": 1.1, "offroad": 0.05},
	"steelwedge": {"name": "STEEL WEDGE", "size": Vector2(17, 32), "speed": 1.0, "accel": 1.04, "grip": 0.97, "steer": 3.1, "armour": 1.35, "mass": 1.35, "offroad": 0.5, "liveries": ["plain", "centre", "nose", "chequer"]},
	"pizzatruck": {"name": "PIZZA TRUCK", "size": Vector2(15, 28), "speed": 0.95, "accel": 0.96, "grip": 0.95, "steer": 3.1, "armour": 1.15, "mass": 1.2, "offroad": 0.25},
	"pumpkin": {"name": "PUMPKIN COACH", "size": Vector2(18, 30), "speed": 0.95, "accel": 0.98, "grip": 0.96, "steer": 3.2, "armour": 1.0, "mass": 1.1, "offroad": 0.3, "liveries": ["plain"]},
	"sleigh": {"name": "SLEIGH", "size": Vector2(16, 30), "speed": 1.0, "accel": 1.02, "grip": 0.9, "steer": 3.2, "armour": 1.0, "mass": 1.0, "offroad": 0.8, "liveries": ["plain", "nose", "sides", "chequer"]},
	"chariot": {"name": "CHARIOT", "size": Vector2(18, 36), "speed": 1.0, "accel": 1.06, "grip": 0.95, "steer": 3.3, "armour": 0.9, "mass": 0.95, "offroad": 0.5, "liveries": ["plain", "nose", "sides"]},
	"hamsterball": {"name": "HAMSTER BALL", "size": Vector2(18, 20), "speed": 0.92, "accel": 1.08, "grip": 0.95, "steer": 3.9, "armour": 0.75, "mass": 0.7, "offroad": 0.4, "liveries": ["plain"]},
	"ufo": {"name": "FLYING SAUCER", "size": Vector2(20, 22), "speed": 1.06, "accel": 1.04, "grip": 0.86, "steer": 3.6, "armour": 0.85, "mass": 0.9, "offroad": 1.0, "liveries": ["plain", "roundel", "centre"]},
	"hovercraft": {"name": "HOVERCRAFT", "size": Vector2(18, 32), "speed": 0.98, "accel": 1.0, "grip": 0.86, "steer": 3.3, "armour": 1.0, "mass": 1.0, "offroad": 1.0},
	"tinlizzie": {"name": "TIN LIZZIE", "size": Vector2(14, 28), "speed": 0.93, "accel": 0.95, "grip": 0.96, "steer": 3.1, "armour": 1.05, "mass": 1.0, "offroad": 0.5},
	"tinsnail": {"name": "TIN SNAIL", "size": Vector2(15, 28), "speed": 0.92, "accel": 0.98, "grip": 0.96, "steer": 3.4, "armour": 0.85, "mass": 0.8, "offroad": 0.6, "liveries": ["plain", "centre", "nose", "chequer", "roundel"]},
	"threewheeler": {"name": "THREE-WHEELER", "size": Vector2(15, 26), "speed": 0.94, "accel": 1.04, "grip": 0.92, "steer": 3.7, "armour": 0.85, "mass": 0.75, "offroad": 0.2},
	"tuktuk": {"name": "TUK-TUK", "size": Vector2(14, 26), "speed": 0.92, "accel": 1.08, "grip": 0.98, "steer": 3.9, "armour": 0.75, "mass": 0.7, "offroad": 0.3},
	"blackcab": {"name": "BLACK CAB", "size": Vector2(15, 30), "speed": 0.97, "accel": 0.98, "grip": 0.98, "steer": 3.8, "armour": 1.1, "mass": 1.1, "offroad": 0.15},
	"camper": {"name": "CAMPER VAN", "size": Vector2(16, 30), "speed": 0.95, "accel": 0.96, "grip": 0.95, "steer": 3.1, "armour": 1.15, "mass": 1.2, "offroad": 0.3},
	"doubledecker": {"name": "DOUBLE-DECKER", "size": Vector2(17, 40), "speed": 0.92, "accel": 0.94, "grip": 0.92, "steer": 2.9, "armour": 1.35, "mass": 1.45, "offroad": 0.15, "liveries": ["plain", "sides", "nose"]},
	"catbus": {"name": "CAT BUS", "size": Vector2(18, 40), "speed": 0.98, "accel": 1.02, "grip": 0.97, "steer": 3.1, "armour": 1.15, "mass": 1.25, "offroad": 0.5, "liveries": ["plain"]},
	"kittycab": {"name": "KITTY CAB", "size": Vector2(16, 24), "speed": 0.92, "accel": 1.06, "grip": 1.0, "steer": 3.8, "armour": 0.8, "mass": 0.75, "offroad": 0.3, "liveries": ["plain"]},
	"hotdog": {"name": "HOT DOG CAR", "size": Vector2(16, 36), "speed": 0.96, "accel": 0.98, "grip": 0.96, "steer": 3.0, "armour": 1.1, "mass": 1.15, "offroad": 0.15, "liveries": ["plain"]},
	"cupcake": {"name": "CUPCAKE CAR", "size": Vector2(18, 22), "speed": 0.92, "accel": 1.06, "grip": 1.0, "steer": 3.8, "armour": 0.8, "mass": 0.75, "offroad": 0.2, "liveries": ["plain"]},
	"duck": {"name": "RUBBER DUCK", "size": Vector2(16, 26), "speed": 0.93, "accel": 1.04, "grip": 0.98, "steer": 3.6, "armour": 0.8, "mass": 0.8, "offroad": 0.4, "liveries": ["plain"]},
	"sharkcar": {"name": "SHARK CAR", "size": Vector2(16, 34), "speed": 1.02, "accel": 1.04, "grip": 1.0, "steer": 3.3, "armour": 1.0, "mass": 1.05, "offroad": 0.05, "liveries": ["plain"]},
	"ladybird": {"name": "LADYBIRD", "size": Vector2(16, 24), "speed": 0.92, "accel": 1.05, "grip": 1.02, "steer": 3.7, "armour": 0.9, "mass": 0.8, "offroad": 0.25, "liveries": ["plain"]},
	"snail": {"name": "SNAIL CAR", "size": Vector2(15, 30), "speed": 0.92, "accel": 0.94, "grip": 1.05, "steer": 3.2, "armour": 1.3, "mass": 1.2, "offroad": 0.4, "liveries": ["plain"]},
	"teapot": {"name": "TEAPOT CAR", "size": Vector2(17, 28), "speed": 0.95, "accel": 0.98, "grip": 0.98, "steer": 3.4, "armour": 1.05, "mass": 1.05, "offroad": 0.1, "liveries": ["plain", "roundel"]},
	"sneaker": {"name": "SNEAKER CAR", "size": Vector2(15, 32), "speed": 0.94, "accel": 1.04, "grip": 1.0, "steer": 3.6, "armour": 0.85, "mass": 0.8, "offroad": 0.3, "liveries": ["plain", "sides", "nose"]},
	"banana": {"name": "BANANA CAR", "size": Vector2(14, 36), "speed": 0.98, "accel": 1.02, "grip": 0.96, "steer": 3.3, "armour": 0.85, "mass": 0.85, "offroad": 0.15, "liveries": ["plain"]},
	"coffin": {"name": "COFFIN ROD", "size": Vector2(14, 36), "speed": 1.08, "accel": 1.08, "grip": 0.92, "steer": 3.0, "armour": 0.9, "mass": 0.95, "offroad": 0.0, "liveries": ["plain", "centre", "roundel"]},
	"tortoise": {"name": "TORTOISE", "size": Vector2(18, 28), "speed": 0.92, "accel": 0.96, "grip": 1.0, "steer": 3.2, "armour": 1.45, "mass": 1.35, "offroad": 0.7, "liveries": ["plain"]},
	"bathtub": {"name": "BATHTUB", "size": Vector2(15, 30), "speed": 0.9, "accel": 1.02, "grip": 0.98, "steer": 3.5, "armour": 0.9, "mass": 0.85, "offroad": 0.3, "liveries": ["plain"]},
	"sofa": {"name": "SOFA RACER", "size": Vector2(18, 24), "speed": 0.9, "accel": 1.04, "grip": 1.0, "steer": 3.6, "armour": 0.9, "mass": 0.9, "offroad": 0.2, "liveries": ["plain"]},
	"bed": {"name": "BED RACER", "size": Vector2(16, 32), "speed": 0.92, "accel": 1.0, "grip": 1.0, "steer": 3.5, "armour": 0.85, "mass": 0.9, "offroad": 0.2, "liveries": ["plain", "centre", "twin", "chequer"]},
	"trolley": {"name": "TROLLEY", "size": Vector2(14, 22), "speed": 0.9, "accel": 1.08, "grip": 0.96, "steer": 3.9, "armour": 0.7, "mass": 0.65, "offroad": 0.2, "liveries": ["plain"]},
	"mower": {"name": "RIDE-ON MOWER", "size": Vector2(16, 24), "speed": 0.9, "accel": 1.04, "grip": 1.0, "steer": 3.6, "armour": 0.9, "mass": 0.9, "offroad": 0.6},
	"soapbox": {"name": "SOAPBOX", "size": Vector2(14, 28), "speed": 0.9, "accel": 1.1, "grip": 1.04, "steer": 3.6, "armour": 0.75, "mass": 0.7, "offroad": 0.1},
	"bumpercar": {"name": "BUMPER CAR", "size": Vector2(18, 22), "speed": 0.9, "accel": 1.06, "grip": 1.04, "steer": 3.9, "armour": 1.0, "mass": 0.9, "offroad": 0.1},
	"fireengine": {"name": "FIRE ENGINE", "size": Vector2(16, 40), "speed": 0.95, "accel": 0.97, "grip": 0.94, "steer": 2.9, "armour": 1.35, "mass": 1.45, "offroad": 0.25, "liveries": ["plain", "sides", "nose", "chequer"]},
	"icecream": {"name": "ICE CREAM VAN", "size": Vector2(16, 30), "speed": 0.95, "accel": 0.96, "grip": 0.95, "steer": 3.1, "armour": 1.15, "mass": 1.2, "offroad": 0.25},
	"schoolbus": {"name": "SCHOOL BUS", "size": Vector2(16, 40), "speed": 0.93, "accel": 0.94, "grip": 0.93, "steer": 2.9, "armour": 1.3, "mass": 1.4, "offroad": 0.2},
	"binlorry": {"name": "BIN LORRY", "size": Vector2(16, 36), "speed": 0.93, "accel": 0.95, "grip": 0.93, "steer": 2.9, "armour": 1.45, "mass": 1.5, "offroad": 0.3},
	"mixer": {"name": "CEMENT MIXER", "size": Vector2(16, 36), "speed": 0.93, "accel": 0.95, "grip": 0.93, "steer": 2.9, "armour": 1.4, "mass": 1.5, "offroad": 0.35},
	"towtruck": {"name": "TOW TRUCK", "size": Vector2(16, 34), "speed": 0.96, "accel": 0.98, "grip": 0.95, "steer": 3.0, "armour": 1.3, "mass": 1.35, "offroad": 0.3},
	"sweeper": {"name": "ROAD SWEEPER", "size": Vector2(16, 28), "speed": 0.92, "accel": 0.96, "grip": 0.98, "steer": 3.5, "armour": 1.15, "mass": 1.2, "offroad": 0.2},
	"milkfloat": {"name": "MILK FLOAT", "size": Vector2(15, 30), "speed": 0.88, "accel": 0.98, "grip": 0.98, "steer": 3.3, "armour": 1.05, "mass": 1.1, "offroad": 0.1},
	"forklift": {"name": "FORKLIFT", "size": Vector2(14, 26), "speed": 0.9, "accel": 1.04, "grip": 1.0, "steer": 3.8, "armour": 1.15, "mass": 1.2, "offroad": 0.2},
	"bulldozer": {"name": "BULLDOZER", "size": Vector2(20, 30), "speed": 0.9, "accel": 0.95, "grip": 0.95, "steer": 3.0, "armour": 1.45, "mass": 1.5, "offroad": 0.9},
	"steamroller": {"name": "STEAMROLLER", "size": Vector2(18, 32), "speed": 0.88, "accel": 0.92, "grip": 1.0, "steer": 3.0, "armour": 1.45, "mass": 1.5, "offroad": 0.3},
	"tractor": {"name": "TRACTOR", "size": Vector2(18, 28), "speed": 0.9, "accel": 0.98, "grip": 0.98, "steer": 3.2, "armour": 1.2, "mass": 1.3, "offroad": 0.9},
	"combine": {"name": "COMBINE", "size": Vector2(20, 36), "speed": 0.9, "accel": 0.94, "grip": 0.95, "steer": 2.9, "armour": 1.4, "mass": 1.5, "offroad": 0.8},
	"snowplough": {"name": "SNOWPLOUGH", "size": Vector2(18, 32), "speed": 0.95, "accel": 0.98, "grip": 0.95, "steer": 3.0, "armour": 1.4, "mass": 1.45, "offroad": 0.75},
	"golfcart": {"name": "GOLF BUGGY", "size": Vector2(14, 24), "speed": 0.92, "accel": 1.06, "grip": 1.02, "steer": 3.8, "armour": 0.8, "mass": 0.75, "offroad": 0.3},
	"bagtug": {"name": "BAGGAGE TUG", "size": Vector2(16, 36), "speed": 0.9, "accel": 0.98, "grip": 0.98, "steer": 3.3, "armour": 1.1, "mass": 1.2, "offroad": 0.2},
	"dumptruck": {"name": "DUMP TRUCK", "size": Vector2(20, 34), "speed": 0.92, "accel": 0.95, "grip": 0.94, "steer": 2.9, "armour": 1.45, "mass": 1.5, "offroad": 0.8},
	"gokart": {"name": "GO-KART", "size": Vector2(14, 22), "speed": 0.96, "accel": 1.1, "grip": 1.1, "steer": 3.9, "armour": 0.7, "mass": 0.65, "offroad": 0.05},
	"shifterkart": {"name": "SHIFTER KART", "size": Vector2(15, 26), "speed": 1.02, "accel": 1.1, "grip": 1.1, "steer": 3.8, "armour": 0.7, "mass": 0.65, "offroad": 0.0},
	"dragster": {"name": "DRAGSTER", "size": Vector2(12, 40), "speed": 1.12, "accel": 1.1, "grip": 0.88, "steer": 2.8, "armour": 0.75, "mass": 0.85, "offroad": 0.0},
	"funnycar": {"name": "FUNNY CAR", "size": Vector2(16, 34), "speed": 1.1, "accel": 1.08, "grip": 0.9, "steer": 3.0, "armour": 0.85, "mass": 0.95, "offroad": 0.0},
	"sprintcar": {"name": "SPRINT CAR", "size": Vector2(18, 26), "speed": 1.02, "accel": 1.08, "grip": 1.06, "steer": 3.6, "armour": 0.8, "mass": 0.8, "offroad": 0.5},
	"sixwheeler": {"name": "SIX-WHEELER", "size": Vector2(17, 32), "speed": 1.06, "accel": 1.06, "grip": 1.1, "steer": 3.5, "armour": 0.75, "mass": 0.8, "offroad": 0.0},
	"fancar": {"name": "FAN CAR", "size": Vector2(16, 30), "speed": 1.06, "accel": 1.04, "grip": 1.12, "steer": 3.4, "armour": 0.8, "mass": 0.85, "offroad": 0.0},
	"trophytruck": {"name": "TROPHY TRUCK", "size": Vector2(18, 32), "speed": 1.02, "accel": 1.04, "grip": 0.96, "steer": 3.2, "armour": 1.2, "mass": 1.25, "offroad": 0.95},
	"jetcar": {"name": "JET CAR", "size": Vector2(18, 40), "speed": 1.12, "accel": 1.06, "grip": 0.9, "steer": 2.8, "armour": 0.85, "mass": 1.0, "offroad": 0.0, "liveries": ["plain", "centre", "nose"]},
	"solarcar": {"name": "SOLAR CAR", "size": Vector2(18, 32), "speed": 1.02, "accel": 0.96, "grip": 1.0, "steer": 3.2, "armour": 0.7, "mass": 0.7, "offroad": 0.0, "liveries": ["plain"]},
	"snowmobile": {"name": "SNOWMOBILE", "size": Vector2(14, 28), "speed": 0.98, "accel": 1.08, "grip": 0.92, "steer": 3.6, "armour": 0.8, "mass": 0.75, "offroad": 0.9},
	"quad": {"name": "QUAD BIKE", "size": Vector2(16, 22), "speed": 0.92, "accel": 1.08, "grip": 1.0, "steer": 3.8, "armour": 0.8, "mass": 0.75, "offroad": 0.9},
	"sidecar": {"name": "SIDECAR", "size": Vector2(18, 28), "speed": 0.98, "accel": 1.08, "grip": 0.98, "steer": 3.5, "armour": 0.8, "mass": 0.8, "offroad": 0.3},
	"rocketcar": {"name": "ROCKET CAR", "size": Vector2(16, 36), "speed": 1.12, "accel": 1.1, "grip": 0.9, "steer": 2.9, "armour": 0.8, "mass": 0.9, "offroad": 0.0, "liveries": ["plain", "centre", "chequer", "roundel"]},
	"marsrover": {"name": "MARS ROVER", "size": Vector2(18, 28), "speed": 0.92, "accel": 1.0, "grip": 0.98, "steer": 3.3, "armour": 1.0, "mass": 1.0, "offroad": 1.0},
	"flyingcarpet": {"name": "FLYING CARPET", "size": Vector2(18, 30), "speed": 1.0, "accel": 1.04, "grip": 0.9, "steer": 3.4, "armour": 0.75, "mass": 0.75, "offroad": 1.0, "liveries": ["plain"]},
	"longship": {"name": "LONGSHIP", "size": Vector2(16, 40), "speed": 0.98, "accel": 1.02, "grip": 0.94, "steer": 3.0, "armour": 1.2, "mass": 1.25, "offroad": 0.5, "liveries": ["plain"]},
	"amphibian": {"name": "AMPHIBIAN", "size": Vector2(18, 36), "speed": 0.92, "accel": 0.95, "grip": 0.93, "steer": 3.0, "armour": 1.25, "mass": 1.35, "offroad": 0.7},
	"clowncar": {"name": "CLOWN CAR", "size": Vector2(15, 20), "speed": 0.9, "accel": 1.06, "grip": 1.0, "steer": 3.9, "armour": 0.8, "mass": 0.8, "offroad": 0.2, "liveries": ["plain", "chequer", "nose"]},
	"hottub": {"name": "HOT TUB TRUCK", "size": Vector2(16, 32), "speed": 0.96, "accel": 0.98, "grip": 0.96, "steer": 3.1, "armour": 1.2, "mass": 1.3, "offroad": 0.4},
}

## [name, body, class, unlocked at the start]. 20 start unlocked; the rest are won (see Garage).
const MODELS := [
	["DOORSTOP", "hatch", "D", true], ["BRICKLET", "hatch", "D", true], ["HOTBOX", "hatch", "C", true], ["KNUCKLEDUSTER", "hatch", "B", false],
	["TWOSTEP", "coupe", "D", true], ["HALFPIPE", "coupe", "C", false], ["GLINTWING", "coupe", "B", false], ["VELVET THUNDER", "coupe", "A", false],
	["GRAND HOOLIGAN", "gt", "B", true], ["LONGSHOT GT", "gt", "A", false], ["SKYRAKE", "gt", "S", false], ["APEX PREDATOR", "gt", "S", false],
	["PEANUT", "mini", "D", true], ["THIMBLE", "mini", "D", false], ["PIPSQUEAK", "mini", "C", false], ["MIGHTY MITE", "mini", "C", false],
	["COMMUTER", "sedan", "D", true], ["TUESDAY", "sedan", "D", false], ["OFFICE PARTY", "sedan", "C", false], ["DEACON", "sedan", "B", false],
	["SCHOOL RUN", "wagon", "D", true], ["HOUNDSTOOTH", "wagon", "C", false], ["PICNIC BOMB", "wagon", "C", false], ["LONG WEEKEND", "wagon", "B", false],
	["HAYMAKER", "pickup", "D", true], ["MUDLARK", "pickup", "C", false], ["BUCKSAW", "pickup", "B", false], ["HAULING ASH", "pickup", "A", false],
	["PLUMBER", "van", "D", true], ["BREADBOX", "van", "D", false], ["MOONLIGHTER", "van", "C", false], ["PAYLOAD", "van", "B", false],
	["BIG MAMA", "muscle", "C", true], ["THUNDERJUG", "muscle", "B", false], ["GRUDGE", "muscle", "A", false], ["HEAVY METAL", "muscle", "S", false],
	["SUNDAY BEST", "roadster", "D", true], ["WINDBURN", "roadster", "C", true], ["FENNEC", "roadster", "B", false], ["SILK ROAD", "roadster", "A", false],
	["SANDFLEA", "buggy", "D", true], ["DUNE GOBLIN", "buggy", "C", false], ["SCORPIONFLY", "buggy", "B", false], ["MIRAGE RUNNER", "buggy", "A", false],
	["GRAVEL RASH", "rally", "C", true], ["SPLATTERMUD", "rally", "B", false], ["YETI STAGE", "rally", "A", false], ["WHITEOUT", "rally", "S", false],
	["CHEESE GRATER", "wedge", "B", false], ["PAPERCUT", "wedge", "A", false], ["TRIGONOMETRY", "wedge", "A", false], ["BLACK DIAMOND", "wedge", "S", false],
	["NIGHTSHIFT", "proto", "A", false], ["LONG HAUL", "proto", "A", false], ["DAWN PATROL", "proto", "S", false], ["STAYER", "proto", "S", false],
	["PINWHEEL", "openwheel", "B", false], ["DARTBOARD", "openwheel", "A", false], ["HAIRPIN", "openwheel", "S", false], ["WHIPCRACK", "openwheel", "S", false],
	["BOOT CAMP", "monster", "C", false], ["LANDSLIDE", "monster", "B", false], ["TECTONIC", "monster", "A", false], ["MOUNTAIN MOVER", "monster", "S", false],
	["GOAT TRACK", "jeep", "D", true], ["BILLY GOAT", "jeep", "C", false], ["FIELD MARSHAL", "jeep", "B", false], ["WARTHOG", "jeep", "A", false],
	["RENTAL", "limo", "D", false], ["BEST MAN", "limo", "C", false], ["RED CARPET", "limo", "B", false], ["OLD MONEY", "limo", "A", false],
	["BEAT COP", "interceptor", "C", false], ["NIGHT WATCH", "interceptor", "B", false], ["LONG ARM", "interceptor", "A", false], ["IRON SHERIFF", "interceptor", "S", false],
	["GREASE MONKEY", "hotrod", "D", true], ["FLATHEAD", "hotrod", "C", false], ["CHERRY BOMB", "hotrod", "B", true], ["BLOWTORCH", "hotrod", "A", false],
	["BUBBLEGUM", "microcar", "D", true], ["TEACUP", "microcar", "D", false], ["EGGCUP", "microcar", "C", false], ["BAD EGG", "microcar", "C", false],
	["RUST BUCKET", "banger", "D", true], ["SCRAPHEAP", "banger", "D", false], ["BODYSHOP", "banger", "C", false], ["LAST STAND", "banger", "B", false],
	["SIDEWAYS", "drift", "C", false], ["TYRE FIRE", "drift", "B", false], ["SMOKESCREEN", "drift", "A", false], ["PENDULUM", "drift", "S", false],
	["NEON VOID", "hyper", "A", false], ["GLASS CANNON", "hyper", "A", false], ["OVERDRIVE", "hyper", "S", false], ["ZERO HOUR", "hyper", "S", false],
	["SUNDAY DRIVER", "classic", "D", false], ["JUKEBOX", "classic", "C", false], ["BOBBYSOXER", "classic", "B", false], ["CHROME DOME", "classic", "B", false],
	["SALT LICK", "streamliner", "B", false], ["PENCIL", "streamliner", "A", false], ["LONG DIVISION", "streamliner", "S", false], ["LIGHTSPEED", "streamliner", "S", false],
	["TOOLBOX", "cabover", "D", false], ["MILKRUN", "cabover", "D", false], ["FLATBACK", "cabover", "C", false], ["WRECKING CREW", "cabover", "B", false],
	# One-off vehicles.
	["THINK TANK", "tank", "B", false], ["WIND-UP MERCHANT", "toytank", "D", false], ["FLOATING VOTER", "hovertank", "A", false], ["HEDGEHOG", "armoured", "B", false],
	["BOILERPLATE", "ironclad", "B", false], ["LONGHORN", "monsterbull", "B", false], ["GOOD BOY", "monsterdog", "C", false], ["DINO MIGHT", "monsterdino", "A", false],
	["PLOT TWIST", "ghoultruck", "A", false], ["PINCUSHION", "spiketruck", "C", false], ["DETENTION", "monsterbus", "A", false], ["HIGH SOCIETY", "monsterlimo", "S", false],
	["HOLY SMOKES", "crimefighter", "A", false], ["GARGOYLE", "jetcruiser", "S", false], ["BLACKOUT", "bridgejumper", "S", false], ["BACKSEAT DRIVER", "talkingcar", "S", false],
	["DEJA VU", "timemachine", "A", false], ["SLIME TIME", "ghostwagon", "B", false], ["EJECTOR SEAT", "spycar", "A", false], ["ROCK BOTTOM", "stoneage", "D", false],
	["FLIGHT OF FANCY", "flyingtourer", "B", false], ["HIGH TEA", "sixwheellimo", "A", false], ["JUMPING JACK", "jumpracer", "S", false], ["HOLY ROLLER", "paradecar", "C", false],
	["ARMCHAIR PILOT", "armchairmini", "D", false], ["ONE SMALL STEP", "moonrover", "C", false], ["ROAD RAGE", "wasteland", "A", false], ["SHOWSTOPPER", "dreamcar", "B", false],
	["ORIGAMI", "steelwedge", "B", false], ["EXTRA CHEESE", "pizzatruck", "C", false], ["MIDNIGHT", "pumpkin", "C", false], ["NAUGHTY LIST", "sleigh", "B", false],
	["THUMBS DOWN", "chariot", "C", false], ["SQUEAKER", "hamsterball", "D", false], ["ABDUCTION", "ufo", "S", false], ["SOFT LANDING", "hovercraft", "B", false],
	["ANY COLOUR", "tinlizzie", "D", false], ["BASKET OF EGGS", "tinsnail", "D", false], ["TOPPLE", "threewheeler", "D", false], ["GRIDLOCK", "tuktuk", "D", false],
	["THE KNOWLEDGE", "blackcab", "C", false], ["FLOWER POWER", "camper", "C", false], ["MIND THE GAP", "doubledecker", "C", false], ["NINE LIVES", "catbus", "B", false],
	["CATNAP", "kittycab", "D", false], ["RELISH", "hotdog", "C", false], ["SPRINKLES", "cupcake", "D", false], ["QUACKERS", "duck", "D", false],
	["GREAT WHITE", "sharkcar", "B", false], ["SPOTTY", "ladybird", "D", false], ["SLOW COACH", "snail", "C", false], ["EARL GREY", "teapot", "C", false],
	["SOLE TRADER", "sneaker", "D", false], ["TOP BANANA", "banana", "C", false], ["DEAD HEAT", "coffin", "B", false], ["HARE TODAY", "tortoise", "C", false],
	["BUBBLE BATH", "bathtub", "D", false], ["COUCH POTATO", "sofa", "D", false], ["SLEEPER", "bed", "D", false], ["TROLLEY DASH", "trolley", "D", false],
	["CUTTING EDGE", "mower", "D", false], ["GRAVITY", "soapbox", "D", false], ["FAIRGROUND", "bumpercar", "D", false], ["FIVE ALARM", "fireengine", "B", false],
	["BRAIN FREEZE", "icecream", "C", false], ["FIELD TRIP", "schoolbus", "C", false], ["REFUSE TO LOSE", "binlorry", "B", false], ["SET IN STONE", "mixer", "B", false],
	["CLAMPDOWN", "towtruck", "C", false], ["CLEAN SWEEP", "sweeper", "C", false], ["GOLD TOP", "milkfloat", "D", false], ["PALLET KNIFE", "forklift", "D", false],
	["BIG PUSH", "bulldozer", "B", false], ["PANCAKE", "steamroller", "C", false], ["TURNIP", "tractor", "C", false], ["GRIM REAPER", "combine", "B", false],
	["SNOW JOKE", "snowplough", "B", false], ["HOLE IN ONE", "golfcart", "D", false], ["LOST LUGGAGE", "bagtug", "D", false], ["TIP RUN", "dumptruck", "B", false],
	["SKIDMARK", "gokart", "C", false], ["POCKET ROCKET", "shifterkart", "A", false], ["QUARTER MILE", "dragster", "S", false], ["STAND-UP COMEDY", "funnycar", "A", false],
	["WINGNUT", "sprintcar", "B", false], ["TWIN STEER", "sixwheeler", "S", false], ["SUCKER PUNCH", "fancar", "A", false], ["SANDSTORM", "trophytruck", "A", false],
	["SOUND BARRIER", "jetcar", "S", false], ["DAYLIGHT ROBBERY", "solarcar", "B", false], ["PISTE OFF", "snowmobile", "C", false], ["MUD PUPPY", "quad", "D", false],
	["THIRD WHEEL", "sidecar", "C", false], ["BLUE TOUCHPAPER", "rocketcar", "S", false], ["DUST DEVIL", "marsrover", "B", false], ["RUG BURN", "flyingcarpet", "B", false],
	["PILLAGE", "longship", "B", false], ["LAME DUCK", "amphibian", "C", false], ["BIG TOP", "clowncar", "D", false], ["HOT WATER", "hottub", "C", false],
]

## Paint patterns drawn over the body panels (see Art.car), and their colours. None of them is red, so the
## driver's colour still repaints only the body.
const LIVERIES := ["plain", "centre", "twin", "sides", "nose", "chequer", "sash", "roundel"]
const LIVERY_COLORS := [Color("f4f0e6"), Color("1c1c24"), Color("ffd84a")]
## Showroom colours (garage and unlock screens); in a race the car takes its driver's colour.
const SHOW_COLORS := [Color("d8323c"), Color("2f6fe0"), Color("f2c230"), Color("3cb34a"), Color("f08a24"), Color("8e44c8"), Color("2ec4c4"), Color("e8e8e8"), Color("e85aa8"), Color("6b6b6b")]

## Bars on the stat cards: label and the stat they show.
const STATS := [["SPEED", "speed"], ["ACCEL", "accel"], ["HANDLING", "handling"], ["ARMOUR", "armour"], ["WEIGHT", "mass"], ["OFF-ROAD", "offroad"]]

static var _all := {}          ## id -> car dictionary
static var _order: Array[String] = []
static var _range := {}        ## stat -> [min, max] over the roster, for the 1…10 ratings


static func _build() -> void:
	if not _all.is_empty():
		return
	var i := 0
	for m in MODELS:
		var name: String = m[0]
		var b: Dictionary = BODIES[m[1]]
		var k: Dictionary = CLASSES[m[2]]
		# A small, fixed variation per model so cars of one body and class still differ.
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(name)
		var c := {
			"id": id_of(name), "name": name, "body": m[1], "class": m[2], "start": m[3], "index": i,
			"speed": k.speed * b.speed * rng.randf_range(0.98, 1.02),
			"accel": k.accel * b.accel * rng.randf_range(0.96, 1.04),
			"grip": k.grip * b.grip * rng.randf_range(0.97, 1.03),
			"steer": b.steer * rng.randf_range(0.97, 1.03),
			"armour": k.armour * b.armour,
			"mass": b.mass,
			"offroad": b.offroad,
			"size": b.size,
			"livery": _livery_for(m[1], i * 3 + int(m[0].length())),
			"livery_color": LIVERY_COLORS[(i / 2) % LIVERY_COLORS.size()],
			"show_color": SHOW_COLORS[(i * 7) % SHOW_COLORS.size()],
		}
		c.handling = c.grip / 8.8 + c.steer / 3.9
		# Price: the class band, more for a car that is better than its class average.
		var score: float = c.speed / k.speed + 0.5 * c.accel / k.accel + 0.5 * c.grip / k.grip + 0.3 * c.armour / k.armour + 0.15 * c.offroad
		c.price = int(round(k.price * clampf(score / 2.45, 0.8, 1.25) / 100.0)) * 100
		_all[c.id] = c
		_order.append(c.id)
		i += 1
	for s in STATS:
		var lo := INF
		var hi := -INF
		for id in _order:
			lo = minf(lo, _all[id][s[1]])
			hi = maxf(hi, _all[id][s[1]])
		_range[s[1]] = [lo, hi]


## The first three bodies already have a centre stripe in their sprite: only patterns that don't cross it. Other
## bodies may name the patterns that suit them (a cat or a cupcake stays plain).
static func _livery_for(body: String, n: int) -> String:
	if body in ["hatch", "coupe", "gt"]:
		return ["plain", "sides", "nose", "chequer"][n % 4]
	var allowed: Array = BODIES[body].get("liveries", LIVERIES)
	return allowed[n % allowed.size()]


static func id_of(name: String) -> String:
	return name.to_lower().replace(" ", "_").replace("-", "_")


## The car with this id (falls back to the first car for an unknown id, e.g. from an old save).
static func get_car(id: String) -> Dictionary:
	_build()
	return _all.get(id, _all[_order[0]])


static func has(id: String) -> bool:
	_build()
	return _all.has(id)


## All ids in roster order (by body, then class within the body).
static func ids() -> Array[String]:
	_build()
	return _order


## Ids sorted for browsing: by class, then price, then name.
static func sorted(list: Array) -> Array[String]:
	_build()
	var out: Array[String] = []
	for id in list:
		out.append(id)
	out.sort_custom(func(a, b):
		var ca: Dictionary = _all[a]
		var cb: Dictionary = _all[b]
		if ca.class != cb.class:
			return CLASS_ORDER.find(ca.class) < CLASS_ORDER.find(cb.class)
		if ca.price != cb.price:
			return ca.price < cb.price
		return ca.name < cb.name)
	return out


static func of_classes(classes: Array) -> Array[String]:
	_build()
	var out: Array[String] = []
	for id in _order:
		if _all[id].class in classes:
			out.append(id)
	return out


static func classes_up_to(cls: String) -> Array:
	return CLASS_ORDER.slice(0, CLASS_ORDER.find(cls) + 1)


static func starters() -> Array[String]:
	_build()
	var out: Array[String] = []
	for id in _order:
		if _all[id].start:
			out.append(id)
	return out


## 1 … 10 for the stat bars.
static func rating(id: String, stat: String) -> int:
	_build()
	var r: Array = _range[stat]
	var v: float = get_car(id)[stat]
	if r[1] - r[0] < 0.0001:
		return 5
	return clampi(1 + int(round((v - r[0]) / (r[1] - r[0]) * 9.0)), 1, 10)
