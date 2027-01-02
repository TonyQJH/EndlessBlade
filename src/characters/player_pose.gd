extends RefCounted

## Local-space body targets for the sword-and-shield fighter. The duel owns
## time and damage; these poses can be replaced on the very next input.
## The rig solves the actual edge, grip and planted feet after sampling.
const Combo := EBTypes.ComboKind
const Kind := EBTypes.AttackKind
const Finish := preload("res://src/combat/finish_beat.gd")
enum Link { FIRST, RETURN, CIRCLE, CHANGE }

var right: Vector3
var right_fore: Vector3
var left: Vector3
var left_fore: Vector3
var blade: Vector3
var spine: Vector3
var head: Vector3
var offset: Vector3
var turn: float
var crouch: float
var advance: float
var step_span: float
var right_thigh: Vector3
var right_shin: Vector3
var left_thigh: Vector3
var left_shin: Vector3
var speed: float
var touchdown: float

func reset() -> void:
	right = Vector3(-0.40, -0.82, 0.41)
	right_fore = Vector3(-0.17, 0.05, 0.92)
	left = Vector3(0.46, -0.84, 0.31)
	left_fore = Vector3(0.10, -0.29, 0.92)
	blade = Vector3(-0.33, 0.69, 0.58)
	spine = Vector3(0.13, 0.22, 0)
	head = Vector3(-0.08, -0.18, 0)
	offset = Vector3.ZERO
	turn = 0.0
	crouch = -0.05
	advance = 0.0
	step_span = 0.0
	right_thigh = Vector3(-0.08, -0.96, -0.24)
	right_shin = Vector3(-0.06, -0.96, -0.26)
	left_thigh = Vector3(0.08, -0.96, 0.24)
	left_shin = Vector3(0.06, -0.98, 0.14)
	speed = 18.0
	touchdown = 0.0

func ready(t: float, long_weapon: float) -> void:
	# Take a half step behind the shield, then bring the point up to guard.
	var set_foot := sin(PI * smoothstep(0.0, 0.54, t))
	var guard := smoothstep(0.04, 0.46, t) * (1.0 - smoothstep(0.56, 1.0, t))
	offset.z = -0.17 * (1.0 - smoothstep(0.0, 0.53, t))
	turn = 0.34 * guard
	spine.x += 0.18 * set_foot
	head.y -= 0.27 * guard
	left_thigh.z += 0.47 * set_foot
	left_shin.z -= 0.12 * set_foot
	left = left.lerp(Vector3(0.09, -0.48, 0.89), guard)
	left_fore = left_fore.lerp(Vector3(-0.25, 0.12, 0.92), guard)
	right.x -= 0.46 * guard
	right_fore.y -= 0.34 * (1.0 - guard)
	blade = Vector3(-0.73, -0.38, 0.59).lerp(Vector3(0.09, 0.98 - 0.68 * long_weapon,
		0.19 + 0.71 * long_weapon), smoothstep(0.12, 0.87, t))
	crouch -= 0.10 * guard

## Move off the defensive line during an earned opening. This is a guard,
## not a predicted swipe: it can be interrupted even before the step lands.
func poised(kind: int, load: float) -> void:
	var low := kind == EBTypes.BreakKind.DODGE
	var high := kind in [EBTypes.BreakKind.PARRY, EBTypes.BreakKind.CLASH]
	turn = -0.23 if low else 0.18
	spine = Vector3(0.32 if low else 0.17, 0.30, -0.10)
	head = Vector3(-0.11, -turn - 0.22, 0.06)
	crouch = -0.19 if low else -0.11
	offset = Vector3(-0.09, 0, 0.07)
	# Slip the rim behind the elbow on a dodge. From the shield-side
	# camera an upright plate otherwise hides a newly exposed shoulder.
	left = Vector3(0.58, -0.79, -0.27) if low else Vector3(0.60, -0.60, 0.18)
	left_fore = Vector3(0.40, -0.37, 0.84) if low else Vector3(0.23, 0.08, 0.84)
	right = Vector3(-0.76, -0.50, -0.45)
	right_fore = Vector3(-0.35, 0.59 if high else -0.20, 0.64)
	blade = Vector3(-0.51, (0.88 if high else 0.30) - 0.38 * load, -0.54 if high else 0.78)
	left_thigh.z += 0.11
	left_shin.z += 0.11
	speed = 14.0

