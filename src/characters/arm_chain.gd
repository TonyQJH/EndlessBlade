extends RefCounted

## Arm solve in the actor's unscaled facing frame. In the imported fist
## +Y exits past the thumb, +Z points from the wrist to the knuckles.
## A goal for the steel is NOT a rotation to write into the wrist bone.
const MAX_FLEX := deg_to_rad(48.0)
const MAX_REST_BEND := deg_to_rad(53.0)
const MAX_ELBOW := deg_to_rad(144.0)
const MIN_ELBOW := deg_to_rad(6.0)
const MAX_PRONATION := 1.65
const MIN_TILT := -0.43
const MAX_TILT := 0.74
# The paired solver exits as soon as the two centres agree. Leave a
# convergence tail after easing the velocity preference at pass 62.
const STAFF_PASSES := 96

var _side: String
var _sign: float
var _arm: int
var _fore: int
var _hand: int
var _upper_length: float
var _lower_length: float
var _grip: Vector3
var _fist: Basis
var _neutral: Vector3
var _hinge: Vector3
var _last := Basis.IDENTITY
var _last_upper := Basis.IDENTITY
var _last_local := Vector3.BACK
var _lower_rest: Basis
var _hand_rest: Basis
var _valid := false
var _staff_fore := Vector3.BACK
var _staff_upper := Vector3.DOWN
var _staff_hint := Vector3.UP
var _prior_arm := Basis.IDENTITY
var _prior_lower := Vector3.BACK
var _max_turn := PI

func _init(rig: EBSkinnedRig, side: String, grip: Transform3D, offset: Vector3) -> void:
	_side = side
	_sign = -1.0 if side == "Right" else 1.0
	var sk := rig._skel
	_arm = rig._bones[side + "Arm"]
	_fore = rig._bones[side + "ForeArm"]
	_hand = rig._bones[side + "Hand"]
	_grip = offset
	_fist = grip.basis
	var units := rig._skeleton_to_body.basis.y.length()
	_upper_length = sk.get_bone_rest(_fore).origin.length() * units
	_lower_length = sk.get_bone_rest(_hand).origin.length() * units
	# The eleven bind poses don't even agree on which way a relaxed
	# thumb points. Work relative to each skin, not a world Euler limit.
	_hand_rest = sk.get_bone_rest(_hand).basis.orthonormalized()
	_lower_rest = sk.get_bone_rest(_fore).basis.orthonormalized()
	var rest := _hand_rest * _fist
	_neutral = rest.transposed().y
	_hinge = (_lower_rest * rest.y).slide(Vector3.UP).normalized()

## A source grip is a point measured from the shoulder in arm lengths, not
## a wrist direction. Remove this skin's upper link and palm before using
## it as a forearm goal. Preserve the FK bend as the arm nears full reach.
func tracked_forearm(upper: Vector3, lower: Vector3, grip: Vector3, frame: Basis) -> Vector3:
	var palm := grip * (_upper_length + _lower_length + _grip.length())
	var wrist := palm - frame * _grip - upper.normalized() * _upper_length
	return lower.lerp(wrist.normalized(), 0.55).normalized()

static func _limit(from: Vector3, to: Vector3, radians: float) -> Vector3:
	var angle := from.angle_to(to)
	if angle <= radians:
		return to
	return from.slerp(to, radians / angle).normalized()

func _local_fore(v: Vector3, plate: bool) -> Vector3:
	# Forearm in fist coordinates. Allow extension towards the thumb
	# on a thrust, much less towards the pommel. Keep a straight wrist
	# behind the face of a shield, even when the shield recoils.
	var y := clampf(v.y, MIN_TILT, MAX_TILT)
	var x := clampf(v.x, -0.53, 0.53) if plate else clampf(v.x * 0.32, -0.20, 0.20)
	var local := Vector3(x, y, sqrt(maxf(0.01, 1.0 - y*y - x*x)))
	local = _limit(Vector3.BACK, local, MAX_FLEX)
	return _limit(_neutral, local, MAX_REST_BEND)

