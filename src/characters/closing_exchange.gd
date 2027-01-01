extends RefCounted

## The last two-person phrase, after the player's actual killing stroke.
## Coordinates are in the hero's facing frame. Neither it nor the dropped
## weapon submits input, changes health or enters the collision world.
const Body := preload("res://src/characters/player_pose.gd")
const Steps := preload("res://src/characters/duel_steps.gd")
const Finish := preload("res://src/combat/finish_beat.gd")
const Reply := Finish.Role.Reply

static func answer(b: Body, steps: Steps, finish: Finish, t: float, joint: Vector3, reach: float) -> void:
	var role := finish.opponent
	var time := finish.answer_time(t)
	var side := role.lean
	var watch := smoothstep(0.10, 0.24, t) * (1.0 - smoothstep(0.73, 0.93, t))
	var close := smoothstep(0.71, 0.94, t)
	b.head.y += 0.23 * side * watch
	b.head.x += 0.26 * close
	if not joint.is_finite():
		b.left.z += 0.55 * watch
		b.left_fore.y += 0.41 * watch
		b.offset.x -= 0.25 * side * watch
		b.right.z -= 0.54 * close
		return
	var pull := smoothstep(-1.35, -0.72, time) * (1.0 - smoothstep(-0.34, 0.04, time))
	var step := smoothstep(-0.78, -0.08, time) * (1.0 - smoothstep(0.18, 0.89, time))
	var turn := smoothstep(-0.30, 0.16, time)
	var swing := turn * 2.0 - 1.0
	var through := smoothstep(-0.12, 0.23, time) * (1.0 - smoothstep(0.27, 0.86, time))
	var play := smoothstep(0.11, 0.25, t) * (1.0 - smoothstep(0.66, 0.91, t))
	var circle := sin(PI * smoothstep(-1.36, 0.81, time))
	var aim := Vector3(0.92 * side, -0.18, 0.32)
	var cross := 1.0
	var lane := -0.17 * side
	var lift := 0.0
	var shield := role.reply == Reply.BARGE
	var thrust := role.reply == Reply.POINT
	var arm := Vector3(-0.76, -0.48, -0.36)
	var fore := Vector3(-0.36, 0.45, 0.67)
	match role.reply:
		Reply.BARGE:
			# Slip the sword arm back so the face of the shield leads.
			b.left = b.left.lerp(Vector3(0.15, -0.11, 0.98), step)
			b.left_fore = b.left_fore.lerp(Vector3(-0.38, 0.13, 0.89), step)
			# Meet a kneeling guard with the legs. The wrist alone cannot
			# lower a plate to chest level once the opponent has buckled.
			b.crouch -= clampf(1.13 - joint.y, 0.0, 0.41) * step
			b.turn -= 0.42 * step
			b.spine.x += 0.43 * through
			b.head.x -= 0.32 * through
			aim = Vector3(-0.53, 0.46, -0.66)
			lane = -0.22
		Reply.POINT:
			arm = Vector3(-0.48, -0.56, -0.81)
			fore = Vector3(-0.14, -0.19, 0.97)
			aim = Vector3(0.17, 0.04, 0.96)
			b.turn -= 0.42 * pull
			b.crouch -= 0.21 * pull
			lane = 0.20
		Reply.RISE:
			arm = Vector3(-0.72, -0.88, -0.42)
			fore = Vector3(-0.49, -0.56, 0.69)
			aim = Vector3(-0.44, -0.67, 0.36)
			b.crouch -= 0.31 * pull
			b.spine.x += 0.51 * pull - 0.38 * through
			lift = 0.53
		Reply.HIGH, Reply.PLUNGE:
			var leap := role.reply == Reply.PLUNGE
			arm = Vector3(-0.64, 0.79, 0.06)
			fore = Vector3(0.31, 0.90, -0.25)
			aim = Vector3(-0.36, 0.54, -0.82)
			b.spine.x += 0.67 * through - 0.25 * pull
			b.crouch -= 0.27 * through
			if leap:
				var air := sin(PI * smoothstep(-0.45, 0.31, time))
				b.offset.y += 0.38 * air
				b.left_thigh.z += 0.62 * air
				b.right_shin.z -= 0.73 * air
			lift = -0.76
		Reply.LOW:
			aim = Vector3(-0.96, 0.04, -0.18)
			b.crouch -= 0.43 * step
			b.spine.x += 0.49 * step
			b.spine.z -= 0.38 * side * step
			lane = 0.37 * side
			lift = -0.27
		Reply.BIND:
			arm = Vector3(-0.79, 0.19, 0.51)
			fore = Vector3(0.55, 0.81, 0.43)
			aim = Vector3(0.71, 0.68, 0.11)
			cross = -1.0
			b.left.z -= 0.86 * step
			b.spine.x += 0.26 * step
		Reply.HOOK:
			aim = Vector3(0.76, 0.04, 0.49)
			fore = Vector3(0.71, -0.16, 0.61)
			cross = -1.0
			lane = 0.48
			b.spine.y += 0.68 * pull
			b.head.y -= 0.50 * pull
			lift = 0.51
		Reply.SIDE, Reply.REVERSE:
			cross = -1.0 if role.reply == Reply.REVERSE else 1.0
			lane = 0.55 * side
			arm = Vector3(-0.42, -0.17, 0.83)
			fore = Vector3(-cross * 0.82, 0.43, 0.42)
			aim = Vector3(-cross * 0.81, 0.41, -0.17)
			b.spine.z += side * 0.47 * pull
			b.crouch -= 0.34 * pull
			b.turn -= 0.44 * cross * pull
			lift = -0.21
	# Close the distance to the animated shoulder/guard, not the original
	# standing mark. This keeps a short club viable against a kneeling titan.
	var x := lane * circle + 0.38 * joint.x * step
	var span := 0.61 if shield else 0.47 + 0.83 * reach
	var rise := joint.y - (1.39 + b.crouch + b.offset.y)
	var along := sqrt(maxf(0.25, span * span - rise * rise - pow(joint.x - x, 2)))
	var distance := clampf(joint.z - along, 0.08, 1.76)
	b.offset.x = lerpf(b.offset.x, x, play)
	b.offset.z = lerpf(b.offset.z, -0.08 * pull + distance * step, play)
	b.offset.y += clampf(rise - 0.45, 0.0, 0.26) * step
	b.crouch -= 0.11 * step
	b.spine.x += 0.24 * step
	b.head.x -= 0.21 * step
	b.right = b.right.lerp(arm, play)
	b.right_fore = b.right_fore.lerp(fore, play)
	b.blade = b.blade.lerp(aim, play)
	if not shield:
		var extend := smoothstep(-0.33, 0.055, time) * (1.0 - smoothstep(0.32, 0.81, time))
		var out := Vector3(cross * swing, lift * swing, 0.35 + 0.58 * (1.0 - absf(swing)))
		if thrust:
			out = Vector3(0.10, 0.05, 1)
		b.right = b.right.lerp(Vector3(-0.21, -0.12, 0.97) + out * 0.68, extend)
		b.right_fore = b.right_fore.lerp(out, extend)
		b.blade = b.blade.lerp(out, extend)
		b.turn += cross * (0.48 * through - 0.30 * pull)
		b.spine.y += cross * 0.66 * through
		b.head.y -= cross * 0.61 * through
		b.left = b.left.lerp(Vector3(0.75, -0.52, -0.57), step)
	# Brake against the lead foot, gather the rear, then lower the point.
	_recover(b, role, t)
	b.speed = 26.0
	steps.closing(time, b.offset, side, distance)

