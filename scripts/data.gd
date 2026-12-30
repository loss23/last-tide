extends RefCounted
## Every number worth tuning lives here.

const PORT: int = 24565
const MAX_PLAYERS: int = 6

# --- time (seconds)
const DAY_LENGTH: float = 240.0
const DAYS: int = 6                  # the volcano erupts when this many days are over
const NIGHT_FROM: float = 0.70       # part of the day at which stalkers appear
const NIGHT_TO: float = 0.97
const LAUNCH_TIME: float = 40.0
const LAUNCH_GRACE: float = 20.0     # extra wait for players who are not at the boat

# --- player
const SPEED: float = 4.7
const FOOD_DRAIN: float = 0.30       # per second, out of 100
const WATER_DRAIN: float = 0.42
const STARVE_DAMAGE: float = 1.5
const TEAM_LIVES: int = 3
const BLEED_TIME: float = 45.0
const BLEED_TIME_ALONE: float = 5.0  # when nobody is left standing to help
const REVIVE_HITS: int = 4
const ACTION_COOLDOWN: float = 0.38
const TORCH_TIME: float = 110.0

# --- campfire
const FIRE_RADIUS: float = 5.5       # stalkers do not come closer
const FIRE_START: float = 130.0
const FIRE_PER_WOOD: float = 40.0
const FIRE_MAX: float = 260.0
const CATCHER_TIME: float = 40.0     # one drink per this many seconds
const CATCHER_MAX: int = 4

const COLORS: Array[Color] = [Color("ff7a59"), Color("4fb6e8"), Color("f6c945"), Color("8fd05a"), Color("c58bf0"), Color("ff9ecb")]

## Order here is the order in the inventory bar.
const ITEMS: Dictionary = {
	"wood": {"name": "Wood"},
	"stone": {"name": "Stone"},
	"fiber": {"name": "Fiber"},
	"hide": {"name": "Hide"},
	"rope": {"name": "Rope"},
	"berries": {"name": "Berries", "food": 9.0, "water": 4.0, "hp": 0.0},
	"coconut": {"name": "Coconut", "food": 10.0, "water": 28.0, "hp": 0.0},
	"meat": {"name": "Raw meat", "food": 10.0, "water": 0.0, "hp": -10.0},
	"cooked": {"name": "Cooked meat", "food": 42.0, "water": 0.0, "hp": 6.0},
	"bandage": {"name": "Bandage", "food": 0.0, "water": 0.0, "hp": 45.0},
	"torch": {"name": "Torch"},
	"obsidian": {"name": "Obsidian"},
	"axe": {"name": "Axe"},
	"spear": {"name": "Spear"},
	"blade": {"name": "Obsidian blade"},
}

## "hits" is how much hammering a frame needs. "place" puts the frame in front of you. "once" means one per player. "fire" needs a lit campfire nearby.
const RECIPES: Array[Dictionary] = [
	{"id": "rope", "name": "Rope", "cost": {"fiber": 3}, "info": "Holds the boat together"},
	{"id": "axe", "name": "Axe", "cost": {"wood": 3, "stone": 2, "fiber": 2}, "once": true, "info": "Twice the wood and stone"},
	{"id": "spear", "name": "Spear", "cost": {"wood": 4, "stone": 2, "rope": 1}, "once": true, "info": "A good weapon"},
	{"id": "blade", "name": "Obsidian blade", "cost": {"spear": 1, "obsidian": 3, "rope": 1}, "once": true, "info": "The best weapon"},
	{"id": "torch", "name": "Torch", "cost": {"wood": 1, "fiber": 2}, "info": "Light that slows stalkers"},
	{"id": "bandage", "name": "Bandage", "cost": {"fiber": 4}, "info": "Heals 45"},
	{"id": "cooked", "name": "Cook meat", "cost": {"meat": 1}, "fire": true, "info": "Needs a lit campfire"},
	{"id": "campfire", "name": "Campfire", "cost": {"wood": 6, "stone": 4}, "place": true, "info": "Keeps stalkers away. Next to most things it makes a combo"},
	{"id": "shelter", "name": "Shelter", "cost": {"wood": 12, "rope": 3}, "place": true, "info": "Heals, and you wake here. Combo: campfire"},
	{"id": "catcher", "name": "Rain catcher", "cost": {"wood": 6, "stone": 2, "rope": 2}, "place": true, "info": "Fills with fresh water. Combo: campfire, garden"},
	{"id": "garden", "name": "Garden", "cost": {"wood": 5, "fiber": 4, "berries": 3}, "place": true, "info": "Grows berries. Combo: rain catcher"},
	{"id": "trap", "name": "Spike trap", "cost": {"wood": 4, "stone": 2}, "place": true, "info": "Hurts what walks over it. Combo: campfire"},
	{"id": "drum", "name": "Drum", "cost": {"wood": 5, "hide": 1, "rope": 1}, "place": true, "info": "Scares creatures off. Combo: campfire"},
]

