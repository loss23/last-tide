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
	_check(s["inv"].get("wood", 0) == 5 and not sim.res[i]["alive"], "a tree gives wood and falls")

	for item: String in D.ITEMS:
		s["inv"][item] = 60
	s["inv"].erase("axe")
	s["inv"].erase("spear")
	for r: Dictionary in D.RECIPES:
		if r.has("fire"):
			continue
		var before: int = sim.structs.size() + int(s["inv"].get(r["id"], 0))
		var at: Vector2 = s["p"]
		for t: int in range(4000):
			at = Vector2(randf_range(-40, 40), randf_range(-20, 40))
			if w.island.walkable(at) and w.island.height(at) > 0.5 and not w.blocked(at, 1.4):
				break
		s["p"] = at + Vector2(0, 2)
		sim.craft(1, r["id"], at)
		_check(sim.structs.size() + int(s["inv"].get(r["id"], 0)) > before, "craft " + str(r["id"]))
		if r["id"] == "campfire":
			sim.craft(1, "cooked", at)
			_check(s["inv"]["cooked"] == 61, "cook at the fire")
	sim.use_item(1, "torch")
	_check(s["torch"] > 0.0, "light a torch")

	for m: String in D.MARKS:
		s["p"] = D.MARKS[m]["p"] + Vector2(0, 3)
		s["cd"] = 0.0
		sim.act(1, "mark", m)
		_check(sim.parts.has(D.MARKS[m]["part"]), "search " + m)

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
	sim.launch = 0.05
	w._me = w.island.boat_p + Vector2(0, -3)
	await _frames(40)
	_check(_win and w.phase == "over", "the crew escapes")
	w.start_round()
	await _frames(20)
	_check(w.phase == "play", "a second round starts")
	print("RESULT failed=%d" % _failed)
	quit(1 if _failed > 0 else 0)
