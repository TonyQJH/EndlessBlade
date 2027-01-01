extends SceneTree

## Standalone: godot --headless --fixed-fps 60 --script res://tests/test_hit_vfx.gd
const El := EBTypes.Element
const ELEMENTS := [El.FIRE, El.ICE, El.SHOCK, El.POISON, El.LIGHT, El.DARK, El.DRAIN]

# The dummy renderer has no GPU readback. Observe the same centre lines sent
# to the real batch. The separate casting layer is tested in test_spell_vfx.gd.
class Probe:
	extends "res://src/combat/hit_vfx.gd"
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()

	func _shard(a: Vector2, b: Vector2, width: float, strength := 1.0) -> void:
		points.append(_plane * Vector3(a.x, a.y, 0))
		points.append(_plane * Vector3(b.x, b.y, 0))
		widths.append(width * _plane.basis.x.length())
		super._shard(a, b, width, strength)

	func sample(dt := 0.0) -> void:
		points.clear()
		widths.clear()
		update_batch(dt)

	func centroid() -> Vector3:
		var sum := Vector3.ZERO
		for point in points:
			sum += point
		return sum / maxi(1, points.size())

var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func _test_elements(fx: Probe) -> void:
	# Same tint, same fan and no edge glint: the geometry itself must read.
	for element in ELEMENTS:
		fx._rng.seed = 61
		var origin := Vector3(2, 1, -3) if element == El.DRAIN else Vector3.ZERO
		fx.spawn_sparks(origin, Color.WHITE, 12, 7.5, 0.0, Vector2.ZERO, 0.0, element)
		fx.sample()
		var hit := fx._active_fx[0]
		var start := fx.points.duplicate()
		var center := fx.centroid()
		_expect(fx._active_fx.size() == 1 and hit.element == element and not hit.resisted
			and start.size() == 24, "Element %d owns one 12-facet impact" % element)
		fx.sample()
		_expect(fx.points == start, "Element %d stays still in hit stop" % element)
		fx.sample(hit.life * 0.64)
		var late := fx.centroid()
		_expect(late.is_finite() and fx.points.size() == start.size(), "Element %d remains finite and bounded" % element)
		match element:
			El.FIRE:
				_expect(start[1].y > start[0].y and late.y > center.y + 0.20, "Flame tips and embers rise")
			El.ICE:
				_expect(fx.widths[0] > 0.04 and fx.points[1].length() > start[1].length()
					and fx.points[1].is_equal_approx(start[1].normalized() * fx.points[1].length()), "Broad icicles grow on fixed axes")
			El.SHOCK:
				var a := start[1] - start[0]
				var b := start[3] - start[2]
				var c := start[5] - start[4]
				_expect(start[1] == start[2] and start[3] == start[4] and a.cross(b).z * b.cross(c).z < 0,
					"Lightning joins consecutive facets in a zigzag")
			El.POISON:
				_expect(start[0].distance_to(start[1]) < 1.6 * fx.widths[0] and late.y < center.y - 0.08,
					"Squat drops fall below the splash")
			El.LIGHT:
				_expect(start[1].is_equal_approx(-start[13]) and start[1].length() > 1.5 * start[3].length(),
					"Sunburst has opposite, alternating long and short rays")
			El.DARK:
				_expect(start[0].dot(fx.points[0]) < 0 and fx.points[0].length() < start[0].length() * 0.5,
					"Dark fragments rotate and close inward")
			El.DRAIN:
				_expect(hit.drain_to == Vector3.INF and fx.points[0].distance_to(origin) < start[0].distance_to(origin) * 0.3
					and late.distance_to(origin) < 0.12, "Without healing, drain beads stay on the wound")
		fx.sample(hit.life)
		_expect(fx._active_fx.is_empty() and fx.points.is_empty() and not fx.is_processing(),
			"Element %d expires without a lingering batch" % element)

