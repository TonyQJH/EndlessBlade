extends RefCounted

## One prop, sampled on the same clock as the dying actor. Keep the mesh
## and the blade markers on the original socket so a cancelled victory
## never leaves a physics body, a detached sword or a stale timer behind.
const Finish := preload("res://src/combat/finish_beat.gd")
const Release := Finish.Role.Release

var _from: Transform3D
var _to: Transform3D
var _flight: float
var _arc: float
var _turn: float
var _shield: bool
var _side: float
var _radius: float
var _tip: Vector3
var _butt: Vector3

static func released(finish: Finish, left: bool) -> bool:
	var item := finish.opponent.release
	return item == Release.BOTH or item == (Release.GUARD if left else Release.SWORD)

static func since_release(finish: Finish, t: float, left: bool) -> float:
	var delay := 0.085 if finish.physical() else 0.25
	if left and finish.opponent.release == Release.BOTH:
		delay += 0.20
	return finish.answer_time(t) - delay

func _init(actor: EBSkinnedRig, left: bool, grip: Transform3D) -> void:
	_from = grip
	_shield = left and actor._has_shield
	_side = 1.0 if left else -1.0
	var role := actor._finish.opponent
	var force := actor._finish.force
	var h := actor.rig_height
	var slide := Vector3(_side, 0, 0.49 * role.lean).normalized()
	var line := Vector3(0.33 * _side, 0, -1.0).normalized()
	var landing := grip.origin + slide * (0.27 + 0.38 * force)
	landing.x = _side * clampf(absf(landing.x), 0.38 * h, 0.79 * h)
	landing.z = clampf(landing.z, -0.55, 0.57)
	if _shield:
		_radius = actor.shield_height() * 0.50
		_to = Transform3D(Basis.looking_at(Vector3.DOWN, line), landing)
	else:
		_tip = actor.blade_tip.position
		_butt = Vector3.DOWN * maxf(0, actor._weapon_length - _tip.y)
		_radius = 0.046 * h if "hammer" in actor._weapon_key else 0.021 * h
		var flat := Basis(Vector3.UP, line, Vector3.UP.cross(line))
		# The axe edge and hooked swords are off the shaft axis. Roll the
		# flat onto the paving instead of balancing the handle on the tip.
		if _tip.slide(Vector3.UP).length() > 0.01:
			flat = flat.rotated(line, wrapf(atan2(-_tip.x, _tip.z), -PI * 0.5, PI * 0.5))
		_to = Transform3D(flat, landing)
	_turn = TAU * _side if actor._is_dual_wield else 0.0
	_arc = (0.05 + 0.25 * force) * (0.48 if _shield or role.giant() else 1.0)
	_flight = clampf(sqrt(0.20 * maxf(0.25, grip.origin.y)) + _arc * 0.45, 0.35, 0.83)
	_to.origin.y = _clearance(_to.basis)

func _clearance(frame: Basis) -> float:
	if _shield:
		return 0.052 + _radius * Vector3.UP.slide(frame.z).length()
	return _radius - minf(0.0, minf((frame * _tip).y, (frame * _butt).y))

func sample(seconds: float) -> Transform3D:
	var t := clampf(seconds / _flight, 0, 1)
	var q := _from.basis.slerp(_to.basis, t).rotated(Vector3.RIGHT, _turn * t)
	var point := _from.origin.lerp(_to.origin, 1.0 - pow(1.0 - t, 1.36))
	point.y = lerpf(_from.origin.y, _to.origin.y, t * t) + 4.0 * _arc * t * (1.0 - t)
	var skip := clampf((seconds - _flight) / 0.22, 0.0, 1.0)
	var bounce := sin(PI * skip)
	point.x += _side * 0.17 * smoothstep(0.0, 1.0, skip)
	q = q.rotated(Vector3.BACK, 0.12 * bounce)
	point.y = maxf(point.y, _clearance(q)) + 0.044 * bounce
	return Transform3D(q, point)
