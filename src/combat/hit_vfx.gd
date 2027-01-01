class_name EBHitVfx
extends MultiMeshInstance3D

## One local batch of tapered facets. Each active record is a whole impact,
## not a node per spark. Coordinates in the drawings are camera-right / up.

const El := EBTypes.Element
const Palette := preload("res://src/combat/edge_palette.gd")
const Spray := preload("res://src/combat/impact_spray.gd")
const MAX_BURSTS := 10
const MAX_FACETS := 20
const SIDES := [-1.0, 1.0]

var _active_fx: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _used := 0
var _plane: Transform3D
var _tint: Color
var _flash := OmniLight3D.new()
var _spray: Spray
var blood_enabled := true
var motion_rate := 1.0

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
	_flash.visible = false
	_flash.shadow_enabled = false
	_flash.omni_attenuation = 0.75
	add_child(_flash)
	set_process(not _active_fx.is_empty())

func spawn_sparks(world_pos: Vector3, color: Color, count: int = 16, speed: float = 6.5,
		delay := 0.0, swipe := Vector2.ZERO, force := 0.0, element := EBTypes.Element.NONE,
		resisted := false, drain_to := Vector3.INF, surface := "") -> void:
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
	var spread := 0.54 if force <= 0.0 else (1.65 if swipe.is_zero_approx() else 1.04)
	for i in range(mini(count, MAX_FACETS)):
		var back := i % 3 == 2
		var angle := axis + _rng.randf_range(-spread, spread) + (PI if back else 0.0)
		var length := _rng.randf_range(0.45, 1.0) * reach * (0.70 if back else 1.0)
		rays.append(Vector2.from_angle(angle) * length)
	var siphon := element == El.DRAIN and not resisted and drain_to.is_finite()
	var life := 0.22 if resisted else (0.32 if siphon else (0.28 if element else 0.24))
	_start(world_pos, color, life, rays, delay, Vector2(swipe.x, -swipe.y).normalized() * reach,
		force, element, resisted, drain_to if siphon else Vector3.INF, surface)

func spawn_super_flash(world_pos: Vector3, delay := 0.0) -> void:
	_start(world_pos, Color(1.0, 0.89, 0.48), 0.26, PackedVector2Array(), delay)

## A knee, heavy boot or falling shoulder kicks grit off the paving.
## Zero light lifetime: this is a low spray, not a second blade flash.
func scuff(point: Vector3, weight: float) -> void:
	var chips := PackedVector2Array()
	for i in range(5 + roundi(9.0 * weight)):
		var side := 1.0 if i % 2 else -1.0
		chips.append(Vector2(side * _rng.randf_range(0.21, 1.17), _rng.randf_range(0.03, 0.47)) * (0.47 + weight))
	_start(point, Color.TRANSPARENT, 0.0, chips, 0.0, Vector2.ZERO, 0.0, El.NONE, false, Vector3.INF, "stone")
	update_batch()

## A just-emptied MultiMesh can still be culled at its previous location
## on the first rendered contact. Bound this duel before any hit is sent.
func frame_duel(hero: Vector3, foe: Vector3) -> void:
	custom_aabb = AABB(to_local(hero), Vector3.ZERO).expand(to_local(foe)).grow(5.0)
	_prepare_spray()
	_spray.custom_aabb = custom_aabb

func _prepare_spray() -> void:
	if not _spray:
		_spray = Spray.new(MAX_BURSTS * MAX_FACETS)
		add_child(_spray)

func _start(world_pos: Vector3, color: Color, life: float, rays := PackedVector2Array(),
		delay := 0.0, slash := Vector2.ZERO, force := 0.0, element := El.NONE,
		resisted := false, drain_to := Vector3.INF, surface := "") -> void:
	if _active_fx.size() >= MAX_BURSTS:
		_active_fx.pop_front()
	var spray := Spray.TINTS.has(surface) and (surface != "flesh" or blood_enabled)
	if spray:
		_prepare_spray()
	_active_fx.append({
		"origin": world_pos, "color": color,
		"age": -maxf(0, delay), "life": life, "rays": rays, "slash": slash, "force": clampf(force, 0.0, 1.0),
		"element": element, "resisted": resisted, "drain_to": drain_to,
		"surface": surface, "spray": spray, "flight": maxf(life, 0.33 + 0.10 * force) if spray else life,
	})
	set_process(true)

func clear_effects() -> void:
	_active_fx.clear()
	_flash.visible = false
	if _spray:
		_spray.multimesh.visible_instance_count = 0
		_spray.used = 0
	motion_rate = 1.0
	custom_aabb = AABB()
	_used = 0
	multimesh.visible_instance_count = 0
	set_process(false)

func _process(dt: float) -> void:
	update_batch(dt * motion_rate)

