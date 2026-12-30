extends SceneTree
## Takes pictures of the important moments:  godot --path . -s res://tests/shots.gd

const D = preload("res://scripts/data.gd")


func _initialize() -> void:
	_run.call_deferred()


func _shot(title: String, wait: float) -> void:
	await create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/%s.png" % title)
	print("shot ", title)


func _go(w: Node, p: Vector2) -> void:
	w.sim.players[1]["p"] = p
	w.teleport(p)


func _run() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var w: Node = main.world
	await _shot("1_menu", 1.5)
	w.host()
	await _shot("2_lobby", 0.5)
	w.start_round()
	await _shot("3_start", 2.0)
	var s: Dictionary = w.sim.players[1]
	for item: String in D.ITEMS:
		s["inv"][item] = 24
	w.send_inventory(1)
	_go(w, Vector2(-8, 12))
	main.hud.toggle_craft()
	await _shot("4_craft", 2.0)
	main.hud.toggle_craft()
	var camp: Vector2 = Vector2(-3, 9)
	for t: int in range(6000):
		if w.island.height(camp) > 1.5 and w.room_for("shelter", camp) and w.room_for("shelter", camp + Vector2(3.4, -1)) and w.room_for("shelter", camp + Vector2(-3.2, -1)) and w.room_for("shelter", camp + Vector2(-3.2, 2.4)) and w.room_for("shelter", camp + Vector2(3.2, 2.6)):
			break
		camp = Vector2(randf_range(-30, 30), randf_range(-14, 30))
	var plan: Dictionary = {"campfire": Vector2.ZERO, "shelter": Vector2(3.4, -1), "catcher": Vector2(-3.2, -1), "garden": Vector2(-3.2, 2.4), "trap": Vector2(3.2, 2.6)}
	for k: String in plan:
		s["inv"]["wood"] = 24
		w.sim.players[1]["p"] = camp + plan[k] + Vector2(0, 1.5)
		w.sim.craft(1, k, camp + plan[k])
		var sid: int = w.sim.structs.keys()[-1]
		if k != "trap":
			w.sim.structs[sid]["work"] = 1
			w.sim._hammer(1, sid)
		if k == "garden" or k == "catcher":
			w.sim.structs[sid]["v"] = 2.0
	_go(w, camp + Vector2(0.3, 2.2))
	await _shot("4_camp", 2.0)
	for item: String in D.ITEMS:
		s["inv"][item] = 24
	w.send_inventory(1)
	w._facing = Vector2(0, 1)
	w.craft("drum")
	await _shot("4_preview", 0.6)
	w.placing = ""
	w.sim.start_event("storm")
	await _shot("4_storm", 3.4)
	w.sim.storm = 0.0
	w.sim.start_event("bombs")
	await _shot("4_bombs", 5.0)
	w.sim.bombs = 0.0
	w.sim.players[1]["hp"] = 100.0
	w.sim.clock = D.DAY_LENGTH * 0.66
	await _shot("5_evening", 2.0)
	w.sim.clock = D.DAY_LENGTH * 0.8
	w.sim._add_mob(D.STALKER, camp + Vector2(-5.8, 3))
	w.sim._add_mob(D.STALKER, camp + Vector2(5.8, 3))
	await _shot("6_night", 1.5)
	w.sim.red_night = true
	await _shot("6_red", 3.0)
	_go(w, w.island.boat_p + Vector2(-1, -4))
	await _shot("6_tide", 2.0)
	w.sim.red_night = false
	for mid: int in w.sim.mobs.keys():
		w.sim.mobs.erase(mid)
	for lid: int in w.sim.loot:
		if w.sim.loot[lid]["k"] == "chest":
			_go(w, w.sim.loot[lid]["p"] + Vector2(1.6, 0.4))
			break
	w.sim.clock = D.DAY_LENGTH * 1.2
	await _shot("6_xmark", 2.0)
	for m: String in D.MARKS:
		_go(w, w.island.mark_p[m] + Vector2(1.5, 3.4))
		await _shot("7_" + m, 2.0)
	_go(w, Vector2(-14, 9))
	await _shot("8_pond", 2.0)
	_go(w, Vector2(3, -16))
	await _shot("8_volcano", 2.0)
	w.sim.stage = 3
	w.send_quest()
	_go(w, w.island.boat_p + Vector2(-1, -3))
	await _shot("9_boat", 2.0)
	w.sim.players[1]["hp"] = 100.0
	w.sim.launch = D.LAUNCH_TIME - 9.5
	await _shot("9_warden", 4.0)
	w.finish(true, "The boat rides the last tide out to open sea.")
	await _shot("9_end", 1.5)
	quit()