static func link_from(previous: int, dir: int) -> int:
	if previous == EBTypes.Dir8.NONE:
		return Link.FIRST
	if previous == dir:
		return Link.CIRCLE
	return Link.RETURN if EBTypes.is_opposite(previous, dir) else Link.CHANGE

## The first part of the recovery meets resistance. Let the shoulders
## continue driving while the edge checks, and pay the delay back before
## the blade returns to guard. The attack and input clocks never change.
static func loaded_time(seconds: float, hit: float, duration: float, load: float) -> float:
	if seconds <= hit or seconds >= duration or load <= 0.0:
		return seconds
	var remaining := duration - hit
	var after := seconds - hit
	var give := minf(0.040, remaining * 0.20)
	var fraction := clampf(after / give, 0.0, 1.0)
	var check := give * (fraction - 0.5 * fraction * fraction)
	var release := smoothstep(0.65 * give, 2.05 * give, after)
	var settle := smoothstep(2.05 * give, remaining, after)
	return seconds + load * lerpf(-check, 0.82 * give * (1.0 - settle), release)

## Contact is the synchronization point, not the end of the stroke.
## Ground, hips, shoulders and edge change direction on successive beats.
func cut(t: float, axis: Vector2, combo: int, inertia: float, step: float, target_height: float,
		contact: float, link: int, reach: float) -> void:
	var heavy := smoothstep(0.20, 0.98, inertia)
	var long := smoothstep(1.08, 1.40, reach)
	var jump := combo != Combo.NONE
	var vertical := absf(axis.y)
	var cross := axis.x - axis.y * vertical * 0.54
	var backhand := maxf(0.0, -axis.x)
	var rising := maxf(0.0, axis.y)
	var chop := maxf(0.0, -axis.y)
	var circle := float(link == Link.CIRCLE)
	var reverse := float(link == Link.RETURN)
	var change := float(link == Link.CHANGE)
	var gather := smoothstep(0.70 + 0.08 * heavy, 1.0, t)
	var load := 1.0 - smoothstep(0.09, contact, t)
	var brace := smoothstep(0.01, contact - 0.05, t) * (1.0 - smoothstep(0.53 + 0.10 * heavy, 1.0, t))
	var hips := smoothstep(contact - 0.08, contact + 0.18, t) - load
	var chest := smoothstep(contact - 0.04, contact + 0.25, t) - (1.0 - smoothstep(0.12, contact + 0.03, t))
	var carry := smoothstep(contact, contact + 0.28, t) * (1.0 - gather)
	var dip := sin(PI * smoothstep(0.0, contact + 0.15, t))
	var stride := 0.10 + 0.07 * heavy - 0.06 * reverse + 0.05 * change
	if not jump and is_finite(target_height):
		# Commit to the step on a real target, not on an empty cut. On a
		# return, some weight is already on the front foot.
		stride = maxf(stride, 0.31 + 0.08 * heavy - 0.09 * reverse - step)
	speed = 40.0
	step_span = step + stride
	advance = step * brace
	offset = Vector3(cross * (0.17 + 0.046 * heavy) * hips, 0, stride * brace)
	offset.x -= (0.06 * rising + 0.09 * change) * dip
	# Return the pelvis over the planted boot while the shoulder turns
	# back. Leaving it at full extension makes the next draw jump sideways.
	offset.x *= 1.0 - gather
	turn = cross * (0.31 + 0.14 * heavy) * hips * (1.0 - gather)
	spine = Vector3(0.09 + 0.23 * brace + 0.18 * heavy * carry,
		0.10 + cross * (0.63 + 0.09 * heavy) * chest, -0.19 * cross * chest)
	spine.x += rising * (0.45 * load - 0.40 * carry) + chop * (0.49 * carry - 0.28 * load)
	spine.z += (0.19 * circle - 0.24 * reverse - 0.15 * change) * dip
	head = Vector3(-0.52 * spine.x, -0.72 * (turn + spine.y), -0.40 * spine.z)
	crouch = -0.08 - (0.12 + 0.10 * heavy) * dip - 0.20 * rising * load - 0.15 * chop * carry
	# Keep a bend in the supporting leg on the way up. Straightening it
	# fully while the hips turn pulls the heel off the ground.
	crouch -= 0.035 * rising * carry

	# A repeated cut circles over the shoulder. A reversal can use the
	# previous exit as its draw; keep that elbow low and the blade out.
	var chamber := 1.0 - smoothstep(contact - 0.14, contact + 0.025, t)
	var loop := (0.46 * circle - 0.35 * reverse + 0.26 * change) * chamber
	# Steering envelope for the sampled KayKit cut: the grip is already
	# braking as the edge runs through the line.
	# On a chop, keep the point back a beat longer and release it faster.
	var arm := 2.0 * smoothstep(0.10 + 0.045 * heavy, contact + 0.21, t) - 1.0
	var edge := 2.0 * smoothstep(contact - 0.17 - reverse * 0.05 + 0.045 * chop,
		contact + 0.25 + 0.04 * heavy - 0.047 * chop, t) - 1.0
	# A diagonal passing the far shoulder travels partly in depth. Open
	# out the elbow there so it still reads as a diagonal from either eye.
	# The actual contact solver and combo recognizer keep the input axis.
	var diagonal := 4.0 * axis.x * axis.x * axis.y * axis.y
	var open := diagonal * (0.20 if jump else 0.20 - 0.15 * chop)
	var plane := (axis * Vector2(1.0 + open, 1.0 - open)).normalized()
	var angle := edge * (1.39 + 0.08 * heavy - 0.15 * long - 0.20 * diagonal)
	var sweep := plane * arm
	var across := absf(axis.x)
	right = Vector3(-0.20 + 0.82 * sweep.x - 0.25 * vertical, -0.13 + 0.71 * sweep.y,
		1.00 - 0.69 * absf(arm) + 0.23 * maxf(0.0, sweep.x))
	right_fore = Vector3(0.16 + 0.66 * sweep.x, 0.06 + 0.69 * sweep.y, 0.97 - 0.45 * absf(arm))
	blade = Vector3(sin(angle) * plane.x, sin(angle) * plane.y + 0.07, cos(angle))
	right.y += across * (loop + 0.13 * backhand * chamber - 0.09 * heavy * carry)
	right_fore.y += across * loop * 0.70
	right_fore.x -= vertical * loop
	blade += Vector3(-vertical, across, 0.0) * loop * 0.76
	# The elbow clears the breastplate before the hand crosses. Brake the
	# backhand out in front instead of winding the elbow behind the ribs.
	var outside := backhand * backhand * carry
	right.z += 0.21 * outside + 0.15 * maxf(sweep.x, 0.0)
	right.y += 0.16 * outside
	right_fore.z += 0.12 * outside
	blade += Vector3(0.0, 0.22, 0.18) * outside
	# A short head needs more travel from the shoulder. Keep the point
	# in front of the hips when the return comes from the opposite side.
	var short := 1.0 - smoothstep(0.72, 1.0, reach)
	right.x += 0.31 * short * sweep.x
	right.y += 0.16 * short * sweep.y
	blade += Vector3(sweep.x, sweep.y, -0.32 * absf(arm)) * 0.29 * short
	blade.y -= (1.0 - smoothstep(1.15, 1.64, target_height)) * 0.11 * backhand * carry
	# The shield follows the opposite shoulder. Fold it beside the body
	# while crossing the chest, then let it fly out to arrest the turn.
	left = Vector3(0.83, -0.45 + 0.26 * rising, -0.32 - 0.50 * sweep.x)
	left_fore = Vector3(0.50, -0.31 + 0.41 * chop, 0.76 - 0.48 * carry)
	left.y -= 0.31 * backhand * chamber + 0.19 * circle * dip
	left_fore.y += 0.56 * reverse * dip
	right = right.lerp(Vector3(-0.49, -0.78, 0.27), gather)
	right_fore = right_fore.lerp(Vector3(-0.22, 0.05, 0.86), gather)
	blade = blade.lerp(Vector3(-0.58, 0.55 - 0.36 * heavy, 0.58), gather)
	spine = spine.lerp(Vector3(0.16, 0.18, 0.0), gather)
	if is_finite(target_height):
		# Cut the knee from a low stance. To reach a giant's head, spring
		# off the rear foot and bring the shoulder up underneath the sword.
		var low := 1.0 - smoothstep(0.52, 1.05, target_height)
		var high := smoothstep(1.83, 2.62, target_height)
		var reach_beat := smoothstep(0.0, contact - 0.04, t) * (1.0 - smoothstep(contact, 0.88, t))
		var lift := (high - low) * reach_beat
		crouch += 0.19 * lift
		spine.x -= 0.31 * lift
		right.y += 0.48 * lift
		right_fore.y += 0.45 * lift
		blade.y += 0.53 * lift
		if high > 0.0:
			offset.y += high * reach_beat * (0.40 if not jump else 0.23)
			right_shin.z -= 0.48 * high * reach_beat
	if not jump:
		var close := smoothstep(0.61 + heavy * 0.10, 1.0, t)
		left = left.lerp(Vector3(0.45, -0.73, 0.33), close)
		left_fore = left_fore.lerp(Vector3(0.14, -0.29, 0.82), close)
		var step_out := sin(PI * smoothstep(0.0, contact - 0.04, t))
		left_thigh.z += 0.12 * brace + 0.43 * step_out
		left_shin.z += 0.12 * brace - 0.13 * step_out
		return

	# Takeoff and landing remain separate from the direction of the cut.
	turn *= 0.55
	offset *= 0.58
	crouch = lerpf(crouch, -0.06, 0.72)
	_airborne(t, axis, combo)

