extends Node3D
## The shared world: connections, messages between players, and everything you see.
## The host runs sim.gd. Each player moves their own figure; the host decides all the rest.

signal session_changed            # connected, crew list or phase changed
signal quest_changed
signal inventory_changed
signal toast(text: String, tone: int)
signal ended(win: bool, reason: String, days: float)
signal closed(reason: String)

const D = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")
const Island = preload("res://scripts/island.gd")
const Actor = preload("res://scripts/actor.gd")
const Sim = preload("res://scripts/sim.gd")
const Sfx = preload("res://scripts/sfx.gd")

const CELL: float = 4.0

# --- the session
var phase: String = "menu"        # menu, connecting, lobby, play, over
var crew: Dictionary = {}         # peer id -> {"name": String, "color": int}
var my_name: String = "Castaway"
var my_color: int = 0
var sim: RefCounted

# --- what this player knows
var island: Node3D
var clock: float = 60.0
var lives: int = 0
var launch: float = -1.0
var quest: Dictionary = {"stage": 0, "need": {}, "have": {}, "parts": []}
var inventory: Dictionary = {}
var stats: Dictionary = {"hp": 100.0, "food": 100.0, "water": 100.0, "torch": 0.0}
var target: Dictionary = {}       # what E would do right now
var typing: bool = false          # the chat line is open
var actors: Dictionary = {}       # peer id -> Actor

var _mob_views: Dictionary = {}
var _res: Array[Dictionary] = []  # {k, p, alive, node}
var _grid: Dictionary = {}        # cell -> list of indexes into _res
var _structs: Dictionary = {}     # id -> {k, p, look, node}
var _marks: Dictionary = {}
var _boat: Sprite3D
var _stuff: Node3D                # parent of everything that belongs to one round
var _loaded: bool = false
var _faded: Array[int] = []

var _me: Vector2 = Vector2.ZERO
var _facing: Vector2 = Vector2.DOWN
var _left: bool = false
var _send: float = 0.0
var _snap: float = 0.0
var _slow: float = 0.0
var _hold: float = 0.0
var _shake: float = 0.0

var _camera: Camera3D
var _look: Vector3 = Vector3.ZERO
var _sun: DirectionalLight3D
var _env: Environment
var _sfx: Node


func _ready() -> void:
	_sfx = Sfx.new()
	add_child(_sfx)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-52, -24, 0)
	add_child(_sun)
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color("1d6f96")
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var holder: WorldEnvironment = WorldEnvironment.new()
	holder.environment = _env
	add_child(holder)
	_camera = Camera3D.new()
	_camera.fov = 36.0
	_camera.far = 260.0
	add_child(_camera)
	_camera.make_current()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)
	_show_menu_island()


# ================================================================ connecting

func play_solo() -> void:
	_reset_session()
	crew[1] = {"name": my_name, "color": my_color}
	start_round()


## Returns "" when the game is open, otherwise what went wrong.
func host() -> String:
	_reset_session()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: int = peer.create_server(D.PORT, D.MAX_PLAYERS - 1)
	if err != OK:
		return "Port %d is busy. Is another game already hosting?" % D.PORT
	multiplayer.multiplayer_peer = peer
	crew[1] = {"name": my_name, "color": my_color}
	phase = "lobby"
	session_changed.emit()
	return ""


func join(address: String) -> String:
	_reset_session()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: int = peer.create_client(address, D.PORT)
	if err != OK:
		return "That address does not work."
	multiplayer.multiplayer_peer = peer
	phase = "connecting"
	session_changed.emit()
	return ""


func leave(reason: String = "") -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	_reset_session()
	_show_menu_island()
	session_changed.emit()
	closed.emit(reason)


func is_host() -> bool:
	return multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id()


func name_of(id: int) -> String:
	if crew.has(id):
		return crew[id]["name"]
	return "Someone"


func _reset_session() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	crew = {}
	sim = null
	phase = "menu"
	_loaded = false


func _on_peer_connected(_id: int) -> void:
	pass    # the newcomer says hello first


func _on_connected() -> void:
	hello.rpc_id(1, my_name, my_color)


func _on_connection_failed() -> void:
	leave("Could not reach that host.")


func _on_server_gone() -> void:
	leave("The host left the game.")


