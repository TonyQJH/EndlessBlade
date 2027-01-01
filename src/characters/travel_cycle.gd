extends RefCounted

## Distance-driven locomotion. Phase zero is the left heel strike in BOTH
## clips; the right foot is half a cycle later. Poses never restart when the
## stick crosses a threshold. Only the airborne foot follows the source XYZ:
## the other shoe stays at a ground mark until its toe leaves the floor.
const Motion := preload("res://src/characters/motion_library.gd")
const Track := Motion.Track
const WALK := &"Armature|walking_man|baselayer"
const RUN := &"Armature|running|baselayer"
const WALK_HEEL := 8.0 / 31.0
const RUN_HEEL := 6.0 / 19.0
const WALK_SUPPORT := 13.0 / 31.0
const RUN_SUPPORT := 3.0 / 19.0

class Shoe:
	var side: String
	var sign_x: float
	var hip: Vector3
	var home: Vector3
	var length: float
	var mark: Vector3
	var pin: Vector3
	var pin_yaw := 0.0
	var yaw := 0.0
	var pitch: float
	var knee: Vector3
	var planted := false
	var phase := 1.0
	var toe_off := 0.0
	var departure := Vector3.ZERO
	var departure_yaw := 0.0
	var stop_from: Vector3
	var stop_pitch: float
	var stop_yaw: float
	var stop_delay: float

	func fit(rig: EBSkinnedRig, name: String) -> void:
		side = name
		sign_x = 1.0 if side == "Left" else -1.0
		var sk := rig._skel
		var body := rig._skeleton_to_body
		hip = (body * sk.get_bone_global_rest(rig._bones[name + "UpLeg"])).origin * rig._body_scale
		var joint := (body * sk.get_bone_global_rest(rig._bones[name + "Leg"])).origin * rig._body_scale
		var rest := (body * sk.get_bone_global_rest(rig._bones[name + "Foot"])).origin * rig._body_scale
		length = joint.distance_to(hip) + joint.distance_to(rest)
		home = hip + Vector3(0.07, 0, 0.19 if sign_x > 0 else 0.25) * sign_x * length
		home.y = rest.y
		mark = home
		knee = Vector3(0.17 * sign_x, 0.0, 1.0)

	func stop(delay: float) -> void:
		stop_delay = delay
		stop_from = mark
		stop_pitch = pitch
		stop_yaw = yaw

	func gather(t: float) -> void:
		var u := smoothstep(stop_delay, stop_delay + 0.16, t)
		mark = stop_from.lerp(home, u)
		mark.y += minf(0.066, stop_from.distance_to(home) * 0.18) * sin(PI * u)
		pitch = stop_pitch * (1.0 - u)
		yaw = stop_yaw * (1.0 - u)
		planted = u == 1.0

	# Stance may be wider than that of the source. Sink through both knees
	# instead of pulling the supporting heel off its mark at full extension.
	func ceiling(pivot: Vector3, turn: float, stance := false) -> float:
		var aim := home if stance else mark
		var joint := pivot + hip.rotated(Vector3.UP, turn)
		var flat := (aim - joint).slide(Vector3.UP)
		var vertical := sqrt(maxf(0.0, length * length * 0.996 - flat.length_squared()))
		return aim.y + vertical - hip.y

var left := Shoe.new()
var right := Shoe.new()
var walk := Motion.LIBRARY.get_animation(WALK)
var run := Motion.LIBRARY.get_animation(RUN)
var phase := 0.0
var active := false
var heel := 0 # -1 right, +1 left, 0 no touchdown this frame
var support := 0.0
var jog := 0.0
var weight := 0.0
var hips := Vector3.ZERO
var yaw := 0.0
var spine := Vector3.ZERO
var head := Vector3.ZERO
var arm := Vector3.ZERO
var fore := Vector3.ZERO
var shield := Vector3.ZERO
var shield_fore := Vector3.ZERO
var blade := Vector3.ZERO
var _previous := Vector3.ZERO
var _stopping := 0.0
var _stop_weight := 0.0
var _travel := 0.0
var _walk_time := 0.0
var _run_time := 0.0

func fit(rig: EBSkinnedRig) -> void:
	left.fit(rig, "Left")
	right.fit(rig, "Right")
	reset()

func reset() -> void:
	phase = 0.0
	weight = 0.0
	active = false
	heel = 0
	_stopping = 0.0
	for shoe in [left, right]:
		shoe.planted = false
		shoe.phase = 1.0
		shoe.departure = Vector3.ZERO
		shoe.departure_yaw = 0.0

func _mix(index: int) -> Vector3:
	return walk.position_track_interpolate(index, _walk_time).lerp(
		run.position_track_interpolate(index, _run_time), jog)