func _airborne(t: float, axis: Vector2, combo: int) -> void:
	var spring := sin(PI * smoothstep(0.0, 0.19, t))
	# Keep the shoulders level through a long horizontal sweep. An
	# early landing reads as a diagonal from the low bridge camera.
	var wide := combo == Combo.ULTRA and absf(axis.x) > 0.9
	touchdown = 0.82 if wide else 0.70
	var flight := sin(PI * smoothstep(0.12 if wide else 0.08, touchdown, t))
	var land := sin(PI * smoothstep(0.70 if wide else 0.60, 0.99, t))
	var twist := signf(axis.x) if absf(axis.x) > 0.1 else -signf(axis.y)
	crouch -= 0.12 * spring + 0.13 * land
	spine.x += 0.27 * land
	match combo:
		Combo.HUGE:
			# Short chasing hop, guard tucked near the ribs.
			offset += Vector3(0, 0.16, 0.10) * flight
			left = left.lerp(Vector3(0.41, -0.85, 0.29), flight)
			left_fore = left_fore.lerp(Vector3(0.14, 0.33, 0.86), flight)
			spine.x += 0.21 * flight
			right_shin.z -= 0.54 * flight
		Combo.MEGA:
			# Turn through the cut; open the shield arm as a counterweight.
			offset += Vector3(0.12 * twist, 0.28, 0.08) * flight
			turn += twist * (0.54 * flight - 0.32 * spring + 0.16 * land)
			spine.z -= 0.32 * twist * flight
			head.y -= 0.48 * turn
			left = left.lerp(Vector3(0.94, -0.51, -0.85), flight)
			left_fore = left_fore.lerp(Vector3(0.53, -0.70, -0.51), flight)
			right_thigh.x -= 0.56 * flight
			right_shin.z -= 0.85 * flight
		Combo.ULTRA:
			# Drive the lead knee up, trail the rear foot and absorb the drop.
			offset += Vector3(0, 0.50, 0.13) * flight
			right_thigh = right_thigh.lerp(Vector3(-0.29, -0.15, 1.04), flight)
			right_shin.z -= 0.08 * flight
			left_thigh.z -= 0.89 * flight
			left_shin.z -= 1.18 * flight
			left = left.lerp(Vector3(0.62, 0.76, -0.41), flight)
			left_fore = left_fore.lerp(Vector3(0.66, 0.53, 0.12), flight)
			spine.x += 0.38 * flight
			crouch -= 0.10 * land

