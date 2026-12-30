extends RefCounted
## Turns the flat drawings into standing cut-outs in the 3D world: that is the 2.5D look.

const TILT: float = -0.24     # lean back a little, towards the camera


static var _loaded: Dictionary = {}


static func tex(id: String) -> Texture2D:
	if not _loaded.has(id):
		_loaded[id] = load("res://art/%s.svg" % id)
	return _loaded[id]


## A cut-out that stands on its lower edge, "size" metres high.
static func stand(id: String, size: float) -> Sprite3D:
	var s: Sprite3D = Sprite3D.new()
	s.shaded = true
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.rotation.x = TILT
	put(s, id, size)
	return s


static func put(s: Sprite3D, id: String, size: float) -> void:
	var t: Texture2D = tex(id)
	s.texture = t
	s.pixel_size = size / float(t.get_height())
	s.offset = Vector2(0.0, float(t.get_height()) * 0.5)


static func shadow(width: float) -> Sprite3D:
	var s: Sprite3D = Sprite3D.new()
	var t: Texture2D = tex("shadow")
	s.texture = t
	s.axis = Vector3.AXIS_Y
	s.pixel_size = width / float(t.get_width())
	s.position.y = 0.07
	s.render_priority = -1
	return s


static func lamp(reach: float, energy: float) -> OmniLight3D:
	var l: OmniLight3D = OmniLight3D.new()
	l.light_color = Color("ffb45e")
	l.omni_range = reach
	l.light_energy = energy
	l.omni_attenuation = 1.2
	l.position = Vector3(0, 1.5, 0.7)
	return l