func _body(speed: float, load: float) -> void:
	_walk_time = fposmod(phase + WALK_HEEL, 1.0) * walk.length
	_run_time = fposmod(phase + RUN_HEEL, 1.0) * run.length
	var belt := _mix(Track.BELT)
	var torso := _mix(Track.TRUNK)
	hips = _mix(Track.ROOT) * Vector3(0.90, 0.95, 0.38)
	hips.y -= 0.050 + 0.049 * jog
	yaw = belt.y * 0.84
	spine = Vector3(0.03 + torso.x + 0.12 * jog, torso.y - yaw, torso.z + belt.z * 0.45)
	head = Vector3(-0.72 * spine.x, -0.78 * torso.y, -0.70 * spine.z)
	# The source runs empty-handed. Retain the alternating shoulder drive
	# and elbow flexion, but fold each forearm under its own piece of gear.
	var r := _mix(Track.R_ARM)
	var f := _mix(Track.R_FORE)
	var l := _mix(Track.L_ARM)
	var g := _mix(Track.L_FORE)
	var effort := lerpf(0.72, 0.49, load) * smoothstep(0.0, 1.08, speed)
	arm = Vector3(-0.25 + r.x * 0.60, -0.36 + 0.64 * r.y, 0.17 + r.z * effort)
	fore = Vector3(-0.15 + f.x * 0.50, 0.08 + f.y * 0.38 + r.z * 0.21, 0.68 + f.z * 0.35)
	shield = Vector3(0.32 + l.x * 0.52, -0.34 + 0.65 * l.y, 0.16 + l.z * 0.68)
	shield_fore = Vector3(0.07 + g.x * 0.31, 0.12 + g.y * 0.35 + l.z * 0.23, 0.76 + g.z * 0.28)
	blade = Vector3(-0.45 + 0.20 * f.x, 0.72 + effort * (0.35 * f.y + 0.32 * r.z), 0.76 - 0.20 * r.z)

func _swing(shoe: Shoe, source: Animation, u: float, heel_time: float, planted: float) -> Vector3:
	# The final two channels of each arm group in the locomotion files
	# are ankle and roll/knee, rather than grip and edge.
	var foot := Track.L_GRIP if shoe == left else Track.R_GRIP
	var offset := heel_time + (0.0 if shoe == left else 0.5)
	var time := fposmod(offset + lerpf(planted, 1.0, u), 1.0) * source.length
	var launch := source.position_track_interpolate(foot, fposmod(offset + planted, 1.0) * source.length)
	var land := source.position_track_interpolate(foot, offset * source.length)
	var ankle := source.position_track_interpolate(foot, time)
	var roll := source.position_track_interpolate(foot + 1, time)
	var lift := maxf(0.0, ankle.y - lerpf(launch.y, land.y, u))
	var stride := inverse_lerp(launch.z, land.z, ankle.z)
	# Normalizing the run's *short* support interval exaggerates the
	# airborne overshoot. Let the heel trail, without a straight-leg split.
	if stride < 0.0:
		stride = 0.28 * tanh(stride / 0.28)
	elif stride > 1.0:
		stride = 1.0 + 0.18 * tanh((stride - 1.0) / 0.18)
	var ease := smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.82, 1.0, u))
	shoe.knee = shoe.knee.lerp(Vector3(roll.y + 0.10 * shoe.sign_x, roll.z, 1.0), 1.0 if source == walk else jog)
	return Vector3(roll.x * ease, lift, stride)

func _shoe(rig: EBSkinnedRig, shoe: Shoe, p: float, span: float, driven: bool, first: bool) -> void:
	var x := shoe.hip.x + shoe.sign_x * lerpf(0.034, 0.009, jog)
	var z := shoe.hip.z + span * 0.49
	var here := Vector3(x, shoe.home.y, z - p * _travel)
	var start := first or p < shoe.phase
	shoe.phase = p
	# Braking lengthens the support interval. A shoe already in flight
	# cannot re-enter it until the *next* heel strike.
	if p < support and (start or shoe.planted):
		if not shoe.planted:
			shoe.pin = rig.to_global(shoe.mark if first else here)
			shoe.pin_yaw = rig.global_rotation.y
		shoe.mark = rig.to_local(shoe.pin) if driven else here
		shoe.mark.y = shoe.home.y
		shoe.yaw = clampf(angle_difference(rig.global_rotation.y, shoe.pin_yaw), -0.61, 0.61)
		shoe.departure = (shoe.mark - here).limit_length(0.43)
		shoe.departure_yaw = shoe.yaw
		shoe.pitch = 0.0
		shoe.planted = true
		shoe.knee = Vector3(0.13 * shoe.sign_x, 0.0, 1.0)
	else:
		if shoe.planted or start:
			shoe.toe_off = support
		var u := clampf(inverse_lerp(shoe.toe_off, 1.0, p), 0.0, 1.0)
		var a := _swing(shoe, walk, u, WALK_HEEL, WALK_SUPPORT)
		var b := _swing(shoe, run, u, RUN_HEEL, RUN_SUPPORT)
		var swing := a.lerp(b, jog)
		var out := sin(PI * u)
		var carry := 1.0 - smoothstep(0.0, 0.55, u)
		shoe.yaw = shoe.departure_yaw * carry
		shoe.pitch = clampf(swing.x, -0.47, lerpf(0.78, 1.18, jog))
		var toe := maxf(0.17 * sin(shoe.pitch), -0.08 * sin(shoe.pitch))
		var up := maxf(toe, swing.y * shoe.length * lerpf(0.77, 0.65, jog) + 0.032 * out)
		shoe.mark = Vector3(x + shoe.sign_x * 0.036 * out, shoe.home.y + up, z - span * (1.0 - swing.z))
		shoe.mark += shoe.departure * carry
		shoe.planted = false
	# At rest the feet are staggered. Don't teleport to the clip's first
	# stride on the first render tick, especially when turning from idle.
	if not shoe.planted or not driven:
		shoe.mark = shoe.home.lerp(shoe.mark, weight)
		shoe.pitch *= weight