func _on_peer_disconnected(id: int) -> void:
	if not is_host() or not crew.has(id):
		return
	say_all("%s left." % name_of(id), 1)
	crew.erase(id)
	if sim != null:
		sim.remove_player(id)
	crew_list.rpc(crew)


## Who sent the message being handled. Calls the host makes to itself count as player 1.
func _sender() -> int:
	var id: int = multiplayer.get_remote_sender_id()
	return id if id != 0 else 1


@rpc("any_peer", "call_remote", "reliable")
func hello(title: String, color: int) -> void:
	if not is_host():
		return
	var id: int = _sender()
	var used: Array = []
	for other: int in crew:
		if other != id:
			used.append(crew[other]["color"])
	var pick: int = posmod(color, D.COLORS.size())
	while used.has(pick) and used.size() < D.COLORS.size():
		pick = (pick + 1) % D.COLORS.size()
	var clean: String = title.strip_edges().left(14)
	crew[id] = {"name": clean if clean != "" else "Castaway", "color": pick}
	crew_list.rpc(crew)
	say_all("%s joined." % name_of(id), 0)
	if phase == "play" and sim != null:
		sim.add_player(id)
		_send_welcome(id)


@rpc("authority", "call_local", "reliable")
func crew_list(list: Dictionary) -> void:
	crew = list.duplicate(true)
	if phase == "connecting":
		phase = "lobby"
	for id: int in actors.keys():
		if not crew.has(id):
			actors[id].queue_free()
			actors.erase(id)
	session_changed.emit()


# ================================================================ a round

## Host only: a new island with everybody who is connected.
func start_round() -> void:
	if not is_host():
		return
	sim = Sim.new()
	sim.w = self
	_loaded = false
	var new_seed: int = randi() % 1000000
	_load_island(new_seed)
	phase = "play"
	sim.new_game(crew.keys())
	for id: int in crew:
		_send_welcome(id)


func _send_welcome(id: int) -> void:
	var kinds: PackedByteArray = PackedByteArray()
	var spots: PackedVector2Array = PackedVector2Array()
	var alive: PackedByteArray = PackedByteArray()
	for r: Dictionary in sim.res:
		kinds.append(r["k"])
		spots.append(r["p"])
		alive.append(1 if r["alive"] else 0)
	var built: Array = []
	for sid: int in sim.structs:
		var s: Dictionary = sim.structs[sid]
		built.append([sid, s["k"], s["p"], s["shown"]])
	if id == my_id():
		_begin(island.seed_value, kinds, spots, alive, built, sim.players[id]["p"])
	else:
		welcome.rpc_id(id, island.seed_value, kinds, spots, alive, built, sim.players[id]["p"])
	send_quest()
	send_inventory(id)


@rpc("authority", "call_remote", "reliable")
func welcome(new_seed: int, kinds: PackedByteArray, spots: PackedVector2Array, alive: PackedByteArray, built: Array, start: Vector2) -> void:
	_begin(new_seed, kinds, spots, alive, built, start)


func _begin(new_seed: int, kinds: PackedByteArray, spots: PackedVector2Array, alive: PackedByteArray, built: Array, start: Vector2) -> void:
	_load_island(new_seed)
	for i: int in range(kinds.size()):
		_add_res(kinds[i], spots[i], alive[i] == 1)
	for b: Array in built:
		_add_struct(b[0], b[1], b[2], b[3])
	inventory = {}
	launch = -1.0
	_me = start
	_look = island.ground(start)
	_loaded = true
	phase = "play"
	session_changed.emit()
	inventory_changed.emit()


func _show_menu_island() -> void:
	_load_island(7)
	clock = D.DAY_LENGTH * 0.2
	launch = -1.0
	var k: int = 0
	for i: int in range(150):
		var p: Vector2 = Vector2(randf_range(-26.0, 30.0), randf_range(8.0, 44.0))
		var h: float = island.height(p)
		if h > 1.0 and p.distance_to(island.camp_p) > 7.0 and p.distance_to(island.POND) > 6.0:
			k = 0 if h < 1.7 else [1, 1, 2, 3, 4][i % 5]
			_add_res(k, p, true)


