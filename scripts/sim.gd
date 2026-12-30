extends RefCounted
## The rules. Runs only on the host; everybody else just sees the results.

const D = preload("res://scripts/data.gd")

var w: Node                        # the World node: island, collisions and messages
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

var clock: float = 0.0
var lives: int = 0
var factor: float = 1.0
var players: Dictionary = {}       # peer id -> player record
var res: Array[Dictionary] = []    # trees, rocks, plants
var structs: Dictionary = {}       # id -> {k, p, v, shown}
var mobs: Dictionary = {}          # id -> creature record
var stage: int = 0
var have: Dictionary = {}
var parts: Array = []
var launch: float = -1.0
var late: float = 0.0
var loot: Dictionary = {}          # id -> {k, p, hits}
var relics: Array = []
var strikes: Array[Dictionary] = []  # lightning, falling rock and slams that are about to land
var storm: float = 0.0             # seconds left
var bombs: float = 0.0
var red_night: bool = false
var rage: float = 0.0
var beaten: int = 0
var boss: int = 0                  # id of the Tide Warden, 0 before it comes
var boss_done: bool = false

var _next_struct: int = 1
var _next_mob: int = 1
var _spawn_stalker: float = 0.0
var _spawn_animals: float = 0.0
var _was_night: bool = false
var _warned_day: int = 0
var _next_loot: int = 1
var _event_at: float = 0.0
var _event_bag: Array = []
var _strike_in: float = 0.0
var _reds: int = 0
var _heave: Dictionary = {}        # building id -> {"id": who hammered last, "t": when}


func new_game(ids: Array) -> void:
	clock = D.DAY_LENGTH * 0.04
	lives = D.TEAM_LIVES
	factor = D.crew_factor(ids.size())
	players.clear()
	structs.clear()
	mobs.clear()
	have.clear()
	parts.clear()
	stage = 0
	launch = -1.0
	late = 0.0
	loot.clear()
	relics.clear()
	strikes.clear()
	storm = 0.0
	bombs = 0.0
	red_night = false
	rage = 0.0
	beaten = 0
	boss = 0
	boss_done = false
	_event_at = D.DAY_LENGTH * 0.22
	_event_bag.clear()
	_reds = 0
	_heave.clear()
	_was_night = false
	_warned_day = 0
	_spawn_animals = 30.0
	rng.randomize()
	_scatter()
	for id: int in ids:
		add_player(id)
	_bury_chests()
	for i: int in range(10):
		_spawn_somewhere(D.CRAB, 0.5, 1.3)
	for i: int in range(5):
		_spawn_somewhere(D.BOAR, 1.7, 4.0)
	var ruins: Vector2 = w.island.mark_p["ruins"]
	for i: int in range(3):
		var a: float = TAU * float(i) / 3.0
		var spot: Vector2 = ruins + Vector2(cos(a), sin(a)) * 5.0
		if w.island.walkable(spot):
			_add_mob(D.BOAR, spot)


func add_player(id: int) -> void:
	var jitter: Vector2 = Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(-1.0, 1.0))
	players[id] = {
		"p": w.island.camp_p + jitter, "flags": 0,
		"hp": 100.0, "food": 85.0, "water": 80.0,
		"inv": {}, "torch": 0.0, "cd": 0.0,
		"down": false, "dead": false, "bleed": 0.0, "revive": 0, "warned": 0.0, "safe": 0.0, "dash": 0.0,
	}
	players[id]["hp"] = _max_hp(id)
	factor = maxf(factor, D.crew_factor(players.size()))


func remove_player(id: int) -> void:
	if not players.has(id):
		return
	var inv: Dictionary = players[id]["inv"]
	players.erase(id)
	# What they carried is not lost: the first crew member still here gets it.
	for other: int in players:
		for item: String in inv:
			_give(other, item, inv[item])
		break


# ---------------------------------------------------------------- setting up

func _scatter() -> void:
	res.clear()
	for k: int in range(D.RES.size()):
		var info: Dictionary = D.RES[k]
		var made: int = 0
		var tries: int = 0
		while made < info["count"] and tries < 5000:
			tries += 1
			var p: Vector2 = Vector2(rng.randf_range(-50.0, 50.0), rng.randf_range(-50.0, 50.0))
			if _free_spot(p, info):
				res.append({"k": k, "p": p, "hits": info["hits"], "alive": true, "regrow": 0.0})
				made += 1


func _free_spot(p: Vector2, info: Dictionary) -> bool:
	if not w.island.walkable(p):
		return false
	var h: float = w.island.height(p)
	if h < info["low"] or h > info["high"]:
		return false
	if p.distance_to(w.island.POND) < 5.4 or p.distance_to(w.island.boat_p) < 5.0 or p.distance_to(w.island.camp_p) < 3.5:
		return false
	for m: String in D.MARKS:
		if p.distance_to(w.island.mark_p[m]) < 5.5:
			return false
	for r: Dictionary in res:
		if p.distance_to(r["p"]) < 2.1:
			return false
	return true


func _add_mob(k: int, p: Vector2) -> void:
	mobs[_next_mob] = {"k": k, "p": p, "home": p, "hp": D.MOBS[k]["hp"], "cd": 0.0, "wind": 0.0, "mad": 0.0, "goal": p, "think": 0.0, "scared": 0.0, "max": D.MOBS[k]["hp"], "left": false, "target": 0}
	_next_mob += 1