func advance(rig: EBSkinnedRig, dt: float, speed: float) -> void:
	heel = 0
	if speed <= 0.0:
		if not active:
			return
		if _stopping == 0.0:
			# If braking in flight, the foot nearest touchdown arrives
			# first. Don't pop both soles down on the same frame.
			var left_first := right.planted if left.planted != right.planted else left.phase > right.phase
			left.stop(0.0 if left_first else 0.10)
			right.stop(0.10 if left_first else 0.0)
			_stop_weight = weight
		_stopping += dt
		left.gather(_stopping)
		right.gather(_stopping)
		weight = _stop_weight * (1.0 - smoothstep(0.0, 0.25, _stopping))
		if _stopping >= 0.26:
			reset()
		return
	var first := not active
	var body := rig.get_parent() as CharacterBody3D
	var driven := body != null
	var distance := speed * dt
	if first:
		active = true
		left.mark = rig._bone_local_xform("LeftFoot").origin
		right.mark = rig._bone_local_xform("RightFoot").origin
	else:
		# A render frame may contain zero, one, or several physics ticks.
		# Integrate the actual displacement exactly once, including slides.
		var actual := rig.global_position.slide(Vector3.UP).distance_to(_previous)
		if driven:
			distance = actual
		elif actual > 0.00001 and actual < 0.85 and dt > 0.0:
			# Scripted walk-ins move the actor without a CharacterBody.
			driven = true
			distance = actual
			speed = minf(actual / dt, EBPlayerController.SPRINT_SPEED)
	_previous = rig.global_position.slide(Vector3.UP)
	if _stopping > 0.0 or distance > 1.1:
		# A resumed walk or a teleport must not inherit a stale world pin.
		for shoe in [left, right]:
			shoe.planted = false
			shoe.phase = 1.0
			shoe.departure = Vector3.ZERO
		distance = 0.0
	_stopping = 0.0
	weight = move_toward(weight, 1.0, dt * 7.5)
	var pace := smoothstep(1.55, 3.95, speed)
	var sprint := smoothstep(EBPlayerController.WALK_SPEED, EBPlayerController.SPRINT_SPEED, speed)
	# Full-stick travel (4.6 m/s) is already a jog. Save the higher heel
	# recovery and forward lean of the original run for an actual sprint.
	jog = 0.72 * pace + 0.28 * sprint
	_travel = minf(1.47, 0.52 + speed * 0.65) + 1.20 * pace + 0.98 * sprint
	support = lerpf(0.515, 0.285, pace) - sprint * 0.078
	var span := _travel * support
	if first:
		# The left boot is already partway through a stance at rest.
		# Starting at phase zero would drag it beyond the knee's reach.
		phase = clampf((left.hip.z + span * 0.49 - left.mark.z) / _travel, 0.0, support * 0.65)
	var next := phase + distance / _travel
	if not first and (not body or body.is_on_floor()):
		if next >= 1.0:
			heel = 1
		elif phase < 0.5 and next >= 0.5:
			heel = -1
	phase = fposmod(next, 1.0)
	_body(speed, rig.inertia)
	_shoe(rig, left, phase, span, driven, first)
	_shoe(rig, right, fposmod(phase + 0.5, 1.0), span, driven, first)
	if body and body.is_on_floor():
		var normal := rig.global_basis.inverse() * body.get_floor_normal()
		if normal.y > 0.5 and normal.y < 0.9999:
			# Plane through the controller's ground point on a ramp. Stay
			# independent of the collider on stairs and at the edge of a drop.
			var slope := atan2(normal.z, normal.y)
			for shoe in [left, right]:
				var rise := -normal.dot(shoe.mark.slide(Vector3.UP)) / normal.y
				shoe.mark.y += clampf(rise, -0.16, 0.16)
				shoe.pitch += slope

func ground_height(pivot: Vector3, turn: float) -> float:
	return maxf(-0.21, minf(left.ceiling(pivot, turn), right.ceiling(pivot, turn)))