func _palm(rig: EBSkinnedRig, target: Basis, lower: Vector3, previous: Basis, dt: float) -> Basis:
	# Preserve the side of the hand when blade and forearm become
	# parallel. A cross product alone changes sign through that pose.
	var y := target.y
	var z: Vector3 = rig._shortest_arc_quat(previous.y, y) * previous.z
	var projected := lower.slide(y)
	if (_sign > 0) == rig._left_lead and not rig.guard_target.is_finite():
		# Turn the knuckles with the cut. Waiting until the point meets
		# the target would strike with the flat and then flip the wrist.
		var swing := rig._pose in ["swing", "jump_finisher", "smash"]
		var chamber := rig._pose == "windup" and rig.incoming_kind in [
			EBTypes.AttackKind.SLASH, EBTypes.AttackKind.TITAN_SMASH]
		if swing or chamber:
			var direction := rig._dir_vec(rig._pose_dir)
			var normal := Vector3(direction.y, -direction.x, 0.0)
			var guide := y.cross(normal.rotated(Vector3.UP, -rig._cur_pivot_yaw))
			# On a reverse cut the edge can pass the forearm on either
			# side. Carry the incoming palm through the crossing instead
			# of forcing half a turn just to keep the same edge leading.
			var reverse := direction.x * _sign > 0.36
			if reverse and guide.dot(z + projected) < 0.0:
				guide = -guide
			var t := rig._pose_time / rig._pose_duration
			var effort := 0.75 * (1.0 - smoothstep(0.45, 0.69, t)) if swing else 0.24 * smoothstep(0.20, 0.83, t)
			if reverse:
				effort *= 0.73
			projected = projected.lerp(guide, effort)
	if projected.length_squared() > 0.0001:
		var angle := z.signed_angle_to(projected.normalized(), y)
		var limit := 13.0 * dt * smoothstep(0.01, 0.22, projected.length_squared())
		z = z.rotated(y, clampf(angle, -limit, limit))
	var x := y.cross(z).normalized()
	return Basis(x, y, x.cross(y))

func _bend(upper: Vector3, lower: Vector3, maximum := MAX_ELBOW) -> Vector3:
	var angle := lower.angle_to(upper)
	if angle >= MIN_ELBOW and angle <= maximum:
		return upper
	var pole := upper.slide(lower)
	if pole.length_squared() < 0.0001:
		pole = Vector3(0.72 * _sign, -1, -0.18).slide(lower)
	angle = clampf(angle, MIN_ELBOW, maximum)
	return lower * cos(angle) + pole.normalized() * sin(angle)

func _fore_basis(frame: Basis, lower: Vector3) -> Basis:
	var straight := frame * _fist.transposed() * _hand_rest.transposed()
	return Basis(Quaternion(straight.y.normalized(), lower.normalized())) * straight

## Near a closed elbow a small change of direction can demand a half
## turn around the humerus. Move the elbow before rolling the shoulder.
## In the previous arm frame, a pure swing quaternion is (x, 0, z, w).
## Both twist components of inverse(swing) * fore are linear in (x, w, z),
## so the closest legal swing is a projection, not an Euler angle flip.
func _guide_elbow(last: Basis, upper: Vector3, lower: Vector3, frame: Basis, turn: float) -> Vector3:
	# Ease out as the elbow opens. Dropping the correction in one
	# frame at a right angle made the arm jump on the way into a bind.
	turn += (PI - MAX_PRONATION) * smoothstep(-0.12, 0.42, upper.dot(lower))
	if turn >= PI - MAX_PRONATION:
		return upper
	var rest := last.transposed() * _fore_basis(frame, lower) * _lower_rest.transposed()
	var q := rest.get_rotation_quaternion()
	# Swing is proportional to (-z, w, x) in the half-vector frame.
	# In arm space the twist boundary is a small circle on the unit sphere.
	var v := last.y + upper
	var y := last * Vector3(q.x, q.y, q.z)
	var w := last * Vector3(-q.z, q.w, q.x)
	var half := (MAX_PRONATION + turn) * 0.5
	if absf(v.dot(y)) * cos(half) <= absf(v.dot(w)) * sin(half):
		return upper
	var side := -1.0 if v.dot(y) * v.dot(w) < 0.0 else 1.0
	var normal := (y * cos(half) - w * (side * sin(half))).normalized()
	var center := -normal * normal.dot(last.y)
	var radius := sqrt(maxf(0.0, 1.0 - center.length_squared()))
	var tangent := upper.slide(normal).normalized()
	if tangent.is_zero_approx() or radius < 0.0001:
		return upper
	# The elbow bend limit cuts an arc out of that circle. Stay on
	# the incoming side even if the closest point is beyond the arc.
	var pin := lower.slide(normal)
	var limit := (cos(MAX_ELBOW) - lower.dot(center)) / maxf(0.00001, radius * pin.length())
	if limit > -1.0 and not pin.is_zero_approx():
		var arc := acos(minf(1.0, limit))
		pin = pin.normalized()
		tangent = pin.rotated(normal, clampf(pin.signed_angle_to(tangent, normal), -arc, arc))
	return _bend((center + radius * tangent).normalized(), lower)

