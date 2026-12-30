extends Node3D
## Starts the game: one World, one Hud, and the keys that open things.

const World = preload("res://scripts/world.gd")
const Hud = preload("res://scripts/hud.gd")

var world: Node3D
var hud: Control
var _start_with: int = 0


func _ready() -> void:
	randomize()
	get_window().content_scale_size = Vector2i(720, 720)
	# The name matters: online messages find this node by its path, /root/Main/World.
	world = World.new()
	world.name = "World"
	add_child(world)
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	layer.add_child(hud)
	hud.setup(world)
	if not OS.get_cmdline_user_args().is_empty():
		world.session_changed.connect(func() -> void: print("session: ", world.phase, " crew ", world.crew.size()))
	_quick_start()


## For testing on one computer:  godot --path . -- --host    and    godot --path . -- --join=127.0.0.1
func _quick_start() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--host":
			world.host()
		elif arg.begins_with("--join="):
			world.join(arg.trim_prefix("--join="))
		elif arg == "--solo":
			world.play_solo()
		elif arg.begins_with("--start-with="):
			_start_with = int(arg.trim_prefix("--start-with="))
			world.session_changed.connect(_start_when_full)


## Used by the online test: the host starts as soon as enough players are in.
func _start_when_full() -> void:
	if world.phase == "lobby" and world.is_host() and world.crew.size() >= _start_with:
		world.start_round.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		world.placing = ""
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		world.attack()
		return
	if not (event is InputEventKey) or not event.pressed or event.echo or world.phase != "play":
		return
	match event.physical_keycode:
		KEY_C:
			hud.toggle_craft()
		KEY_T:
			hud.open_chat()
			get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			if world.placing != "":
				world.placing = ""
			else:
				hud.toggle_leave()