func _spawn_somewhere(k: int, low: float, high: float) -> void:
	for i: int in range(200):
		var p: Vector2 = Vector2(rng.randf_range(-48.0, 48.0), rng.randf_range(-48.0, 48.0))
		var h: float = w.island.height(p)
		if h > low and h < high and w.island.walkable(p) and _nearest_player(p, 12.0) == 0:
			_add_mob(k, p)
			return


# ---------------------------------------------------------------- every frame

func tick(dt: float) -> void:
	clock += dt
	_tick_time()
	_tick_players(dt)
	_tick_plants(dt)
	_tick_structs(dt)
	_tick_mobs(dt)
	_tick_events(dt)
	_tick_strikes(dt)
	_tick_launch(dt)
	if clock >= D.DAY_LENGTH * D.DAYS and launch < 0.0:
		w.finish(false, "The volcano erupted before the boat was ready.")


func _tick_time() -> void:
	var day: int = int(clock / D.DAY_LENGTH) + 1
	var night: bool = D.is_night(clock)
	if night and not _was_night:
		red_night = day >= 2 and (rng.randf() < 0.4 or (day >= 4 and _reds == 0))
		if red_night:
			_reds += 1
			w.say_all("Blood tide! Many stalkers tonight, and they carry obsidian.", 1)
			w.effect_all("rumble", w.island.boat_p)
		else:
			w.say_all("Night falls and the tide comes in. Stay near a fire.", 1)
		_spawn_stalker = 5.0
	elif not night and _was_night:
		w.say_all("Dawn. The stalkers burn away.", 0)
		for id: int in mobs.keys():
			if mobs[id]["k"] == D.STALKER:
				w.effect_all("poof", mobs[id]["p"])
				mobs.erase(id)
		red_night = false
	_was_night = night
	if day > _warned_day:
		_warned_day = day
		if day == D.DAYS:
			w.say_all("The ground shakes. This is the last day!", 1)
			w.effect_all("rumble", w.island.VOLCANO)
		elif day == D.DAYS - 1:
			w.say_all("The volcano rumbles. Two days left.", 1)
			w.effect_all("rumble", w.island.VOLCANO)


func _tick_players(dt: float) -> void:
	var standing: int = 0
	for id: int in players:
		if not players[id]["down"] and not players[id]["dead"]:
			standing += 1
	for id: int in players:
		var s: Dictionary = players[id]
		s["cd"] = maxf(s["cd"] - dt, 0.0)
		s["warned"] = maxf(s["warned"] - dt, 0.0)
		s["safe"] = maxf(s["safe"] - dt, 0.0)
		s["dash"] = maxf(s["dash"] - dt, 0.0)
		if s["dead"]:
			continue
		if s["down"]:
			if standing == 0:
				s["bleed"] = minf(s["bleed"], D.BLEED_TIME_ALONE)
			s["bleed"] = s["bleed"] - dt
			if s["bleed"] <= 0.0:
				_respawn_or_die(id)
			continue
		s["torch"] = maxf(s["torch"] - dt, 0.0)
		s["food"] = maxf(s["food"] - D.FOOD_DRAIN * dt, 0.0)
		s["water"] = maxf(s["water"] - D.WATER_DRAIN * dt, 0.0)
		var change: float = 0.0
		if s["food"] <= 0.0:
			change -= D.STARVE_DAMAGE
		if s["water"] <= 0.0:
			change -= D.STARVE_DAMAGE
		if change == 0.0:
			if s["food"] > 40.0 and s["water"] > 40.0:
				change += 0.6
			if relics.has("sun"):
				change += 0.6
			var bed: int = _near_struct(s["p"], "shelter", 4.0)
			if bed != 0:
				change += 6.0 if _paired(bed, "campfire") else 2.0
		elif s["warned"] <= 0.0:
			s["warned"] = 12.0
			w.say_to(id, "You are starving. Find food and water!", 1)
		s["hp"] = minf(s["hp"] + change * dt, _max_hp(id))
		if s["hp"] <= 0.0:
			_knock_down(id)
	if players.is_empty():
		return
	for id: int in players:
		if not players[id]["dead"]:
			return
	w.finish(false, "The island claimed the whole crew.")


func _tick_plants(dt: float) -> void:
	for i: int in range(res.size()):
		var r: Dictionary = res[i]
		if r["alive"]:
			continue
		r["regrow"] = r["regrow"] - dt
		if r["regrow"] <= 0.0 and _nearest_player(r["p"], 2.0) == 0 and not _built_on(r["p"]):
			r["alive"] = true
			r["hits"] = D.RES[r["k"]]["hits"]
			w.res_set.rpc(i, true)


func _tick_structs(dt: float) -> void:
	rage = maxf(rage - dt, 0.0)
	var sea: float = D.tide(clock, launch)
	for id: int in structs.keys():
		var s: Dictionary = structs[id]
		if w.island.height(s["p"]) < sea - 0.06:
			w.effect_all("splash", s["p"])
			w.say_all("The tide washed away a %s." % str(D.STRUCTS[s["k"]]["name"]).to_lower(), 1)
			_remove_struct(id)
			continue
		if s["work"] > 0:
			continue
		match s["k"]:
			"campfire":
				s["v"] = maxf(s["v"] - dt * (2.0 if storm > 0.0 else 1.0), 0.0)
			"catcher":
				s["v"] = minf(s["v"] + dt / D.CATCHER_TIME * (6.0 if storm > 0.0 else 1.0), float(D.CATCHER_MAX))
			"garden":
				s["v"] = minf(s["v"] + dt / D.GARDEN_TIME * (3.0 if _paired(id, "catcher") or storm > 0.0 else 1.0), float(D.GARDEN_MAX))
			"drum", "trap":
				s["v"] = maxf(s["v"] - dt, 0.0)
		_show_struct(id)