func _load_island(new_seed: int) -> void:
	if _stuff != null:
		_stuff.queue_free()
	_stuff = Node3D.new()
	add_child(_stuff)
	actors = {}
	_mob_views = {}
	_res.clear()
	_grid = {}
	_structs = {}
	_marks = {}
	_faded.clear()
	if island == null or island.seed_value != new_seed:
		if island != null:
			island.queue_free()
		island = Island.new()
		add_child(island)
		island.build(new_seed)
	for m: String in D.MARKS:
		var info: Dictionary = D.MARKS[m]
		var node: Sprite3D = Art.stand(m, info["size"])
		node.position = island.ground(info["p"]) - Vector3(0, 0.15, 0)
		_stuff.add_child(node)
		_marks[m] = node
	_boat = Art.stand("boat_0", 3.6)
	_boat.position = island.ground(island.boat_p) - Vector3(0, 0.2, 0)
	_stuff.add_child(_boat)
	_plant_tufts()


## Loose grass, only for looks: one MultiMesh, so it costs almost nothing.
func _plant_tufts() -> void:
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = island.seed_value
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.6, 0.4)
	quad.center_offset = Vector3(0, 0.2, 0)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = Art.tex("tuft")
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	quad.material = mat
	var spots: Array[Vector2] = []
	for i: int in range(1500):
		var p: Vector2 = Vector2(dice.randf_range(-48.0, 48.0), dice.randf_range(-48.0, 48.0))
		if island.height(p) > 1.5 and p.distance_to(island.POND) > 5.0 and p.distance_to(island.VOLCANO) > 14.0:
			spots.append(p)
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = quad
	many.instance_count = spots.size()
	for i: int in range(spots.size()):
		var size: float = dice.randf_range(0.7, 1.3)
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size, size, size)), island.ground(spots[i])))
		many.set_instance_color(i, Color("6fbf4b").lerp(Color("b4e06a"), dice.randf()))
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = many
	_stuff.add_child(node)


# ================================================================ messages: player to host

@rpc("any_peer", "call_remote", "unreliable_ordered")
func move(p: Vector2, left: bool) -> void:
	_move(_sender(), p, left)


func _move(id: int, p: Vector2, left: bool) -> void:
	if sim == null or not sim.players.has(id) or not p.is_finite():
		return
	var s: Dictionary = sim.players[id]
	if s["down"] or s["dead"]:
		return
	s["left"] = left
	# A figure may only be somewhere it could have walked to. Too far off: call it back.
	if s["p"].distance_to(p) >= 8.0:
		teleport.rpc_id(id, s["p"])
	elif island.walkable(p):
		s["p"] = p


@rpc("any_peer", "call_local", "reliable")
func ask(what: String, a: Variant, b: Variant) -> void:
	if not is_host() or sim == null or phase != "play":
		return
	var id: int = _sender()
	match what:
		"attack":
			sim.attack(id)
			_show_swing.rpc(id)
		"act":
			if a is String:
				sim.act(id, a, b)
				_show_swing.rpc(id)
		"craft":
			if a is String and b is Vector2:
				sim.craft(id, a, b)
		"use":
			if a is String and D.ITEMS.has(a):
				sim.use_item(id, a)
		"give":
			if a is String and D.ITEMS.has(a):
				sim.give_away(id, a)


@rpc("any_peer", "call_local", "reliable")
func chat(text: String) -> void:
	if is_host():
		var line: String = text.strip_edges().left(90)
		if line != "":
			say_all("%s: %s" % [name_of(_sender()), line], 2)


# ================================================================ messages: host to players

func say_all(text: String, tone: int) -> void:
	_say.rpc(text, tone)


func say_to(id: int, text: String, tone: int) -> void:
	_say.rpc_id(id, text, tone)


@rpc("authority", "call_local", "reliable")
func _say(text: String, tone: int) -> void:
	toast.emit(text, tone)


func effect_all(kind: String, p: Vector2) -> void:
	_effect.rpc(kind, p)


@rpc("authority", "call_local", "unreliable")
func _effect(kind: String, p: Vector2) -> void:
	if not _loaded:
		return
	var gap: float = p.distance_to(_me)
	if kind == "rumble":
		_shake = 1.6
		gap = 0.0
	if gap < 24.0:
		_sfx.play(kind, -gap * 0.7)
	if kind == "hurt" and gap < 1.5:
		_shake = maxf(_shake, 0.3)
	match kind:
		"poof":
			_burst(p, Color("5b4a9c"), 14)
		"build":
			_burst(p, Color("e6d3a8"), 14)
		"found":
			_burst(p, Color("ffe05c"), 26)
		"hurt":
			_burst(p, Color("f0476a"), 8)


