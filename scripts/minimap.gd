extends Control
## The small map: the island picture with the crew, the boat and the places to search.

const D = preload("res://scripts/data.gd")

var world: Node3D
var _picture: ImageTexture
var _seed: int = -1


func _process(_dt: float) -> void:
	if not is_visible_in_tree() or world == null or world.island == null:
		return
	if world.island.seed_value != _seed:
		_seed = world.island.seed_value
		_picture = ImageTexture.create_from_image(world.island.map_image)
	queue_redraw()


func _spot(p: Vector2) -> Vector2:
	return (p + Vector2(64, 64)) / 129.0 * size


func _draw() -> void:
	if _picture == null:
		return
	var frame: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(frame.grow(5.0), Color("2a2036"))
	draw_texture_rect(_picture, frame, false)
	for m: String in D.MARKS:
		var found: bool = world.quest["parts"].has(D.MARKS[m]["part"])
		var at: Vector2 = _spot(world.island.mark_p[m])
		draw_circle(at, 6.5, Color("2a2036"))
		draw_circle(at, 4.5, Color("8f8a9c") if found else Color("ffe05c"))
	var boat: Vector2 = _spot(world.island.boat_p)
	draw_rect(Rect2(boat - Vector2(7, 5), Vector2(14, 10)), Color("2a2036"))
	draw_rect(Rect2(boat - Vector2(5, 3), Vector2(10, 6)), Color("ff7a59"))
	for lid: int in world.loot:
		if world.loot[lid]["k"] == "crate":
			var c: Vector2 = _spot(world.loot[lid]["p"])
			draw_rect(Rect2(c - Vector2(7, 7), Vector2(14, 14)), Color("2a2036"))
			draw_rect(Rect2(c - Vector2(5, 5), Vector2(10, 10)), Color("7df0ff"))
	for id: int in world.actors:
		if not world.crew.has(id):
			continue
		var p: Vector2 = _spot(world.actors[id].at)
		draw_circle(p, 6.0, Color.WHITE if id == world.my_id() else Color("2a2036"))
		draw_circle(p, 4.0, D.COLORS[world.crew[id]["color"]])