func _remove_struct(id: int) -> void:
	structs.erase(id)
	_heave.erase(id)
	w.struct_del.rpc(id)


## Is this building lashed to a finished one of that kind? A campfire only counts while it burns.
func _paired(id: int, kind: String) -> bool:
	for other: int in structs:
		var o: Dictionary = structs[other]
		if other == id or o["k"] != kind or o["work"] > 0:
			continue
		if kind == "campfire" and o["v"] <= 0.0:
			continue
		if o["p"].distance_to(structs[id]["p"]) < D.LINK:
			return true
	return false


func _hammer(id: int, sid: int) -> void:
	var s: Dictionary = structs[sid]
	var power: int = 2 if _role(id) == "builder" else 1
	var last: Dictionary = _heave.get(sid, {"id": id, "t": -9.0})
	if last["id"] != id and clock - last["t"] < D.HEAVE_TIME:
		power *= 2
		w.effect_all("combo", s["p"])
	_heave[sid] = {"id": id, "t": clock}
	s["work"] = maxi(s["work"] - power, 0)
	w.effect_all("hammer", s["p"])
	if s["work"] == 0:
		w.effect_all("build", s["p"])
		for other: int in structs:
			var o: Dictionary = structs[other]
			if other == sid or o["work"] > 0 or o["p"].distance_to(s["p"]) >= D.LINK:
				continue
			var c: Dictionary = D.combo(s["k"], o["k"])
			if not c.is_empty():
				w.effect_all("combo", s["p"])
				w.say_all("%s! %s" % [c["name"], c["info"]], 0)
	_show_struct(sid)


## What players see of a building. Below zero: a frame that still needs that many hits.
## Otherwise: a fire is lit, a trap or drum is ready, a catcher or garden holds so much.
func struct_look(id: int) -> int:
	var s: Dictionary = structs[id]
	if s["work"] > 0:
		return -int(s["work"])
	if s["k"] == "trap" or s["k"] == "drum":
		return 1 if s["v"] <= 0.0 else 0
	if s["k"] == "campfire":
		return 1 if s["v"] > 0.0 else 0
	return int(s["v"])


func _show_struct(id: int) -> void:
	var look: int = struct_look(id)
	if look != structs[id]["shown"]:
		structs[id]["shown"] = look
		w.struct_set.rpc(id, look)


func _tick_launch(dt: float) -> void:
	if launch < 0.0:
		return
	launch = maxf(launch - dt, 0.0)
	if boss == 0 and not boss_done and launch < D.LAUNCH_TIME - 10.0:
		_wake_warden()
	if launch > 0.0 or not boss_done:
		return
	late += dt
	var aboard: int = 0
	var missing: int = 0
	for id: int in players:
		if players[id]["dead"] or players[id]["down"]:
			continue
		if players[id]["p"].distance_to(w.island.boat_p) < 9.0:
			aboard += 1
		else:
			missing += 1
	if aboard > 0 and (missing == 0 or late > D.LAUNCH_GRACE):
		w.finish(true, "The boat rides the last tide out to open sea.")


# ---------------------------------------------------------------- creatures

func _tick_mobs(dt: float) -> void:
	for id: int in mobs:
		_tick_mob(mobs[id], dt)
	_tick_traps()
	for id: int in mobs.keys():
		if mobs.has(id) and mobs[id]["hp"] <= 0.0:
			_beat(id, 0)

	_spawn_animals -= dt
	if _spawn_animals <= 0.0:
		_spawn_animals = 25.0
		if _count(D.CRAB) < 10:
			_spawn_somewhere(D.CRAB, 0.5, 1.3)
		if _count(D.BOAR) < 7:
			_spawn_somewhere(D.BOAR, 1.7, 4.0)

	var night: bool = D.is_night(clock)
	if not night and launch < 0.0:
		return
	_spawn_stalker -= dt
	if _spawn_stalker > 0.0:
		return
	var day: int = int(clock / D.DAY_LENGTH) + 1
	var cap: int = 1 + day + players.size()
	if launch >= 0.0:
		_spawn_stalker = 4.5 / factor
		cap += 3
	else:
		_spawn_stalker = maxf(4.0, 13.0 - float(day))
	if red_night:
		cap = cap * 2
		_spawn_stalker *= 0.5
	if _count(D.STALKER) >= cap:
		return
	var targets: Array = []
	for id: int in players:
		if _standing(id):
			targets.append(id)
	if targets.is_empty():
		return
	var around: Vector2 = players[targets[rng.randi() % targets.size()]]["p"]
	for i: int in range(20):
		var a: float = rng.randf() * TAU
		var p: Vector2 = around + Vector2(cos(a), sin(a)) * rng.randf_range(13.0, 17.0)
		if w.island.walkable(p) and not _lit(p, D.FIRE_RADIUS):
			_add_mob(D.STALKER, p)
			return