## A sword can land after this node's process tick. Submit the contact
## frame before hit stop, without advancing any existing effect's lifetime.
func update_batch(dt := 0.0) -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := camera.get_camera_transform() if camera else Transform3D.IDENTITY
	var span := 2.0 / camera.get_camera_projection().y.y if camera else 1.0
	var to_local_space := global_transform.affine_inverse() if is_inside_tree() else Transform3D.IDENTITY
	_used = 0
	if _spray:
		_spray.used = 0
	var brightest := 0.0
	for i in range(_active_fx.size() - 1, -1, -1):
		var fx := _active_fx[i]
		fx.age += dt
		if fx.age < 0.0:
			continue
		if fx.age >= fx.flight:
			_active_fx.remove_at(i)
			continue

		var center: Vector3 = fx.origin
		var enchanted: bool = fx.element != El.NONE
		var ink: Color = Palette.EDGE[fx.element] if enchanted and not fx.resisted else fx.color
		var radius := 0.52
		if camera:
			var depth := (eye.origin - center).dot(eye.basis.z)
			if depth <= camera.near:
				continue
			# One reflection shared by overlapping hits. Put the light in
			# front of the metal rather than inside the other fighter.
			var energy: float = fx.force * (1.0 - smoothstep(0.010, 0.085, fx.age))
			if fx.resisted:
				energy *= 0.45
			if energy > brightest:
				brightest = energy
				_flash.global_position = center + center.direction_to(eye.origin) * minf(depth * 0.12, 0.42)
				_flash.light_color = ink
				_flash.light_energy = energy * (1.60 + 1.16 * energy)
				_flash.omni_range = 0.98 + 0.82 * energy
			# Pull out of the target's torso along the sight line. Keep depth
			# testing, and bound projected size for both clashes and giant duels.
			var bias := minf(0.85, (depth - camera.near) * 0.18)
			if enchanted:
				# The shield's strike point is on its far face. Keep the
				# camera-space centre, move flecks past the raised rim.
				bias = minf(1.05, (depth - camera.near) * 0.28)
			var height := span
			if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
				center += eye.basis.z * bias
			else:
				center = center.lerp(eye.origin, bias / depth)
				height *= depth - bias
			radius = clampf(radius, height * 0.095, height * 0.13)

		radius *= 1.0 + 0.50 * fx.force
		_plane = to_local_space * Transform3D(eye.basis.scaled(Vector3.ONE * radius), center)
		if fx.spray and (blood_enabled or fx.surface != "flesh"):
			_spray.scatter(_plane, fx)
		if fx.age >= fx.life:
			continue
		var t: float = fx.age / fx.life
		var siphon: bool = fx.drain_to.is_finite() and (not camera or not camera.is_position_behind(fx.drain_to))
		var drain: Vector3 = to_local_space * fx.drain_to - _plane.origin if siphon else Vector3.ZERO
		# Additive MultiMesh colours are linear, unlike the UI palette.
		_tint = ink.srgb_to_linear() if enchanted else ink
		_tint.a *= 1.0 - smoothstep(0.60 if siphon else 0.32, 1.0, t)
		_draw_impact(fx, t, drain)
	_flash.visible = brightest > 0.0
	multimesh.visible_instance_count = _used
	if _spray:
		_spray.multimesh.visible_instance_count = _spray.used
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

func _draw_impact(fx: Dictionary, t: float, drain: Vector3) -> void:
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
	if fx.resisted:
		# Break a short ripple into tangential flecks on the shield face.
		var radius := 0.28 + 0.14 * t * (2.0 - t)
		var arc := minf(0.65, TAU * 0.91 / rays.size()) * (1.0 - 0.75 * t)
		for i in rays.size():
			var rim := Vector2.from_angle(i * TAU / rays.size() + 0.23 * t) * radius
			_shard(rim, rim.rotated(arc), 0.09 - 0.055 * t)
		return
	var force: float = fx.force
	var slash: Vector2 = fx.slash
	var glints := 3 if force > 0.0 else (0 if slash.is_zero_approx() else 2)
	var enchanted: bool = fx.element >= El.FIRE and fx.element <= El.DRAIN
	if enchanted:
		# Leave room for a complete bolt even on a small hit.
		glints = mini(glints, maxi(0, rays.size() - 4))
	var hot := 1.0 - smoothstep(0.0, 0.29 if force > 0.0 else 0.34, t)
	if glints > 0 and hot > 0.0:
		_draw_glint(slash, force, hot * (0.58 if enchanted else 1.0), mini(glints, rays.size()))
	if enchanted:
		_draw_element(fx.element, rays, rays.size() - glints, t, drain)
		return
	# A glancing highlight on a wet cut, not a second shower of steel.
	var flecks := mini(6, rays.size()) if fx.spray and fx.surface == "flesh" else rays.size()
	# Short, hot leading flecks followed by a colder, wider fan. The
	# direction is the actual stroke, including shallow counter swipes.
	var drive := 1.0 - pow(1.0 - t, 2.0 + 1.4 * force)
	var travel := lerpf(0.22 + force * 0.26, 0.98 + force * 0.69, drive)
	var fall := Vector2(0, -(0.28 + force * 0.31) * t * t)
	for i in range(glints, flecks):
		var along := slash * (0.36 * force if i % 3 else -0.17 * force)
		var jet := rays[i] + along
		var tip := jet * travel + fall * (0.70 + (i % 5) * 0.15)
		var tail := 0.23 + (0.13 if i % 3 == 0 else 0.26) * force - 0.20 * t
		var trail := (jet + Vector2(0, -0.36 * t)) * tail
		_shard(tip - trail, tip, (0.046 if i % 4 == 0 else 0.027) * (1.0 + force * 0.52 - 0.7 * t))

