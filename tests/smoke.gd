extends SceneTree
## Plays one whole round through the rules, without a window:
##   godot --headless --path . -s res://tests/smoke.gd

const D = preload("res://scripts/data.gd")

var _failed: int = 0
var _win: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("PASS  " if ok else "FAIL  ", what)
	if not ok:
		_failed += 1


func _frames(n: int) -> void:
	for i: int in range(n):
		await process_frame


func _run() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(3)
	var w: Node = main.world
	w.ended.connect(func(win: bool, _why: String, _days: float) -> void: _win = win)
	w.my_role = 0
	w.play_solo()
	await _frames(20)
	var sim: RefCounted = w.sim
	var s: Dictionary = sim.players[1]
	_check(w.phase == "play", "round starts")
	_check(sim.res.size() > 200, "island is planted: %d" % sim.res.size())
	_check(w.actors.has(1), "the player is on the island")

	var i: int = 0
	while sim.res[i]["k"] != 1:
		i += 1
	s["p"] = sim.res[i]["p"] + Vector2(1, 0)
	for hit: int in range(5):
		s["cd"] = 0.0
		sim.act(1, "res", i)
	_check(s["inv"].get("wood", 0) == 10 and not sim.res[i]["alive"], "a tree gives wood and falls, a forager gets extra")

	for item: String in D.ITEMS:
		s["inv"][item] = 60
	s["inv"].erase("axe")
	s["inv"].erase("spear")
	s["inv"].erase("blade")
	for r: Dictionary in D.RECIPES:
		if r.has("fire"):
			continue
		var before: int = sim.structs.size() + int(s["inv"].get(r["id"], 0))
		var at: Vector2 = s["p"]
		for t: int in range(4000):
			at = Vector2(randf_range(-40, 40), randf_range(-20, 40))
			if w.island.walkable(at) and w.island.height(at) > 1.5 and not w.blocked(at, 1.4):
				break
		s["p"] = at + Vector2(0, 2)
		sim.craft(1, r["id"], at)
		_check(sim.structs.size() + int(s["inv"].get(r["id"], 0)) > before, "craft " + str(r["id"]))
		if r.has("place"):
			var sid: int = sim.structs.keys()[-1]
			var hits: int = 0
			while sim.structs[sid]["work"] > 0 and hits < 20:
				s["cd"] = 0.0
				sim.act(1, "struct", sid)
				hits += 1
			_check(hits == D.STRUCTS[r["id"]]["hits"], "hammer up " + str(r["id"]))
		if r["id"] == "campfire":
			sim.craft(1, "cooked", at)
			_check(s["inv"]["cooked"] == 61, "cook at the fire")
	sim.use_item(1, "torch")
	_check(s["torch"] > 0.0, "light a torch")

	for m: String in D.MARKS:
		s["p"] = w.island.mark_p[m] + Vector2(0, 3)
		s["cd"] = 0.0
		sim.act(1, "mark", m)
		_check(sim.parts.has(D.MARKS[m]["part"]), "search " + m)

	await _new_things(w, sim, s)

	sim.clock = D.DAY_LENGTH * 0.8
	s["hp"] = 100.0
	await _frames(30)
	sim._add_mob(D.STALKER, s["p"] + Vector2(1, 0))
	var count: int = sim.mobs.size()
	for hit: int in range(4):
		s["cd"] = 0.0
		sim.attack(1)
		sim.mobs[sim.mobs.keys()[-1]]["p"] = s["p"] + Vector2(1, 0)
	_check(sim.mobs.size() < count, "a stalker can be beaten")
	s["safe"] = 0.0
	sim.hurt(1, 500.0)
	_check(s["down"], "knocked down")
	sim._respawn_or_die(1)
	_check(not s["down"] and sim.lives == D.TEAM_LIVES - 1, "wakes at camp")

	for step: int in range(4):
		for item: String in D.ITEMS:
			s["inv"][item] = 60
		s["p"] = w.island.boat_p + Vector2(0, -3)
		s["hp"] = 100.0
		s["cd"] = 0.0
		sim.act(1, "boat", 0)
	_check(sim.stage == 3 and sim.launch > 0.0, "boat built and launching")
	sim.launch = D.LAUNCH_TIME - 11.0
	await create_timer(0.4).timeout
	_check(sim.boss != 0 and w.boss_hp > 0.0, "the Tide Warden rises")
	s["inv"]["blade"] = 1
	sim.launch = 0.05
	await _frames(10)
	_check(w.phase == "play", "nobody leaves while it stands")
	var blows: int = 0
	while sim.boss != 0 and blows < 60:
		s["p"] = sim.mobs[sim.boss]["p"] + Vector2(0, -1)
		s["cd"] = 0.0
		sim.attack(1)
		blows += 1
	_check(sim.boss_done, "the Warden falls after %d blows" % blows)
	s["down"] = false
	s["hp"] = 100.0
	s["p"] = w.island.boat_p + Vector2(0, -3)
	w._me = w.island.boat_p + Vector2(0, -3)
	await _frames(40)
	_check(_win and w.phase == "over", "the crew escapes")
	w.start_round()
	await _frames(20)
	_check(w.phase == "play", "a second round starts")
	print("RESULT failed=%d" % _failed)
	quit(1 if _failed > 0 else 0)


