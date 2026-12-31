extends SceneTree

## Standalone: godot --headless --fixed-fps 60 --script res://tests/test_hit_vfx.gd
const Spell := preload("res://src/core/types.gd").SpellId

# The dummy renderer has no GPU readback. Observe the same centre lines sent
# to the real batch; neither tint nor material participates in the signature.
class Probe:
	extends "res://src/combat/hit_vfx.gd"
	var points := PackedVector3Array()

	func _shard(a: Vector2, b: Vector2, width: float, strength := 1.0) -> void:
		points.append(_plane * Vector3(a.x, a.y, 0))
		points.append(_plane * Vector3(b.x, b.y, 0))
		super._shard(a, b, width, strength)

var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func _run() -> void:
	var fx := Probe.new()
	root.add_child(fx)
	var batch: WeakRef = weakref(fx.multimesh)
	var mesh: WeakRef = weakref(fx.multimesh.mesh)
	var mat: WeakRef = weakref(fx.material_override)
	fx.spawn_spell_burst(Vector3.ZERO, Spell.NONE)
	fx.spawn_sparks(Vector3.ZERO, Color.WHITE, 0)
	_expect(fx._active_fx.is_empty() and not fx.is_processing(), "No work for empty emissions")
	fx.spawn_sparks(Vector3.ZERO, Color.WHITE)
	fx._process(0.03)
	_expect(fx.is_processing() and fx.multimesh.visible_instance_count == 16, "Default sparks without a camera")
	fx.clear_effects()

	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	camera.rotation = Vector3(-0.16, 0.72, 0)
	fx.position = Vector3(1, 2, 3)
	for distance: float in [0.5, 6.0]:
		camera.fov = 42.0 if distance < 1.0 else 56.0
		var origin := camera.to_global(Vector3(distance * 0.13, 0, -distance))
		var signatures := {}
		for spell in range(Spell.FIRE, Spell.DARK + 1):
			fx.points.clear()
			fx.spawn_spell_burst(origin, spell)
			_expect(fx._active_fx.size() == 1 and fx.is_processing(), "One live spell %d" % spell)
			var life: float = fx._active_fx[0].life
			fx._process(0.30 * life)
			var lines := PackedVector2Array()
			var radius := 0.0
			for p in fx.points:
				var offset := camera.unproject_position(fx.to_global(p)) - camera.unproject_position(origin)
				radius = maxf(radius, offset.length() / root.get_visible_rect().size.y)
				lines.append(offset.round())
			signatures[hash(lines)] = true
			_expect(radius > 0.05 and radius < 0.18, "Spell %d at %.1fm: projected radius %.3f" % [spell, distance, radius])
			_expect(fx.multimesh.visible_instance_count * 2 == lines.size(), "All facets batched")
			fx._process(0.41)
			_expect(fx._active_fx.is_empty() and fx.multimesh.visible_instance_count == 0 and not fx.is_processing(),
				"Spell %d expires and stops processing" % spell)
		_expect(signatures.size() == 8, "Eight distinct colour-independent line patterns")

	var target := camera.to_global(Vector3(0, 0, -3))
	for i in range(32):
		fx.spawn_sparks(target, Color.from_hsv(i / 32.0, 1, 1), 100, 9.0)
	fx._process(0.04)
	_expect(fx._active_fx.size() == Probe.MAX_BURSTS and fx.multimesh.visible_instance_count == fx.multimesh.instance_count,
		"Rapid hits stay within both burst and spark budgets")
	_expect(fx.get_child_count() == 0 and batch.get_ref() == fx.multimesh and mesh.get_ref() == fx.multimesh.mesh
		and mat.get_ref() == fx.material_override, "No per-hit nodes or replacement resources")
	fx.spawn_spell_burst(target, Spell.HEAL)
	fx._process(0.23)
	_expect(fx._active_fx.size() == 1 and fx._active_fx[0].spell_id == Spell.HEAL, "Overlapping lifetimes expire independently")
	fx.clear_effects()
	fx.clear_effects()
	_expect(fx._active_fx.is_empty() and fx.multimesh.visible_instance_count == 0 and not fx.is_processing(), "Immediate restart clear")
	fx.spawn_sparks(target, Color.WHITE, 3)
	fx._process(0.01)
	_expect(fx.multimesh.visible_instance_count == 3, "Only new effects return after restart")
	fx.free()
	camera.free()
	_expect(batch.get_ref() == null and mesh.get_ref() == null and mat.get_ref() == null, "Resources die with their owner")
	print("Hit VFX: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)