func _test_transfer(fx: Probe, camera: Camera3D) -> void:
	var near := camera.to_global(Vector3(0.5, 0.4, -2.1))
	var far := camera.to_global(Vector3(-0.7, 0, -3.6))
	for wound: Vector3 in [near, far]:
		var attacker := far if wound == near else near
		fx.spawn_sparks(wound, Color.RED, 18, 7.5, 0.03, Vector2.DOWN, 0.8, El.DRAIN, false, attacker)
		var life: float = fx._active_fx[0].life
		fx.sample()
		_expect(fx.points.is_empty() and not fx._flash.visible, "No drain before the delayed hit")
		fx.sample(0.03)
		var start := fx.to_global(fx.centroid())
		fx.sample(life * 0.47)
		var middle := fx.to_global(fx.centroid())
		fx.sample(life * 0.41)
		var end := fx.to_global(fx.centroid())
		var path := attacker - start
		var progress := (middle - start).dot(path) / path.length_squared()
		_expect(camera.unproject_position(start).distance_to(camera.unproject_position(wound)) < root.get_visible_rect().size.y * 0.08
			and progress > 0.2 and progress < 0.8 and end.distance_to(attacker) < 0.10,
			"Drain travels from contact to the attacker's world position in either direction")
		fx.sample(life * 0.2)
		_expect(fx._active_fx.is_empty() and not fx.is_processing(), "Transfer expires after arrival")

	fx.spawn_sparks(far, Color.SKY_BLUE, 20, 7.5, 0.0, Vector2.LEFT, 1.0, El.DRAIN, true, near)
	fx.sample()
	var ward := fx._active_fx[0]
	_expect(ward.resisted and ward.element == El.DRAIN and ward.drain_to == Vector3.INF
		and fx._flash.light_color == Color.SKY_BLUE, "Resistance takes precedence over a return target and uses the shield tint")
	fx.sample(ward.life * 0.65)
	var extent := 0.0
	for p in fx.points:
		var delta := camera.unproject_position(fx.to_global(p)) - camera.unproject_position(far)
		extent = maxf(extent, delta.length() / root.get_visible_rect().size.y)
	_expect(extent > 0.01 and extent < 0.085, "Resisted shards stay on the guard, not the attacker")
	fx.sample(ward.life * 0.4)
	_expect(fx.points.is_empty() and not fx._flash.visible and not fx.is_processing(), "Guard ripple dissipates cleanly")

func _test_element_budget(fx: Probe, origin: Vector3) -> void:
	for i in 30:
		fx.spawn_sparks(origin, Color.WHITE, 100, 8.0, 0.0, Vector2.RIGHT, 1.0, ELEMENTS[i % ELEMENTS.size()])
	fx.sample()
	_expect(fx._active_fx.size() == 10 and fx.points.size() == 400 and fx.multimesh.visible_instance_count == 200
		and fx.get_child_count() == 1 and fx._flash.visible, "Ten enchanted hits share one light and 200 facets including glints")
	fx.spawn_sparks(origin, Color.RED, 20, 6.0, 0.2, Vector2.LEFT, 1.0, El.DRAIN, false, origin + Vector3.LEFT)
	fx.clear_effects()
	fx.sample(0.25)
	_expect(fx.points.is_empty() and not fx._flash.visible and not fx.is_processing(), "Restart cancels active and pending enchantments")
	for count in range(1, 5):
		fx.spawn_sparks(origin, Color.WHITE, count, 6.0, 0.0, Vector2.UP, 0.8, El.SHOCK)
	fx.sample()
	_expect(fx.points.size() == 20 and fx.multimesh.visible_instance_count == 10, "Partial bolts respect even a one-facet request")
	fx.clear_effects()

