extends SceneTree

## godot --headless --path . --script res://tests/test_spell_vfx.gd
## Inspect the submissions, not the dummy renderer's empty GPU buffers.
const P := EBTypes.SpellId
const E := EBTypes.Element

class Probe:
	extends "res://src/combat/spell_vfx.gd"
	var positions := PackedVector3Array()
	var shapes := {}
	var overflow := false
	var finite := true
	var peak := 0
	var ice_peak := 0

	func _begin_batch(camera: Camera3D) -> void:
		positions.clear()
		shapes.clear()
		super._begin_batch(camera)

	func _quad(kind: Shape, point: Vector3, x: Vector3, y: Vector3, hue: Color, gain: float, t := 0.0, seed := 0.0) -> void:
		finite = finite and point.is_finite() and x.is_finite() and y.is_finite() and is_finite(gain)
		overflow = overflow or (_used >= QUADS and gain > 0.001)
		var before := _used
		super._quad(kind, point, x, y, hue, gain, t, seed)
		if _used != before:
			positions.append(point)
			shapes[kind] = true
			peak = maxi(peak, _used)

	func _crystal(base: Vector3, tip: Vector3, width: float, roll: float, gain: float) -> void:
		finite = finite and base.is_finite() and tip.is_finite() and is_finite(width)
		overflow = overflow or _solid >= CRYSTALS
		var before := _solid
		super._crystal(base, tip, width, roll, gain)
		if _solid != before:
			positions.append(tip)
			shapes[Shape.ICE] = true
			ice_peak = maxi(ice_peak, _solid)

const MARK := {
	P.FIRE: Probe.Shape.FIRE, P.ICE: Probe.Shape.ICE, P.SHOCK: Probe.Shape.THREAD,
	P.POISON: Probe.Shape.DROP, P.HEAL: Probe.Shape.STAR, P.SHIELD: Probe.Shape.WARD,
	P.LIGHT: Probe.Shape.SUN, P.DARK: Probe.Shape.VOID,
}

var hero := EBSkinnedRig.new()
var foe := EBSkinnedRig.new()
var fx := Probe.new()
var camera := Camera3D.new()
var recognizer := EBRuneRecognizer.new()
var impacts := 0
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func _empty() -> bool:
	return not fx.is_processing() and not fx._light.visible and fx.spell == P.NONE and fx._trace.is_empty() \
		and fx._pulses.is_empty() and fx.multimesh.visible_instance_count == 0 and fx._ice.multimesh.visible_instance_count == 0

func _cast(id: int, level := 1, resisted := false, healed := 0) -> void:
	var stroke := recognizer.guide_stroke(id)
	for i in stroke.size():
		stroke[i] += root.get_visible_rect().get_center() + Vector2(i * 0.17, sin(i) * 2.0)
	fx.cast(hero, foe, {"spell": id, "level": level, "resisted": resisted, "healed": healed}, stroke)

func _schools() -> void:
	var signatures := {}
	for id: int in MARK:
		var name := EBTypes.spell_name_zh(id)
		var start := impacts
		_cast(id)
		fx._process(0.04)
		_expect(impacts == start and fx._trace.size() == 29 and fx.shapes.has(Probe.Shape.THREAD),
			"Trace is bounded, comes before impact: " + name)
		fx._process(0.21)
		var defensive := id in [P.HEAL, P.SHIELD]
		var anchor := hero.spell_target() if defensive else foe.spell_target()
		if id == P.SHIELD:
			anchor = hero.shield_contact(0.0)
		var screen := camera.unproject_position(fx._focus)
		var radius := screen.distance_to(camera.unproject_position(fx._focus + camera.global_basis.x * fx._radius))
		radius /= root.get_visible_rect().size.y
		_expect(screen.distance_to(camera.unproject_position(anchor)) < 0.05 and radius > 0.13 and radius < 0.24,
			"Projected impact stays on its socket and within frame scale: " + name)
		_expect(fx.shapes.has(MARK[id]) and fx._light.visible and fx._light.global_position.is_equal_approx(fx._focus),
			"School-specific geometry and one light at contact: " + name)
		_expect(fx.positions.size() == fx.multimesh.visible_instance_count + fx._ice.multimesh.visible_instance_count
			and (fx._solid > 0) == (id == P.ICE), "Only frost uses solid prisms: " + name)
		var signature := hash(fx.positions)
		signatures[signature] = true
		fx._process(0.19)
		_expect(not fx.positions.is_empty() and hash(fx.positions) != signature and not fx._light.visible,
			"Moving afterglow outlives light: " + name)
		fx._process(0.25)
		_expect(_empty() and impacts == start + (0 if defensive else 1), "Single offensive impact, automatic release: " + name)
	_expect(signatures.size() == 8, "Eight distinct spatial patterns even without colours, textures or shape IDs")