func evade(elapsed: float, duration: float, side: float, kind: int, direction: int, height: float) -> void:
	# An extended hold lengthens only the middle of the step. Extending a
	# normalized curve would slow or even reverse the initial dodge.
	var out := smoothstep(0.0, 0.105, elapsed)
	var back := smoothstep(0.0, 0.115, duration - elapsed)
	var lean := out * back
	var foot := sin(PI * out) + sin(PI * back)
	var edge := kind in [Kind.SLASH, Kind.TITAN_SMASH]
	var duck := edge and EBTypes.same_axis(direction, EBTypes.Dir8.RIGHT)
	var rush := kind in [Kind.THRUST, Kind.STEPBACK_CHARGE, Kind.BASH, Kind.KICK]
	var overhead := edge and direction == EBTypes.Dir8.DOWN
	var plant := sin(PI * out)
	var recover := sin(PI * back)
	var width := lerpf(0.64, 0.88, smoothstep(2.35, 3.14, height))
	offset = Vector3(side * width, -0.39 if duck else -0.18, -0.34 if rush else -0.10) * lean
	offset.y -= (0.13 * plant + 0.08 * recover)
	turn = -side * (0.75 if rush else 0.35) * lean
	spine = Vector3(0.76 if duck else (0.05 if rush else 0.31), -side * 0.31, -side * 0.44) * lean
	head = Vector3(-0.32 if duck else -0.15, side * 0.50, side * 0.21) * lean
	# The shield leads on its own side. On the sword side turn it edge-on
	# and keep the point low enough to read the opponent's next tell.
	left = Vector3(0.62, -0.50, 0.73 if side > 0 else -0.30)
	left_fore = Vector3(-0.34 if side > 0 else 0.49, 0.25, 0.79)
	right = Vector3(-0.71, -0.62, -0.39 if side > 0 else 0.38)
	right_fore = Vector3(-0.48, -0.27, 0.80)
	blade = Vector3(-0.77, 0.14 if duck else 0.49, 0.61)
	if overhead:
		# Clear the falling head with a long side step. Keep looking up
		# along the shaft while the weapon travels past the vacant lane.
		turn += 0.25 * side * lean
		spine.z -= 0.26 * side * lean
		left.y += (0.69 if side > 0 else 0.26) * lean
		left_fore.y += 0.42 * lean
		blade.z -= 0.76 * lean
	elif rush:
		right.z -= 0.65 * lean
		left_fore.z -= 0.57 * lean
		spine.x -= 0.26 * lean
	elif duck:
		if kind == Kind.TITAN_SMASH:
			# Let a long head run past the shoulders. Turn the shield flat
			# against the body and stay outside the follow-through arc.
			offset += Vector3(0.08 * side, -0.08, -0.28) * lean
			spine.x += 0.18 * lean
			left.y -= 0.20 * lean
		right.y += 0.30 * lean
		left_fore.y -= 0.52 * lean
		blade.z -= 0.82 * lean
	blade.y += 0.48 * recover
	if side > 0:
		left_thigh.z += foot * 0.55
	else:
		right_thigh.z += foot * 0.55
	speed = 30.0