@rpc("authority", "call_local", "reliable")
func _show_swing(id: int) -> void:
	if actors.has(id):
		actors[id].swing()


@rpc("authority", "call_local", "reliable")
func teleport(p: Vector2) -> void:
	_me = p


@rpc("authority", "call_local", "reliable")
func res_set(i: int, alive: bool) -> void:
	if _loaded and i < _res.size():
		_res[i]["alive"] = alive
		_dress_res(i)


@rpc("authority", "call_local", "unreliable")
func res_hit(i: int) -> void:
	if not _loaded or i >= _res.size():
		return
	var r: Dictionary = _res[i]
	if r["p"].distance_to(_me) < 20.0:
		_sfx.play("chop", -r["p"].distance_to(_me) * 0.7)
	var node: Sprite3D = r["node"]
	var tw: Tween = node.create_tween()
	tw.tween_property(node, "rotation:z", 0.09, 0.05)
	tw.tween_property(node, "rotation:z", -0.06, 0.08)
	tw.tween_property(node, "rotation:z", 0.0, 0.10)
	_burst(r["p"], Color("a4aec2") if r["k"] == 2 else Color("8fd05a"), 7)


@rpc("authority", "call_local", "reliable")
func struct_add(sid: int, kind: String, p: Vector2, look: int) -> void:
	if _loaded:
		_add_struct(sid, kind, p, look)


@rpc("authority", "call_local", "reliable")
func struct_set(sid: int, look: int) -> void:
	if _loaded and _structs.has(sid):
		_structs[sid]["look"] = look
		_dress_struct(sid)


@rpc("authority", "call_local", "unreliable")
func mob_hit(mid: int) -> void:
	if _mob_views.has(mid):
		_mob_views[mid].flash()
		_sfx.play("chop", -4.0)


func send_quest() -> void:
	var need: Dictionary = D.stage_need(sim.stage, sim.factor)
	_quest.rpc({"stage": sim.stage, "need": need, "have": sim.have, "parts": sim.parts})


@rpc("authority", "call_local", "reliable")
func _quest(q: Dictionary) -> void:
	quest = q.duplicate(true)
	if _loaded:
		Art.put(_boat, "boat_%d" % clampi(quest["stage"], 0, 3), 3.6)
	quest_changed.emit()


func send_inventory(id: int) -> void:
	_inventory.rpc_id(id, sim.players[id]["inv"])


@rpc("authority", "call_local", "reliable")
func _inventory(inv: Dictionary) -> void:
	inventory = inv.duplicate()
	inventory_changed.emit()


@rpc("authority", "call_local", "unreliable_ordered")
func _stats(hp: float, food: float, water: float, torch: float) -> void:
	stats = {"hp": hp, "food": food, "water": water, "torch": torch}


## Host only. The first call wins.
func finish(win: bool, reason: String) -> void:
	if phase == "play":
		phase = "over"
		_finish.rpc(win, reason, clock / D.DAY_LENGTH)


@rpc("authority", "call_local", "reliable")
func _finish(win: bool, reason: String, days: float) -> void:
	phase = "over"
	target = {}
	_sfx.play("win" if win else "lose", 4.0)
	if not win:
		_shake = 1.5
	elif _boat != null:
		var tw: Tween = _boat.create_tween()
		tw.tween_property(_boat, "position", _boat.position + Vector3(0, 0, 22), 9.0).set_ease(Tween.EASE_IN)
		for id: int in actors:
			actors[id].visible = false
			actors[id].set_process(false)
	ended.emit(win, reason, days)