func _tick_mob(m: Dictionary, dt: float) -> void:
	var info: Dictionary = D.MOBS[m["k"]]
	var p: Vector2 = m["p"]
	m["cd"] = maxf(m["cd"] - dt, 0.0)
	m["mad"] = maxf(m["mad"] - dt, 0.0)
	if m["k"] == D.WARDEN:
		_tick_warden(m, dt)
		return
	m["scared"] = maxf(m["scared"] - dt, 0.0)
	if m["wind"] > 0.0:
		m["wind"] = m["wind"] - dt
		if m["wind"] <= 0.0:
			m["cd"] = 1.1
			var hit: int = m["target"]
			if _standing(hit) and players[hit]["p"].distance_to(p) < 1.75:
				hurt(hit, info["damage"])
		return

	var prey: int = _nearest_player(p, 60.0 if m["k"] == D.STALKER else 9.0)
	var gap: float = 999.0
	var to: Vector2 = Vector2.ZERO
	if prey != 0:
		to = players[prey]["p"] - p
		gap = to.length()
	var dir: Vector2 = Vector2.ZERO
	var speed: float = info["speed"]

	if m["k"] == D.CRAB:
		if gap < 3.4:
			dir = -to.normalized()
	elif m["k"] == D.BOAR:
		var angry: bool = m["mad"] > 0.0 or gap < info["aggro"]
		if angry and prey != 0 and p.distance_to(m["home"]) < 15.0:
			dir = to.normalized()
	elif prey != 0:
		dir = to.normalized()
		if players[prey]["torch"] > 0.0 and gap < 3.0:
			speed *= 0.5

	if m["scared"] > 0.0:
		m["p"] = w.slide(p, -to.normalized() * info["speed"] * 1.6 * dt, 0.35)
		return
	if dir != Vector2.ZERO and m["k"] != D.CRAB:
		m["left"] = to.x < 0.0
		if gap < 1.4:
			if m["cd"] <= 0.0:
				m["wind"] = 0.42
				m["target"] = prey
			return
	if dir == Vector2.ZERO:
		dir = _wander(m, dt)
		speed *= 0.4
	if m["k"] == D.STALKER:
		var fire: int = _near_fire(p, D.FIRE_RADIUS + 0.4)
		if fire != 0:
			var away: Vector2 = (p - structs[fire]["p"]).normalized()
			if p.distance_to(structs[fire]["p"]) < D.FIRE_RADIUS:
				dir = away
			else:
				dir = away.orthogonal() * 0.5
	if dir != Vector2.ZERO:
		if absf(dir.x) > 0.1:
			m["left"] = dir.x < 0.0
		m["p"] = w.slide(p, dir * speed * dt, 0.35)


func _wander(m: Dictionary, dt: float) -> Vector2:
	m["think"] = m["think"] - dt
	var p: Vector2 = m["p"]
	if m["think"] <= 0.0:
		m["think"] = rng.randf_range(2.0, 6.0)
		m["goal"] = m["home"] + Vector2(rng.randf_range(-5.0, 5.0), rng.randf_range(-5.0, 5.0))
	var to: Vector2 = m["goal"] - p
	if to.length() < 0.5:
		return Vector2.ZERO
	return to.normalized()


# ---------------------------------------------------------------- traps, weather, falling rock, the Warden

func _tick_traps() -> void:
	for sid: int in structs.keys():
		var s: Dictionary = structs[sid]
		if s["k"] != "trap" or s["work"] > 0 or s["v"] > 0.0:
			continue
		for mid: int in mobs:
			var m: Dictionary = mobs[mid]
			var reach: float = 2.0 if m["k"] == D.WARDEN else 0.95
			if m["k"] == D.CRAB or m["p"].distance_to(s["p"]) > reach:
				continue
			m["hp"] = m["hp"] - (56.0 if _paired(sid, "campfire") else 28.0)
			s["v"] = 2.5
			s["uses"] = s["uses"] - 1
			w.mob_hit.rpc(mid)
			break
		if s["uses"] <= 0:
			w.effect_all("poof", s["p"])
			_remove_struct(sid)


func _tick_events(dt: float) -> void:
	storm = maxf(storm - dt, 0.0)
	bombs = maxf(bombs - dt, 0.0)
	if clock >= _event_at and launch < 0.0:
		_event_at = (floorf(clock / D.DAY_LENGTH) + 1.0 + rng.randf_range(0.2, 0.45)) * D.DAY_LENGTH
		if _event_bag.is_empty():
			_event_bag = ["storm", "bombs", "crate"]
			_event_bag.shuffle()
		start_event("crate" if clock < D.DAY_LENGTH else str(_event_bag.pop_back()))
	if storm <= 0.0 and bombs <= 0.0:
		return
	_strike_in -= dt
	if _strike_in > 0.0:
		return
	_strike_in = 1.0 if bombs > 0.0 else 4.0
	for id: int in players:
		if not _standing(id):
			continue
		var off: Vector2 = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * (6.0 if bombs > 0.0 else 3.5)
		if bombs > 0.0:
			strike(players[id]["p"] + off, 1.9, 1.5, 24.0, "bomb")
		else:
			strike(players[id]["p"] + off, 1.7, 1.4, 22.0, "bolt")


func start_event(what: String) -> void:
	_strike_in = 3.0
	match what:
		"storm":
			storm = 48.0
			w.say_all("A storm! Rain fills the catchers, but watch for lightning.", 1)
			w.effect_all("thunder", w.island.camp_p)
		"bombs":
			bombs = 22.0
			w.say_all("The volcano spits rock! Dodge, then collect the obsidian.", 1)
			w.effect_all("rumble", w.island.VOLCANO)
		"crate":
			for i: int in range(300):
				var p: Vector2 = Vector2(rng.randf_range(-36.0, 36.0), rng.randf_range(-24.0, 34.0))
				if w.island.walkable(p) and w.island.height(p) > 1.2 and not w.blocked(p, 1.0) and p.distance_to(w.island.camp_p) > 14.0:
					_drop("crate", p)
					for k: int in range(2):
						_add_mob(D.BOAR, p + Vector2(1.6 - 3.2 * float(k), 0.6))
					w.say_all("A supply crate came down. It is on the map!", 0)
					w.effect_all("found", p)
					return


