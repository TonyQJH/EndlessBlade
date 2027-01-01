extends RefCounted

## Approach from behind the duel mark, set the lead foot, challenge, then
## leave a clean beat before the first real tell. Local +Z faces the rival.
const Cast := preload("res://src/combat/duel_performance.gd")
const Call := Cast.Call
const Sign := Cast.Sign
const Body := preload("res://src/characters/player_pose.gd")

## The actor lets the opponent see one decision, acts, then watches for
## an answer. Hands, gaze and weight don't all start or stop together.
static func _sign(b: Body, sign_id: int, u: float, side: float) -> void:
	if u <= 0.0 or u >= 1.0:
		return
	var eyes := smoothstep(0.0, 0.18, u) * (1.0 - smoothstep(0.60, 0.96, u))
	var set := smoothstep(0.04, 0.34, u) * (1.0 - smoothstep(0.69, 1.0, u))
	var move := smoothstep(0.22, 0.69, u)
	var cut := smoothstep(0.38, 0.58, u)
	var snap := sin(PI * smoothstep(0.29, 0.77, u))
	var breathe := sin(TAU * u)
	b.head.y -= 0.21 * side * eyes
	b.spine.z += 0.07 * side * set
	match sign_id:
		Sign.PEEK:
			b.turn += 0.54 * set
			b.crouch -= 0.15 * set
			b.left = b.left.lerp(Vector3(0.24, -0.43, 0.91), set)
			b.left_fore = b.left_fore.lerp(Vector3(-0.32, 0.22, 0.93), set)
			b.head.y -= 0.48 * eyes
			b.head.z -= 0.24 * eyes
			b.right.z -= 0.58 * set
		Sign.BAR, Sign.PROD:
			var bar := sign_id == Sign.BAR
			b.turn -= (0.43 if bar else 0.68) * set
			b.right = b.right.lerp(Vector3(-0.28, -0.37, 0.96), set)
			b.right_fore = b.right_fore.lerp(Vector3(0.06, 0.34, 0.99), set)
			b.blade = b.blade.lerp(Vector3(0.98, 0.07, 0.13) if bar else Vector3(-0.10, -0.09, 1), set)
			b.offset.z += (0.04 if bar else 0.22) * snap
			b.crouch -= 0.14 * snap
			b.spine.x += 0.33 * snap
			b.head.x -= 0.29 * snap
			b.left.z -= 0.52 * set
		Sign.WEIGH, Sign.INSPECT:
			var inspect := sign_id == Sign.INSPECT
			b.right = b.right.lerp(Vector3(-0.76, -0.48 + 0.23 * breathe, 0.34), set)
			b.right_fore = b.right_fore.lerp(Vector3(0.35, 0.82, 0.42), set)
			b.blade = b.blade.lerp(Vector3(0.75, 0.21 + 0.42 * breathe, 0.48) if inspect
				else Vector3(-0.54, 0.74 + 0.35 * breathe, -0.26), set)
			b.head.y -= (0.66 if inspect else 0.39) * eyes
			b.head.x += 0.32 * eyes
			b.head.z -= 0.31 * move * eyes
		Sign.BECKON:
			# Curl the point back towards the chin twice, inviting a rush.
			var hook := 0.5 - 0.5 * cos(4 * PI * smoothstep(0.15, 0.81, u))
			b.right = b.right.lerp(Vector3(-0.72, -0.19, 0.74), set)
			b.right_fore = b.right_fore.lerp(Vector3(0.34, 0.19 + 0.64 * hook, 0.92 - 0.81 * hook), set)
			b.blade = b.blade.lerp(Vector3(-0.21, 0.28 + 0.64 * hook, 0.87 - 1.23 * hook), set)
			b.head.x -= 0.26 * eyes
			b.spine.x -= 0.19 * set
		Sign.BOW, Sign.VOW:
			var formal := sign_id == Sign.VOW
			b.turn -= side * 0.48 * set
			b.crouch -= (0.29 if formal else 0.14) * set
			b.spine.x += (0.31 if formal else 0.67) * set
			b.head.x += 0.37 * eyes - 0.37 * set * cut
			b.right = b.right.lerp(Vector3(-0.68, -0.67, 0.38), set)
			b.right_fore = b.right_fore.lerp(Vector3(0.76, 0.51, 0.33), set)
			b.blade = b.blade.lerp(Vector3(-0.19, 0.97, 0.13) if formal else Vector3(0.89, -0.31, 0.23), set)
			b.left = b.left.lerp(Vector3(0.86, -0.35, -0.62), set)
		Sign.DISMISS, Sign.COMMAND:
			var command := sign_id == Sign.COMMAND
			b.turn += side * (0.53 - 0.92 * cut) * set
			b.spine.x -= 0.21 * set
			b.head.x -= 0.24 * eyes
			b.head.y += 0.48 * side * cut * eyes
			b.right = b.right.lerp(Vector3(-0.99, 0.15, 0.06), set)
			b.right_fore = b.right_fore.lerp(Vector3(-0.21 - 0.59 * move, 0.81 - 0.69 * move, 0.52), set)
			b.blade = b.blade.lerp(Vector3(-0.79, 0.64 - 0.98 * cut, 0.29), set)
			b.left = b.left.lerp(Vector3(1, 0.24 if command else -0.82, -0.19), set)
			b.left_fore = b.left_fore.lerp(Vector3(0.64, 0.38 if command else -0.36, 0.52), set)
		Sign.SCRAPE, Sign.QUAKE:
			var quake := sign_id == Sign.QUAKE
			b.crouch -= (0.36 if quake else 0.18) * set
			b.turn += (-0.54 + move * 0.89) * set
			b.spine.x += (0.54 if quake else 0.24) * set
			b.right = b.right.lerp(Vector3(-0.50, -0.87, -0.12), set)
			b.right_fore = b.right_fore.lerp(Vector3(-0.40, -0.72, 0.51), set)
			b.blade = b.blade.lerp(Vector3(-0.42, -0.95, 0.22), set)
			b.left.x += 0.65 * set
			b.head.x -= 0.34 * move * eyes
		Sign.THROAT:
			b.spine.x -= 0.16 * set
			b.head.x -= 0.27 * eyes
			b.right = b.right.lerp(Vector3(-0.27 - 0.53 * move, -0.12, 0.83), set)
			b.right_fore = b.right_fore.lerp(Vector3(0.68 - 1.43 * move, 0.46, 0.51), set)
			b.blade = b.blade.lerp(Vector3(0.95, -0.04, 0.16), set)
			b.left.z -= 0.71 * set
		Sign.SKY, Sign.HAUL:
			var high := sign_id == Sign.SKY
			b.turn += (0.56 - cut * 0.83) * set
			b.spine.y -= 0.45 * side * set
			b.right = b.right.lerp(Vector3(-0.69, 0.59 if high else -0.41, -0.23), set)
			b.right_fore = b.right_fore.lerp(Vector3(0.27, 0.98, 0.10), set)
			b.blade = b.blade.lerp(Vector3(-0.26, 0.96, 0.12) if high else Vector3(0.65, 0.44, -0.61), set)
			b.head.x -= 0.46 * eyes
			b.left.z += 0.52 * set
		Sign.TWIRL:
			var wheel := TAU * smoothstep(0.12, 0.82, u)
			b.turn -= 0.67 * set * breathe
			b.right = b.right.lerp(Vector3(-0.89, -0.21, 0.49), set)
			b.right_fore = b.right_fore.lerp(Vector3(-0.31, 0.09 + 0.34 * sin(wheel), 0.96), set)
			b.blade = b.blade.lerp(Vector3(-cos(wheel), sin(wheel), 0.42), set)
			b.left.x += 0.52 * set
		Sign.CROUCH, Sign.FLINCH:
			var fake := sign_id == Sign.FLINCH
			var p := snap if fake else set
			b.offset.x += side * (0.32 * p - 0.12 * set)
			b.offset.z += (0.31 if fake else -0.08) * p
			b.turn -= 0.68 * side * p
			b.crouch -= 0.29 * p
			b.spine.x += 0.59 * p
			b.head.x -= 0.48 * p
			b.right = b.right.lerp(Vector3(-0.72, -0.30, -0.67), p)
			b.left = b.left.lerp(Vector3(0.11, -0.31, 0.93), p)
			b.blade = b.blade.lerp(Vector3(-0.69, -0.05, -0.62), p)
		Sign.HISS, Sign.SNIFF, Sign.CACKLE:
			var laugh := sign_id == Sign.CACKLE
			var sniff := sign_id == Sign.SNIFF
			var shake := sin(6 * PI * u) * set
			b.spine.x += (0.14 * set if laugh else 0.46 * set) + 0.115 * shake
			b.head.x += (-0.48 if laugh else -0.27) * eyes + 0.15 * shake
			b.head.z += side * 0.47 * eyes
			b.head.y += side * (0.54 if sniff else 0.26) * breathe * set
			b.crouch -= 0.17 * set - 0.035 * shake
			b.left.x += 0.49 * set
			b.right.y += 0.35 * shake
			b.right.z -= 0.71 * set
			b.blade.y -= 0.52 * set
		Sign.VEIL:
			b.turn += 0.81 * set
			b.spine.x += 0.24 * set
			b.left = b.left.lerp(Vector3(0.08, -0.26, 0.93), set)
			b.left_fore = b.left_fore.lerp(Vector3(-0.69, 0.11, 0.76), set)
			b.head.y -= 0.73 * eyes
			b.right.z -= 0.61 * set
			b.blade = b.blade.lerp(Vector3(-0.59, 0.89, -0.24), set)
		Sign.DRUM, Sign.CHEST:
			var beat := sin(PI * smoothstep(0.07, 0.47, u)) + sin(PI * smoothstep(0.47, 0.87, u))
			b.crouch -= 0.085 * beat
			b.spine.x += 0.25 * beat
			b.head.x -= 0.15 * beat
			if sign_id == Sign.CHEST:
				b.left = b.left.lerp(Vector3(0.47, -0.26, 0.76), set)
				b.left_fore = b.left_fore.lerp(Vector3(-0.89, 0.33, -0.41), beat)
				b.right.z -= 0.63 * set
			else:
				b.left.z += 0.47 * set
				b.right_fore = b.right_fore.lerp(Vector3(0.71, 0.48, 0.45), beat)
				b.blade = b.blade.lerp(Vector3(0.89, -0.34, 0.23), beat)
		Sign.WAKE, Sign.LOCK:
			var lock := sign_id == Sign.LOCK
			var lift := smoothstep(0.37, 0.45, u) if lock else move
			b.head.x += (0.64 - 0.91 * lift) * set
			b.spine.x += (0.54 - 0.68 * lift) * set
			b.turn -= side * 0.82 * (1.0 - lift) * set
			b.crouch -= 0.36 * (1.0 - lift) * set
			b.right.y -= 0.54 * set
			b.right_fore.y += (lift - 0.53) * set
			b.left_fore = b.left_fore.lerp(Vector3(-0.71, 0.22, 0.47), set)
			b.blade.y -= 0.79 * set * (1.0 - lift)