func _send_snapshot() -> void:
	var ids: PackedInt32Array = PackedInt32Array()
	var ps: PackedFloat32Array = PackedFloat32Array()
	for id: int in sim.players:
		var s: Dictionary = sim.players[id]
		var f: int = 0
		if s.get("left", false):
			f |= Actor.FLIP
		if s["down"]:
			f |= Actor.DOWN
		if s["dead"]:
			f |= Actor.DEAD
		if s["torch"] > 0.0 and not s["down"]:
			f |= Actor.TORCH
		if s["inv"].has("axe"):
			f |= Actor.AXE
		if s["inv"].has("spear"):
			f |= Actor.SPEAR
		ids.append(id)
		ps.append_array(PackedFloat32Array([s["p"].x, s["p"].y, float(f), s["hp"]]))
	var ms: PackedFloat32Array = PackedFloat32Array()
	for mid: int in sim.mobs:
		var m: Dictionary = sim.mobs[mid]
		var state: float = (1.0 if m["left"] else 0.0) + (2.0 if m["wind"] > 0.0 else 0.0)
		ms.append_array(PackedFloat32Array([float(mid), float(m["k"]), m["p"].x, m["p"].y, state]))
	_snapshot.rpc(sim.clock, sim.lives, sim.launch, ids, ps, ms)


@rpc("authority", "call_local", "unreliable_ordered")
func _snapshot(now: float, lives_left: int, launching: float, ids: PackedInt32Array, ps: PackedFloat32Array, ms: PackedFloat32Array) -> void:
	if not _loaded or phase != "play":
		return
	clock = now
	lives = lives_left
	launch = launching
	for i: int in range(ids.size()):
		var id: int = ids[i]
		if not crew.has(id):
			continue
		var p: Vector2 = Vector2(ps[i * 4], ps[i * 4 + 1])
		if not actors.has(id):
			var a: Node3D = Actor.new()
			_stuff.add_child(a)
			a.setup_player(island, crew[id]["color"], crew[id]["name"], id == my_id())
			a.snap(p)
			actors[id] = a
		var actor: Node3D = actors[id]
		if id != my_id():
			actor.goal = p
		actor.flags = int(ps[i * 4 + 2])
		if ps[i * 4 + 3] < actor.hp - 4.0:
			actor.flash()
		actor.hp = ps[i * 4 + 3]
	var seen: Dictionary = {}
	for i: int in range(int(ms.size() / 5.0)):
		var mid: int = int(ms[i * 5])
		var p: Vector2 = Vector2(ms[i * 5 + 2], ms[i * 5 + 3])
		seen[mid] = true
		if not _mob_views.has(mid):
			var v: Node3D = Actor.new()
			_stuff.add_child(v)
			v.setup_mob(island, int(ms[i * 5 + 1]))
			v.snap(p)
			_mob_views[mid] = v
		var view: Node3D = _mob_views[mid]
		var state: int = int(ms[i * 5 + 4])
		view.goal = p
		view.flags = Actor.FLIP if state & 1 != 0 else 0
		if state & 2 != 0:
			view.flash()
	for mid: int in _mob_views.keys():
		if not seen.has(mid):
			_mob_views[mid].queue_free()
			_mob_views.erase(mid)


# ================================================================ things that stand on the island

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


func _add_res(k: int, p: Vector2, alive: bool) -> void:
	var node: Sprite3D = Art.stand(D.RES[k]["id"], D.RES[k]["size"])
	node.position = island.ground(p) - Vector3(0, 0.06, 0)
	node.flip_h = int(absf(p.x) * 10.0) % 2 == 0
	node.scale = Vector3.ONE * (0.88 + fposmod(p.x * 7.3 + p.y * 3.1, 0.26))
	_stuff.add_child(node)
	var blot: Sprite3D = Art.shadow(2.4 if D.RES[k]["solid"] > 0.0 else 1.5)
	blot.position += island.ground(p)
	_stuff.add_child(blot)
	var i: int = _res.size()
	_res.append({"k": k, "p": p, "alive": alive, "node": node})
	var c: Vector2i = _cell(p)
	if not _grid.has(c):
		_grid[c] = []
	_grid[c].append(i)
	if not alive:
		_dress_res(i)


func _dress_res(i: int) -> void:
	var r: Dictionary = _res[i]
	var info: Dictionary = D.RES[r["k"]]
	if r["alive"]:
		Art.put(r["node"], info["id"], info["size"])
	else:
		Art.put(r["node"], info["empty"], info["empty_size"])


