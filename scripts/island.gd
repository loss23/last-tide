extends Node3D
## The island: height, where you can walk, the ground mesh, the sea and the map picture.

const D = preload("res://scripts/data.gd")
const HALF: int = 64                  # the mesh covers -64..64 metres
const VOLCANO: Vector2 = Vector2(0, -30)
const VOLCANO_BLOCK: float = 12.0
const POND: Vector2 = Vector2(-11, 3)
const POND_LEVEL: float = 1.35

var seed_value: int = -1
var map_image: Image
var boat_p: Vector2 = Vector2(2, 40)
var camp_p: Vector2 = Vector2(2, 34)
var mark_p: Dictionary = {}           # place -> position
var mark_where: Dictionary = {}       # place -> "west" and so on

var _noise: FastNoiseLite = FastNoiseLite.new()
var _sea: ShaderMaterial
var _sea_mesh: MeshInstance3D
var _pond_mat: StandardMaterial3D

const SEA_SHADER: String = "
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D height_map : filter_linear, repeat_disable;
uniform vec3 shallow : source_color = vec3(0.36, 0.86, 0.84);
uniform vec3 deep : source_color = vec3(0.08, 0.42, 0.62);
uniform vec3 tint = vec3(1.0);
uniform float tide = 0.0;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = clamp((world_pos.xz + 64.0) / 128.0, 0.0, 1.0);
	float ground = textureLod(height_map, uv, 0.0).r * 8.0 - 4.0;
	float depth = tide - ground;
	float wave = sin(world_pos.x * 0.45 + TIME * 0.9 + sin(world_pos.z * 0.3)) + sin(world_pos.z * 0.7 - TIME * 0.7);
	float reach = depth + 0.10 * sin(TIME * 1.3 + world_pos.x * 0.15);
	float foam = 1.0 - smoothstep(0.10, 0.34, reach);
	float glint = smoothstep(1.55, 1.75, wave) * 0.22;
	vec3 col = mix(shallow, deep, smoothstep(0.3, 2.9, depth));
	col = mix(col + vec3(glint), vec3(1.0), foam * 0.85);
	ALBEDO = col * tint;
	ALPHA = mix(0.62, 0.97, smoothstep(0.1, 2.0, depth));
}
"


func build(new_seed: int) -> void:
	seed_value = new_seed
	_noise.seed = new_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	_noise.frequency = 0.035
	_find_beach()
	_place_marks()
	_build_ground()
	_build_smoke()


## Ground height at a point (x, z). The sea is at 0.
func height(p: Vector2) -> float:
	var d: float = p.length()
	var dir: Vector2 = Vector2.DOWN
	if d > 0.01:
		dir = p / d
	var edge: float = 47.0 + _noise.get_noise_2d(dir.x * 30.0, dir.y * 30.0) * 6.0
	var t: float = (edge - d) / 14.0
	var h: float = 1.6 * clampf(t, -2.4, 1.0)
	if t > 0.6:
		h += (_noise.get_noise_2d(p.x, p.y) * 0.5 + 0.5) * 1.3 * smoothstep(0.6, 1.6, t)
	var v: float = p.distance_to(VOLCANO)
	if v < 15.0:
		h += 13.0 * pow(1.0 - v / 15.0, 1.3)
		if v < 3.0:
			h -= (3.0 - v) * 1.5
	var w: float = p.distance_to(POND)
	if w < 8.0:
		h = lerpf(h, 1.7, 1.0 - smoothstep(4.5, 8.0, w))
		if w < 4.5:
			h -= 1.1 * (1.0 - (w / 4.5) * (w / 4.5))
	return h


func walkable(p: Vector2) -> bool:
	if p.distance_to(VOLCANO) < VOLCANO_BLOCK or p.distance_to(POND) < 2.8:
		return false
	if p.y < -34.0 and absf(p.x) < 14.0:
		return false
	return height(p) > -0.4


func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, height(p), p.y)


func set_tint(c: Color) -> void:
	_sea.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))


func _find_beach() -> void:
	var z: float = 60.0
	while z > 20.0 and height(Vector2(2, z)) < 0.3:
		z -= 0.25
	boat_p = Vector2(2, z)
	camp_p = Vector2(2, z - 6.0)


func _place_marks() -> void:
	var skip: int = seed_value % 4
	var turn: int = int(seed_value / 4.0) % 3
	var spots: Array[int] = []
	for i: int in range(4):
		if i != skip:
			spots.append(i)
	var k: int = turn
	for m: String in D.MARKS:
		mark_p[m] = D.SPOTS[spots[k % 3]]
		mark_where[m] = D.SPOT_NAMES[spots[k % 3]]
		k += 1


func set_tide(level: float) -> void:
	_sea_mesh.position.y = level
	_sea.set_shader_parameter("tide", level)


