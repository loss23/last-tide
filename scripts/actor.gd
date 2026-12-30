extends Node3D
## How a player or a creature looks. It follows the position the host reports.

const D = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")

const FLIP: int = 1
const DOWN: int = 2
const DEAD: int = 4
const TORCH: int = 8
const AXE: int = 16
const SPEAR: int = 32
const BLADE: int = 64

var island: Node3D
var goal: Vector2 = Vector2.ZERO
var at: Vector2 = Vector2.ZERO
var flags: int = 0
var hp: float = 100.0
var is_player: bool = false
var is_me: bool = false

var _art: String = ""
var _size: float = 1.0
var _body: Sprite3D
var _tool: Sprite3D
var _label: Label3D
var _light: OmniLight3D
var _step: float = 0.0
var _frame: int = 0
var _speed: float = 0.0
var _flash: float = 0.0
var _swing: float = 0.0
var _tool_id: String = ""


func setup_player(land: Node3D, color: int, title: String, me: bool) -> void:
	is_player = true
	is_me = me
	_setup(land, "player_%d" % color, 1.8, "player_%d_0" % color)
	_tool = Art.stand("i_axe", 0.75)
	_tool.visible = false
	add_child(_tool)
	_label = Label3D.new()
	_label.text = title
	_label.font_size = 48
	_label.outline_size = 14
	_label.pixel_size = 0.0065
	_label.modulate = D.COLORS[color].lerp(Color.WHITE, 0.45)
	_label.outline_modulate = Color("2a2036")
	_label.position = Vector3(0, 2.15, 0)
	_label.rotation.x = -0.6
	_label.no_depth_test = true
	add_child(_label)
	_light = Art.lamp(8.0, 2.4)
	_light.visible = false
	add_child(_light)


func setup_mob(land: Node3D, kind: int) -> void:
	var info: Dictionary = D.MOBS[kind]
	_setup(land, info["id"], info["size"], info["id"])
	if kind == D.WARDEN:
		_body.offset.y -= 18.0
	if kind == D.STALKER:
		_body.shaded = false


func _setup(land: Node3D, art: String, size: float, first: String) -> void:
	island = land
	_art = art
	_size = size
	add_child(Art.shadow(size * 0.75))
	_body = Art.stand(first, size)
	add_child(_body)


func snap(p: Vector2) -> void:
	goal = p
	at = p
	position = island.ground(p)


func flash() -> void:
	_flash = 0.22


func swing() -> void:
	_swing = 0.25


func _process(dt: float) -> void:
	if island == null:
		return
	var before: Vector2 = at
	if at.distance_to(goal) > 6.0:
		at = goal
	elif is_me:
		at = goal
	else:
		at = at.lerp(goal, 1.0 - exp(-13.0 * dt))
	_speed = lerpf(_speed, before.distance_to(at) / maxf(dt, 0.001), 0.25)
	position = island.ground(at)
	var lying: bool = flags & DOWN != 0
	visible = flags & DEAD == 0
	_flash = maxf(_flash - dt, 0.0)
	_swing = maxf(_swing - dt, 0.0)

	var moving: bool = _speed > 0.4 and not lying
	_step = _step + dt * (9.0 if moving else 2.4)
	var bounce: float = absf(sin(_step)) if moving else 0.0
	var breathe: float = 0.0 if moving else sin(_step) * 0.02
	var left: bool = flags & FLIP != 0
	_body.flip_h = left
	if not is_player and _art == "boar":
		_body.flip_h = not left     # the boar is drawn facing left
	_body.position.y = bounce * 0.09 * _size
	_body.scale = Vector3(1.0 - breathe, 1.0 + breathe, 1.0)
	_body.rotation.z = 0.0
	if _swing > 0.0:
		_body.rotation.z = (0.35 if left else -0.35) * sin(_swing / 0.25 * PI)
	if lying:
		_body.rotation.z = PI * 0.47
		_body.position.y = 0.25
	_body.modulate = Color(2.2, 0.9, 0.9) if _flash > 0.0 else Color.WHITE

	if not is_player:
		return
	var frame: int = 1 if moving and sin(_step) > 0.0 else 0
	if frame != _frame:
		_frame = frame
		_body.texture = Art.tex("%s_%d" % [_art, frame])
	_light.visible = flags & TORCH != 0
	_light.light_energy = 2.2 + sin(_step * 5.0) * 0.2
	_show_tool(left, lying)


func _show_tool(left: bool, lying: bool) -> void:
	var want: String = ""
	if flags & TORCH != 0:
		want = "i_torch"
	elif flags & BLADE != 0:
		want = "i_blade"
	elif flags & SPEAR != 0:
		want = "i_spear"
	elif flags & AXE != 0:
		want = "i_axe"
	if want != _tool_id:
		_tool_id = want
		if want != "":
			Art.put(_tool, want, 0.75)
	_tool.visible = want != "" and not lying
	var side: float = -1.0 if left else 1.0
	_tool.flip_h = left
	_tool.position = Vector3(0.5 * side, 0.45 + _body.position.y, 0.12)
	_tool.rotation.z = -side * sin(_swing / 0.25 * PI) * 1.3