static func sign_time(t: float, after: bool) -> float:
	return (t - 0.66) / 0.31 if after else t / 0.32

static func floor_weight(role: Cast, t: float) -> float:
	var after := t > 0.5
	var cue := role.taunt if after else role.greeting
	if cue not in [Sign.SCRAPE, Sign.QUAKE]:
		return 0.0
	var u := sign_time(t, after)
	return smoothstep(0.12, 0.36 if cue == Sign.SCRAPE else 0.49, u) * (1.0 - smoothstep(0.69, 0.92, u))

static func rim_weight(role: Cast, t: float) -> float:
	if role.opening != Call.KNOCK:
		return 0.0
	return smoothstep(0.352, Cast.CHALLENGE - 0.014, t) * (1.0 - smoothstep(Cast.CHALLENGE + 0.012, 0.49, t))

static func second_edge(role: Cast, t: float, leading: Vector3) -> Vector3:
	var mirror := leading * Vector3(-1, 1, 1)
	var pass_by := smoothstep(0.11, 0.28, t) * (1.0 - smoothstep(0.47, 0.67, t))
	var axis := Vector3(-0.81, 0.56, 0.32) if role.opening == Call.CROSS else Vector3(0.75, -0.37, -0.34)
	return mirror.lerp(axis, pass_by).normalized()

