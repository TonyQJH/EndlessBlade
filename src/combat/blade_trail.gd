class_name EBBladeTrail
extends MeshInstance3D

## High-definition 3D glowing sword ribbon trail rendered via ImmediateMesh.

const MAX_SAMPLES: int = 16
const SAMPLE_LIFE: float = 0.115

var _samples: Array[Dictionary] = [] # [{base: Vector3, tip: Vector3, age: float}]
var _mesh: ImmediateMesh
var _mat: StandardMaterial3D
var emitting: bool = false
var trail_color: Color = Color(0.55, 0.88, 1.0, 0.92)

func _ready() -> void:
	_mesh = ImmediateMesh.new()
	mesh = _mesh
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.vertex_color_use_as_albedo = true
	material_override = _mat
	top_level = true

func push_segment(base_pos: Vector3, tip_pos: Vector3) -> void:
	if not emitting:
		return
	_samples.append({"base": base_pos, "tip": tip_pos, "age": 0.0})
	while _samples.size() > MAX_SAMPLES:
		_samples.pop_front()

func clear_trail() -> void:
	_samples.clear()
	_mesh.clear_surfaces()

func _process(dt: float) -> void:
	var i: int = _samples.size() - 1
	while i >= 0:
		_samples[i]["age"] = float(_samples[i]["age"]) + dt
		if float(_samples[i]["age"]) >= SAMPLE_LIFE:
			_samples.remove_at(i)
		i -= 1

	_mesh.clear_surfaces()
	if _samples.size() < 2:
		return

	# A narrow hot edge and a soft skirt. Using the full socket-to-tip span
	# made a giant's hammer draw a solid sheet across both fighters.
	for width: float in [0.22, 0.035]:
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for s in _samples:
			var life := 1.0 - clampf(float(s.age) / SAMPLE_LIFE, 0.0, 1.0)
			var tip: Vector3 = s.tip
			var edge := tip.direction_to(s.base) * minf(width, 0.40 * tip.distance_to(s.base))
			var intensity := (0.30 if width > 0.1 else 0.67) * life * life
			_mesh.surface_set_color(Color(trail_color, 0.0))
			_mesh.surface_add_vertex(tip + edge * sqrt(life))
			_mesh.surface_set_color(Color(trail_color, trail_color.a * intensity))
			_mesh.surface_add_vertex(tip)
		_mesh.surface_end()
