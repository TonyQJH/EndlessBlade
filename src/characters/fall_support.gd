extends RefCounted

## The paving in the tumbling skeleton's coordinate system. Work before
## posing the wrists: neither a sword nor a shield can slide out of a hand.
const Role := preload("res://src/combat/duel_performance.gd")
var up: Vector3
var floor_y: float
var height: float
var tilt: float
var role: Role
var press: float
var phase: float
var pivot_inverse: Transform3D
var front: Vector3
var rear: Vector3

func _init(actor: EBSkinnedRig) -> void:
	# These are in actor space, outside the turning pelvis. Start the
	# recovery on the boots that were actually there at the lethal hit.
	front = actor._bone_local_xform("LeftFoot").origin
	rear = actor._bone_local_xform("RightFoot").origin

func align(actor: EBSkinnedRig) -> void:
	var pivot := actor._model_pivot
	var scale := actor._body_scale
	var pitch := absf(actor._cur_pivot_pitch)
	phase = actor._finish.phase(actor._pose_time)
	role = actor._finish.opponent
	height = actor.rig_height / scale
	up = Vector3.UP * pivot.basis.orthonormalized()
	tilt = smoothstep(0.23, 1.43, pitch)
	press = smoothstep(0.06, role.accent, phase) * (1.0 - smoothstep(role.accent, role.floor_beat(), phase))
	# Rigs have different spinal curvature and shoulder width. Bring the
	# trunk to rest first; a low wrist should bend, not levitate its owner.
	var low := minf(up.dot(actor._body_joint("Hips")) - 0.085 * height,
		up.dot(actor._body_joint("Spine02")) - 0.093 * height)
	low = minf(low, up.dot(actor._body_joint("Head")) - 0.063 * height)
	for joint in ["LeftArm", "RightArm"]:
		low = minf(low, up.dot(actor._body_joint(joint)) - 0.030 * height)
	var bounce := sin(PI * smoothstep(role.floor_beat(), role.floor_beat() + 0.062, phase))
	var settle := smoothstep(1.08, 1.47, pitch)
	var level := lerpf(pivot.position.y / scale, 0.015 * height * bounce - low, settle)
	floor_y = minf(-level, low)
	pivot.position.y = -floor_y * scale
	pivot_inverse = pivot.transform.affine_inverse()

func leg(actor: EBSkinnedRig, side: String, hip: Vector3, ankle: Vector3, upper: float, lower: float) -> void:
	var sign_x := -1.0 if side == "Right" else 1.0
	var lead := sign_x * role.lean > 0.0
	var level := floor_y + 0.053 * height
	var pole := Vector3(0.20 * sign_x, 0, 1)
	var time := actor._finish.answer_time(phase)
	var stagger := smoothstep(0.06 if lead else 0.17, 0.18 if lead else 0.29, phase)
	var recover := smoothstep(-0.83 if lead else -0.57, -0.22 if lead else -0.06, time)
	if not actor._finish.physical() or (lead and role.kneels()):
		recover = 0.0
	var mark := Vector3(0.115 * sign_x, 0, (0.075 if lead else -0.14)) * actor.rig_height
	mark.z += -0.23 + (0.51 if lead else 0.31) * recover
	mark = (front if sign_x > 0 else rear).lerp(mark, stagger)
	var step := sin(PI * stagger) + sin(PI * recover)
	var release := smoothstep(0.18, 0.58, time)
	ankle = (pivot_inverse * mark).lerp(ankle, release)
	level += 0.047 * height * step * (1.0 - release)
	ankle += up * (level - up.dot(ankle))
	if role.kneels() and lead:
		# Put the supporting knee down first, with the shin folded back.
		var dy := clampf(level - up.dot(hip), -upper, 0.0)
		var knee := hip + pole.slide(up).normalized() * sqrt(maxf(0.0, upper * upper - dy * dy)) + up * dy
		var heel := Vector3(0.26 * sign_x, 0, -1).slide(up).normalized()
		var rise := clampf(level - up.dot(knee), -lower, lower)
		ankle = ankle.lerp(knee + heel * sqrt(maxf(0.0, lower * lower - rise * rise)) + up * rise, press)
		pole = pole.lerp(hip.direction_to(knee), press)
	# Let the other leg slide straight as the hip rolls. A standing stance
	# rotated through 90° would leave one boot buried and one in the air.
	var away := Vector3(sign_x * (0.39 if lead else 0.14), -1, 0).slide(up).normalized()
	var extension := (0.87 if lead else 0.984) if not role.prone() else 0.991
	var span := (upper + lower) * extension
	var drop := level - up.dot(hip)
	ankle = ankle.lerp(hip + away * sqrt(maxf(0.0, span * span - drop * drop)) + up * drop, tilt)
	pole = pole.lerp(Vector3.RIGHT * sign_x + up * (0.15 if role.prone() else 0.77), tilt)
	actor._reach(side + "UpLeg", side + "Leg", side + "Foot", ankle, pole)