func deflect(t: float, line: Vector2, shove: bool) -> void:
	# The common two-blade solver owns contact; only the release is free
	# to vary with the player's swipe. A won bind drives forward instead.
	var k := sin(PI * smoothstep(0.0 if shove else 0.36, 0.97, t))
	var axis := Vector2(-0.65, 0.76) if shove else line
	var reach := 0.31 if shove else -0.13
	offset.z = reach * k
	offset.x = axis.x * 0.18 * k
	turn = axis.x * 0.41 * k
	head.y -= 0.48 * turn
	right = Vector3(-0.18 + 0.45 * axis.x, 0.05 + 0.29 * axis.y, 0.94)
	right_fore = Vector3(0.22 + 0.45 * axis.x, 0.24 + 0.36 * axis.y, 0.82)
	blade = Vector3(0.80 * axis.x, 0.59 + 0.61 * axis.y, 0.47)
	left = Vector3(0.70, -0.53, -0.23 if shove else 0.38)
	spine = Vector3(0.36 if shove else -0.12, 0.47 * axis.x, -0.14 * axis.x) * k
	crouch -= 0.08 * k
	speed = 34.0

func lose_guard(t: float, line: Vector2) -> void:
	# The last point of durability absorbed this blow. The shield flies
	# wide, the rear foot catches the weight and the sword covers the gap.
	var shock := smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.20, 0.66, t))
	var drop := smoothstep(0.08, 0.48, t) * (1.0 - smoothstep(0.63, 1.0, t))
	left = Vector3(0.01 + 0.92 * shock, -0.38 - 0.51 * drop, 0.96 - 1.26 * drop)
	left_fore = Vector3(-0.53 + 1.25 * shock, 0.24 - 0.92 * drop, 0.87 - 0.34 * shock)
	right_fore.y += 0.60 * drop
	blade = blade.lerp(Vector3(0.62, 0.77, 0.22), drop)
	offset = Vector3(0.14 * line.x, 0, -0.24) * shock
	spine += Vector3(-0.38 * shock + 0.23 * drop, 0.34 * shock, 0.22 * line.x * shock)
	head.x -= 0.21 * shock
	right_thigh.z -= 0.35 * drop
	crouch -= 0.16 * drop
	speed = 32.0