## Distance along a real cutting edge where it crosses a sphere of
## radius `reach`. When out of range use the closest part of the edge.
static func _edge_travel(heel: Vector3, edge: Vector3, reach: float) -> float:
	return sqrt(maxf(0.0, reach * reach - heel.slide(edge).length_squared())) - heel.dot(edge)

## The hand can bank the blade without changing the line of the swipe.
## Guide the entire chain about the shoulder on entry and exit, never at
## contact. This preserves both link lengths, wrist bend and palm seating.
func _cut_plane(rig: EBSkinnedRig, start: Vector3, upper: Vector3, fore: Vector3, frame: Basis) -> Basis:
	var at := rig.contact_delay(rig._pose == "jump_finisher")
	var time := rig._edge_time()
	var span := maxf(0.001, rig._pose_duration - at)
	var draw := time < at
	var phase := time / at if draw else (time - at) / span
	var amount := smoothstep(0.0, 0.45, phase) * (1.0 - smoothstep(0.68, 0.96, phase)) if draw \
		else smoothstep(0.04, 0.39, phase) * (1.0 - smoothstep(0.64, 0.97, phase))
	if amount <= 0.0:
		return Basis.IDENTITY
	var shoulder := rig._model_pivot.transform * start
	var tip := upper * _upper_length + fore * _lower_length + frame * (_grip + rig.blade_tip.position / rig._body_scale)
	var turned := rig._model_pivot.basis.orthonormalized()
	var length := tip.length() * rig._body_scale
	var swipe := rig._dir_vec(rig._pose_dir)
	var along := Vector3(swipe.x, swipe.y, 0)
	var across := along.cross(Vector3.BACK)
	var line := Vector3(-0.16, 1.34, 0.64)
	if rig._counter_target.is_finite():
		line.y = clampf(rig._counter_target.y, 1.19, 1.71)
		line.z = maxf(line.z, rig._counter_target.z - 0.90 * rig.blade_tip.position.length())
	var shift := across * (line - shoulder).dot(across)
	shift.z = line.z - shoulder.z
	shift = shift.limit_length(length * 0.59)
	var reach := sqrt(maxf(0.0, length * length - shift.length_squared()))
	var aim := turned.transposed() * (shift + along * (-reach if draw else reach))
	if draw and rig._counter_target.is_finite():
		# A short blade aimed high has less room for the backswing.
		# Reserve enough of the arc to get to the joint without snapping
		# from the bottom of the chamber to the top in a single frame.
		var centre := turned.transposed() * shoulder.direction_to(rig._counter_target)
		aim = _limit(centre, aim.normalized(), minf(PI, (at - time) * 33.0))
	var turn := rig._shortest_arc_quat(tip, aim)
	return Basis(Quaternion.IDENTITY.slerp(turn, amount * minf(1.0, 1.18 / maxf(0.001, turn.get_angle()))))

