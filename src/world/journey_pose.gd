extends RefCounted

## A one-frame layer over the current stride. Keep the rig's own hand,
## helmet and grounded-leg solvers, without replacing its locomotion state.
var right := Vector3(-0.42, -0.80, 0.36)
var forearm := Vector3(-0.12, 0.0, 1.0)
var blade := Vector3(-0.46, 0.84, 0.28)
var shield := Vector3(0.45, -0.85, 0.24)
var left_fore := Vector3(0.14, -0.31, 0.91)
var spine := Vector3.ZERO
var head := Vector3.ZERO
var turn := 0.0
var knees := 0.0
var step := Vector3.ZERO
var back_foot := Vector3.ZERO
var stow := 0.0

func apply(rig: EBSkinnedRig, dt: float, weight: float) -> Vector3:
	if weight <= 0.001:
		return rig.socket_weapon_r.global_position
	var arm := rig._cur_r_arm
	var fore := rig._cur_r_fore
	var edge := rig._cur_blade_up
	var plate := rig._cur_l_arm
	var elbow := rig._cur_l_fore
	var look := rig._cur_head_rot
	var chest := rig._cur_spine_rot
	var hips := rig._cur_hips_offset
	var yaw := rig._cur_pivot_yaw
	var planted := rig._steps.active
	var front := rig._steps.lead
	var rear := rig._steps.trail
	rig._cur_r_arm = arm.lerp(right, weight).normalized()
	rig._cur_r_fore = fore.lerp(forearm, weight).normalized()
	rig._cur_blade_up = edge.lerp(blade, weight).normalized()
	rig._cur_l_arm = plate.lerp(shield, weight).normalized()
	rig._cur_l_fore = elbow.lerp(left_fore, weight).normalized()
	rig._cur_head_rot = look.lerp(head, weight)
	rig._cur_spine_rot = chest.lerp(spine, weight)
	rig._cur_hips_offset.y -= knees * weight
	rig._cur_pivot_yaw += turn * weight
	if not step.is_zero_approx() or not back_foot.is_zero_approx():
		rig._steps.active = true
		rig._steps.lead = step * weight
		rig._steps.trail = back_foot * weight
	# The normal solve has already spent one angular step returning to
	# guard. Recover that step plus this frame's motion, or the rope wrist
	# is rate-limited to chest height indefinitely at high frame rates.
	rig._apply_skeleton_pose(2.0 * dt)
	rig._sync_equipment_sockets()
	var fist := rig.socket_weapon_r.global_position
	# Free the rope hand. Sling the actual equipped blade across the back;
	# the source socket and the player's parent never change.
	if stow > 0.0:
		var shoulder := rig._bone_local_xform("Spine02").origin + Vector3(-0.31, 0.23, -0.25)
		var sheath := Transform3D(Basis(Vector3.BACK, 3.78), shoulder)
		rig.socket_weapon_r.transform = rig.socket_weapon_r.transform.interpolate_with(sheath, stow)
	# The solved skeleton stays on screen but the next walking pose starts
	# from its own unweighted inputs, even on a 30 Hz frame or interruption.
	rig._cur_r_arm = arm
	rig._cur_r_fore = fore
	rig._cur_blade_up = edge
	rig._cur_l_arm = plate
	rig._cur_l_fore = elbow
	rig._cur_head_rot = look
	rig._cur_spine_rot = chest
	rig._cur_hips_offset = hips
	rig._cur_pivot_yaw = yaw
	rig._steps.active = planted
	rig._steps.lead = front
	rig._steps.trail = rear
	return fist