static func shield_drive(t: float) -> float:
	return smoothstep(0.0, 0.24, t) * (1.0 - smoothstep(0.41, 0.95, t))

func burst(t: float, step: float) -> void:
	# A short shield drive opens the guard. It is not a second damage hit.
	var drive := shield_drive(t)
	advance = step * drive
	turn = -0.36 * drive
	left = Vector3(0.12, -0.16, 0.97)
	left_fore = Vector3(-0.28, 0.23, 0.94)
	right = Vector3(-0.68, -0.72, -0.45)
	right_fore = Vector3(-0.42, -0.40, 0.54)
	blade = Vector3(-0.59, -0.16, -0.77)
	spine = Vector3(0.46, -0.37, -0.07) * drive
	head.x -= 0.18 * drive
	speed = 30.0

func withdraw(t: float, finish: Finish) -> void:
	var lower := smoothstep(0.10, 0.88, t)
	var step := sin(PI * smoothstep(0.0, 0.76, t))
	var trail := 1.0 - smoothstep(0.04, 0.72, t)
	var side := -finish.axis.x
	offset.z = -0.19 * lower
	right = Vector3(-0.60, -0.65, 0.30)
	right_fore = Vector3(-0.29, 0.49 - 0.85 * lower, 0.84)
	blade = Vector3(-0.66, 0.35 - 0.62 * lower, 0.71)
	left_fore.y -= 0.24 * lower
	right_thigh.z += 0.43 * step
	spine.x -= 0.17 * step
	head.x += 0.23 * lower
	match finish.style:
		Finish.Style.SWEEP:
			# Carry a light edge out past the finishing shoulder.
			turn = 0.52 * side * trail
			right.x += 0.87 * side * trail
			blade = blade.lerp(Vector3(side, -0.19, 0.47), trail)
			left.z -= 0.59 * trail
		Finish.Style.HEAVE:
			# Rear foot catches a heavy transverse cut. Recover below the hip.
			turn = 0.68 * side * trail
			crouch -= 0.18 * trail
			spine.x += 0.41 * trail
			right_fore = right_fore.lerp(Vector3(0.64 * side, -0.38, 0.78), trail)
			blade = blade.lerp(Vector3(0.86 * side, -0.46, 0.43), trail)
			left.x += 0.45 * trail
		Finish.Style.RISE:
			right = right.lerp(Vector3(-0.91, 0.47, 0.10), trail)
			right_fore = right_fore.lerp(Vector3(0.11, 0.91, 0.52), trail)
			blade = blade.lerp(Vector3(-0.71, 0.67, -0.26), trail)
			turn = -0.42 * step
		Finish.Style.DROP:
			right.z += 0.46 * trail
			blade = blade.lerp(Vector3(0.34 * side, -0.46, 0.87), trail)
			crouch -= (0.14 + 0.11 * finish.load) * trail
			spine.x += 0.49 * trail
			left_thigh.z += 0.42 * trail
		Finish.Style.THRUST:
			offset.z -= 0.20 * step
			right.z -= 0.73 * step
			right_fore = right_fore.lerp(Vector3(0.24, 0.07, 1.0), trail)
			blade = blade.lerp(Vector3(0.14, 0.04, 1.0), trail)
			left.z += 0.52 * step
		Finish.Style.CAST:
			turn = 0.40 * step
			right_fore = right_fore.lerp(Vector3(0.69, 0.59, 0.62), trail)
			blade = blade.lerp(Vector3(-0.66, 0.81, 0.02), trail)
		Finish.Style.FADE:
			# No second cast, overhead flourish or lunge on lingering damage.
			offset.z *= 0.42
			blade.y = -0.30
			right_fore.y = -0.29
			head.x += 0.19 * step
	if not finish.opponent:
		return
	# Respond to the falling opponent, not just the outgoing weapon.
	# Nothing here starts another cut, trail, or damage event.
	var release := smoothstep(0.08, 0.62, t)
	var clear := finish.opponent.lean
	match finish.opponent.family:
		EBTypes.EnemyArchetype.DUAL_BLADE:
			offset.x -= 0.31 * clear * release
			turn += 0.52 * clear * step
			head.y -= 0.40 * clear * step
			left.z += 0.63 * step
		EBTypes.EnemyArchetype.POLEARM:
			offset.z -= 0.23 * release
			left.y += 0.43 * step
			blade = blade.lerp(Vector3(-0.78, 0.16, 0.45), release)
		EBTypes.EnemyArchetype.HEAVY_SHIELD:
			offset.x += 0.22 * clear * release
			spine.x += 0.25 * step
			left_fore.y += 0.68 * step
			turn -= 0.40 * clear * release
		EBTypes.EnemyArchetype.GIANT_TITAN:
			offset.z -= 0.31 * release
			crouch -= 0.23 * step
			left.y += 0.62 * step
			left_fore.y += 0.41 * step
			head.x += 0.46 * (1.0 - release) - 0.16 * release
		_:
			turn += 0.24 * clear * release
			right.x -= 0.32 * release
			head.y -= 0.28 * clear * release