func solve(rig: EBSkinnedRig, target: Basis, transport: Basis, dt: float,
		contact: Vector3, lock: float, plate: bool) -> void:
	if rig._heaving and rig._transfer and not plate and _sign < 0.0 and lock == 0.0:
		# Brake the last bit of palm roll with the heavy head. Otherwise
		# even a stationary shaft can drag the wrist round it at the
		# maximum cut speed just as the next draw starts.
		var drawing := rig._pose in ["windup", "stepback"]
		var gap := rig._pose_time if drawing else rig._pose_duration - rig._pose_time
		dt *= lerpf(0.18, 1.0, smoothstep(0.0, 0.14, gap))
	var start := rig._body_joint(_side + "Arm")
	var joint := rig._body_joint(_side + "ForeArm")
	var wrist := rig._body_joint(_side + "Hand")
	var upper := start.direction_to(joint)
	var lower := joint.direction_to(wrist)
	var reset := not _valid or dt >= 0.20
	var previous := target if reset else transport * _last
	var basis := target if plate else _palm(rig, target, lower, previous, dt)
	var local := _local_fore(basis.transposed() * lower, plate)
	if not plate and not rig._unarmed:
		# The end of the range is reserved for reaching, not the idle grip.
		var carrying := rig._pose in ["idle", "walk", "run", "withdraw", "hit_react", "staggered"]
		var effort := 0.67 if carrying else 0.96
		if rig._heaving:
			effort = 0.63
		elif rig._pose == "swing" and (_sign > 0) == rig._left_lead:
			# A free cut should not hold maximum radial deviation for its
			# entire arc. Let the elbow drive and reserve extension for reach.
			var reverse := smoothstep(0.0, 0.85, rig._dir_vec(rig._pose_dir).x * _sign)
			effort = 0.79 - 0.15 * reverse
		var extension := 0.53 if rig._heaving and _sign < 0.0 else 1.0
		local = _neutral.slerp(local, lerpf(effort, extension, lock))
	if not reset:
		local = _limit(_last_local, local, dt * 12.0)
	var directed := basis * local
	var wanted := wrist + target * _grip - basis * _grip
	var correct := start.direction_to(wanted - directed * _lower_length)
	var leading_elbow := _sign > 0.0 and rig._is_dual_wield and rig._pose == "bash"
	if not leading_elbow:
		upper = upper.lerp(correct, 0.54).normalized()
	var previous_arm := transport * _last_upper.y
	if not reset:
		upper = _limit(previous_arm, upper, dt * 20.0)
	if lock > 0.0:
		# Treat forearm + hilt + the contacted part of the edge as a
		# single bent link. Solve the shoulder/elbow triangle about the
		# actual contact, so a short blade doesn't force a folded hand.
		var offset := target.transposed() * (contact - wrist)
		if rig._heaving:
			# Keep the same striking surface through the arc. A nearby
			# shield can catch a long blade closer to its heel.
			offset = _grip
			if _sign < 0.0:
				var base := rig.blade_base.position / rig._body_scale
				var tip := rig.blade_tip.position / rig._body_scale
				var edge := base.direction_to(tip)
				var travel := base.distance_to(tip) * rig._titan.on_edge
				if rig.guard_target.is_finite():
					var heel := _grip + base + local * _lower_length
					travel = clampf(_edge_travel(heel, edge, start.distance_to(contact) + 0.79 * _upper_length), 0.0, travel)
				offset += base + edge * travel
		elif not plate and lock > 0.6 and not rig.binding_blades():
			# Use the visible edge, not the end of an imaginary straight
			# extension on a hooked blade or axe head.
			var low := rig.blade_base.position / rig._body_scale
			var high := rig.blade_tip.position / rig._body_scale
			var hit := Geometry3D.get_closest_point_to_segment(offset - _grip, low, high) + _grip
			if hit.distance_squared_to(offset) < 0.0144:
				# Let a cut meet a little farther down the edge when the
				# other fighter steps in. Preserve the tip for a thrust.
				if rig._pose in ["swing", "jump_finisher"]:
					var edge := low.direction_to(high)
					var heel := _grip + low + local * _lower_length
					var distance := contact.distance_to(start + upper * _upper_length)
					var on_edge := _edge_travel(heel, edge, distance)
					var travel := (hit - _grip - low).dot(edge)
					on_edge = clampf(on_edge, maxf(0.0, travel - 0.17), low.distance_to(high))
					hit = _grip + low + edge * on_edge
				offset = offset.lerp(hit, smoothstep(0.60, 0.98, lock))
		var lever := offset + local * _lower_length
		var ray := start.direction_to(contact)
		var distance := maxf(start.distance_to(contact), 0.0001)
		var along := clampf((distance * distance + _upper_length * _upper_length - lever.length_squared())
			/ (2.0 * distance), -_upper_length, _upper_length)
		var hint := (joint - start).slide(ray)
		var out := Vector3(_sign * 0.65, -1, -0.22).slide(ray)
		if not reset and not plate:
			hint += previous_arm.slide(ray) * _upper_length * 0.67
		var pole := (hint + out * _upper_length * (0.0 if plate else 0.32)).normalized()
		if rig._heaving:
			# A controlled swing of the upper arm keeps the pole on the
			# outside of the ribs as the wrist rolls under a long haft.
			var guide := Vector3(0.78 * _sign, -0.93, -0.24)
			pole = (guide.slide(ray) + hint * 0.32).normalized()
		if pole.is_zero_approx():
			pole = out.normalized()
		var radius := sqrt(maxf(0.0, _upper_length * _upper_length - along * along))
		var elbow := start + ray * along + pole * radius
		var aim := rig._shortest_arc_quat(basis * lever, contact - elbow)
		if rig._heaving and not reset:
			# Aim the lever first. Only the roll around it is still free.
			# Transport the last palm on that axis; a reverse sweep must
			# never take a half-turn shortcut as it passes the far hip.
			var fixed := Basis(aim) * basis
			var carried := Basis(rig._shortest_arc_quat(previous * lever, contact - elbow)) * previous
			var roll := carried.get_rotation_quaternion().angle_to(fixed.get_rotation_quaternion())
			fixed = carried.slerp(fixed, minf(1.0, 8.0 * dt / maxf(0.0001, roll)))
			basis = basis.slerp(fixed, lock)
		else:
			basis = Basis(Quaternion.IDENTITY.slerp(aim, lock)) * basis
		upper = upper.slerp(start.direction_to(elbow), lock).normalized()
	if rig._is_player and _sign < 0 and rig._pose in ["swing", "jump_finisher"] and not rig.guard_target.is_finite():
		var plane := _cut_plane(rig, start, upper, basis * local, basis)
		basis = plane * basis
		upper = plane * upper
	var striking := (_sign > 0.0) == rig._left_lead and not plate
	if striking and lock > 0.6 and (rig._pose in ["swing", "jump_finisher"] or rig._heaving) \
			and (rig._counter_target.is_finite() or rig.guard_target.is_finite()):
		# At close quarters use a point nearer the heel instead of
		# folding the elbow through the shoulder. Reorient both links
		# together: an incoming plate can interrupt a backhand mid-roll.
		lower = basis * local
		upper = _bend(upper, lower)
		var base := rig.blade_base.position / rig._body_scale
		var tip := rig.blade_tip.position / rig._body_scale
		var heel := upper * _upper_length + lower * _lower_length + basis * (_grip + base)
		var edge := basis * base.direction_to(tip)
		var aim := contact - start
		var cut := clampf(_edge_travel(heel, edge, aim.length()), 0.0, base.distance_to(tip))
		var align := rig._shortest_arc_quat(heel + edge * cut, aim)
		var roll := Basis(Quaternion.IDENTITY.slerp(align, smoothstep(0.60, 1.0, lock)))
		upper = roll * upper
		basis = roll * basis
	var releasing := rig._heaving and rig._pose in ["smash", "bash", "charge"] \
		and rig._pose_time > rig._impact_time() + 0.04
	if not reset and (lock < 0.999 or releasing):
		var change := previous.get_rotation_quaternion().angle_to(basis.get_rotation_quaternion())
		var limit := dt * (16.0 if releasing else 25.0 + 13.0 * lock)
		basis = previous.slerp(basis, minf(1.0, limit / maxf(0.0001, change)))
	lower = basis * local
	if lock < 0.999 or releasing:
		if not leading_elbow:
			upper = _bend(upper, lower)
		if not reset:
			upper = _limit(previous_arm, upper, (16.0 if releasing else 21.0 + 11.0 * lock) * dt)
	# The closing bind tracks the partner before the actual strike.
	# Keep guiding the elbow as the two swords approach one another.
	if not reset and not leading_elbow and (lock < 0.999 or rig._last_weight > 0.0):
		upper = _guide_elbow(transport * _last_upper, upper, lower, basis, dt * (22.0 + 5.0 * lock))
	# In a fall the stone is a constraint on the whole arm. Lift from
	# the shoulder first, then roll the forearm and fist as one unit.
	if rig._support:
		var up := rig._support.up
		var floor_y := rig._support.floor_y
		var margin := rig._support.height * 0.032
		upper = rig._support.incline(upper, (floor_y + margin - up.dot(start)) / _upper_length, 0)
		var elbow := start + upper * _upper_length
		var held := rig._support.height * 0.021
		var offset := _grip
		if plate:
			held = 0.01 + rig.shield_height() * 0.5 * up.slide(basis.z).length() / rig._body_scale
		elif _sign < 0.0 or rig._is_dual_wield:
			offset += rig.blade_tip.position / rig._body_scale
		for i in 3:
			var depth := floor_y - up.dot(elbow)
			var lift := (depth + margin) / _lower_length
			var delta := rig._shortest_arc_quat(lower, rig._support.incline(lower, lift, 0.0))
			basis = Basis(delta) * basis
			lower = basis * local
			var extremity := basis * (offset + local * _lower_length)
			if plate:
				held = 0.01 + rig.shield_height() * 0.5 * up.slide(basis.z).length() / rig._body_scale
			if up.dot(extremity) >= depth + held:
				break
			var aim := rig._support.incline(extremity.normalized(), (depth + held) / extremity.length(), 0)
			basis = Basis(rig._shortest_arc_quat(extremity, aim)) * basis
			lower = basis * local
	# A hard stop has four degrees of give beyond the moving limit.
	if upper.angle_to(lower) > deg_to_rad(148.0):
		var arm := _bend(upper, lower, deg_to_rad(148.0))
		if rig._support:
			var support := rig._support
			arm = support.incline(arm, (support.floor_y + 0.032 * support.height - support.up.dot(start)) / _upper_length, 0)
		upper = arm
	var heavy := rig.archetype == EBTypes.EnemyArchetype.HEAVY_SHIELD \
		and rig._pose in ["swing", "windup", "bash", "stepback", "charge"]
	if _sign < 0 and (rig._heaving or heavy):
		# As the tool is levered off stone, constrain the entire forearm
		# and weapon, not just the tip marker or the impact effect.
		var up := rig._model_pivot.basis.y.normalized()
		var elbow := start + upper * _upper_length
		var clearance := 0.072
		if heavy:
			if rig._weapon_key == "boss_war_hammer":
				clearance = 0.20
			if rig._pose == "swing" and EBTypes.same_axis(rig._pose_dir, EBTypes.Dir8.RIGHT):
				clearance += 0.44 * smoothstep(1.0, 1.6, rig._pose_time / rig._impact_time())
		var height := (clearance - rig._model_pivot.position.y) / rig._body_scale
		var point := basis * (_grip + local * _lower_length + rig.blade_tip.position / rig._body_scale)
		var gap := height - elbow.dot(up)
		if point.dot(up) < gap:
			var lift := asin(clampf(gap / point.length(), -1.0, 1.0))
			var horizontal := point.slide(up).normalized()
			if not horizontal.is_zero_approx():
				var correction := Basis(rig._shortest_arc_quat(point, horizontal * cos(lift) + up * sin(lift)))
				basis = correction * basis
				lower = basis * local
	_write(rig, upper, lower, basis, transport, 1.0 if reset else dt)
	_last_local = local
	_last = basis
	_valid = true