## size: height in metres. solid: collision radius. hits: gathers before it is used up.
const RES: Array[Dictionary] = [
	{"id": "palm", "name": "Palm", "size": 5.2, "solid": 0.35, "hits": 4, "give": "wood", "amount": 1, "last": "coconut", "last_amount": 2, "regrow": 260.0, "count": 42, "low": 0.55, "high": 1.75, "empty": "stump", "empty_size": 0.6},
	{"id": "tree", "name": "Tree", "size": 5.4, "solid": 0.5, "hits": 5, "give": "wood", "amount": 1, "last": "", "last_amount": 0, "regrow": 300.0, "count": 78, "low": 1.7, "high": 4.0, "empty": "stump", "empty_size": 0.7},
	{"id": "rock", "name": "Rock", "size": 1.5, "solid": 0.8, "hits": 4, "give": "stone", "amount": 1, "last": "", "last_amount": 0, "regrow": 260.0, "count": 38, "low": 0.8, "high": 4.0, "empty": "rubble", "empty_size": 0.45},
	{"id": "fiber", "name": "Tall grass", "size": 1.15, "solid": 0.0, "hits": 1, "give": "fiber", "amount": 2, "last": "", "last_amount": 0, "regrow": 130.0, "count": 58, "low": 1.0, "high": 4.0, "empty": "fiber", "empty_size": 0.35},
	{"id": "berry", "name": "Berry bush", "size": 1.2, "solid": 0.0, "hits": 1, "give": "berries", "amount": 3, "last": "", "last_amount": 0, "regrow": 150.0, "count": 26, "low": 1.5, "high": 4.0, "empty": "berry_empty", "empty_size": 1.2},
]

const STRUCTS: Dictionary = {
	"campfire": {"name": "Campfire", "size": 0.6, "solid": 0.5, "hits": 2},
	"shelter": {"name": "Shelter", "size": 2.6, "solid": 1.2, "hits": 6},
	"catcher": {"name": "Rain catcher", "size": 1.7, "solid": 0.7, "hits": 4},
	"garden": {"name": "Garden", "size": 1.1, "solid": 0.7, "hits": 4},
	"trap": {"name": "Spike trap", "size": 0.65, "solid": 0.0, "hits": 2},
	"drum": {"name": "Drum", "size": 1.35, "solid": 0.6, "hits": 4},
}

const MOBS: Array[Dictionary] = [
	{"id": "crab", "size": 0.75, "hp": 20.0, "speed": 2.6, "damage": 0.0, "aggro": 0.0, "drops": {"meat": 1}},
	{"id": "boar", "size": 1.2, "hp": 60.0, "speed": 3.7, "damage": 12.0, "aggro": 4.5, "drops": {"meat": 2, "hide": 1}},
	{"id": "stalker", "size": 2.0, "hp": 44.0, "speed": 3.5, "damage": 14.0, "aggro": 99.0, "drops": {}},
	{"id": "warden", "size": 4.2, "hp": 240.0, "speed": 2.1, "damage": 24.0, "aggro": 99.0, "drops": {}},
]
const CRAB: int = 0
const BOAR: int = 1
const STALKER: int = 2
const WARDEN: int = 3

## Two finished buildings this close get lashed together and work as a pair.
const LINK: float = 4.5
const COMBOS: Array[Dictionary] = [
	{"pair": ["campfire", "shelter"], "name": "Warm camp", "info": "Resting heals three times as fast."},
	{"pair": ["campfire", "catcher"], "name": "Tea kitchen", "info": "Every drink also heals."},
	{"pair": ["campfire", "trap"], "name": "Fire spikes", "info": "The trap does double damage."},
	{"pair": ["campfire", "drum"], "name": "War dance", "info": "Drumming makes the crew hit harder."},
	{"pair": ["catcher", "garden"], "name": "Watered garden", "info": "It grows three times as fast."},
]
const HEAVE_TIME: float = 1.6        # two people hammering within this time work twice as fast
const GARDEN_TIME: float = 45.0
const GARDEN_MAX: int = 3
const DRUM_REST: float = 35.0
const TRAP_USES: int = 6