func answer(style: String, t: float) -> void:
	# React to the same beats as the other fighter, without adding an
	# attack, consuming a turn or making a cinematic cue playable.
	var check := sin(PI * smoothstep(0.0, 0.40, t))
	var reply := smoothstep(0.17, 0.46, t) * (1.0 - smoothstep(0.66, 0.94, t))
	var shift := smoothstep(0.02, 0.29, t) * (1.0 - smoothstep(0.69, 0.97, t))
	offset.z = -0.16 * shift
	blade = Vector3(-0.61, 0.42 - 0.72 * shift, 0.62)
	left = left.lerp(Vector3(0.16, -0.47, 0.83), shift)
	left_fore = left_fore.lerp(Vector3(-0.40, 0.19, 0.84), shift)
	spine.x += 0.17 * check
	right_thigh.z += 0.35 * check
	crouch -= 0.09 * check
	match style:
		"retreat":
			# Stay behind the shield, then point past the guard on the reply.
			var point := sin(PI * smoothstep(0.55, 0.96, t))
			right.z += 0.65 * point
			right_fore.y += 0.25 * point
			blade = blade.lerp(Vector3(0.19, 0.25, 0.98), point)
		"rally", "god_king_arena":
			turn += 0.48 * reply
			right.x -= 0.39 * reply
			right_fore.y += 0.69 * reply
			blade = blade.lerp(Vector3(-0.44, 0.84, 0.23), reply)
			left_fore.x += 0.69 * reply
		"sidestep", "cross":
			var side := 1.0 if style == "sidestep" else -1.0
			offset.x = 0.32 * side * shift
			turn = -side * (0.26 * check + 0.52 * reply)
			crouch -= 0.14 * reply
			right_fore.x += side * 0.53 * reply
			blade = blade.lerp(Vector3(side * 0.61, 0.34, 0.68), reply)
		"plant", "flourish":
			var low := style == "flourish"
			offset.z += (-0.20 if low else 0.36) * reply
			crouch -= (0.26 if low else 0.05) * reply
			spine.x += (0.42 if low else 0.12) * reply
			left_fore.y += 0.41 * reply
			blade = blade.lerp(Vector3(-0.68, -0.17 if low else 0.58, 0.63), reply)
		"brace", "wall":
			var repel := style == "wall"
			offset.z += (-0.32 if repel else 0.33) * reply
			turn -= 0.47 * reply
			spine.x += (-0.32 if repel else 0.29) * reply
			right_fore.z -= 0.50 * reply
			left_fore.z += 0.48 * reply
		"roar", "fury_roar":
			var slam := style == "fury_roar"
			var brace := smoothstep(0.33, 0.56, t) * (1.0 - smoothstep(0.67, 0.92, t)) if slam else check
			offset.z -= 0.18 * brace
			head.x += 0.29 * shift
			crouch -= (0.32 if slam else 0.11) * brace
			spine.x += (0.36 if slam else -0.35) * brace
			left.y += 0.68 * brace
			left_fore.y += 0.35 * brace
			right.x -= 0.31 * brace
