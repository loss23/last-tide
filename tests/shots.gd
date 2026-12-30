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
	for t: int in range(400):
		if w.island.walkable(camp) and not w.blocked(camp, 1.4) and not w.blocked(camp + Vector2(3, -1), 1.4) and not w.blocked(camp + Vector2(-3, -1), 1.4):
			break
		camp = Vector2(randf_range(-20, 20), randf_range(9, 26))
	_go(w, camp + Vector2(0, 1.8))
	w.sim.craft(1, "campfire", camp)
	w.sim.craft(1, "shelter", camp + Vector2(3, -1))
	w.sim.craft(1, "catcher", camp + Vector2(-3, -1))
	w.sim.use_item(1, "torch")
	w.sim.clock = D.DAY_LENGTH * 0.66
	await _shot("5_evening", 2.0)
	w.sim.clock = D.DAY_LENGTH * 0.8
	w.sim._add_mob(D.STALKER, camp + Vector2(-5.8, 3))
	w.sim._add_mob(D.STALKER, camp + Vector2(5.8, 3))
	await _shot("6_night", 1.5)
	w.sim.clock = D.DAY_LENGTH * 1.2
	for m: String in D.MARKS:
		_go(w, D.MARKS[m]["p"] + Vector2(1.5, 3.4))
		await _shot("7_" + m, 2.0)
	_go(w, Vector2(-14, 9))
	await _shot("8_pond", 2.0)
	_go(w, Vector2(3, -16))
	await _shot("8_volcano", 2.0)
	w.sim.stage = 3
	w.send_quest()
	_go(w, w.island.boat_p + Vector2(-1, -3))
	await _shot("9_boat", 2.0)
	w.finish(true, "The boat rides the last tide out to open sea.")
	await _shot("9_end", 1.5)
	quit()
