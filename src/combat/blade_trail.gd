class_name EBBladeTrail
extends MeshInstance3D

## High-definition 3D glowing sword ribbon trail rendered via ImmediateMesh.

const MAX_SAMPLES: int = 16
const SAMPLE_LIFE: float = 0.16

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

	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for s in _samples:
		var life_t: float = 1.0 - clampf(float(s["age"]) / SAMPLE_LIFE, 0.0, 1.0)
		var c_tip := Color(trail_color.r, trail_color.g, trail_color.b, life_t * 0.92)
		var c_base := Color(trail_color.r, trail_color.g, trail_color.b, life_t * 0.16)
		_mesh.surface_set_color(c_base)
		_mesh.surface_add_vertex(s["base"])
		_mesh.surface_set_color(c_tip)
		_mesh.surface_add_vertex(s["tip"])
	_mesh.surface_end()