const ROLES: Array[Dictionary] = [
	{"id": "forager", "name": "Forager", "info": "Gathers one extra every time"},
	{"id": "builder", "name": "Builder", "info": "Buildings cost half, hammers twice as fast"},
	{"id": "hunter", "name": "Hunter", "info": "Hits 50% harder, 30 more health"},
	{"id": "scout", "name": "Scout", "info": "Runs faster and dodges more often"},
]

## Dug up from the X marks. Each one helps the whole crew for the rest of the round.
const RELICS: Dictionary = {
	"idol": {"name": "Tide idol", "info": "One more life"},
	"lantern": {"name": "Storm lantern", "info": "Torches burn twice as long"},
	"shell": {"name": "Swift shell", "info": "The crew runs faster"},
	"sun": {"name": "Sun stone", "info": "20 more health, faster healing"},
	"fang": {"name": "Boar fang", "info": "The crew hits 30% harder"},
}
const CHESTS: int = 4
const DIG_HITS: int = 4
const LOOT: Dictionary = {
	"crate": {"size": 1.5, "text": "Open the supply crate"},
	"chest": {"size": 1.15, "text": "Dig here"},
	"obsidian": {"size": 0.7, "text": "Take the obsidian"},
}

## The three places that hide a boat part.
const MARKS: Dictionary = {
	"plane": {"name": "Wrecked plane", "size": 3.8, "solid": 2.3, "part": "canvas", "part_name": "Sailcloth", "need": "Needs an axe to pry it open"},
	"ruins": {"name": "Old ruins", "size": 5.0, "solid": 2.5, "part": "compass", "part_name": "Compass", "need": "Too dark inside. Light a torch"},
	"lighthouse": {"name": "Lighthouse", "size": 11.0, "solid": 1.7, "part": "chart", "part_name": "Sea chart", "need": "The stairs are gone. Needs 3 rope"},
}

## Every island puts the three places on three of these spots.
const SPOTS: Array[Vector2] = [Vector2(-29, -11), Vector2(27, -14), Vector2(25, 21), Vector2(-25, 21)]
const SPOT_NAMES: Array[String] = ["west", "north-east", "south-east", "south-west"]

## Item counts are for one player and grow with the crew.
const STAGES: Array[Dictionary] = [
	{"name": "Build the hull", "cost": {"wood": 20, "rope": 6}, "parts": []},
	{"name": "Raise the sail", "cost": {"wood": 10, "rope": 4}, "parts": ["canvas"]},
	{"name": "Stock the boat", "cost": {"cooked": 3, "coconut": 4}, "parts": ["compass", "chart"]},
	{"name": "Launch the boat", "cost": {}, "parts": []},
]


static func crew_factor(players: int) -> float:
	return 1.0 + 0.5 * float(maxi(players, 1) - 1)


static func stage_need(stage: int, factor: float) -> Dictionary:
	var out: Dictionary = {}
	var cost: Dictionary = STAGES[stage]["cost"]
	for k: String in cost:
		out[k] = int(ceil(float(cost[k]) * factor))
	return out


static func day_part(clock: float) -> float:
	return fmod(clock, DAY_LENGTH) / DAY_LENGTH


static func is_night(clock: float) -> bool:
	var f: float = day_part(clock)
	return f > NIGHT_FROM and f < NIGHT_TO


static func recipe(id: String) -> Dictionary:
	for r: Dictionary in RECIPES:
		if r["id"] == id:
			return r
	return {}


## How high the sea stands. It comes in every night, a bit higher each time, and for the launch.
static func tide(clock: float, launch: float) -> float:
	var f: float = day_part(clock)
	var day: float = floorf(clock / DAY_LENGTH) + 1.0
	var level: float = smoothstep(0.62, 0.76, f) * (1.0 - smoothstep(0.92, 1.0, f)) * high_tide(day)
	if launch >= 0.0:
		level = maxf(level, 0.5 * (1.0 - launch / LAUNCH_TIME))
	return level


static func high_tide(day: float) -> float:
	return 0.50 + 0.08 * day


static func combo(a: String, b: String) -> Dictionary:
	for c: Dictionary in COMBOS:
		if a != b and c["pair"].has(a) and c["pair"].has(b):
			return c
	return {}


static func price(what: String, role: int) -> Dictionary:
	var r: Dictionary = recipe(what)
	var out: Dictionary = {}
	for item: String in r["cost"]:
		out[item] = int(r["cost"][item])
		if r.has("place") and ROLES[role]["id"] == "builder":
			out[item] = int(ceil(float(out[item]) * 0.5))
	return out
