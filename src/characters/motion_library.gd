extends RefCounted

## World-space FK from the CC0 source, expressed in an unturned +Z stance.
## The tracks are sampled, never played on the destination skeleton. The combat
## clock owns the playhead; there is no second timer to drift through a hit stop.
const LIBRARY: AnimationLibrary = preload("res://assets/motion/fighter.tres")
const Family := EBTypes.EnemyArchetype
enum Track { ROOT, TRUNK, BELT, R_ARM, R_FORE, R_GRIP, R_EDGE, L_ARM, L_FORE, L_GRIP, L_EDGE }

var clip: Animation
var seconds := 0.0
var weight := 0.0
var edge_weight := 0.0
var shift := Vector3.ZERO
var spine := Vector3.ZERO
var turn := 0.0
var arm := Vector3.ZERO
var fore := Vector3.ZERO
var grip := Vector3.ZERO
var blade := Vector3.ZERO
var other := Vector3.ZERO
var other_fore := Vector3.ZERO
var other_grip := Vector3.ZERO
var other_blade := Vector3.ZERO

func clear() -> void:
	weight = 0.0
	edge_weight = 0.0
	clip = null

func _track(index: int) -> Vector3:
	return clip.position_track_interpolate(index, seconds)

func _sample(yaw: float, bank: float) -> void:
	var trunk := _track(Track.TRUNK)
	var belt := _track(Track.BELT)
	shift = _track(Track.ROOT)
	# Keep the authored stance and the extra reach for a short weapon.
	# Distribute the smaller source twists across the belt and ribcage.
	var slack := 1.0 - smoothstep(0.24, 0.85, absf(yaw))
	turn = clampf(0.33 * belt.y, -0.23, 0.23) * slack
	spine = Vector3(0.63 * trunk.x, 0.42 * trunk.y, 0.74 * trunk.z + 0.20 * belt.z)
	spine.y = clampf(spine.y, -0.29, 0.29) * slack
	shift *= Vector3(0.42, 0.54, 0.48)
	# The source vectors already include their parents' rotation. Undo
	# the destination pivot exactly once, including for the spare arm.
	var body := Basis(Vector3.UP, -yaw - turn * weight)
	var plane := body * Basis(Vector3.BACK, bank)
	arm = plane * _track(Track.R_ARM)
	fore = plane * _track(Track.R_FORE)
	grip = plane * _track(Track.R_GRIP)
	blade = plane * _track(Track.R_EDGE)
	other = body * _track(Track.L_ARM)
	other_fore = body * _track(Track.L_FORE)
	other_grip = body * _track(Track.L_GRIP)
	other_blade = body * _track(Track.L_EDGE)

static func _attack(action: String, family: int, line: Vector2) -> StringName:
	var staff := family == Family.POLEARM
	var vertical := absf(line.y) > 0.9
	if action == "bash":
		return &"Block_Attack"
	if action in ["thrust", "exec_stab"]:
		return &"2H_Melee_Attack_Stab" if staff else &"1H_Melee_Attack_Stab"
	if staff or (action == "smash" and vertical):
		return &"2H_Melee_Attack_Chop" if vertical else &"2H_Melee_Attack_Slice"
	if family == Family.DUAL_BLADE:
		return &"Dualwield_Melee_Attack_Slice" if absf(line.y) > 0.5 else &"Dualwield_Melee_Attack_Chop"
	if vertical:
		return &"1H_Melee_Attack_Chop"
	return &"1H_Melee_Attack_Slice_Diagonal" if absf(line.y) > 0.4 else &"1H_Melee_Attack_Slice_Horizontal"

