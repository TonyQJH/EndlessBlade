class_name EBHitVfx
extends MultiMeshInstance3D

## One local batch of tapered facets. Each active record is a whole impact,
## not a node per spark. Coordinates in the drawings are camera-right / up.

const Spell := preload("res://src/core/types.gd").SpellId
const MAX_BURSTS := 10
const MAX_FACETS := 20 # Per burst; the largest spell uses 6 forks of 3.
const SIDES := [-1.0, 1.0]
const SPELLS := { # Tint, lifetime in seconds.
	Spell.FIRE: [Color(1.0, 0.29, 0.055), 0.31],
	Spell.ICE: [Color(0.38, 0.85, 1.0), 0.32],
	Spell.SHOCK: [Color(0.56, 0.67, 1.0), 0.20],
	Spell.POISON: [Color(0.31, 0.91, 0.15), 0.36],
	Spell.HEAL: [Color(0.24, 1.0, 0.57), 0.40],
	Spell.SHIELD: [Color(0.31, 0.66, 1.0), 0.34],
	Spell.LIGHT: [Color(1.0, 0.89, 0.48), 0.26],
	Spell.DARK: [Color(0.63, 0.16, 1.0), 0.34],
}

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

func spawn_sparks(world_pos: Vector3, color: Color, count: int = 16, speed: float = 6.5) -> void:
	if count <= 0:
		return
	# A shearing fan with a shorter backspray. Sample once, independent of combat RNG.
	var axis := _rng.randf_range(0.28, 0.94)
	if _rng.randf() < 0.5:
		axis = PI - axis
	var rays := PackedVector2Array()
	var reach := clampf(speed / 7.5, 0.15, 1.1)
	for i in range(mini(count, MAX_FACETS)):
		var back := i % 3 == 2
		var angle := axis + _rng.randf_range(-0.54, 0.54) + (PI if back else 0.0)
		var length := _rng.randf_range(0.45, 1.0) * reach * (0.70 if back else 1.0)
		rays.append(Vector2.from_angle(angle) * length)
	_start(world_pos, Spell.NONE, color, 0.24, rays)

func spawn_spell_burst(world_pos: Vector3, spell_id: int) -> void:
	if SPELLS.has(spell_id):
		_start(world_pos, spell_id, SPELLS[spell_id][0], SPELLS[spell_id][1])

func _start(world_pos: Vector3, spell_id: int, color: Color, life: float, rays := PackedVector2Array()) -> void:
	if _active_fx.size() >= MAX_BURSTS:
		_active_fx.pop_front()
	_active_fx.append({
		"origin": world_pos, "spell_id": spell_id, "color": color,
		"age": 0.0, "life": life, "rays": rays,
	})
	set_process(true)

func clear_effects() -> void:
	_active_fx.clear()
	_used = 0
	multimesh.visible_instance_count = 0
	set_process(false)