func _channels_and_ticks() -> void:
	fx.channel(hero)
	fx._process(2.0)
	_expect(fx._light.global_position.is_equal_approx(hero.casting_hand()) and fx._used == 2, "Charge stays on the ring hand")
	hero.play_pose("channel")
	hero.advance_pose(0.2)
	fx._process(0.05)
	_expect(fx._light.global_position.is_equal_approx(hero.casting_hand()), "Charge follows wrist motion")
	fx.cancel_channel()
	_expect(_empty(), "Cancel without a cast extinguishes both layers")
	var start := impacts
	for element in [E.FIRE, E.SHOCK, E.POISON, E.LIGHT]:
		for i in 12:
			fx.damage_tick(foe, element)
	fx.damage_tick(foe, E.DARK)
	fx._process(0.03)
	_expect(fx._pulses.size() == 4 and fx._used == 24 and not fx._light.visible, "Repeated status ticks coalesce by element")
	_expect(fx.shapes.has(Probe.Shape.FLAME) and fx.shapes.has(Probe.Shape.THREAD)
		and fx.shapes.has(Probe.Shape.STAR) and fx.shapes.has(Probe.Shape.VAPOUR),
		"Element IDs route to burn, electricity, light and poison, not heal or shield")
	fx.channel(hero)
	fx._process(0.03)
	fx.cancel_channel()
	_expect(fx._used == 24 and not fx._light.visible, "Canceling a charge preserves unrelated pulses")
	fx._process(0.2)
	_expect(_empty() and start == impacts, "No extra camera or audio hits on status ticks")
	_cast(P.FIRE, 6, true)
	fx._process(0.19)
	var weak := fx._radius
	_expect(fx._power < 0.5 and fx._used > 0 and not fx.shapes.has(Probe.Shape.WAVE), "Resisted contact sputters without a ground wave")
	fx._process(0.26)
	_expect(fx._used == 0 and impacts == start, "Resisted cast has a shorter tail and no heavy impact")
	_cast(P.FIRE, 6)
	fx._process(0.04)
	_expect(fx._radius > weak, "Normal radius exceeds the resisted radius")
	fx.yield_to_windup()
	fx._process(0.19)
	_expect(_empty() and impacts == start, "New windup clears the foreground and pending kick")
	_cast(P.DARK)
	fx._process(0.12)
	var before := camera.unproject_position(fx._focus)
	foe.play_pose("hit_react", 0.32)
	foe.advance_pose(0.14)
	fx._process(0.14)
	var after := camera.unproject_position(fx._focus)
	_expect(before.distance_to(after) > 1 and after.distance_to(camera.unproject_position(foe.spell_target())) < 0.05,
		"Effect tracks the recoiling skeleton instead of the encounter marker")
	camera.rotation.y += PI
	fx._process(0.02)
	_expect(fx._used == 0 and not fx._light.visible, "Behind-camera contact does not draw or light the caster")
	camera.rotation.y -= PI
	fx.clear_effects()

func _drain() -> void:
	_cast(P.DARK)
	fx._process(0.47)
	var plain := fx._used
	_expect(not fx.shapes.has(Probe.Shape.GLOW), "No healing light at full HP")
	_cast(P.DARK, 1, false, 18)
	fx._process(0.47)
	var chest := camera.unproject_position(hero.spell_target())
	_expect(fx._used > plain and fx.shapes.has(Probe.Shape.GLOW)
		and camera.unproject_position(fx.positions[-1]).distance_to(chest) < 0.1,
		"Only effective life steal draws a return path to the caster")
	fx.clear_effects()

func _budget() -> void:
	var objects := [fx.multimesh, fx._ice.multimesh, fx._light, fx.material_override]
	for hz: int in [30, 60, 120]:
		var dt := 1.0 / hz
		for id in MARK:
			_cast(id, 6, false, 18 if id == P.DARK else 0)
			# Stress the release/impact overlap with all four tick layers.
			for el in [E.FIRE, E.SHOCK, E.POISON, E.LIGHT]:
				fx.damage_tick(foe, el)
			for frame in ceili(0.71 * hz):
				fx._process(dt)
			_expect(_empty() and fx.finite and not fx.overflow, "%d Hz, maximum rank %d stays within both draw budgets" % [hz, id])
	_expect(fx.get_child_count() == 2 and objects == [fx.multimesh, fx._ice.multimesh, fx._light, fx.material_override],
		"All schools reuse the same batches, light and shader material")
	print("Spell peak: %d / %d quads, %d / %d ice prisms" % [fx.peak, Probe.QUADS, fx.ice_peak, Probe.CRYSTALS])

func _run() -> void:
	hero.apply_player_loadout({})
	foe.build(EBTypes.EnemyArchetype.SWORD_SHIELD)
	root.add_child(hero)
	root.add_child(foe)
	hero.rotation.y = PI
	foe.position.z = -1.9
	root.add_child(camera)
	camera.make_current()
	root.add_child(fx)
	fx.position = Vector3(3, 0, 1)
	fx.impact.connect(func(): impacts += 1)
	var quads: WeakRef = weakref(fx.multimesh)
	var ice: WeakRef = weakref(fx._ice.multimesh)
	var light: WeakRef = weakref(fx._light)
	var mat: WeakRef = weakref(fx.material_override)
	_expect(_empty() and not fx._light.shadow_enabled, "No idle rendering or shadow map")
	for eye in [Vector3(1.7, 1.8, 1.39), Vector3(-2.3, 1.03, 3.82)]:
		camera.look_at_from_position(eye, Vector3(0, 1.24, -1.05))
		_schools()
	_channels_and_ticks()
	_drain()
	_budget()
	_cast(P.ICE)
	fx._process(0.25)
	fx.clear_effects()
	_expect(_empty(), "Restart clears ice, quads and light synchronously")
	fx.channel(hero)
	hero.free()
	fx._process(0.03)
	_expect(_empty(), "No orphaned charge after freeing a caster")
	fx.free()
	foe.free()
	camera.free()
	_expect(not quads.get_ref() and not ice.get_ref() and not mat.get_ref() and not light.get_ref(), "Owner releases all effect resources")
	print("Spell VFX: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)