## draw: 0..1 before release; phase: 0..1 between release and contact;
## recover: 0..1 after contact. Time markers are taken from each source clip.
func attack(action: String, family: int, line: Vector2, yaw: float, draw: float,
		phase: float, recover: float, player: bool, stopped: bool, connected := false) -> void:
	clip = LIBRARY.get_animation(_attack(action, family, line))
	var marks: Vector3 = clip.get_meta(&"beats")
	var cut := action in ["swing", "jump_finisher", "smash"]
	var vertical := absf(line.y) > 0.9
	# The Knight horizontal is a true right-handed backhand. Follow that
	# arc in the opposite direction for a forehand, NOT a reflection of
	# the right arm through the spine. Dual blades have their own handoff.
	var reverse := cut and (line.y > 0.0 if vertical else line.x > 0.0) and family != Family.DUAL_BLADE
	var start := clip.length if reverse else 0.0
	var chamber := marks.z if reverse else marks.x
	var exit := marks.x if reverse else marks.z
	var end := 0.0 if reverse else clip.length
	var bank := 0.0
	if cut and not vertical:
		var slope := 0.0 if absf(line.y) < 0.4 else 0.49
		bank = clampf(atan2(line.y * signf(line.x), absf(line.x)) - slope, -0.72, 0.72)
	if draw < 1.0:
		seconds = lerpf(start, chamber, draw)
		# Settle onto the chosen school/weapon's exact tell. In particular
		# a long axe and a short knife cannot share a camera-space endpoint.
		weight = smoothstep(0.0, 0.32, draw) * (1.0 - smoothstep(0.48, 0.96, draw))
		weight *= 0.44 if player else 0.76
	elif phase < 1.0:
		seconds = lerpf(chamber, marks.y, phase)
		weight = (0.27 if player else 0.41) * sin(PI * smoothstep(0.0, 0.79, phase))
		if stopped:
			weight *= 1.0 - smoothstep(0.0, 0.58, phase)
	else:
		# After a shield checks the edge, return to the near side of the
		# same trajectory. Never play a second hit on the way out.
		var through := clampf(recover / 0.35, 0.0, 1.0)
		var settle := clampf((recover - 0.35) / 0.65, 0.0, 1.0)
		if stopped:
			exit = chamber
			end = start
		elif connected:
			# Resistance shortens the available arc. The remaining
			# momentum goes into the shoulder, not through the target.
			exit = lerpf(marks.y, exit, 0.26)
		seconds = lerpf(lerpf(marks.y, exit, through), end, settle)
		weight = smoothstep(0.03, 0.35, recover) * (1.0 - smoothstep(0.65, 1.0, recover))
		weight *= 0.40 if player or stopped else 0.65
		if connected and not stopped:
			weight *= 0.40
		if action == "smash":
			# Keep the massive head down until after the floor beat.
			weight *= 0.35 * smoothstep(1.62, 2.25, phase)
	# Short two-hand sword poses have less room between the palms than
	# a pole. Preserve the motion while keeping the shaft out of the ribs.
	if family == Family.POLEARM:
		weight *= 0.64 if draw < 1.0 or phase >= 1.0 else 0.35
	elif action == "smash" and phase < 1.0:
		weight *= 0.51
	edge_weight = weight * (0.57 if cut else 0.38)
	_sample(yaw, bank)
	if reverse:
		# Reversing the arm arc mustn't move the pelvis backwards on a
		# lunge. Reuse the forward weight transfer under the reversed cut.
		var drive := minf(1.0, phase)
		var u := lerpf(marks.x * draw, marks.y, drive)
		shift = clip.position_track_interpolate(Track.ROOT, lerpf(u, clip.length, recover)) * 0.44

func react(pose: String, t: float, elapsed: float, duration: float, yaw: float, side: float) -> void:
	var key: StringName
	match pose:
		"block", "intercept":
			key = &"Block"
			# Only the lift; the raised plate is the live interception mark.
			t = minf(1.0, elapsed / 0.125) * 0.32
			weight = 0.60 * (1.0 - smoothstep(0.055, 0.15, elapsed))
			if pose == "intercept":
				# A reactive lift must settle before the other fighter's
				# fast cut arrives; leave the target steady for the bind.
				t = minf(1.0, elapsed / 0.055) * 0.32
				weight = 0.38 * (1.0 - smoothstep(0.015, 0.055, elapsed))
		"block_hit":
			key = &"Block_Hit"
			weight = 0.60 * smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.62, 1.0, t))
		"hit_react":
			key = &"Hit_A" if side > 0.0 else &"Hit_B"
			weight = 0.46 * smoothstep(0.0, 0.10, t) * (1.0 - smoothstep(0.66, 1.0, t))
		"dodge_l", "dodge_r":
			key = &"Dodge_Left" if pose == "dodge_l" else &"Dodge_Right"
			t = clampf(minf(elapsed / 0.105, (duration - elapsed) / 0.115), 0.0, 1.0)
			weight = 0.44 * smoothstep(0.0, 0.46, t)
		_:
			return
	if weight <= 0.0:
		return
	clip = LIBRARY.get_animation(key)
	seconds = clip.length * t
	edge_weight = 0.36 * weight
	_sample(yaw, 0.0)
	if pose in ["dodge_l", "dodge_r"]:
		# The gameplay sidestep already clears the active blade.
		shift.x = 0.0