func _finished(sim: RefCounted, kind: String, at: Vector2) -> int:
	sim.craft(1, kind, at)
	var id: int = sim.structs.keys()[-1]
	sim.structs[id]["work"] = 1
	sim.structs[id]["p"] = at
	sim._hammer(1, id)
	return id


func _new_things(w: Node, sim: RefCounted, s: Dictionary) -> void:
	for item: String in D.ITEMS:
		s["inv"][item] = 200
	for id: int in sim.structs.keys():
		sim._remove_struct(id)
	var at: Vector2 = Vector2.ZERO
	for t: int in range(5000):
		at = Vector2(randf_range(-30, 30), randf_range(-14, 28))
		if w.room_for("shelter", at) and w.room_for("shelter", at + Vector2(3.5, 0)) and w.room_for("shelter", at + Vector2(-3.5, 0)) and w.island.height(at) > 1.6:
			break
	s["p"] = at + Vector2(0, 1.5)
	var fire: int = _finished(sim, "campfire", at)
	var drum: int = _finished(sim, "drum", at + Vector2(3.5, 0))
	var trap: int = _finished(sim, "trap", at + Vector2(-3.5, 0))
	_check(sim.structs.size() == 3, "three buildings stand")
	_check(sim._paired(drum, "campfire") and sim._paired(trap, "campfire"), "fire, drum and trap are lashed together")
	_check(w._links.get_child_count() > 0, "the ropes are drawn")
	s["cd"] = 0.0
	s["p"] = at + Vector2(3.5, 1.5)
	sim.act(1, "struct", drum)
	_check(sim.rage > 0.0, "war dance")
	sim._add_mob(D.BOAR, at + Vector2(-3.5, 0))
	var boar: int = sim.mobs.keys()[-1]
	sim._tick_traps()
	_check(sim.mobs[boar]["hp"] < 10.0, "fire spikes do double damage")
	sim.mobs.erase(boar)
	_check(D.price("shelter", 1)["wood"] == 6, "a builder pays half")
	w.crew[2] = {"name": "Helper", "color": 1, "role": 0}
	sim.add_player(2)
	sim.structs[fire]["work"] = 9
	sim._hammer(1, fire)
	sim._hammer(2, fire)
	_check(sim.structs[fire]["work"] == 6, "two hammers together count double")
	sim.structs[fire]["work"] = 0
	sim.players.erase(2)
	w.crew.erase(2)
	w.craft("shelter")
	_check(w.placing == "shelter", "the preview opens")
	await _frames(3)
	w.placing = ""

	var low: Vector2 = Vector2.ZERO
	for t: int in range(20000):
		low = Vector2(randf_range(-55, 55), randf_range(-20, 55))
		if w.room_for("campfire", low) and w.island.height(low) < 0.45:
			break
	s["p"] = low
	sim.craft(1, "campfire", low)
	var n: int = sim.structs.size()
	sim.clock = D.DAY_LENGTH * 0.84
	sim._tick_structs(0.1)
	_check(n == 4 and sim.structs.size() == 3, "the night tide takes a fire on the beach")
	sim.clock = D.DAY_LENGTH * 0.3
	sim._was_night = false

	for what: String in ["storm", "bombs", "crate"]:
		sim.start_event(what)
	_check(sim.storm > 0.0 and sim.bombs > 0.0, "storm and falling rock begin")
	s["p"] = at
	s["hp"] = 100.0
	s["safe"] = 0.0
	sim.strike(at, 2.0, 0.05, 20.0, "bomb")
	sim._tick_strikes(0.1)
	_check(s["hp"] == 80.0, "a rock hurts")
	sim.dash(1)
	sim.strike(at, 2.0, 0.05, 20.0, "bolt")
	sim._tick_strikes(0.1)
	_check(s["hp"] == 80.0, "a dodge avoids it")
	sim.storm = 0.0
	sim.bombs = 0.0
	var crates: int = 0
	for id: int in sim.loot.keys():
		if not sim.loot.has(id):
			continue
		s["p"] = sim.loot[id]["p"]
		if sim.loot[id]["k"] == "crate":
			crates += 1
		for hit: int in range(D.DIG_HITS):
			if sim.loot.has(id):
				s["cd"] = 0.0
				sim.act(1, "loot", id)
	_check(crates == 1 and sim.loot.is_empty(), "the crate opens")
	_check(sim.relics.size() == D.CHESTS, "%d relics dug up" % sim.relics.size())
	sim.relics.erase("fang")
	sim.lives = D.TEAM_LIVES
	sim.mobs.clear()
	await _frames(3)