func strike(p: Vector2, radius: float, delay: float, damage: float, kind: String) -> void:
	strikes.append({"p": p, "r": radius, "t": delay, "damage": damage, "k": kind})
	w.strike_mark.rpc(p, radius, delay, kind)


func _tick_strikes(dt: float) -> void:
	for i: int in range(strikes.size() - 1, -1, -1):
		var k: Dictionary = strikes[i]
		k["t"] = k["t"] - dt
		if k["t"] > 0.0:
			continue
		strikes.remove_at(i)
		for id: int in players:
			if _standing(id) and players[id]["p"].distance_to(k["p"]) < k["r"]:
				hurt(id, k["damage"])
		if k["k"] == "slam":
			continue
		for mid: int in mobs.keys():
			if mobs[mid]["p"].distance_to(k["p"]) < k["r"]:
				mobs[mid]["hp"] = mobs[mid]["hp"] - 40.0
		if k["k"] == "bomb" and rng.randf() < 0.4 and w.island.walkable(k["p"]) and w.island.height(k["p"]) > 0.2:
			_drop("obsidian", k["p"])


func _wake_warden() -> void:
	var at: Vector2 = w.island.boat_p + Vector2(5, 0)
	for i: int in range(60):
		var a: float = rng.randf() * PI
		var p: Vector2 = w.island.boat_p + Vector2(cos(a), sin(a)) * rng.randf_range(4.0, 6.5)
		if w.island.walkable(p):
			at = p
			break
	boss = _next_mob
	_add_mob(D.WARDEN, at)
	mobs[boss]["hp"] = float(D.MOBS[D.WARDEN]["hp"]) * factor
	mobs[boss]["max"] = mobs[boss]["hp"]
	mobs[boss]["cd"] = 2.0
	w.say_all("The Tide Warden rises! Beat it to break free.", 1)
	w.effect_all("rumble", at)


func _tick_warden(m: Dictionary, dt: float) -> void:
	if m["wind"] > 0.0:
		m["wind"] = m["wind"] - dt
		return
	var prey: int = _nearest_player(m["p"], 80.0)
	if prey == 0:
		return
	var to: Vector2 = players[prey]["p"] - m["p"]
	if to.length() < 5.5 and m["cd"] <= 0.0:
		var hurt_much: bool = m["hp"] < m["max"] * 0.5
		m["wind"] = 1.0
		m["cd"] = 2.0 if hurt_much else 2.8
		strike(players[prey]["p"], 2.3, 0.95, D.MOBS[D.WARDEN]["damage"], "slam")
		if hurt_much:
			var side: Vector2 = to.normalized().orthogonal() * 3.6
			strike(players[prey]["p"] + side, 1.8, 1.25, D.MOBS[D.WARDEN]["damage"], "slam")
			strike(players[prey]["p"] - side, 1.8, 1.25, D.MOBS[D.WARDEN]["damage"], "slam")
		return
	if to.length() > 2.2:
		m["left"] = to.x < 0.0
		m["p"] = w.slide(m["p"], to.normalized() * float(D.MOBS[D.WARDEN]["speed"]) * dt, 0.8)


# ---------------------------------------------------------------- things to find

func _drop(kind: String, p: Vector2) -> void:
	loot[_next_loot] = {"k": kind, "p": p, "hits": D.DIG_HITS if kind == "chest" else 1}
	w.loot_add.rpc(_next_loot, kind, p)
	_next_loot += 1


func _bury_chests() -> void:
	var made: int = 0
	for i: int in range(2000):
		if made >= D.CHESTS:
			return
		var p: Vector2 = Vector2(rng.randf_range(-42.0, 42.0), rng.randf_range(-42.0, 42.0))
		if not _free_spot(p, {"low": 0.95, "high": 4.0}) or p.distance_to(w.island.camp_p) < 14.0:
			continue
		var apart: bool = true
		for id: int in loot:
			if loot[id]["p"].distance_to(p) < 16.0:
				apart = false
		if apart:
			_drop("chest", p)
			made += 1


func _open(id: int, lid: int) -> void:
	if not loot.has(lid) or players[id]["p"].distance_to(loot[lid]["p"]) > 3.2:
		return
	var l: Dictionary = loot[lid]
	l["hits"] = l["hits"] - 1
	if l["hits"] > 0:
		w.effect_all("hammer", l["p"])
		return
	loot.erase(lid)
	w.loot_del.rpc(lid)
	if l["k"] == "obsidian":
		_give(id, "obsidian", 1)
		w.effect_all("craft", l["p"])
	elif l["k"] == "crate":
		var kinds: Array = [["bandage", 2], ["torch", 3], ["rope", 5], ["cooked", 3], ["coconut", 3], ["obsidian", 2], ["wood", 12]]
		kinds.shuffle()
		var names: PackedStringArray = PackedStringArray()
		for i: int in range(3):
			_give(id, kinds[i][0], kinds[i][1])
			names.append("%d %s" % [kinds[i][1], str(D.ITEMS[kinds[i][0]]["name"]).to_lower()])
		w.say_all("%s opened the crate: %s." % [w.name_of(id), ", ".join(names)], 0)
		w.effect_all("found", l["p"])
	else:
		var unseen: Array = []
		for r: String in D.RELICS:
			if not relics.has(r):
				unseen.append(r)
		if unseen.is_empty():
			return
		var found: String = unseen[rng.randi() % unseen.size()]
		relics.append(found)
		if found == "idol":
			lives += 1
		w.say_all("%s! %s." % [D.RELICS[found]["name"], D.RELICS[found]["info"]], 0)
		w.effect_all("found", l["p"])
		w.send_quest()