func ride(rig: EBSkinnedRig, dt: float, t: float, down: bool, weight: float) -> void:
	# The hoist takes up slack, the helmet follows the passing masonry,
	# then the front boot catches the brake before both knees extend.
	var brake := sin(PI * smoothstep(0.75, 1.04, t))
	var load := sin(PI * smoothstep(-0.15, 0.24, t))
	var glance := sin(PI * smoothstep(0.08, 0.88, t))
	var sway := sin(t * TAU * 1.45)
	var look := 0.32 if down else -0.31
	knees = 0.05 + 0.17 * brake + 0.12 * load
	turn = 0.13 * sway - 0.27 * glance
	spine = Vector3(0.09 + 0.32 * brake + 0.17 * load, -0.22 * glance, 0.07 * sway)
	head = Vector3(look * glance - 0.15 * brake, 0.30 * sway, 0.02)
	right = Vector3(-0.46, -0.76, 0.22 - 0.43 * load)
	forearm = Vector3(-0.19, -0.25 + 0.63 * glance, 0.88)
	blade = Vector3(-0.32 - 0.15 * load, 0.86 - 0.38 * brake, 0.30 + 0.52 * brake)
	shield = Vector3(0.61, -0.72, 0.13 + 0.31 * brake)
	left_fore = Vector3(0.22, -0.18 + 0.48 * load, 0.91)
	step = Vector3(0.09, 0.09 * sin(PI * smoothstep(0.68, 0.88, t)), 0.16 * brake)
	back_foot = Vector3(-0.06, 0.12 * sin(PI * smoothstep(-0.14, 0.11, t)), -0.08)
	apply(rig, dt, weight)

func rappel(rig: EBSkinnedRig, dt: float, phase: float, weight: float, release: float) -> Vector3:
	var stroke := sin(phase * TAU * 2.2)
	var tuck := smoothstep(-0.20, 0.09, phase)
	knees = 0.12 + 0.08 * stroke
	spine = Vector3(0.28 - 0.52 * tuck, -0.26 + 0.12 * stroke, -0.13)
	head = Vector3(0.31 + 0.18 * stroke, -0.21, 0.13)
	right = Vector3(-0.34, -0.16 + 0.97 * tuck + stroke * 0.26, 0.76)
	forearm = Vector3(0.31, 0.90 + stroke * 0.14, 0.49)
	blade = Vector3.UP
	shield = Vector3(0.60, -0.67, -0.33)
	left_fore = Vector3(0.15, -0.36, 0.76)
	step = Vector3(0.04, 0.36 + 0.20 * stroke, 0.18)
	back_foot = Vector3(-0.04, 0.19 - 0.15 * stroke, 0.33)
	stow = smoothstep(0.05, 0.80, weight) * (1.0 - release)
	return apply(rig, dt, weight)

func land(rig: EBSkinnedRig, dt: float, weight: float) -> void:
	knees = 0.38
	spine = Vector3(0.81, -0.33, -0.16)
	head = Vector3(-0.14, 0.11, 0.16)
	right = Vector3(-0.53, -0.71, 0.42)
	forearm = Vector3(-0.14, -0.81, 0.52)
	blade = Vector3(-0.77, 0.16, 0.49)
	shield = Vector3(0.79, -0.29, -0.24)
	left_fore = Vector3(0.18, -0.34, 0.88)
	step = Vector3(0.13, 0.0, 0.22)
	back_foot = Vector3(-0.07, 0.0, -0.21)
	apply(rig, dt, weight)

func gather(rig: EBSkinnedRig, dt: float, at: Vector3, reach: float, catch: float, depth: float) -> void:
	var local := rig.to_local(at)
	var angle := clampf(atan2(local.x, local.z), -1.15, 1.15)
	var still := rig._pose == "idle"
	var low := reach * depth * (1.0 if still else 0.25)
	knees = 0.24 * low
	turn = angle * 0.51 + 0.18 - 0.28 * catch
	spine = Vector3(0.18 + 0.75 * low, angle * 0.24 + 0.26, -0.23 * low)
	head = Vector3(0.32 * reach - 0.17 * catch, angle * 0.25 - 0.24, 0.08)
	right = Vector3(-0.51 + 0.39 * reach, -0.70 + 0.23 * catch, 0.74 * reach)
	forearm = Vector3(0.19 * angle, -0.63 * reach + 0.84 * catch, 0.84)
	blade = Vector3(-0.88 + 0.56 * catch, 0.34 + 0.81 * catch, 0.22)
	shield = Vector3(0.72, -0.82, -0.45 * reach)
	if still:
		step = Vector3(0.065, 0.065 * sin(PI * reach), 0.12 * reach)
	apply(rig, dt, maxf(reach, catch) * (1.0 if still else 0.75))