## Rotate an already solved hinge about the shoulder–wrist or hip–ankle
## line until it clears the ground. Neither segment changes length.
func clear_hinge(ray: Vector3, center: Vector3, pole: Vector3, radius: float) -> Vector3:
	var gap := floor_y + 0.032 * height - up.dot(center)
	if radius * up.dot(pole) >= gap:
		return pole
	var limit := up.slide(ray)
	var fraction := clampf(gap / maxf(0.0001, radius * limit.length()), -1.0, 1.0)
	var vertical := limit.normalized()
	var across := ray.cross(vertical)
	if across.dot(pole) < 0.0:
		across = -across
	return vertical * fraction + across * sqrt(maxf(0.0, 1.0 - fraction * fraction))

func hand(actor: EBSkinnedRig, side: String, frame: Basis) -> Basis:
	var right := side == "Right"
	var shield := not right and actor._has_shield
	var blade := right or actor._is_dual_wield
	var grip := actor._grip_offset_r if right else actor._grip_offset_l
	var scale := actor._body_scale
	var wrist := actor._body_joint(side + "Hand")
	var shoulder := actor._body_joint(side + "Arm")
	var pole := actor._body_joint(side + "ForeArm") - shoulder
	var level := floor_y + 0.049 * height
	if shield:
		# Roll a plate onto its back instead of driving its rim through
		# the floor. Account for the full radius, including a tilted rim.
		var turn := actor._shortest_arc_quat(frame.z, up)
		frame = Basis(Quaternion.IDENTITY.slerp(turn, 0.93 * tilt)) * frame
		var rim := actor.shield_height() * 0.5 * up.slide(frame.z).length() / scale
		level = maxf(level, floor_y + rim - up.dot(frame * grip) + 0.01)
	var desired := minf(up.dot(wrist), floor_y + height * (0.19 if shield else 0.11))
	var y := maxf(level, lerpf(up.dot(wrist), desired, tilt))
	var target := wrist + up * (y - up.dot(wrist))
	actor._reach(side + "Arm", side + "ForeArm", side + "Hand", target, pole)
	if blade:
		var edge := frame * (grip + actor.blade_tip.position / scale)
		var rest := floor_y + height * (0.048 if role.giant() else 0.019)
		var delta := rest - up.dot(actor._body_joint(side + "Hand"))
		var aim := incline(edge.normalized(), delta / edge.length(), tilt)
		frame = Basis(actor._shortest_arc_quat(edge.normalized(), aim)) * frame
	return frame

func incline(axis: Vector3, minimum: float, weight: float) -> Vector3:
	var slope := clampf(minimum, -1.0, 1.0)
	var y := lerpf(maxf(slope, axis.dot(up)), slope, weight)
	return axis.slide(up).normalized() * sqrt(maxf(0.0, 1.0 - y * y)) + up * y