# ---------------------------------------------------------------- getting hurt

func hurt(id: int, amount: float) -> void:
	var s: Dictionary = players[id]
	if s["safe"] > 0.0:
		return
	s["hp"] = s["hp"] - amount
	w.effect_all("hurt", s["p"])
	if s["hp"] <= 0.0:
		_knock_down(id)


func _knock_down(id: int) -> void:
	var s: Dictionary = players[id]
	if s["down"] or s["dead"]:
		return
	s["hp"] = 0.0
	s["down"] = true
	s["revive"] = 0
	s["bleed"] = D.BLEED_TIME
	w.say_all("%s is down! Help them up." % w.name_of(id), 1)


func _respawn_or_die(id: int) -> void:
	var s: Dictionary = players[id]
	if lives <= 0:
		s["dead"] = true
		w.say_all("%s is lost." % w.name_of(id), 1)
		return
	lives -= 1
	s["down"] = false
	s["hp"] = 60.0
	s["food"] = maxf(s["food"], 50.0)
	s["water"] = maxf(s["water"], 50.0)
	var inv: Dictionary = s["inv"]
	for item: String in inv.keys():
		if item != "axe" and item != "spear" and item != "blade":
			_take(id, item, int(inv[item] / 2.0))
	var at: Vector2 = w.island.camp_p
	for sid: int in structs:
		if structs[sid]["k"] == "shelter" and structs[sid]["work"] == 0:
			at = structs[sid]["p"] + Vector2(0, 2.0)
	if not w.island.walkable(at):
		at = w.island.camp_p
	s["p"] = at
	w.teleport.rpc_id(id, at)
	w.say_all("%s wakes up at camp. Lives left: %d" % [w.name_of(id), lives], 1)


# ---------------------------------------------------------------- what players do

func act(id: int, kind: String, what: Variant) -> void:
	if not _standing(id):
		return
	var s: Dictionary = players[id]
	if s["cd"] > 0.0:
		return
	s["cd"] = D.ACTION_COOLDOWN
	match kind:
		"res":
			if what is int:
				_gather(id, what)
		"struct":
			if what is int:
				_use_struct(id, what)
		"player":
			if what is int:
				_revive(id, what)
		"loot":
			if what is int:
				_open(id, what)
		"mark":
			if what is String:
				_search(id, what)
		"boat":
			_work_on_boat(id)
		"pond":
			if s["p"].distance_to(w.island.POND) < 6.0:
				s["water"] = minf(s["water"] + 22.0, 100.0)
				w.effect_all("drink", s["p"])


func _gather(id: int, i: int) -> void:
	if i < 0 or i >= res.size():
		return
	var r: Dictionary = res[i]
	if not r["alive"] or players[id]["p"].distance_to(r["p"]) > 3.2:
		return
	var info: Dictionary = D.RES[r["k"]]
	var amount: int = info["amount"]
	if _has(id, "axe") and (info["give"] == "wood" or info["give"] == "stone"):
		amount *= 2
	if _role(id) == "forager":
		amount += 1
	_give(id, info["give"], amount)
	r["hits"] = r["hits"] - 1
	w.res_hit.rpc(i)
	if r["hits"] <= 0:
		if info["last"] != "":
			_give(id, info["last"], info["last_amount"])
		r["alive"] = false
		r["regrow"] = info["regrow"] * rng.randf_range(0.8, 1.3)
		w.res_set.rpc(i, false)


func _use_struct(id: int, sid: int) -> void:
	if not structs.has(sid) or players[id]["p"].distance_to(structs[sid]["p"]) > 3.6:
		return
	var s: Dictionary = structs[sid]
	if s["work"] > 0:
		_hammer(id, sid)
		return
	if s["k"] == "campfire":
		if not _has(id, "wood"):
			w.say_to(id, "You need wood to feed the fire.", 1)
			return
		if s["v"] > D.FIRE_MAX - D.FIRE_PER_WOOD:
			w.say_to(id, "The fire is as big as it gets.", 0)
			return
		_take(id, "wood", 1)
		s["v"] = s["v"] + D.FIRE_PER_WOOD
		w.effect_all("fire", s["p"])
	elif s["k"] == "catcher":
		if s["v"] < 1.0:
			w.say_to(id, "Still empty. It fills slowly.", 1)
			return
		s["v"] = s["v"] - 1.0
		players[id]["water"] = minf(players[id]["water"] + 40.0, 100.0)
		if _paired(sid, "campfire"):
			players[id]["hp"] = minf(players[id]["hp"] + 18.0, _max_hp(id))
		w.effect_all("drink", s["p"])
	elif s["k"] == "garden":
		if s["v"] < 1.0:
			w.say_to(id, "Nothing is ripe yet.", 1)
			return
		_give(id, "berries", int(s["v"]) * 4)
		s["v"] = 0.0
		w.effect_all("eat", s["p"])
	elif s["k"] == "drum":
		if s["v"] > 0.0:
			w.say_to(id, "The drum skin needs %d more seconds." % ceili(s["v"]), 1)
			return
		s["v"] = D.DRUM_REST
		w.effect_all("drum", s["p"])
		for mid: int in mobs:
			if mobs[mid]["k"] != D.WARDEN and mobs[mid]["p"].distance_to(s["p"]) < 13.0:
				mobs[mid]["scared"] = 4.0
				mobs[mid]["wind"] = 0.0
		if _paired(sid, "campfire"):
			rage = 14.0
			w.say_all("War dance! The crew hits harder.", 0)
	_show_struct(sid)