static func present(body: Body, role: Cast, t: float) -> float:
	var advance := 0.54 * smoothstep(0.01, 0.23, t) + 0.46 * smoothstep(0.21, 0.39, t)
	var plant := sin(PI * smoothstep(0.18, 0.35, t))
	var load := sin(PI * smoothstep(0.20, 0.45, t))
	var hold := smoothstep(0.22, 0.48, t) * (1.0 - smoothstep(0.68, 0.98, t))
	var draw := smoothstep(0.39, 0.72, t) * (1.0 - smoothstep(0.76, 1.0, t))
	var turn := role.lean * sin(PI * t)
	var staff := 0.0
	body.speed = 22.0
	body.offset = Vector3(-0.14 * turn, 0.0, -role.approach * (1.0 - advance))
	body.turn = 0.31 * turn
	body.crouch -= 0.13 * plant
	body.spine.x += 0.19 * plant
	body.head.y -= 0.26 * turn
	body.right_fore.y -= 0.41 * (1.0 - advance)
	match role.opening:
		Call.SALUTE, Call.KNOCK, Call.POINT:
			# Brace the rim, rebound at the wrist, then part the shield and
			# weapon to reveal the face during the second half of the line.
			var knock := rim_weight(role, t)
			var check := sin(PI * smoothstep(Cast.CHALLENGE, 0.545, t)) if role.opening == Call.KNOCK else 0.0
			var point := draw if role.opening == Call.POINT else 0.0
			body.right = body.right.lerp(Vector3(-0.63 - 0.34 * check, -0.42, 0.61), hold)
			body.right_fore = body.right_fore.lerp(Vector3(0.38 - 0.69 * check, 0.64, 0.44), hold)
			body.left = body.left.lerp(Vector3(0.77, -0.83, 0.34), hold)
			body.left_fore = body.left_fore.lerp(Vector3(0.18, -0.38, 0.85), hold)
			body.left = body.left.lerp(Vector3(0.13, -0.57, 0.94), knock)
			body.left_fore = body.left_fore.lerp(Vector3(-0.59, -0.17, 0.82), knock)
			body.left.z -= 0.42 * check
			body.spine.y -= 0.36 * knock - 0.24 * check
			body.head.y += 0.36 * knock - 0.29 * check
			body.crouch -= 0.085 * check
			body.blade = body.blade.lerp(Vector3(0.25, 1, 0.04), hold)
			body.blade = body.blade.lerp(Vector3(0.87, -0.39, 0.24), knock)
			body.turn -= 0.63 * point
			body.right = body.right.lerp(Vector3(-0.36, -0.24, 0.88), point)
			body.right_fore = body.right_fore.lerp(Vector3(0, 0.23, 1), point)
			body.blade = body.blade.lerp(Vector3(0.17, 0.06, 1), point)
			body.head.x += 0.26 * hold - 0.25 * draw
			if role.loss == Cast.Loss.CROWN:
				var rise := smoothstep(0.473, 0.652, t) * (1.0 - smoothstep(0.69, 0.85, t))
				body.spine.x -= 0.24 * rise
				body.right.y += 0.94 * rise
				body.blade = body.blade.lerp(Vector3(-0.62, 0.82, 0.10), rise)
		Call.CROSS, Call.HUNT:
			var split := smoothstep(0.37, 0.60, t) * (1.0 - smoothstep(0.74, 1.0, t))
			var hunt := role.opening == Call.HUNT
			body.offset.x -= turn * (0.34 if hunt else 0.18)
			body.turn += turn * (0.64 * load - 0.91 * split)
			body.crouch -= (0.31 if hunt else 0.15) * hold
			body.spine.x += 0.53 * hold
			body.spine.z -= 0.25 * turn
			body.head.x -= 0.43 * hold
			body.right = Vector3(-0.54, -0.54, 0.64).lerp(Vector3(-0.94, 0.12, -0.23), split)
			body.left = Vector3(0.51, -0.61, 0.62).lerp(Vector3(0.93, -0.18, 0.32), split)
			var coil := load * (0.36 if hunt else 1.0)
			body.right_fore = Vector3(0.83 * coil - 0.61 * split, 0.48 * coil, 0.57)
			body.left_fore = Vector3(-0.77 * coil + 0.52 * split, 0.28 * coil, 0.61)
			body.blade = Vector3(-0.67 + 1.58 * coil, 0.54 - 0.84 * split, 0.52)
		Call.PLANT, Call.WHEEL:
			# The polearm solver moves both hands with this one shaft.
			var wheel := role.opening == Call.WHEEL
			# Clear the low drag with both hands before rotating the haft
			# across the chest. Overlapping the two folds the rear elbow
			# against the ribs while the front arm is already straight.
			var sweep := smoothstep(0.26 if role.greeting == Sign.SCRAPE else 0.15, 0.68, t)
			staff = 0.45 + 0.55 * hold
			body.turn = role.lean * (0.81 - 1.43 * sweep) * (1.0 - smoothstep(0.70, 1.0, t))
			body.right = Vector3(-0.51, -0.67 + 0.62 * hold, -0.44 + 0.86 * draw)
			body.spine.y -= 0.72 * turn
			body.offset.z += 0.14 * draw
			body.blade = Vector3(-0.34 + 0.48 * draw, 1.0 - 0.94 * draw, -0.22 + 1.04 * draw)
			if wheel:
				body.blade = Vector3(0.87 - 1.84 * sweep, 0.85 * sin(PI * sweep) - 0.14, 0.12 + 0.51 * draw)
			else:
				var set_staff := plant_weight(t)
				# Bend into the planted butt. The rear fist can no longer
				# borrow the missing reach from a backwards wrist.
				body.crouch -= 0.50 * set_staff
				body.spine.x += 0.24 * set_staff
				body.head.x -= 0.22 * set_staff
				body.right.y -= 0.83 * set_staff
		Call.WALL, Call.RAM:
			var wall := role.opening == Call.WALL
			var reveal := smoothstep(0.424, 0.587, t) * (1.0 - smoothstep(0.73, 0.925, t))
			body.turn += 0.43 * load - 0.72 * hold
			body.crouch -= (0.19 if wall else 0.30) * hold
			body.offset.z += (0.08 if wall else 0.22) * hold - 0.10 * draw
			body.left = Vector3(0.78, -0.68, -0.31).lerp(Vector3(0.28, -0.61, 0.75), hold)
			body.left_fore = Vector3(0.36, -0.37, 0.83).lerp(Vector3(-0.38, 0.12, 0.92), hold)
			# Hide behind the slab on the step, then open it like a gate.
			# A permanent wall leaves the actor invisible through the line.
			body.left = body.left.lerp(Vector3(0.99, -0.43, 0.03), reveal)
			body.left_fore = body.left_fore.lerp(Vector3(0.52, -0.31, 0.71), reveal)
			body.turn += 0.74 * reveal
			body.head.y -= 0.61 * reveal
			body.spine.x += 0.22 * reveal
			body.right.x -= 0.52 * draw
			body.right_fore.y += 0.64 * draw
			body.blade = Vector3(-0.79, 0.57 - 0.83 * load, 0.12)
			body.head.x -= 0.18 * hold
		Call.ROAR, Call.HOIST, Call.IGNITE:
			# Drop into the knees before throwing the weapon up. The chest
			# leads the throat; the hand stays high through the audible call.
			var machine := role.opening == Call.IGNITE
			var high := role.opening == Call.HOIST
			var heave := smoothstep(0.32, 0.455, t) * (1.0 - smoothstep(0.682, 0.81, t))
			var roar := smoothstep(0.37, 0.49, t) * (1.0 - smoothstep(0.64, 0.86, t))
			var pulse := sin((t - Cast.CHALLENGE) * 38.0) * roar
			body.crouch -= (0.17 if machine else 0.31) * load + 0.10 * draw
			body.turn -= 0.45 * heave
			# Project the chest towards the viewer; arching the whole spine
			# back hides the small stone head behind its own collar.
			body.spine.x += 0.65 * load + 0.20 * roar + 0.055 * pulse
			body.head.x += 0.34 * load - 0.22 * roar + 0.085 * pulse
			body.offset.z += 0.15 * draw - 0.16 * heave
			body.right = Vector3(-0.56, -0.88, 0.21).lerp(Vector3(-0.79, 0.51 if high else 0.23, 0.30), heave)
			body.right_fore = Vector3(-0.19, -0.30, 0.92).lerp(Vector3(-0.12, 1.0, 0.30), heave)
			body.blade = Vector3(-0.67, 0.68 - 0.88 * load, 0.42).lerp(
				Vector3(-0.14 if high else -0.57, 0.90, -0.06), heave)
			body.left = Vector3(0.72 + 0.25 * roar, -0.64 + 0.59 * heave, 0.33)
			body.left_fore = Vector3(0.38, -0.48 + 0.63 * roar, 0.80)
			if machine:
				var lock := smoothstep(0.20, 0.25, t) - smoothstep(0.40, 0.44, t)
				body.turn += 0.46 * lock
				body.left_fore = body.left_fore.lerp(Vector3(-0.65, 0.19, 0.80), lock)
	_sign(body, role.greeting, sign_time(t, false), role.lean)
	_sign(body, role.taunt, sign_time(t, true), role.lean)
	match role.id:
		"the_god_king":
			# A deliberate half-turn in answer to the traveller; lower
			# the command like a sentence rather than bobbing into guard.
			var face := 1.0 - smoothstep(0.09, 0.32, t)
			var sentence := smoothstep(0.675, 0.762, t) * (1.0 - smoothstep(0.846, 0.97, t))
			body.turn -= 1.12 * face
			body.head.y += 0.81 * (1.0 - smoothstep(0.15, 0.308, t))
			body.right = body.right.lerp(Vector3(-0.49, 0.37, 0.79), sentence)
			body.right_fore = body.right_fore.lerp(Vector3(0.10, 0.02, 0.97), sentence)
			body.blade = body.blade.lerp(Vector3(0.26, -0.34, 0.94), sentence)
			body.spine.x -= 0.25 * sentence
		"the_dark_knight":
			var mark := smoothstep(0.485, 0.593, t) * (1.0 - smoothstep(0.66, 0.81, t))
			body.blade = body.blade.lerp(Vector3(-0.31, -0.13, 1), mark)
			body.head.z += 0.29 * mark
			body.turn -= 0.26 * mark
		"feral_troll":
			var bark := sin(PI * smoothstep(0.472, 0.686, t))
			body.spine.x += 0.31 * bark
			body.head.x -= 0.41 * bark
			body.head.z += 0.19 * bark
			body.offset.z += 0.33 * bark
			body.left_fore = body.left_fore.lerp(Vector3(0.59, -0.41, 0.81), bark)
		"zero_mech":
			var scan := smoothstep(0.43, 0.475, t) - 2.0 * smoothstep(0.51, 0.59, t) + smoothstep(0.62, 0.68, t)
			body.right.y += 0.25 * smoothstep(0.32, 0.48, t) * (1.0 - smoothstep(0.67, 0.81, t))
			body.head.y += 0.46 * scan
			body.spine.y += 0.18 * scan
			body.left_fore.z += 0.31 * scan
		"assassin":
			var feint := sin(PI * smoothstep(0.732, 0.875, t))
			body.left_fore = body.left_fore.lerp(Vector3(-0.21, 0.07, 0.97), feint)
			body.right_fore = body.right_fore.lerp(Vector3(-0.58, 0.51, -0.61), feint)
			body.head.y += 0.78 * feint
	# Release into guard before gameplay takes the rig. Shapes such as a
	# spread pair of blades should not snap shut on the idle frame.
	var rest := smoothstep(0.88, 1.0, t)
	body.right = body.right.lerp(Vector3(-0.40, -0.82, 0.41), rest)
	body.right_fore = body.right_fore.lerp(Vector3(-0.17, 0.05, 0.92), rest)
	body.left = body.left.lerp(Vector3(0.46, -0.84, 0.31), rest)
	body.left_fore = body.left_fore.lerp(Vector3(0.10, -0.29, 0.92), rest)
	body.blade = body.blade.lerp(Vector3(-0.33, 0.69, 0.58), rest)
	if role.family == Cast.Family.POLEARM:
		staff = maxf(staff, sin(PI * clampf(sign_time(t, t > 0.5), 0.0, 1.0)))
	return staff