func _draw_element(element: int, rays: PackedVector2Array, count: int, t: float, drain: Vector3) -> void:
	var spread := t * (2.0 - t)
	if element == El.SHOCK:
		# Snap the bends between poses, never reroll them during hit stop.
		var polarity := 0.14 if floori(t * 7) % 2 == 0 else -0.14
		for first in range(0, count, 4):
			var steps := mini(4, count - first)
			var bolt := rays[first] * (1.09 + 0.44 * spread)
			var bend := bolt.orthogonal() * polarity
			polarity = -polarity
			var previous := Vector2.ZERO
			for j in range(1, steps + 1):
				var joint := bolt * (float(j) / steps)
				if j < steps:
					joint += bend
					bend = -bend
				_shard(previous, joint, 0.082 - 0.011 * j)
				previous = joint
		return
	if element == El.DRAIN:
		# Stagger the beads in 3D so the return also works across depth.
		# Without an actual heal the same beads just close on the wound.
		var wound := _plane.origin
		var moving := not drain.is_zero_approx()
		var axis := _plane.basis.inverse() * drain if moving else Vector3.ZERO
		var wake := Vector2(axis.x, axis.y).limit_length(3.0) * 0.10
		for i in count:
			var u := smoothstep(0.06, 0.66, t - 0.052 * (i % 5))
			_plane.origin = wound + drain * u
			var lift := sin(PI * u) if moving else 0.0
			var offset := rays[i] * (0.53 - 0.47 * u)
			var bead := offset + Vector2(0, 0.34 * lift)
			_shard(bead, bead + offset * 0.48 - wake * lift, 0.10 - 0.05 * u)
		_plane.origin = wound
		return
	for i in count:
		var ray := rays[i]
		match element:
			El.FIRE:
				var sway := sin(i * 2.4 + 8.0 * t)
				var ember := Vector2(ray.x * (0.55 + 0.55 * spread) + 0.10 * sway,
					ray.y * 0.40 + (0.55 + ray.length()) * t)
				var flame := (0.64 if i % 3 == 0 else 0.32) * (1.0 - 0.75 * t)
				_shard(ember, ember + Vector2(0.13 * sway, flame), 0.05 + 0.26 * flame)
			El.ICE:
				var base := ray * (0.05 + 0.50 * t * t)
				var spike := ray * (0.86 + 0.57 * spread)
				_shard(base, spike, (0.16 if i % 3 == 0 else 0.088) * (1.0 - 0.55 * t))
			El.POISON:
				var drop := ray * (0.36 + 0.62 * spread) + Vector2(0, t * (0.42 - 1.98 * t))
				var size := 0.075 + 0.023 * (i % 3)
				_shard(drop, drop + Vector2(-0.06 * ray.x, size * (1.18 + 1.2 * t)), size)
			El.LIGHT:
				var spoke := Vector2.from_angle(i * TAU / count)
				var length := (1.05 if i % 2 == 0 else 0.57) * (1.0 + 0.35 * spread)
				_shard(spoke * (0.03 + 0.44 * t * t), spoke * length, 0.085 - 0.052 * t)
			El.DARK:
				var rim := Vector2.from_angle(i * TAU / count + 3.9 * t)
				rim *= (0.58 + 0.42 * ray.length()) * (1.0 - 0.93 * t)
				_shard(rim, rim.rotated(0.55) * 0.66, 0.11 - 0.065 * t)

func _draw_glint(slash: Vector2, force: float, hot: float, count: int) -> void:
	# A shearing white edge on a cut, a shorter crossed glint for steel.
	# All three facets come out of the existing spark budget.
	var metal := slash.is_zero_approx()
	var axis := Vector2(0.49, 0.10) if metal else slash
	axis *= (0.78 + force * 0.59) * (1.0 + (1.0 - hot) * 0.32)
	var color := _tint
	_tint = color.lerp(Color.WHITE, 0.87)
	_shard(axis * -0.46, axis * 0.89, (0.055 + 0.042 * force) * hot, hot)
	_tint = color
	if count >= 2:
		if metal:
			var cross := axis.orthogonal() * 0.81
			_shard(-cross * 0.68, cross, 0.061 * hot, hot)
		else:
			var shear := axis.rotated(0.16 + 0.14 * (1.0 - hot))
			_shard(-shear * 0.71, shear * 0.42, 0.046 * hot, 0.74 * hot)
	if count >= 3:
		_shard(axis * -0.32, axis * 0.48, (0.16 + 0.24 * force) * hot, 0.40 * hot)
