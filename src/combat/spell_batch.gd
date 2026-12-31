extends MultiMeshInstance3D

## Two persistent draw batches: translucent quads and actual faceted ice.
## All drawing commands take world coordinates. No node or material per mote.
enum Shape { GLOW, THREAD, STAR, FLAME, VAPOUR, FIRE, VOID, DROP, WAVE, WARD, SUN, ICE }
const QUADS := 192
const CRYSTALS := 24
const SURFACE := preload("res://src/combat/spell.gdshader")

var _ice := MultiMeshInstance3D.new()
var _light := OmniLight3D.new()
var _eye := Transform3D.IDENTITY
var _local := Transform3D.IDENTITY
var _used := 0
var _solid := 0
var _energy := 0.0

func _init() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.045
	noise.fractal_octaves = 4
	var tile := noise.get_seamless_image(192, 192)
	tile.generate_mipmaps()
	var material := ShaderMaterial.new()
	material.shader = SURFACE
	material.set_shader_parameter("grain", ImageTexture.create_from_image(tile))
	_setup(self, QuadMesh.new(), material, QUADS)
	_setup(_ice, _prism(), material, CRYSTALS)
	add_child(_ice)
	_light.shadow_enabled = false
	_light.hide()
	add_child(_light)
	# Read the sockets after both skeletons and the camera have advanced.
	process_priority = 2

static func _setup(node: MultiMeshInstance3D, mesh: Mesh, material: Material, limit: int) -> void:
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = limit
	batch.visible_instance_count = 0
	node.multimesh = batch

static func _prism() -> ArrayMesh:
	# A tapered, irregular six-sided crystal, based at the origin along +Y.
	var vertices := PackedVector3Array()
	var shades := PackedColorArray()
	var uv := PackedVector2Array()
	var cuts: Array[float] = [0.27, 0.87, 0.46, 0.64, 0.16, 0.71]
	for i in 6:
		var a := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 6)
		var b := Vector3.RIGHT.rotated(Vector3.UP, (i + 1) * TAU / 6)
		var top_a := a + Vector3.UP * (0.59 + 0.16 * cuts[i])
		var top_b := b + Vector3.UP * (0.59 + 0.16 * cuts[(i + 1) % 6])
		var tip := Vector3(0.22, 1.0, 0.06)
		var foot := Color(0.008, 0.074, 0.31)
		var face := foot.lerp(Color(0.49, 1.17, 1.65), cuts[i])
		var cap := face.lightened(0.36)
		vertices.append_array([a * 0.39, b * 0.39, top_a, top_a, b * 0.39, top_b, top_a, top_b, tip])
		shades.append_array([foot, foot, face, face, foot, face, cap, cap, Color(0.85, 1.4, 1.7)])
		uv.append_array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.DOWN, Vector2.RIGHT,
			Vector2.ONE, Vector2.ZERO, Vector2.RIGHT, Vector2(0.5, 1)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = shades
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _begin_batch(camera: Camera3D) -> void:
	_eye = camera.get_camera_transform() if camera else Transform3D.IDENTITY
	_local = global_transform.affine_inverse()
	_used = 0
	_solid = 0
	_energy = 0.0

func _end_batch() -> void:
	multimesh.visible_instance_count = _used
	_ice.multimesh.visible_instance_count = _solid
	_light.light_energy = _energy
	_light.visible = _energy > 0.01

func _illuminate(point: Vector3, hue: Color, reach: float, energy: float) -> void:
	_energy = energy
	_light.global_position = point
	_light.light_color = hue.linear_to_srgb()
	_light.omni_range = reach

func _quad(kind: Shape, point: Vector3, x: Vector3, y: Vector3, hue: Color, gain: float, t := 0.0, seed := 0.0) -> void:
	if gain <= 0.001 or _used >= QUADS:
		return
	var normal := x.cross(y)
	if normal.length_squared() < 0.0000000001:
		return
	var axes := Basis(x, y, normal.normalized())
	multimesh.set_instance_transform(_used, _local * Transform3D(axes, point))
	multimesh.set_instance_color(_used, hue)
	multimesh.set_instance_custom_data(_used, Color(kind, t, seed, gain))
	_used += 1

func _sprite(kind: Shape, point: Vector3, size: Vector2, hue: Color, gain: float, t := 0.0, seed := 0.0) -> void:
	_quad(kind, point, _eye.basis.x * size.x, _eye.basis.y * size.y, hue, gain, t, seed)

func _thread(a: Vector3, b: Vector3, width: float, hue: Color, gain: float) -> void:
	var axis := b - a
	var side := _eye.basis.z.cross(axis).normalized()
	_quad(Shape.THREAD, (a + b) * 0.5, axis * 1.17, side * width, hue, gain)

func _crystal(base: Vector3, tip: Vector3, width: float, roll: float, gain: float) -> void:
	if _solid >= CRYSTALS or gain <= 0.001 or width <= 0.0001 or base.is_equal_approx(tip):
		return
	var axis := tip - base
	var side := axis.cross(_eye.basis.z)
	if side.is_zero_approx():
		side = axis.cross(_eye.basis.x)
	side = side.normalized().rotated(axis.normalized(), roll)
	var axes := Basis(side * width, axis, side.cross(axis).normalized() * width)
	_ice.multimesh.set_instance_transform(_solid, _local * Transform3D(axes, base))
	_ice.multimesh.set_instance_color(_solid, Color.WHITE)
	_ice.multimesh.set_instance_custom_data(_solid, Color(Shape.ICE, 0, roll, gain))
	_solid += 1
