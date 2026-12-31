class_name EBHitVfx
extends MultiMeshInstance3D

## One local batch of tapered facets. Each active record is a whole impact,
## not a node per spark. Coordinates in the drawings are camera-right / up.

const MAX_BURSTS := 10
const MAX_FACETS := 20
const SIDES := [-1.0, 1.0]

var _active_fx: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _used := 0
var _plane: Transform3D
var _tint: Color

func _init() -> void:
	# A short heel, long point and brighter spine give the blade ribbon's
	# additive glint without lights, textures or per-colour materials.
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3.ZERO, Vector3(0.28, 0.5, 0), Vector3.RIGHT,
		Vector3(0.28, -0.5, 0), Vector3(0.28, 0, 0),
	])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([
		Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.30),
		Color(0.55, 0.6, 0.7, 0.65), Color.WHITE,
	])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 4, 1, 2, 4, 2, 3, 4, 3, 0, 4])
	var facet := ArrayMesh.new()
	facet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = facet
	multimesh.instance_count = MAX_BURSTS * MAX_FACETS
	multimesh.visible_instance_count = 0

func _ready() -> void:
	set_process(not _active_fx.is_empty())

func spawn_sparks(world_pos: Vector3, color: Color, count: int = 16, speed: float = 6.5, delay := 0.0, swipe := Vector2.ZERO) -> void:
	if count <= 0:
		return
	# A shearing fan with a shorter backspray. Sample once, independent of combat RNG.
	var axis := _rng.randf_range(0.28, 0.94)
	if not swipe.is_zero_approx():
		# Screen Y increases downwards; the camera-facing mesh uses +Y up.
		axis = Vector2(swipe.x, -swipe.y).angle()
	elif _rng.randf() < 0.5:
		axis = PI - axis
	var rays := PackedVector2Array()
	var reach := clampf(speed / 7.5, 0.15, 1.1)
	for i in range(mini(count, MAX_FACETS)):
		var back := i % 3 == 2
		var angle := axis + _rng.randf_range(-0.54, 0.54) + (PI if back else 0.0)
		var length := _rng.randf_range(0.45, 1.0) * reach * (0.70 if back else 1.0)
		rays.append(Vector2.from_angle(angle) * length)
	_start(world_pos, color, 0.24, rays, delay, Vector2(swipe.x, -swipe.y).normalized() * reach)

func spawn_super_flash(world_pos: Vector3) -> void:
	_start(world_pos, Color(1.0, 0.89, 0.48), 0.26)

func _start(world_pos: Vector3, color: Color, life: float, rays := PackedVector2Array(), delay := 0.0, slash := Vector2.ZERO) -> void:
	if _active_fx.size() >= MAX_BURSTS:
		_active_fx.pop_front()
	_active_fx.append({
		"origin": world_pos, "color": color,
		"age": -maxf(0, delay), "life": life, "rays": rays, "slash": slash,
	})
	set_process(true)

func clear_effects() -> void:
	_active_fx.clear()
	_used = 0
	multimesh.visible_instance_count = 0
	set_process(false)

func _process(dt: float) -> void:
	update_batch(dt)

## A sword can land after this node's process tick. Submit the contact
## frame before hit stop, without advancing any existing effect's lifetime.
func update_batch(dt := 0.0) -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := camera.get_camera_transform() if camera else Transform3D.IDENTITY
	var span := 2.0 / camera.get_camera_projection().y.y if camera else 1.0
	var to_local_space := global_transform.affine_inverse() if is_inside_tree() else Transform3D.IDENTITY
	_used = 0
	for i in range(_active_fx.size() - 1, -1, -1):
		var fx := _active_fx[i]
		fx.age += dt
		if fx.age < 0.0:
			continue
		if fx.age >= fx.life:
			_active_fx.remove_at(i)
			continue

		var center: Vector3 = fx.origin
		var radius := 0.52
		if camera:
			var depth := (eye.origin - center).dot(eye.basis.z)
			if depth <= camera.near:
				continue
			# Pull out of the target's torso along the sight line. Keep depth
			# testing, and bound projected size for both clashes and giant duels.
			var bias := minf(0.85, (depth - camera.near) * 0.18)
			var height := span
			if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
				center += eye.basis.z * bias
			else:
				center = center.lerp(eye.origin, bias / depth)
				height *= depth - bias
			radius = clampf(radius, height * 0.095, height * 0.13)

		_plane = to_local_space * Transform3D(eye.basis.scaled(Vector3.ONE * radius), center)
		var t: float = fx.age / fx.life
		_tint = fx.color
		_tint.a *= 1.0 - smoothstep(0.32, 1.0, t)
		_draw_impact(fx, t)
	multimesh.visible_instance_count = _used
	if _active_fx.is_empty():
		set_process(false)

func _shard(a: Vector2, b: Vector2, width: float, strength := 1.0) -> void:
	var along := b - a
	var across := Vector2(-along.y, along.x).normalized() * width
	var axes := Basis(Vector3(along.x, along.y, 0), Vector3(across.x, across.y, 0), Vector3.BACK)
	var tint := _tint
	tint.a *= strength
	multimesh.set_instance_transform(_used, _plane * Transform3D(axes, Vector3(a.x, a.y, 0)))
	multimesh.set_instance_color(_used, tint)
	_used += 1

func _draw_impact(fx: Dictionary, t: float) -> void:
	var rays: PackedVector2Array = fx.rays
	if rays.is_empty():
		# Super attack: a short horizontal flash, not a cast of Light.
		var flash := 0.69 + 0.43 * smoothstep(0.0, 0.24, t)
		for side: float in SIDES:
			_shard(Vector2(-0.15 * side, 0), Vector2(flash * side, 0), 0.145 - 0.09 * t)
			_shard(Vector2(0, -0.08 * side), Vector2(0, 0.68 * side), 0.10 - 0.06 * t)
		for i in range(4):
			var ray := Vector2.from_angle(PI * 0.25 + i * PI * 0.5)
			_shard(ray * (0.22 + 0.36 * t), ray * (0.52 + 0.28 * t), 0.06)
		return
	var travel := 0.23 + 0.77 * t * (2.0 - t)
	var fall := Vector2(0, -0.28 * t * t)
	var slash: Vector2 = fx.slash
	for i in range(rays.size()):
		if i < 2 and not slash.is_zero_approx():
			# Spend two existing facets on a directional glint. The sparks
			# have barely separated when the first contact frame is held.
			var hot := 1.0 - smoothstep(0.0, 0.34, t)
			if hot > 0.0:
				var axis := slash if i == 0 else slash.orthogonal() * 0.36
				_shard(axis * -0.42, axis * 0.92, 0.065 * hot, hot)
			continue
		var tip := rays[i] * travel + fall
		var trail := (rays[i] + Vector2(0, -0.36 * t)) * (0.27 - 0.20 * t)
		_shard(tip - trail, tip, (0.042 if i % 4 == 0 else 0.024) * (1.0 - 0.7 * t))