func _add_struct(sid: int, kind: String, p: Vector2, look: int) -> void:
	if _structs.has(sid):
		return
	var root: Node3D = Node3D.new()
	root.position = island.ground(p)
	_stuff.add_child(root)
	root.add_child(Art.shadow(D.STRUCTS[kind]["size"] * 1.4 + 0.8))
	root.add_child(Art.stand(kind, D.STRUCTS[kind]["size"]))
	var rec: Dictionary = {"k": kind, "p": p, "look": look, "node": root, "flame": null, "light": null, "label": null}
	if kind == "campfire":
		var flame: Sprite3D = Art.stand("flame", 1.15)
		flame.shaded = false
		flame.position = Vector3(0, 0.22, 0.03)
		root.add_child(flame)
		var light: OmniLight3D = Art.lamp(10.0, 3.2)
		root.add_child(light)
		rec["flame"] = flame
		rec["light"] = light
	elif kind == "catcher":
		var label: Label3D = Label3D.new()
		label.font_size = 48
		label.outline_size = 14
		label.pixel_size = 0.007
		label.position = Vector3(0, 2.0, 0)
		label.rotation.x = -0.6
		label.no_depth_test = true
		root.add_child(label)
		rec["label"] = label
	_structs[sid] = rec
	_dress_struct(sid)


func _dress_struct(sid: int) -> void:
	var s: Dictionary = _structs[sid]
	if s["k"] == "campfire":
		s["flame"].visible = s["look"] == 1
		s["light"].visible = s["look"] == 1
	elif s["k"] == "catcher":
		s["label"].text = "%d/%d" % [s["look"], D.CATCHER_MAX]


func _burst(p: Vector2, color: Color, amount: int) -> void:
	var bit: BoxMesh = BoxMesh.new()
	bit.size = Vector3(0.13, 0.13, 0.13)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	bit.material = mat
	var parts: CPUParticles3D = CPUParticles3D.new()
	parts.mesh = bit
	parts.one_shot = true
	parts.explosiveness = 0.95
	parts.amount = amount
	parts.lifetime = 0.6
	parts.direction = Vector3.UP
	parts.spread = 60.0
	parts.initial_velocity_min = 2.0
	parts.initial_velocity_max = 4.5
	parts.position = island.ground(p) + Vector3(0, 0.8, 0.3)
	_stuff.add_child(parts)
	parts.emitting = true
	var tw: Tween = parts.create_tween()
	tw.tween_interval(1.2)
	tw.tween_callback(parts.queue_free)


# ================================================================ walking and bumping

func _push(p: Vector2, center: Vector2, reach: float) -> Vector2:
	var d: Vector2 = p - center
	var l: float = d.length()
	if l >= reach:
		return p
	if l < 0.01:
		return center + Vector2(0, reach)
	return center + d / l * reach


## Moves along obstacles instead of stopping dead. Used by players and creatures.
func slide(p: Vector2, step: Vector2, radius: float) -> Vector2:
	var np: Vector2 = p + step
	if not island.walkable(np):
		if island.walkable(p + Vector2(step.x, 0)):
			np = p + Vector2(step.x, 0)
		elif island.walkable(p + Vector2(0, step.y)):
			np = p + Vector2(0, step.y)
		else:
			return p
	var c: Vector2i = _cell(np)
	for cx: int in range(c.x - 1, c.x + 2):
		for cy: int in range(c.y - 1, c.y + 2):
			var list: Array = _grid.get(Vector2i(cx, cy), [])
			for i: int in list:
				var r: Dictionary = _res[i]
				var solid: float = D.RES[r["k"]]["solid"]
				if r["alive"] and solid > 0.0:
					np = _push(np, r["p"], solid + radius)
	for sid: int in _structs:
		np = _push(np, _structs[sid]["p"], D.STRUCTS[_structs[sid]["k"]]["solid"] + radius)
	for m: String in D.MARKS:
		np = _push(np, D.MARKS[m]["p"], D.MARKS[m]["solid"] + radius)
	np = _push(np, island.boat_p, 2.0 + radius)
	return np if island.walkable(np) else p


## Is there already something on this spot?
func blocked(p: Vector2, radius: float) -> bool:
	for r: Dictionary in _res:
		var solid: float = D.RES[r["k"]]["solid"]
		if r["alive"] and p.distance_to(r["p"]) < maxf(solid, 0.4) + radius:
			return true
	for sid: int in _structs:
		if p.distance_to(_structs[sid]["p"]) < D.STRUCTS[_structs[sid]["k"]]["solid"] + radius + 0.2:
			return true
	for m: String in D.MARKS:
		if p.distance_to(D.MARKS[m]["p"]) < D.MARKS[m]["solid"] + radius + 1.0:
			return true
	return p.distance_to(island.boat_p) < 3.0 + radius


