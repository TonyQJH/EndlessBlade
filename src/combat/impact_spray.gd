extends MultiMeshInstance3D

## Opaque cores over a translucent edge. Unlike the additive blade sparks
## these can darken bright armour. One reusable batch for all live impacts.
const TINTS := {
	"flesh": [Color("#500915"), Color("#b30e1e"), Color("#fc4833")],
	"stone": [Color("#483e35"), Color("#928270"), Color("#cebaa2")],
	"bone": [Color("#927858"), Color("#c9ac82"), Color("#ffe5c0")],
	"machine": [Color("#482e22"), Color("#b0562d"), Color("#ff9e50")],
	"spectral": [Color("#164443"), Color("#38aba0"), Color("#99fae5")],
}
var used := 0

func _init(budget: int) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3.ZERO, Vector3(0.62, 0.47, 0), Vector3(0.89, 0.34, 0),
		Vector3.RIGHT, Vector3(0.83, -0.44, 0), Vector3(0.53, -0.38, 0),
		Vector3(0.68, 0.11, 0),
	])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([
		Color(0.5, 0.4, 0.4, 0.14), Color.WHITE, Color(1.4, 1.2, 1.2),
		Color.WHITE, Color(0.62, 0.52, 0.50), Color(0.44, 0.40, 0.4, 0.78), Color.WHITE,
	])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 6, 1, 2, 6, 2, 3, 6, 3, 4, 6, 4, 5, 6, 5, 0, 6])
	var drop := ArrayMesh.new()
	drop.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = drop
	multimesh.instance_count = budget
	multimesh.visible_instance_count = 0

func scatter(plane: Transform3D, fx: Dictionary) -> void:
	var rays: PackedVector2Array = fx.rays
	var colors: Array = TINTS[fx.surface]
	var liquid: bool = fx.surface == "flesh"
	var mist: bool = fx.surface == "spectral"
	var t: float = fx.age / fx.flight
	var progress := t * (1.68 - 0.68 * t)
	var fade := 1.0 - smoothstep(0.48, 1.0, t)
	var gravity := -0.56 if mist else 1.43 if liquid else 1.15
	var hot := 1.0 - smoothstep(0.0, 0.26, t)
	for i in rays.size():
		var ray := rays[i]
		var weight := 0.68 + 0.14 * (i % 5)
		var fall := Vector2.DOWN * gravity * weight
		var arc := ray * (1.42 if liquid else 0.92) + Vector2.UP * 0.29
		# In the camera plane +Y is up. The opening spray is already
		# separated on the held frame, then curls down under gravity.
		var reach: float = 0.40 + 0.28 * fx.force
		if liquid and i % 3 == 0:
			reach += 0.27
		var end := ray * reach + arc * progress - fall * t * t
		var axis := (arc - fall * 2.0 * t).normalized()
		var width := (0.063 if i % 4 == 0 else 0.031) * weight * (1.0 + 0.50 * hot)
		var length := width * (1.5 + 0.57 * (i % 3))
		if liquid or mist:
			length += hot * (0.55 if i % 4 == 0 else 0.22) * ray.length()
		else:
			axis = axis.rotated(t * (6.0 + float(i % 4)))
			width *= 1.45
		var tint: Color = colors[2 if i % 5 == 1 else i % 2].srgb_to_linear()
		tint.a = fade * (0.54 if mist else 0.98)
		var a := Vector3(axis.x, axis.y, 0)
		var axes := Basis(a * length, Vector3(-axis.y, axis.x, 0) * width, Vector3.BACK)
		var start := Vector3(end.x, end.y, 0.025 * weight) - a * length
		multimesh.set_instance_transform(used, plane * Transform3D(axes, start))
		multimesh.set_instance_color(used, tint)
		used += 1