func _process(dt: float) -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := camera.get_camera_transform() if camera else Transform3D.IDENTITY
	var span := 2.0 / camera.get_camera_projection().y.y if camera else 1.0
	var to_local_space := global_transform.affine_inverse() if is_inside_tree() else Transform3D.IDENTITY
	_used = 0
	for i in range(_active_fx.size() - 1, -1, -1):
		var fx := _active_fx[i]
		fx.age += dt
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
	var snap := smoothstep(0.0, 0.24, t)
	match fx.spell_id:
		Spell.NONE:
			var travel := 0.23 + 0.77 * t * (2.0 - t)
			var fall := Vector2(0, -0.28 * t * t)
			var rays: PackedVector2Array = fx.rays
			for i in range(rays.size()):
				var tip := rays[i] * travel + fall
				var trail := (rays[i] + Vector2(0, -0.36 * t)) * (0.27 - 0.20 * t)
				_shard(tip - trail, tip, (0.042 if i % 4 == 0 else 0.024) * (1.0 - 0.7 * t))
		Spell.FIRE:
			# Split flame, bent spine and two embers racing the crest.
			var base := Vector2(-0.04, -0.43 + 0.43 * t)
			var rise := 0.66 + 0.34 * snap
			_shard(base, base + Vector2(0.26, 0.72 * rise), 0.39 - 0.16 * t)
			_shard(base + Vector2(0.09, 0.24), base + Vector2(-0.19 + 0.24 * t, 1.18 * rise), 0.22)
			_shard(base, base + Vector2(-0.49, 0.78 * rise), 0.19)
			_shard(base + Vector2(0.09, 0.07), base + Vector2(0.55, 0.63 * rise), 0.15)
			for side: float in SIDES:
				var ember := base + Vector2(0.34 * side, 0.68 + 0.36 * t + 0.08 * side)
				_shard(ember, ember + Vector2(0.04, 0.15), 0.055)
		Spell.ICE:
			# Six forks fracture outwards, leaving the impact centre clear.
			for i in range(6):
				var ray := Vector2.from_angle(PI * 0.5 + TAU * i / 6.0)
				var arm := ray * (0.63 + 0.26 * snap + 0.15 * t)
				_shard(arm * (0.03 + 0.43 * t * t), arm, 0.095)
				for side: float in SIDES:
					_shard(arm * 0.48, arm * 0.72 + arm.orthogonal() * side * 0.20, 0.057)
		Spell.SHOCK:
			# A descending broken lance with two off-axis discharges.
			var kink := Vector2(-0.21, 0.01 - 0.18 * t)
			var knee := kink + Vector2(0.43, 0.13)
			_shard(kink + Vector2(-0.06, -0.10), Vector2(0.33, 1.01 - 0.38 * t), 0.16)
			_shard(kink - Vector2(0.07, 0.02), knee + Vector2(0.10, 0.03), 0.105)
			_shard(knee + Vector2(0.06, 0.10), Vector2(-0.32, -0.58 - 0.47 * snap), 0.15)
			_shard(kink, kink + Vector2(-0.43, 0.16), 0.069)
			_shard(knee, knee + Vector2(0.49, -0.26), 0.064)
		Spell.POISON:
			# Crossed barbs shedding uneven, heavy drops.
			for side: float in SIDES:
				_shard(Vector2(-0.50 * side, 0.46), Vector2(0.56 * side, -0.39), 0.18)
				var drop := Vector2(side * 0.45, -0.43 - (0.47 + side * 0.14) * t * t)
				_shard(drop, drop + Vector2(0, 0.26 + 0.13 * t), 0.14)
			_shard(Vector2(0, -0.46 - 0.58 * t * t), Vector2.ZERO, 0.17)
		Spell.HEAL:
			# A small cross rises between two cupped leaves.
			var core := Vector2(0, -0.19 + 0.63 * t)
			for side: float in SIDES:
				_shard(core, core + Vector2(0.42 * side, 0), 0.19)
				_shard(core, core + Vector2(0, 0.42 * side), 0.19)
				var leaf := Vector2(side * (0.47 + 0.15 * snap), -0.41 + 0.40 * t)
				_shard(leaf, leaf + Vector2(-0.47 * side, -0.29), 0.11)
				_shard(leaf, leaf + Vector2(0.09 * side, 0.64), 0.13)
		Spell.SHIELD:
			# Two chamfered plates lock together around a central ridge.
			for side: float in SIDES:
				var gap := Vector2(side * 0.22 * (1.0 - snap), 0)
				var shoulder := gap + Vector2(side * 0.65, 0.43)
				var hip := gap + Vector2(side * 0.51, -0.28)
				_shard(shoulder, gap + Vector2(0, 0.68), 0.12)
				_shard(shoulder, hip, 0.15)
				_shard(hip, gap + Vector2(0, -0.82), 0.13)
			_shard(Vector2(0, 0.54), Vector2(0, -0.60), 0.10, snap)
		Spell.LIGHT:
			# A horizontal flash cuts across four detached, drifting glints.
			var flash := 0.69 + 0.43 * snap
			for side: float in SIDES:
				_shard(Vector2(-0.15 * side, 0), Vector2(flash * side, 0), 0.145 - 0.09 * t)
				_shard(Vector2(0, -0.08 * side), Vector2(0, 0.68 * side), 0.10 - 0.06 * t)
			for i in range(4):
				var ray := Vector2.from_angle(PI * 0.25 + i * PI * 0.5)
				_shard(ray * (0.22 + 0.36 * t), ray * (0.52 + 0.28 * t), 0.06)
		Spell.DARK:
			# Three hooked vanes twist inwards around an empty pupil.
			for i in range(3):
				var arm := Vector2.from_angle(TAU * i / 3.0 + 0.53 - 1.14 * t) * (1.0 - 0.58 * t)
				var tangent := arm.orthogonal()
				var elbow := arm * 0.67
				_shard(elbow - tangent * 0.14, arm * 0.36 + tangent * 0.82, 0.20)
				_shard(elbow + tangent * 0.12, arm * 0.29 - tangent * 0.39, 0.24)