func _revive(id: int, other: int) -> void:
	if not players.has(other) or not players[other]["down"] or players[other]["dead"]:
		return
	if players[id]["p"].distance_to(players[other]["p"]) > 3.2:
		return
	var o: Dictionary = players[other]
	o["revive"] = o["revive"] + 1
	w.effect_all("fire", o["p"])
	if o["revive"] >= D.REVIVE_HITS:
		o["down"] = false
		o["hp"] = 35.0
		o["food"] = maxf(o["food"], 20.0)
		o["water"] = maxf(o["water"], 20.0)
		w.say_all("%s is back on their feet." % w.name_of(other), 0)


func _search(id: int, mark: String) -> void:
	if not D.MARKS.has(mark):
		return
	var m: Dictionary = D.MARKS[mark]
	if parts.has(m["part"]) or players[id]["p"].distance_to(w.island.mark_p[mark]) > 5.0:
		return
	var ok: bool = false
	if mark == "plane":
		ok = _has(id, "axe")
	elif mark == "ruins":
		ok = players[id]["torch"] > 0.0
	elif mark == "lighthouse":
		ok = _take(id, "rope", 3)
	if not ok:
		w.say_to(id, m["need"] + ".", 1)
		return
	parts.append(m["part"])
	w.say_all("%s found the %s!" % [w.name_of(id), str(m["part_name"]).to_lower()], 0)
	w.effect_all("found", w.island.mark_p[mark])
	_check_stage()
	w.send_quest()


func _work_on_boat(id: int) -> void:
	if players[id]["p"].distance_to(w.island.boat_p) > 5.0:
		return
	if stage >= 3:
		if launch < 0.0:
			launch = D.LAUNCH_TIME
			late = 0.0
			_spawn_stalker = 3.0
			w.say_all("The tide is rising. Hold the beach until it lifts the boat!", 1)
			w.effect_all("rumble", w.island.boat_p)
			w.send_quest()
		return
	var need: Dictionary = D.stage_need(stage, factor)
	var gave: bool = false
	for item: String in need:
		var missing: int = need[item] - int(have.get(item, 0))
		var n: int = mini(missing, int(players[id]["inv"].get(item, 0)))
		if n > 0:
			_take(id, item, n)
			have[item] = int(have.get(item, 0)) + n
			gave = true
	if gave:
		w.effect_all("build", w.island.boat_p)
	else:
		w.say_to(id, "You carry nothing the boat needs right now.", 1)
	_check_stage()
	w.send_quest()


func _check_stage() -> void:
	while stage < 3:
		var need: Dictionary = D.stage_need(stage, factor)
		for item: String in need:
			if int(have.get(item, 0)) < need[item]:
				return
		for part: String in D.STAGES[stage]["parts"]:
			if not parts.has(part):
				return
		have.clear()
		stage += 1
		w.effect_all("found", w.island.boat_p)
		w.say_all("Done! Next: %s." % str(D.STAGES[stage]["name"]).to_lower(), 0)


func attack(id: int) -> void:
	if not _standing(id):
		return
	var s: Dictionary = players[id]
	if s["cd"] > 0.0:
		return
	s["cd"] = D.ACTION_COOLDOWN
	w.effect_all("swing", s["p"])
	var damage: float = 8.0
	if _has(id, "axe"):
		damage = 14.0
	if _has(id, "spear"):
		damage = 22.0
	if _has(id, "blade"):
		damage = 36.0
	if _role(id) == "hunter":
		damage *= 1.5
	if relics.has("fang"):
		damage *= 1.3
	if rage > 0.0:
		damage *= 1.5
	var best: int = 0
	var best_gap: float = 2.7 if _has(id, "spear") or _has(id, "blade") else 2.2
	for mid: int in mobs:
		var gap: float = s["p"].distance_to(mobs[mid]["p"])
		if mobs[mid]["k"] == D.WARDEN:
			gap -= 1.4
		if gap < best_gap:
			best_gap = gap
			best = mid
	if best == 0:
		return
	var m: Dictionary = mobs[best]
	m["hp"] = m["hp"] - damage
	m["mad"] = 8.0
	if m["k"] != D.WARDEN:
		m["p"] = w.slide(m["p"], (m["p"] - s["p"]).normalized() * 0.7, 0.35)
	w.mob_hit.rpc(best)
	if m["hp"] <= 0.0:
		_beat(best, id)


## A creature is beaten. "id" is who did it, 0 when a trap or falling rock did.
func _beat(mid: int, id: int) -> void:
	var m: Dictionary = mobs[mid]
	if id == 0:
		id = _nearest_player(m["p"], 12.0)
	var drops: Dictionary = D.MOBS[m["k"]]["drops"]
	if id != 0:
		for item: String in drops:
			_give(id, item, drops[item])
		if m["k"] == D.STALKER and red_night:
			_give(id, "obsidian", 1)
	if m["k"] == D.STALKER:
		beaten += 1
	w.effect_all("poof", m["p"])
	mobs.erase(mid)
	if m["k"] == D.WARDEN:
		boss_done = true
		boss = 0
		w.effect_all("found", m["p"])
		w.say_all("The Tide Warden sinks. The way out is open!", 0)