func _run() -> void:
	var fx := Probe.new()
	root.add_child(fx)
	var batch: WeakRef = weakref(fx.multimesh)
	var mesh: WeakRef = weakref(fx.multimesh.mesh)
	var mat: WeakRef = weakref(fx.material_override)
	var light: WeakRef = weakref(fx._flash)
	fx.spawn_sparks(Vector3.ZERO, Color.WHITE, 0)
	_expect(fx._active_fx.is_empty() and not fx.is_processing(), "No work for empty emissions")
	fx.spawn_sparks(Vector3.ZERO, Color.WHITE)
	fx._process(0.03)
	_expect(fx.is_processing() and fx.multimesh.visible_instance_count == 16, "Default sparks without a camera")
	fx.clear_effects()
	fx.spawn_sparks(Vector3.ZERO, Color.WHITE, 20, 8.2, 0.05)
	fx._process(0.04)
	_expect(fx.is_processing() and fx.multimesh.visible_instance_count == 0, "No parry flash before the weapons approach")
	fx._process(0.03)
	_expect(fx.multimesh.visible_instance_count == 20, "The contact sparks are visible as hit stop begins")
	fx.clear_effects()

	fx.points.clear()
	fx.spawn_sparks(Vector3.ZERO, Color.WHITE, 10, 6.5, 0.0, Vector2.DOWN)
	fx.update_batch()
	_expect(fx.multimesh.visible_instance_count == 10 and fx.points[0].direction_to(fx.points[1]).is_equal_approx(Vector3.DOWN)
		and fx._active_fx[0].age == 0.0, "Downward swipe glints along the edge in the frozen frame without adding facets")
	fx._process(0.10)
	_expect(fx.multimesh.visible_instance_count == 8, "Only the short contact flash fades before the backspray")
	fx.clear_effects()
	_test_elements(fx)

	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	camera.rotation = Vector3(-0.16, 0.72, 0)
	fx.position = Vector3(1, 2, 3)
	for distance: float in [0.5, 6.0]:
		camera.fov = 42.0 if distance < 1.0 else 56.0
		var origin := camera.to_global(Vector3(distance * 0.13, 0, -distance))
		fx.points.clear()
		fx.spawn_super_flash(origin)
		fx._process(0.08)
		var radius := 0.0
		for p in fx.points:
			var offset := camera.unproject_position(fx.to_global(p)) - camera.unproject_position(origin)
			radius = maxf(radius, offset.length() / root.get_visible_rect().size.y)
		_expect(radius > 0.05 and radius < 0.18, "Super at %.1fm: projected radius %.3f" % [distance, radius])
		_expect(fx.multimesh.visible_instance_count == 8 and fx.points.size() == 16, "All super facets batched")
		fx._process(0.19)
		_expect(fx._active_fx.is_empty() and fx.multimesh.visible_instance_count == 0 and not fx.is_processing(),
			"Super expires and stops processing")

	var target := camera.to_global(Vector3(0, 0, -3))
	fx.spawn_sparks(target, Color.ORANGE, 20, 8.0, 0.03, Vector2.RIGHT, 1.0)
	fx.update_batch()
	_expect(not fx._flash.visible and not fx.multimesh.visible_instance_count, "No light or streak before contact")
	fx._process(0.03)
	var brightness := fx._flash.light_energy
	_expect(fx._flash.visible and brightness > 0 and fx._flash.global_position.distance_to(target) < 0.5
		and fx.multimesh.visible_instance_count == 20, "Flash lights the contact with no new facets")
	fx.spawn_sparks(target, Color.WHITE, 6, 4.0, 0.0, Vector2.ZERO, 0.2)
	fx.update_batch()
	_expect(fx._flash.light_color == Color.ORANGE and fx._flash.light_energy == brightness, "Strongest overlapping contact owns the light")
	fx._process(0.11)
	_expect(not fx._flash.visible and fx.multimesh.visible_instance_count == 20, "Reflection and glint die before the spray")
	fx.clear_effects()
	_test_transfer(fx, camera)
	_test_element_budget(fx, target)
	for i in range(32):
		fx.spawn_sparks(target, Color.from_hsv(i / 32.0, 1, 1), 100, 9.0)
	fx._process(0.04)
	_expect(fx._active_fx.size() == Probe.MAX_BURSTS and fx.multimesh.visible_instance_count == fx.multimesh.instance_count,
		"Rapid hits stay within both burst and spark budgets")
	_expect(fx.get_child_count() == 1 and light.get_ref() == fx._flash and batch.get_ref() == fx.multimesh
		and mesh.get_ref() == fx.multimesh.mesh and mat.get_ref() == fx.material_override, "No per-hit nodes or replacement resources")
	fx.spawn_super_flash(target)
	fx._process(0.23)
	_expect(fx._active_fx.size() == 1 and fx.multimesh.visible_instance_count == 8, "Overlapping lifetimes expire independently")
	fx.clear_effects()
	fx.clear_effects()
	_expect(fx._active_fx.is_empty() and fx.multimesh.visible_instance_count == 0 and not fx.is_processing(), "Immediate restart clear")
	fx.spawn_sparks(target, Color.WHITE, 3)
	fx._process(0.01)
	_expect(fx.multimesh.visible_instance_count == 3, "Only new effects return after restart")
	_test_spray(fx, target)
	fx.free()
	camera.free()
	_expect(light.get_ref() == null and batch.get_ref() == null and mesh.get_ref() == null and mat.get_ref() == null, "Resources die with their owner")
	print("Hit VFX: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _test_spray(fx: Probe, target: Vector3) -> void:
	fx.clear_effects()
	fx.frame_duel(target, target + Vector3.FORWARD)
	var droplets := fx._spray.multimesh
	var total := fx.get_child_count()
	for surface in ["plate", "flesh", "stone", "bone", "machine", "spectral"]:
		fx.blood_enabled = false
		fx.spawn_sparks(target, Color.WHITE, 12, 8.0, 0.0, Vector2.LEFT, 0.8,
			EBTypes.Element.NONE, false, Vector3.INF, surface)
		fx.update_batch()
		_expect(droplets.visible_instance_count == (0 if surface in ["plate", "flesh"] else 12)
			and fx.multimesh.visible_instance_count > 0, "Blood toggle leaves sparks and inorganic debris: " + surface)
		fx.clear_effects()
	fx.blood_enabled = true
	for i in 15:
		fx.spawn_sparks(target, Color.WHITE, 45, 8.0, 0.0, Vector2.RIGHT, 1.0,
			EBTypes.Element.NONE, false, Vector3.INF, "flesh")
	fx.update_batch()
	_expect(droplets.visible_instance_count == Probe.MAX_BURSTS * Probe.MAX_FACETS
		and fx._spray.multimesh == droplets and fx.get_child_count() == total, "One bounded batch, even under a flurry")
	fx.motion_rate = 0.5
	fx._process(0.6)
	_expect(not fx.multimesh.visible_instance_count and droplets.visible_instance_count > 0 and not fx._flash.visible,
		"Wet spray falls after the additive glint expires")
	fx.clear_effects()
	_expect(not droplets.visible_instance_count and fx.motion_rate == 1.0, "Retry clears the spray and local effect clock")