static func plant_weight(t: float) -> float:
	return smoothstep(0.25, Cast.CHALLENGE - 0.02, t) * (1.0 - smoothstep(0.54, 0.77, t))

static func answer(body: Body, role: Cast, t: float, reach: float) -> void:
	body.ready(t, reach)
	var guard := smoothstep(0.33, 0.57, t) * (1.0 - smoothstep(0.75, 0.98, t))
	var react := sin(PI * smoothstep(0.47, 0.91, t))
	body.offset.z -= 0.23 * (1.0 - smoothstep(0.04, 0.44, t))
	match role.family:
		EBTypes.EnemyArchetype.GIANT_TITAN:
			body.offset.z -= 0.26 * react
			body.crouch -= 0.19 * react
			body.head.x += 0.36 * guard
			body.spine.x -= 0.19 * guard
			body.left.y += 0.32 * guard
			body.right.x -= 0.32 * guard
			body.blade.y -= 0.63 * guard
		EBTypes.EnemyArchetype.DUAL_BLADE:
			body.offset.x += role.lean * 0.20 * guard
			body.turn -= 0.61 * role.lean * guard
			body.crouch -= 0.13 * guard
			body.blade.x -= 0.63 * guard
			body.left.y -= 0.42 * guard
			body.left_fore.y -= 0.59 * guard
		EBTypes.EnemyArchetype.POLEARM:
			body.offset.z -= 0.19 * guard
			body.turn -= 0.48 * react
			body.blade = body.blade.lerp(Vector3(-0.81, 0.12, 0.58), guard)
		EBTypes.EnemyArchetype.HEAVY_SHIELD:
			body.offset.z += 0.22 * react
			body.crouch -= 0.16 * react
			body.spine.x += 0.23 * react
			body.right_fore.y += 0.39 * guard
		_:
			body.right_fore.y += 0.38 * react - 0.30 * reach * guard
			body.left.z -= 0.55 * react
			body.blade.x -= 0.59 * react
			body.blade.y -= 0.32 * reach * guard
			body.blade.z -= 0.31 * reach * guard
	var return_look := sin(PI * smoothstep(0.68, 0.97, t))
	if role.taunt in [Sign.FLINCH, Sign.PROD, Sign.QUAKE]:
		body.left = body.left.lerp(Vector3(0.12, -0.35, 0.92), return_look)
		body.left_fore = body.left_fore.lerp(Vector3(-0.36, 0.24, 0.86), return_look)
		body.crouch -= 0.16 * return_look
		body.offset.z -= 0.13 * return_look
	elif role.taunt in [Sign.BOW, Sign.VOW, Sign.COMMAND]:
		body.head.x += 0.23 * return_look
		body.right_fore.y += 0.59 * return_look
		body.blade = body.blade.lerp(Vector3(-0.34, 0.93, 0.02), return_look)
	else:
		body.spine.y += role.lean * 0.24 * return_look
		body.head.y -= role.lean * 0.32 * return_look
		body.right.z -= 0.51 * return_look