func dash(id: int) -> void:
	if _standing(id) and players[id]["dash"] <= 0.0:
		players[id]["safe"] = 0.35
		players[id]["dash"] = 0.4
		w.effect_all("dash", players[id]["p"])


func craft(id: int, what: String, at: Vector2) -> void:
	var r: Dictionary = D.recipe(what)
	if r.is_empty() or not _standing(id):
		return
	var s: Dictionary = players[id]
	if r.has("once") and _has(id, what):
		w.say_to(id, "You already have one.", 1)
		return
	var cost: Dictionary = D.price(what, w.role_of(id))
	for item: String in cost:
		if int(s["inv"].get(item, 0)) < cost[item]:
			w.say_to(id, "Not enough %s." % str(D.ITEMS[item]["name"]).to_lower(), 1)
			return
	if r.has("fire") and not _lit(s["p"], 4.0):
		w.say_to(id, "Stand next to a lit campfire.", 1)
		return
	if r.has("place"):
		if at.distance_to(s["p"]) > 4.0 or not w.room_for(what, at):
			w.say_to(id, "No room here. Face an open spot.", 1)
			return
	for item: String in cost:
		_take(id, item, cost[item])
	if r.has("place"):
		var sid: int = _next_struct
		_next_struct += 1
		structs[sid] = {"k": what, "p": at, "v": D.FIRE_START if what == "campfire" else 0.0, "shown": 0, "work": D.STRUCTS[what]["hits"], "uses": D.TRAP_USES}
		structs[sid]["shown"] = struct_look(sid)
		w.struct_add.rpc(sid, what, at, structs[sid]["shown"])
		w.effect_all("hammer", at)
	else:
		_give(id, what, 1)
		w.effect_all("craft", s["p"])


func use_item(id: int, item: String) -> void:
	if not _standing(id) or not _has(id, item):
		return
	var s: Dictionary = players[id]
	if item == "torch":
		_take(id, item, 1)
		s["torch"] = s["torch"] + D.TORCH_TIME * (2.0 if relics.has("lantern") else 1.0)
		w.effect_all("fire", s["p"])
		return
	var info: Dictionary = D.ITEMS[item]
	if not info.has("food"):
		return
	if item == "bandage" and s["hp"] >= _max_hp(id) - 1.0:
		w.say_to(id, "You are not hurt.", 0)
		return
	_take(id, item, 1)
	s["food"] = minf(s["food"] + info["food"], 100.0)
	s["water"] = minf(s["water"] + info["water"], 100.0)
	s["hp"] = clampf(s["hp"] + info["hp"], 1.0, _max_hp(id))
	w.effect_all("eat", s["p"])


func give_away(id: int, item: String) -> void:
	if not _standing(id) or not _has(id, item):
		return
	var best: int = 0
	var best_gap: float = 4.0
	for other: int in players:
		if other == id or players[other]["dead"]:
			continue
		var gap: float = players[other]["p"].distance_to(players[id]["p"])
		if gap < best_gap:
			best_gap = gap
			best = other
	if best == 0:
		w.say_to(id, "Nobody is close enough to give that to.", 1)
		return
	_take(id, item, 1)
	_give(best, item, 1)
	w.say_to(best, "%s gave you: %s" % [w.name_of(id), str(D.ITEMS[item]["name"]).to_lower()], 0)


# ---------------------------------------------------------------- small helpers

func _role(id: int) -> String:
	return D.ROLES[w.role_of(id)]["id"]


func _max_hp(id: int) -> float:
	return 100.0 + (30.0 if _role(id) == "hunter" else 0.0) + (20.0 if relics.has("sun") else 0.0)


func _standing(id: int) -> bool:
	return players.has(id) and not players[id]["down"] and not players[id]["dead"]


func _has(id: int, item: String) -> bool:
	return int(players[id]["inv"].get(item, 0)) > 0


func _give(id: int, item: String, n: int) -> void:
	var inv: Dictionary = players[id]["inv"]
	inv[item] = int(inv.get(item, 0)) + n
	w.send_inventory(id)


func _take(id: int, item: String, n: int) -> bool:
	var inv: Dictionary = players[id]["inv"]
	var left: int = int(inv.get(item, 0)) - n
	if left < 0:
		return false
	if left == 0:
		inv.erase(item)
	else:
		inv[item] = left
	w.send_inventory(id)
	return true


func _nearest_player(p: Vector2, reach: float) -> int:
	var best: int = 0
	var best_gap: float = reach
	for id: int in players:
		if not _standing(id):
			continue
		var gap: float = p.distance_to(players[id]["p"])
		if gap < best_gap:
			best_gap = gap
			best = id
	return best


func _near_struct(p: Vector2, kind: String, reach: float) -> int:
	for id: int in structs:
		if structs[id]["k"] == kind and structs[id]["work"] == 0 and p.distance_to(structs[id]["p"]) < reach:
			return id
	return 0


func _built_on(p: Vector2) -> bool:
	for id: int in structs:
		if p.distance_to(structs[id]["p"]) < 1.8:
			return true
	return false


func _near_fire(p: Vector2, reach: float) -> int:
	for id: int in structs:
		if structs[id]["k"] == "campfire" and structs[id]["work"] == 0 and structs[id]["v"] > 0.0 and p.distance_to(structs[id]["p"]) < reach:
			return id
	return 0


func _lit(p: Vector2, reach: float) -> bool:
	return _near_fire(p, reach) != 0


func _count(k: int) -> int:
	var n: int = 0
	for id: int in mobs:
		if mobs[id]["k"] == k:
			n += 1
	return n