# ================================================================ every frame

func _process(dt: float) -> void:
	if phase == "play" and sim != null and is_host():
		sim.tick(minf(dt, 0.1))
		_snap -= dt
		if _snap <= 0.0:
			_snap = 1.0 / 15.0
			if phase == "play":
				_send_snapshot()
		_slow -= dt
		if _slow <= 0.0:
			_slow = 0.2
			for id: int in sim.players:
				var s: Dictionary = sim.players[id]
				_stats.rpc_id(id, s["hp"], s["food"], s["water"], s["torch"])
	if phase == "play" and _loaded:
		_steer(dt)
		_fade_trees()
	_move_camera(dt)
	_light_the_day()
	for sid: int in _structs:
		var flame: Variant = _structs[sid]["flame"]
		if flame != null:
			var t: float = Time.get_ticks_msec() / 1000.0 + float(sid)
			flame.scale = Vector3(1.0 + sin(t * 9.0) * 0.07, 1.0 + sin(t * 13.0) * 0.12, 1.0)
			_structs[sid]["light"].light_energy = 3.1 + sin(t * 11.0) * 0.3


func can_move() -> bool:
	if not actors.has(my_id()):
		return false
	return actors[my_id()].flags & (Actor.DOWN | Actor.DEAD) == 0


func _key(a: Key, b: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0


func _steer(dt: float) -> void:
	_hold = maxf(_hold - dt, 0.0)
	var way: Vector2 = Vector2.ZERO
	if can_move() and not typing:
		way = Vector2(_key(KEY_D, KEY_RIGHT) - _key(KEY_A, KEY_LEFT), _key(KEY_S, KEY_DOWN) - _key(KEY_W, KEY_UP))
	if way != Vector2.ZERO:
		way = way.normalized()
		_facing = way
		if way.x != 0.0:
			_left = way.x < 0.0
		var speed: float = D.SPEED
		if island.height(_me) < 0.0:
			speed *= 0.65
		_me = slide(_me, way * speed * dt, 0.32)
	if actors.has(my_id()):
		var mine: Node3D = actors[my_id()]
		mine.goal = _me
	_send -= dt
	if _send <= 0.0:
		_send = 1.0 / 15.0
		if is_host():
			_move(1, _me, _left)
		else:
			move.rpc_id(1, _me, _left)
	target = _find_target() if can_move() else {}
	if typing or not can_move() or _hold > 0.0:
		return
	if Input.is_physical_key_pressed(KEY_E) and not target.is_empty():
		_hold = D.ACTION_COOLDOWN + 0.03
		ask.rpc_id(1, "act", target["kind"], target["id"])
	elif Input.is_physical_key_pressed(KEY_SPACE):
		attack()


func attack() -> void:
	if phase == "play" and can_move() and not typing:
		_hold = D.ACTION_COOLDOWN + 0.03
		ask.rpc_id(1, "attack", null, null)


func craft(id: String) -> void:
	ask.rpc_id(1, "craft", id, _me + _facing * 2.0)


func use_item(id: String) -> void:
	ask.rpc_id(1, "use", id, null)


func give_item(id: String) -> void:
	ask.rpc_id(1, "give", id, null)


func click() -> void:
	_sfx.play("click")


## The closest thing E can be used on, with the words for the hint.
func _find_target() -> Dictionary:
	var best: Dictionary = {}
	var best_gap: float = 99.0
	for id: int in actors:
		if id != my_id() and actors[id].flags & Actor.DOWN != 0 and actors[id].flags & Actor.DEAD == 0:
			if actors[id].at.distance_to(_me) < 2.6:
				return {"kind": "player", "id": id, "text": "Help %s up" % name_of(id)}
	if _me.distance_to(island.boat_p) < 4.2:
		var stage: int = quest["stage"]
		var text: String = "Add materials to the boat"
		if stage >= 3:
			text = "Launch the boat" if launch < 0.0 else "Hold the beach!"
		return {"kind": "boat", "id": 0, "text": text}
	for m: String in D.MARKS:
		var info: Dictionary = D.MARKS[m]
		if _me.distance_to(info["p"]) < 4.4 and not quest["parts"].has(info["part"]):
			return {"kind": "mark", "id": m, "text": "Search the %s" % str(info["name"]).to_lower()}
	for sid: int in _structs:
		var s: Dictionary = _structs[sid]
		var gap: float = _me.distance_to(s["p"])
		if gap < 2.2 and gap < best_gap and s["k"] != "shelter":
			best_gap = gap
			best = {"kind": "struct", "id": sid, "text": "Add wood to the fire" if s["k"] == "campfire" else "Drink rain water"}
	var c: Vector2i = _cell(_me)
	for cx: int in range(c.x - 1, c.x + 2):
		for cy: int in range(c.y - 1, c.y + 2):
			var list: Array = _grid.get(Vector2i(cx, cy), [])
			for i: int in list:
				var r: Dictionary = _res[i]
				var gap: float = _me.distance_to(r["p"]) - D.RES[r["k"]]["solid"]
				if r["alive"] and gap < 1.5 and gap < best_gap:
					best_gap = gap
					best = {"kind": "res", "id": i, "text": "Gather: %s" % str(D.RES[r["k"]]["name"]).to_lower()}
	if best.is_empty() and _me.distance_to(island.POND) < 5.4:
		return {"kind": "pond", "id": 0, "text": "Drink from the pond"}
	return best


## Trees that stand between the camera and you turn see-through.
func _fade_trees() -> void:
	var now: Array[int] = []
	var c: Vector2i = _cell(_me)
	for cx: int in range(c.x - 1, c.x + 2):
		for cy: int in range(c.y, c.y + 3):
			var list: Array = _grid.get(Vector2i(cx, cy), [])
			for i: int in list:
				var r: Dictionary = _res[i]
				var d: Vector2 = r["p"] - _me
				if r["alive"] and r["k"] <= 1 and absf(d.x) < 2.0 and d.y > 0.1 and d.y < 5.5:
					now.append(i)
	for i: int in _faded:
		if not now.has(i):
			_res[i]["node"].alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			_res[i]["node"].modulate = Color.WHITE
	for i: int in now:
		if not _faded.has(i):
			_res[i]["node"].alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
			_res[i]["node"].modulate = Color(1, 1, 1, 0.4)
	_faded = now


func _move_camera(dt: float) -> void:
	var away: Vector3 = Vector3(0, 12.6, 14.6)
	if phase == "play" or phase == "over":
		var goal: Vector3 = island.ground(_me) + Vector3(0, 0.8, 0)
		if phase == "over" and _boat != null:
			goal = _boat.position
		_look = _look.lerp(goal, 1.0 - exp(-7.0 * dt))
	else:
		var t: float = Time.get_ticks_msec() / 1000.0
		_look = island.ground(island.camp_p) + Vector3(sin(t * 0.12) * 5.0, 1.0, -2.0)
		away = Vector3(0, 11.0, 17.0)
	_shake = maxf(_shake - dt, 0.0)
	var jolt: Vector3 = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * minf(_shake, 1.0) * 0.18
	_camera.position = _look + away + jolt
	_camera.rotation = Vector3(-atan2(away.y, away.z), 0.0, 0.0)


func _light_the_day() -> void:
	var f: float = D.day_part(clock)
	var dark: float = smoothstep(0.62, 0.73, f) * (1.0 - smoothstep(0.94, 1.0, f))
	var dusk: float = clampf(1.0 - absf(f - 0.65) / 0.08, 0.0, 1.0)
	var glow: float = 0.0
	if clock > D.DAY_LENGTH * float(D.DAYS - 1):
		glow = 0.35
	var light: Color = Color("fff4dc").lerp(Color("ff9a5c"), maxf(dusk, glow)).lerp(Color("6f8dff"), dark)
	_sun.light_color = light
	_sun.light_energy = lerpf(0.80, 0.16, dark)
	_env.ambient_light_color = Color("cfe4ff").lerp(Color("5562b8"), dark)
	_env.ambient_light_energy = lerpf(0.46, 0.34, dark)
	var tint: Color = Color.WHITE.lerp(Color("ffb38a"), dusk * 0.6).lerp(Color("35427e"), dark)
	island.set_tint(tint)
	_env.background_color = Color("1d6f96") * tint