func prepare_staff(transport: Basis, dt: float) -> void:
	var rest := Vector3(-_sign * 0.66, 1.0, 0.37).normalized()
	_staff_hint = rest
	_max_turn = PI
	if _valid and dt < 0.20:
		_prior_arm = transport * _last_upper
		_prior_lower = transport * (_last * _last_local)
		_max_turn = 26.0 * dt
		var bend := _prior_lower - _prior_arm.y
		_staff_hint = rest.lerp(bend.normalized(), exp(-dt * 9.0))

## Project a grip into the reach of one hand. The polearm solver feeds the
## corrected point to the OTHER arm, so corrections move one shared shaft.
## The elbow can swivel on a circle about shoulder–wrist; clamp that swivel
## to the wrist cone rather than jumping between two discrete IK branches.
func staff_wrist(start: Vector3, wrist: Vector3, basis: Basis, weight: float, iteration: int) -> Vector3:
	var a := _upper_length
	var b := _lower_length
	var delta := wrist - start
	if iteration >= 16:
		# Close the last gap with small corrections to both links. Starting
		# a fresh triangle here can choose the opposite elbow even though
		# the wrist only needs to move a few millimetres.
		var residual := delta - _staff_upper * a - _staff_fore * b
		# Re-project into the incoming arm's cone on every pass. Previously
		# the last passes could advance a full frame EACH while fitting the
		# opposite palm, spinning the rear sleeve on a reverse sweep.
		var release := smoothstep(42.0, 62.0, iteration)
		var stride := _max_turn * 1.38 + release * PI
		var wanted := _limit(_prior_lower, (_staff_fore * b + 0.55 * residual).normalized(), stride)
		_staff_fore = _limit(basis.z, wanted, MAX_FLEX)
		_staff_fore = _limit(basis * _neutral, _staff_fore, MAX_REST_BEND)
		var upper := _limit(_prior_arm.y, (_staff_upper * a + 0.55 * residual).normalized(), stride)
		_staff_upper = _bend(upper, _staff_fore)
		var turn := _max_turn * 1.12 + release * (PI - MAX_PRONATION)
		_staff_upper = _guide_elbow(_prior_arm, _staff_upper, _staff_fore, basis, turn)
		return start + _staff_upper * a + _staff_fore * b
	var knuckles := basis * Vector3.BACK.slerp(_neutral, 0.32)
	var neutral := _neutral.angle_to(Vector3.BACK)
	var cone := minf(MAX_FLEX - 0.32 * neutral, MAX_REST_BEND - 0.68 * neutral)
	var near := sqrt(a*a + b*b + 2.0*a*b*cos(MAX_ELBOW))
	var length := clampf(delta.length(), near, (a+b) * 0.985)
	var dir := delta.normalized()
	var angle := dir.angle_to(knuckles)
	var bend := acos(clampf((length*length + b*b - a*a) / (2.0 * b * length), -1.0, 1.0))
	var hint := _staff_hint
	if angle > bend + cone or bend > angle + cone:
		# Outside the arc, the nearest solution is on the cone boundary.
		# Project the upper link onto its sphere; swinging an entire fully
		# extended arm here would move the other hand away from the haft.
		var outward := dir.slide(knuckles).normalized()
		if outward.is_zero_approx():
			outward = hint.slide(knuckles).normalized()
		if bend > angle + cone:
			outward = -outward
		if angle < 0.34:
			outward = hint.slide(knuckles).normalized().slerp(outward, smoothstep(0.0, 0.34, angle))
		_staff_fore = knuckles * cos(cone) + outward * sin(cone)
		_staff_upper = _bend((delta - _staff_fore * b).normalized(), _staff_fore)
	else:
		var around := knuckles.slide(dir).normalized()
		var tangent := hint.slide(dir).normalized()
		var limit := acos(clampf((cos(cone) - cos(angle) * cos(bend)) / maxf(0.00001, sin(angle) * sin(bend)), -1.0, 1.0))
		if not around.is_zero_approx():
			var turn := around.signed_angle_to(tangent, dir)
			tangent = around.rotated(dir, clampf(turn, -limit, limit))
		_staff_fore = dir * cos(bend) + tangent * sin(bend)
		_staff_upper = (dir * length - _staff_fore * b).normalized()
	# At the inside of the reach sphere two opposed elbow branches can
	# exchange order. Stay on the incoming side and move the pole instead.
	var slack := smoothstep(8.0, 22.0, iteration) * PI + weight * 0.13
	if _sign < 0.0:
		# The back hand is the fulcrum. Let the forward arm reach for
		# the new shaft position before unwinding the rear elbow.
		slack = minf(slack, 0.42 * _max_turn)
	var stride := _max_turn + slack
	if _prior_arm.y.angle_to(_staff_upper) > stride or _prior_lower.angle_to(_staff_fore) > stride:
		_staff_upper = _limit(_prior_arm.y, _staff_upper, stride)
		_staff_fore = _limit(_prior_lower, (delta - _staff_upper * a).normalized(), stride)
		_staff_fore = _limit(knuckles, _staff_fore, cone)
		_staff_upper = _bend(_staff_upper, _staff_fore)
	_staff_upper = _guide_elbow(_prior_arm, _staff_upper, _staff_fore, basis, _max_turn + slack * 0.5)
	if _prior_arm.y.angle_to(_staff_upper) > stride:
		_staff_upper = _bend(_limit(_prior_arm.y, _staff_upper, stride), _staff_fore)
	return start + _staff_upper * a + _staff_fore * b

