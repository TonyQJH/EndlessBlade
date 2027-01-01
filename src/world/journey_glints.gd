extends MultiMeshInstance3D

## One transparent draw per group. Phase and lifetime come from the
## interaction that owns the group, never a delayed particle callback.
func _init(parent: Node3D, count: int, color: Color, power: float, flare := 0.0, shaft := false) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/world/journey_glint.gdshader")
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("power", power)
	mat.set_shader_parameter("flare", flare)
	mat.set_shader_parameter("shaft", shaft)
	var plane := QuadMesh.new()
	plane.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = plane
	multimesh.instance_count = count
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(self)

func put(i: int, pos: Vector3, width: float, height := -1.0, lean := 0.0) -> void:
	var scale_x := maxf(width, 0.0001)
	var scale_y := scale_x if height < 0.0 else maxf(height, 0.0001)
	var axes := Basis(Vector3.BACK, lean) * Basis.from_scale(Vector3(scale_x, scale_y, 1))
	multimesh.set_instance_transform(i, Transform3D(axes, pos))