static func _recover(b: Body, role: Finish.Role, t: float) -> void:
	var floor_t := role.floor_beat()
	var watch := smoothstep(role.answer_hit + 0.08, floor_t, t)
	var beat := sin(PI * smoothstep(floor_t - 0.035, floor_t + 0.105, t))
	var follow := sin(PI * smoothstep(role.answer_hit + 0.06, 0.973, t))
	match role.loss:
		Finish.Role.Loss.CROWN, Finish.Role.Loss.OATH:
			# Acknowledge the salute. Only lower the point once the knee
			# and then the breastplate have come to rest.
			b.right_fore = b.right_fore.lerp(Vector3(0.32, 0.71, 0.56), follow)
			b.blade = b.blade.lerp(Vector3(-0.24, 0.95, 0.12), follow)
			b.head.x += 0.21 * beat
			b.left.z -= 0.44 * watch
		Finish.Role.Loss.RIM, Finish.Role.Loss.TOWER, Finish.Role.Loss.DRAG:
			b.left = b.left.lerp(Vector3(0.94, -0.69, -0.17), watch)
			b.left_fore.y -= 0.31 * watch
			b.spine.y -= 0.34 * follow
			b.head.y += 0.29 * follow
			b.right.z -= 0.73 * watch
		_:
			if role.giant():
				b.crouch -= 0.21 * beat
				b.spine.x -= 0.14 * beat
				b.left = b.left.lerp(Vector3(0.28, -0.28, 0.93), beat)
				b.left_fore.y += 0.38 * beat
				b.right = b.right.lerp(Vector3(-0.78, -0.42, -0.38), watch)
			elif role.family == Finish.Role.Family.DUAL_BLADE:
				b.turn += 0.61 * role.lean * watch
				b.head.y -= 0.46 * role.lean * watch
				b.right_fore = b.right_fore.lerp(Vector3(-0.96, 0.12, 0.46), follow)
				b.blade = b.blade.lerp(Vector3(-0.65, -0.19, -0.74), follow)
			else:
				b.turn -= 0.26 * role.lean * watch
				b.blade = b.blade.lerp(Vector3(-0.33, -0.36, 0.74), watch)