func staff_elbow(start: Vector3) -> Vector3:
	return start + _staff_upper * _upper_length

## A hit can rotate the parent chest without advancing animation time.
## Both grips inherit that same rigid transform. Keep the incoming bend
## and use the actually posed bones as the next solve's velocity origin.
func carried_frame(rig: EBSkinnedRig) -> Basis:
	var axes := rig._skeleton_to_body.basis.orthonormalized()
	_last_upper = axes * rig._skel.get_bone_global_pose(_arm).basis.orthonormalized()
	_last = axes * rig._skel.get_bone_global_pose(_hand).basis.orthonormalized() * _fist
	return _last

func finish_staff(rig: EBSkinnedRig, basis: Basis, transport: Basis, dt: float) -> void:
	_write(rig, _staff_upper, _staff_fore, basis, transport, dt)
	_last_local = basis.transposed() * _staff_fore
	_last = basis
	_valid = true

func _write(rig: EBSkinnedRig, upper: Vector3, lower: Vector3, frame: Basis, transport: Basis, dt: float) -> void:
	var sk := rig._skel
	upper = upper.normalized()
	var axes := rig._skeleton_to_body.basis.orthonormalized()
	var parent := axes * sk.get_bone_global_pose(sk.get_bone_parent(_arm)).basis.orthonormalized()
	var arm := parent * sk.get_bone_rest(_arm).basis.orthonormalized()
	arm = Basis(rig._shortest_arc_quat(arm.y, upper)) * arm
	var hinge := lower.slide(upper)
	if hinge.length_squared() > 0.00001:
		var roll := (arm * _hinge).signed_angle_to(hinge.normalized(), upper)
		arm = arm.rotated(upper, roll * smoothstep(0.0, 0.28, hinge.length_squared()))
	# Carry pronation in the forearm. The remaining hand rotation relative
	# to its own bind pose is pure swing, with no residual axial spin.
	var hand := frame * _fist.transposed()
	var fore := _fore_basis(frame, lower)
	var last := transport * _last_upper
	var x: Vector3 = rig._shortest_arc_quat(last.y, upper) * last.x
	var swivel := x.signed_angle_to(arm.x, upper)
	var turn := clampf(swivel, -dt * 11.0, dt * 11.0)
	arm = arm.rotated(upper, turn - swivel)
	# When the grip turns over, rotate the humerus as well. The old
	# shoulder-only hint could simply move a 180° twist up one joint.
	var relative := arm.transposed() * fore * _lower_rest.transposed()
	var roll := atan2(relative.z.x - relative.x.z, relative.x.x + relative.z.z)
	var spill := roll - clampf(roll, -1.43, 1.43)
	# Relax part of the twist before hitting a hard limit. The elbow is
	# least informative about roll near full extension or full flexion.
	var bias := roll * (0.32 - 0.17 * hinge.length_squared())
	var balance := turn + (spill if absf(spill) > absf(bias) else bias)
	var change := clampf(balance, -dt * 23, dt * 23) - turn
	var excess := roll - change
	arm = arm.rotated(upper, change + excess - clampf(excess, -MAX_PRONATION, MAX_PRONATION))
	sk.set_bone_pose_rotation(_arm, (parent.transposed() * arm).get_rotation_quaternion())
	sk.set_bone_pose_rotation(_fore, (arm.transposed() * fore).get_rotation_quaternion())
	sk.set_bone_pose_rotation(_hand, (fore.transposed() * hand).get_rotation_quaternion())
	_last_upper = arm.orthonormalized()