func _color_at(p: Vector2, h: float) -> Color:
	var v: float = p.distance_to(VOLCANO)
	var c: Color
	if h < 0.12:
		c = Color("dcb878").lerp(Color("8fae9c"), clampf(-h * 0.5, 0.0, 1.0))
	else:
		c = Color("f6db9c").lerp(Color("86cf5e"), smoothstep(1.0, 1.45, h + _noise.get_noise_2d(p.x * 4.0, p.y * 4.0) * 0.2))
		var lush: float = _noise.get_noise_2d(p.x + 500.0, p.y)
		if h > 1.4:
			c = c.lerp(Color("55a650"), smoothstep(-0.1, 0.35, lush) * 0.8)
			c = c.lerp(Color("a6dc62"), smoothstep(0.35, 0.6, _noise.get_noise_2d(p.x * 3.0, p.y * 3.0)) * 0.5)
	if v < 15.0:
		c = c.lerp(Color("7a5a5e"), 1.0 - smoothstep(9.0, 14.5, v))
		c = c.lerp(Color("4d3a48"), 1.0 - smoothstep(2.5, 8.0, v))
		if v < 2.6:
			c = Color("ff7a2e")
	var w: float = p.distance_to(POND)
	if w < 5.2:
		c = c.lerp(Color("d9b67a"), 1.0 - smoothstep(4.0, 5.2, w))
	return c


func _build_ground() -> void:
	var n: int = HALF * 2 + 1
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(n * n)
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var index: PackedInt32Array = PackedInt32Array()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(n * n)
	map_image = Image.create(n, n, false, Image.FORMAT_RGBA8)
	for z: int in range(n):
		for x: int in range(n):
			var p: Vector2 = Vector2(x - HALF, z - HALF)
			var h: float = height(p)
			var c: Color = _color_at(p, h)
			heights[z * n + x] = h
			bytes[z * n + x] = int(clampf((h + 4.0) / 8.0, 0.0, 1.0) * 255.0)
			verts.append(Vector3(p.x, h, p.y))
			colors.append(c)
			if h < 0.0:
				c = Color("5bc7cf").lerp(Color("1d6f96"), clampf(-h / 3.0, 0.0, 1.0))
			elif p.distance_to(POND) < 3.8:
				c = Color("4fc3e8")
			map_image.set_pixel(x, z, c)
	for z: int in range(n):
		for x: int in range(n):
			var l: float = heights[z * n + maxi(x - 1, 0)]
			var r: float = heights[z * n + mini(x + 1, n - 1)]
			var u: float = heights[maxi(z - 1, 0) * n + x]
			var d: float = heights[mini(z + 1, n - 1) * n + x]
			normals.append(Vector3(l - r, 2.0, u - d).normalized())
			if x < n - 1 and z < n - 1:
				var i: int = z * n + x
				index.append_array(PackedInt32Array([i, i + 1, i + n, i + 1, i + n + 1, i + n]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	var land: MeshInstance3D = MeshInstance3D.new()
	land.mesh = mesh
	land.material_override = mat
	add_child(land)

	var shader: Shader = Shader.new()
	shader.code = SEA_SHADER
	_sea = ShaderMaterial.new()
	_sea.shader = shader
	var height_image: Image = Image.create_from_data(n, n, false, Image.FORMAT_L8, bytes)
	_sea.set_shader_parameter("height_map", ImageTexture.create_from_image(height_image))
	_sea.set_shader_parameter("tint", Vector3.ONE)
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(420, 420)
	var sea: MeshInstance3D = MeshInstance3D.new()
	sea.mesh = plane
	sea.material_override = _sea
	add_child(sea)
	_sea_mesh = sea

	_pond_mat = StandardMaterial3D.new()
	_pond_mat.albedo_color = Color(0.31, 0.77, 0.91, 0.82)
	_pond_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pond_mat.roughness = 1.0
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = 4.3
	disc.bottom_radius = 4.3
	disc.height = 0.02
	var pond: MeshInstance3D = MeshInstance3D.new()
	pond.mesh = disc
	pond.material_override = _pond_mat
	pond.position = Vector3(POND.x, POND_LEVEL, POND.y)
	add_child(pond)


func _build_smoke() -> void:
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = 0.8
	ball.height = 1.6
	ball.radial_segments = 10
	ball.rings = 5
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.42, 0.36, 0.42, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ball.material = mat
	var smoke: CPUParticles3D = CPUParticles3D.new()
	smoke.mesh = ball
	smoke.amount = 18
	smoke.lifetime = 6.0
	smoke.direction = Vector3(0.35, 1.0, 0.0)
	smoke.spread = 12.0
	smoke.gravity = Vector3(0.2, 0.1, 0.0)
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 1.9
	smoke.scale_amount_min = 0.7
	smoke.scale_amount_max = 1.7
	smoke.position = ground(VOLCANO) + Vector3(0, 1.0, 0)
	add_child(smoke)
