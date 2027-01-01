class_name EBBladeTrail
extends MeshInstance3D

## A broad translucent wake follows the cutting edge. A narrow camera-facing
## filament keeps the tip readable when the blade points straight at the lens.

const MAX_SAMPLES := 20
const SAMPLE_LIFE := 0.135
const Palette := preload("res://src/combat/edge_palette.gd")

var _samples: Array[Dictionary] = [] # [{base: Vector3, tip: Vector3, age: float}]
var _mesh: ImmediateMesh
var _mat: StandardMaterial3D
var _fresh := false
var _primed := false
var _power := 1.0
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
	_mat.vertex_color_is_srgb = true
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	top_level = true

func begin_swing(tint: Color, power: float) -> void:
	clear_trail()
	trail_color = tint
	_power = power
	emitting = true

func push_segment(base_pos: Vector3, tip_pos: Vector3, cutting := true) -> void:
	if not emitting:
		return
	if not cutting:
		# Replace the start point during the backswing instead of drawing
		# a second slash in the opposite direction.
		_samples.clear()
	_samples.append({"base": base_pos, "tip": tip_pos, "age": 0.0})
	_fresh = true
	while _samples.size() > MAX_SAMPLES:
		_samples.pop_front()

func clear_trail() -> void:
	_samples.clear()
	_fresh = false
	_primed = false
	_mesh.clear_surfaces()

## The coloured fringe is attached to this frame's leading hand. Keep
## the white/amber/red defensive tell visible down the middle. No history
## here: a feint or a raised sword should never paint a second cut.
func prime(start: Vector3, tip: Vector3, element: int, phase: float) -> void:
	clear_trail()
	emitting = false
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var along := tip - start
	var facing := tip.direction_to(camera.global_position)
	var across := along.cross(facing).normalized()
	if across.is_zero_approx():
		return
	_primed = true
	var ink: Color = Palette.EDGE[element]
	var heat := smoothstep(0.02, 0.44, phase)
	var span := clampf(along.length() * 0.073, 0.042, 0.095)
	start += facing * 0.026
	# A continuous, tapered halo leaves the shape of the actual blade
	# intact. One brighter pulse travels from the guard toward the point.
	for side: float in [-1.0, 1.0]:
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in 13:
			var u := i / 12.0
			var pulse := 1.0 - smoothstep(0.0, 0.28, absf(u - phase))
			var taper := smoothstep(0.0, 0.23, u) * (1.0 - smoothstep(0.78, 1.0, u))
			var at := start + along * u
			var edge := across * side * span * taper
			_pair(at + edge * 0.18, at + edge * (0.99 + 0.52 * pulse),
				Color(ink, heat * (0.60 + 0.38 * pulse)), Color(ink, 0.0))
		_mesh.surface_end()

## The duel samples and submits the ribbon in order. A node process after
## the duel would lose the last sample when both rigs enter hit stop.
func update_ribbon(dt: float) -> void:
	if _primed:
		clear_trail()
	if _samples.is_empty():
		return
	# The newest socket was just sampled this frame. Aging it immediately
	# removed most of the bright leading edge at 30 fps.
	var age := dt if emitting else dt * 1.55
	for i in _samples.size() - int(_fresh):
		_samples[i].age += age
	_fresh = false
	while not _samples.is_empty() and _samples[0].age >= SAMPLE_LIFE:
		_samples.pop_front()
	_mesh.clear_surfaces()
	if _samples.size() < 2:
		return

	var camera := get_viewport().get_camera_3d()
	var eye := camera.get_camera_transform().origin if camera else Vector3.ZERO
	var hot := trail_color.lerp(Color.WHITE, 0.67)
	var last := _samples.size() - 1
	# Subdivide long spans along the arc instead of cutting flat corners
	# between fast frames. Only the outer portion of the blade paints a fan.
	for band in 3:
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in last:
			var a := _samples[i]
			var b := _samples[i + 1]
			var pre: Vector3 = _samples[maxi(0, i - 1)].tip
			var post: Vector3 = _samples[mini(last, i + 2)].tip
			var distance: float = a.tip.distance_to(b.tip)
			var steps := clampi(ceili(distance / 0.16), 1, 4)
			var speed := distance / maxf(a.age - b.age, 0.001)
			for j in range(0 if i == 0 else 1, steps + 1):
				var u := float(j) / steps
				var tip: Vector3 = a.tip.cubic_interpolate(b.tip, pre, post, u)
				var life := 1.0 - lerpf(a.age, b.age, u) / SAMPLE_LIFE
				var alpha := _power * life * sqrt(life) * smoothstep(0.6, 5.0, speed) * trail_color.a
				var inside: Vector3 = a.base.lerp(b.base, u) - tip
				var edge := inside.limit_length(0.58) * (0.61 * sqrt(life))
				var tangent: Vector3 = (b.tip - pre).lerp(post - a.tip, u)
				var normal := tangent.cross(eye - tip).normalized() * (0.014 * sqrt(life) * _power)
				match band:
					0:
						_pair(tip + edge, tip, Color(trail_color, 0.0), Color(trail_color, 0.42 * alpha))
					1:
						_pair(tip - normal * 3.0, tip + normal * 3.0, Color(trail_color, 0.0), Color(trail_color, 0.20 * alpha))
					2:
						_pair(tip - normal, tip + normal, Color(hot, 0.16 * alpha), Color(hot, 0.91 * alpha))
		_mesh.surface_end()

func _pair(a: Vector3, b: Vector3, start: Color, finish: Color) -> void:
	_mesh.surface_set_color(start)
	_mesh.surface_add_vertex(a)
	_mesh.surface_set_color(finish)
	_mesh.surface_add_vertex(b)
