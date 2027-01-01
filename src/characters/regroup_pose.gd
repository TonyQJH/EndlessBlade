extends RefCounted

## Reusable body-space targets for the break between exchanges. The rig
## still solves the palms, weapon, knees and feet on every frame.
const LANDING := 0.59
const Finish := preload("res://src/combat/finish_beat.gd")
const Family := EBTypes.EnemyArchetype

# Normalized distance travelled at tenths of Kay Lousberg's CC0
# Adventurers/Knight Hit_A, in world space. Use the rhythm, not the
# translations or the proportions of the source rig. Hands check first,
# then the chest catches up. Our own strike axis determines direction.
const GRIP_TRAVEL := [0.0, 0.38, 0.52, 0.57, 0.64, 0.72, 0.80, 0.87, 0.94, 0.98, 1.0]
const CHEST_TRAVEL := [0.0, 0.19, 0.45, 0.51, 0.57, 0.66, 0.76, 0.85, 0.93, 0.98, 1.0]

static func _pulse(track: Array, t: float) -> float:
	var at := clampf(t, 0.0, 1.0) * (track.size() - 1)
	var i := mini(floori(at), track.size() - 2)
	var distance := cubic_interpolate(track[i], track[i+1], track[maxi(i-1, 0)],
		track[mini(i+2, track.size()-1)], at - i)
	return sin(PI * distance)

var spine: Vector3
var head: Vector3
var right: Vector3
var right_fore: Vector3
var left: Vector3
var left_fore: Vector3
var blade: Vector3
var offset: Vector3
var turn: float
var pitch: float
var crouch: float
var step: float
var staff: float
var floor_weight: float

## The first contact compresses the upper body; the hips and the weapon
## keep travelling after the hit stop. A downward cut folds the torso, a
## rising cut opens it. The supporting foot stays under the trailing hip.
func struck(line: Vector2, strength: float, weight: float, t: float, family: int, pressure: float) -> void:
	var force := minf(1.09, strength * (1.0 + 0.24 * pressure)) * (1.0 - 0.38 * weight)
	var whip := _pulse(GRIP_TRAVEL, t)
	var snap := force * (0.90 + 0.10 * whip) * (1.0 - smoothstep(0.22, 0.84, t))
	var carry := force * _pulse(CHEST_TRAVEL, t)
	# The hips follow the impact, then the outside boot and the loose
	# equipment catch up. Leave the held point where the blade found it.
	var step_in := force * sin(PI * smoothstep(0.09, 1.0, t))
	var drop := maxf(0.0, -line.y)
	var rise := maxf(0.0, line.y)
	var flank := line.x
	spine = Vector3(0.14 + 0.22 * carry, 0.12, 0.0)
	spine += Vector3(-0.38 + 0.95 * drop - 0.34 * rise, 0.65 * flank, -0.49 * flank) * snap
	head = Vector3(-0.26 + 0.68 * drop - 0.22 * rise, 0.45 * flank, -0.38 * flank) * snap
	head.x += 0.20 * carry
	offset = Vector3(0.25 * flank, 0.0, -0.21) * carry
	offset.z -= (0.13 + 0.04 * drop) * step_in
	turn = flank * (0.39 * carry + 0.22 * step_in) - 0.29 * rise * carry
	crouch = -0.09 - (0.16 + 0.23 * drop) * carry + 0.07 * rise * snap
	step = (1.0 if flank < -0.3 else -1.0) * step_in
	spine += Vector3(0.31 * drop - 0.39 * rise, 0.29 * flank, -0.33 * flank) * carry
	head.x += (0.36 * drop - 0.30 * rise) * carry
	right = Vector3(-0.77, -0.71 + 0.52 * snap, -0.11 - 0.36 * carry)
	right_fore = Vector3(-0.46, -0.56 * carry, 0.66)
	left = Vector3(0.82, -0.69 + 0.28 * snap, -0.37)
	left_fore = Vector3(0.70, -0.56 - 0.26 * carry, 0.23)
	blade = Vector3(-0.73 + 0.27 * flank * snap, 0.46 * snap - 0.84 * carry, 0.40)
	right_fore.y += (0.83 * rise - 0.45 * drop) * whip * force - 0.30 * step_in
	right_fore.x += 0.36 * flank * whip * force
	left_fore.z -= 0.28 * whip * force
	right.z -= 0.55 * flank * carry
	left.z += 0.28 * flank * carry
	staff = 0.36 if family == EBTypes.EnemyArchetype.POLEARM else 0.0
	floor_weight = 0.0
	# A second impact can arrive while the trailing foot is still catching
	# the first one. Lower the stance instead of returning to the same pose.
	var catch := pressure * (1.0 - smoothstep(0.36, 0.92, t))
	crouch -= 0.105 * catch
	step -= 0.50 * catch
	turn += 0.16 * flank * catch
	head.z -= 0.14 * flank * catch
	if family in [Family.SWORD_SHIELD, Family.HEAVY_SHIELD]:
		# The shield lags the torso, then the elbow checks its return. Its
		# handle never leaves the palm, even on rapid opposite-side cuts.
		var ring := sin(t * TAU * 2.1) * exp(-t * 3.3) * force
		left.z += 0.23 * flank * snap - 0.42 * carry
		left.y -= 0.34 * drop * snap + 0.27 * carry
		left_fore.y += 0.62 * ring + 0.42 * rise * snap
		# The trailing rim stays clear of the next cut on a fast reversal.
		left_fore.z -= (0.78 - 0.18 * flank) * carry
		right_fore.y -= 0.27 * ring
		if family == Family.HEAVY_SHIELD:
			crouch -= 0.13 * step_in
			left.y -= 0.45 * step_in
			spine.x += 0.26 * step_in
	elif family == Family.DUAL_BLADE:
		offset.x += 0.13 * flank * carry
		turn += 0.28 * flank * carry
		left.y += 0.64 * carry
		left_fore.z -= 0.82 * step_in
	elif family == Family.POLEARM:
		# Roll across the breastplate. The one-handed recoil points over
		# the rear shoulder, which would pull a two-hand grip apart.
		staff += 0.28 * carry
		blade = Vector3(0.78, 0.10 + (0.60 * flank + rise - 0.67 * drop) * carry,
			0.66 - 0.25 * step_in)
		right.y -= 0.42 * drop * step_in
		right.z += 0.45 * carry
	elif family == Family.GIANT_TITAN:
		crouch -= 0.14 * carry
		left.z += 0.51 * carry
		spine.x += 0.34 * step_in
		left_fore.y += 0.87 * step_in

## What knocked the fighter over determines the first movement. What they
## are carrying determines how they catch themselves and hit the floor.
func fall(t: float, finish: Finish, family: int, height: float, weight: float) -> void:
	var down := finish.fall(t) if finish else smoothstep(0.23 + 0.15 * weight, 0.91, t)
	var buckle := sin(PI * smoothstep(0.10, 0.72, t))
	var snap := smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.11, 0.43, t))
	pitch = -1.44 * down
	turn = (-0.32 if family == Family.DUAL_BLADE else 0.20) * down
	offset = Vector3(0, 0.083 * height * down, -0.32 * down - 0.10 * buckle)
	crouch = -0.04 - (0.12 + 0.26 * weight) * buckle
	spine = Vector3(-0.06 * down + 0.35 * buckle, 0.25 * down, 0.18 * buckle)
	head = Vector3(0.24 * buckle, -0.18, 0)
	right = Vector3(-0.48 - 0.37 * down, -0.92 + 0.62 * down, 0.22)
	right_fore = Vector3(-0.34, -0.48 + 0.51 * down, 0.65 - 0.76 * down)
	left = Vector3(0.55 + 0.34 * down, -0.83 + 0.45 * down, 0.05)
	left_fore = Vector3(0.62, -0.60, 0.41 - 0.69 * down)
	blade = Vector3(-0.86, -0.44 + 0.32 * down, 0.28 - 0.46 * down)
	staff = 0.0
	step = 0.0
	if finish:
		# A poison pulse or spell may catch a backstep in mid-air. Land
		# where the fighter was, then stumble forward before collapsing.
		var stumble := smoothstep(0.14, 0.76, t)
		offset.z -= finish.retreat * (1.0 - stumble)
		var side := finish.axis.x
		var impact := snap * (1.0 - 0.35 * weight)
		match finish.style:
			Finish.Style.SWEEP, Finish.Style.HEAVE:
				var heavy := finish.style == Finish.Style.HEAVE
				turn += side * (0.58 * impact - (0.50 if heavy else 0.28) * down)
				offset.x += side * (0.13 + 0.16 * finish.load) * (buckle + 0.60 * down)
				spine.z -= side * (0.46 * impact + (0.32 if heavy else 0.12) * buckle)
				spine.x -= 0.28 * impact
				head.z -= 0.28 * side * impact
				left_fore.y += 0.72 * impact
				if heavy:
					right.y += 0.63 * buckle
					crouch -= 0.13 * buckle
			Finish.Style.RISE:
				spine.x -= 0.69 * impact
				head.x -= 0.36 * impact
				offset.y += 0.10 * impact
				offset.z -= 0.20 * buckle
				right.y += 0.78 * impact
				left.y += 0.86 * impact
				turn += 0.37 * side * buckle
			Finish.Style.DROP:
				crouch -= 0.24 * impact + 0.11 * buckle
				spine.x += 0.62 * impact
				head.x += 0.31 * impact
				turn -= 0.32 * side * impact
				left.z += 0.82 * buckle
				right_fore.y -= 0.48 * impact
				step = -buckle
			Finish.Style.THRUST:
				offset.z -= 0.28 * impact
				spine.x += -0.32 * impact + 0.62 * buckle
				left = left.lerp(Vector3(-0.15, -0.62, 0.79), buckle)
				left_fore = left_fore.lerp(Vector3(-0.88, -0.34, 0.35), buckle)
				head.x += 0.39 * buckle
			Finish.Style.CAST:
				offset.z -= 0.34 * buckle
				spine.x -= 0.50 * impact
				right.y += 0.84 * impact
				left.y += 0.84 * impact
				blade.y += 1.08 * impact
			Finish.Style.FADE:
				var sink := sin(PI * smoothstep(0.0, 0.66, t))
				crouch -= 0.22 * sink
				head.x += 0.54 * sink
				spine.x += 0.35 * sink
				right_fore.y -= 0.36 * sink
				step = -sink
		step += finish.retreat * sin(PI * stumble)
	match family:
		Family.DUAL_BLADE:
			turn -= 0.63 * buckle
			offset.x += 0.21 * buckle
			spine.z -= 0.55 * buckle
			right_fore.y += 0.96 * buckle
		Family.POLEARM:
			# The shaft rolls across the hips, still in both hands.
			staff = 0.54 * buckle
			blade = Vector3(0.85, 0.54 * buckle, 0.19 - 0.30 * down)
			spine.y -= 0.62 * buckle
		Family.HEAVY_SHIELD:
			left += Vector3(0.51, 0.16, -0.78) * buckle
			left_fore.x += 0.52 * buckle
			turn += 0.46 * buckle
		Family.GIANT_TITAN:
			crouch -= 0.21 * buckle
			spine.x += 0.22 * buckle
			left.z += 0.82 * buckle
			left_fore.y += 0.77 * buckle
		_:
			left.y -= 0.42 * buckle
			spine.y += 0.32 * buckle

## Preserve the reason the guard opened. A missed cut carries the shoulder
## forward; a shield stops it cold; a parry sends the hands apart.
func stagger(kind: int, elapsed: float, remaining: float, family: int, weight: float) -> void:
	# Hang briefly at the top of a broken guard. Remap only the opponent's
	# pose; aiming, player swings, the blue circle and the break run normally.
	if kind in [EBTypes.BreakKind.PARRY, EBTypes.BreakKind.BLOCK, EBTypes.BreakKind.DODGE]:
		var span := 0.49 + weight * 0.24
		if elapsed < span:
			var u := elapsed / span
			elapsed = span * (u + sin(TAU * u) * 0.115)
	var sway := sin(elapsed * lerpf(6.7, 3.5, weight))
	var catch := sin(PI * smoothstep(0.0, 0.49 + weight * 0.24, elapsed))
	var recover := 1.0 - smoothstep(0.0, 0.28, remaining)
	var drop := 0.18 + 0.18 * weight
	turn = 0.0
	step = 0.0
	staff = 0.75
	floor_weight = 0.0
	crouch = -0.09 - drop * catch
	offset = Vector3(0.05 * sway, 0.0, -0.05)
	head = Vector3(-0.16 + 0.08 * sway, -0.16, 0.06)
	spine = Vector3(0.18, 0.15 * sway, 0.09 * sway)
	right = Vector3(-0.70, -0.62, -0.16)
	right_fore = Vector3(-0.33, -0.40, 0.74)
	left = Vector3(0.75, -0.65, -0.20)
	left_fore = Vector3(0.46, -0.30, 0.64)
	blade = Vector3(-0.79, -0.30, 0.40)
	match kind:
		EBTypes.BreakKind.DODGE:
			spine = Vector3(0.49 + 0.33 * catch, -0.42, -0.15 * sway)
			offset.z = 0.12 + 0.23 * catch
			step = catch
			right.z = 0.82
			left.z = -0.87
			blade = Vector3(-0.59, -0.53, 0.76)
			if family == EBTypes.EnemyArchetype.GIANT_TITAN:
				# Don't spring upright off the floor before the knee is exposed.
				right_fore.y -= 0.48 * (1.0 - recover)
				blade.y -= 0.34 * (1.0 - recover)
		EBTypes.BreakKind.BLOCK:
			offset.z -= 0.20 * catch
			spine = Vector3(-0.20 - 0.17 * catch, 0.47, -0.10)
			right_fore.y = 0.38 + 0.42 * catch
			blade.y = 0.38 + 0.30 * catch
		EBTypes.BreakKind.STAB:
			# Absorb the thrust, then buckle. Let the guard drop instead
			# of presenting an intact shield during the counter window.
			var fold := smoothstep(0.04, 0.28, elapsed)
			spine.x = lerpf(-0.48, 0.42 + 0.23 * catch, fold)
			spine.z = 0.21 * fold
			offset.z -= 0.19 * catch
			crouch -= 0.10
			left = Vector3(0.76, -0.85, -0.48)
			left_fore = Vector3(0.80, -0.55, 0.18)
		EBTypes.BreakKind.SHOCK, EBTypes.BreakKind.SUPER:
			var jolt := sin(elapsed * 34.0) * exp(-elapsed * 2.8)
			spine.x = -0.23 + 0.14 * jolt
			head.z += 0.25 * jolt
			right.y = -0.16 + jolt * 0.30
			left.y = -0.16 - jolt * 0.30
		_:
			spine.x = -0.23 - 0.25 * catch
			head.x -= 0.26 * catch
			right.y = -0.27 + 0.53 * catch
			left.y = -0.24 + 0.36 * catch
			blade.y = 0.17 + 0.65 * catch
	if family == EBTypes.EnemyArchetype.POLEARM:
		# Roll the long haft down, clear of the exposed shoulder.
		blade.x = 0.91
		blade.y *= 0.23
		right.y -= 0.54
		staff = 0.18
	elif family in [EBTypes.EnemyArchetype.SWORD_SHIELD, EBTypes.EnemyArchetype.HEAVY_SHIELD]:
		# A stagger opens the shield side, not just the sword arm. Keep the
		# rim out of the chest target through the recoil and the counter.
		left_fore = left_fore.lerp(Vector3(0.95, -0.51, -0.19), 1.0 - recover)
		left.z -= 0.33 * (1.0 - recover)
	turn = -0.22 * spine.y
	spine *= 1.0 - recover * 0.80
	offset *= 1.0 - recover
	crouch = lerpf(crouch, -0.04, recover)
	right = right.lerp(Vector3(-0.42, -0.80, 0.18), recover)
	left = left.lerp(Vector3(0.45, -0.79, 0.28), recover)
	blade = blade.lerp(Vector3(-0.49, 0.76, 0.44), recover)

func sample(style: String, t: float, weight: float) -> void:
	# Lose balance, find a footing, answer the opponent, then reset.
	var recoil := smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.16, 0.46, t))
	var plant := smoothstep(0.12, 0.33, t) * (1.0 - smoothstep(0.46, 0.75, t))
	var answer := smoothstep(0.32, 0.58, t) * (1.0 - smoothstep(0.67, 0.94, t))
	var away := smoothstep(0.03, 0.29, t) * (1.0 - smoothstep(0.69, 0.94, t))
	var drift := sin(PI * t)
	spine = Vector3(0.06 - recoil * 0.45 + plant * 0.24, 0.22 + 0.42 * recoil, 0.16 * recoil)
	head = Vector3(-0.05 - 0.28 * recoil - 0.15 * plant, -0.18 - 0.32 * recoil, 0.0)
	right = Vector3(-0.38 - 0.48 * recoil, -0.78 + 0.36 * recoil, 0.31)
	right_fore = Vector3(-0.28, 0.16, 0.97)
	left = Vector3(0.46 + 0.42 * recoil, -0.76, 0.32)
	left_fore = Vector3(0.08, 0.05, 0.91)
	blade = Vector3(-0.58, 0.81 - 1.32 * recoil, 0.35)
	offset = Vector3(0.0, 0.0, -away * (0.38 - 0.17 * weight))
	turn = 0.18 * recoil
	crouch = -0.05 - 0.15 * plant
	step = sin(PI * smoothstep(0.02, 0.29, t)) - sin(PI * smoothstep(0.70, 0.96, t))
	staff = 0.0
	floor_weight = 0.0
	match style:
		"retreat", "rally":
			# Drop the rim with the knees. A straight forearm otherwise
			# hides the speaker for most of the close-up after a counter.
			var salute := answer if style == "rally" else 0.0
			turn -= 0.56 * answer
			left = left.lerp(Vector3(0.24, -0.54, 0.86), answer)
			left_fore = left_fore.lerp(Vector3(-0.23, -0.16, 0.94), answer)
			left_fore.y -= 0.68 * maxf(recoil, plant)
			right = right.lerp(Vector3(-0.61, -0.52 + 1.16 * salute, 0.26), answer)
			right_fore = right_fore.lerp(Vector3(0.16, 0.92, 0.48), answer)
			blade = blade.lerp(Vector3(0.39 - 0.61 * salute, 0.92, 0.12), answer)
		"sidestep", "cross":
			# Fold low on landing, split the guard or cross both blades.
			var cross := answer if style == "cross" else 0.0
			offset = Vector3(0.42 * away, 0.14 * maxf(0, step), -0.47 * away)
			turn = -0.81 * away + 1.08 * answer
			spine.x += 0.34 * plant
			crouch -= 0.12 * plant
			right = Vector3(-0.82 + 0.40 * cross, -0.57, 0.43)
			left = Vector3(0.82 - 0.40 * cross, -0.54, 0.47)
			right_fore = Vector3(0.36 * cross, 0.24, 0.94)
			left_fore = Vector3(-0.36 * cross, 0.12, 0.92)
			blade = Vector3(-0.81 + 1.65 * cross, 0.84 - 0.68 * plant, 0.24)
		"plant", "flourish":
			# The shaft remains in both hands while the rear palm steers.
			staff = drift
			var spin := smoothstep(0.25, 0.83, t) if style == "flourish" else 0.0
			turn = -0.52 * plant + 0.64 * answer
			right = Vector3(-0.49, -0.88 + (0.76 if style == "flourish" else 0.13) * answer, 0.61)
			blade = Vector3(-0.47 + 0.88 * sin(TAU * spin), cos(TAU * spin), 0.30)
		"brace", "wall":
			var brace := maxf(plant, answer)
			left = left.lerp(Vector3(0.32, -0.56, 0.83), brace)
			left_fore = left_fore.lerp(Vector3(-0.16, -0.12, 0.92), brace)
			right = right.lerp(Vector3(-0.92, -0.47, -0.10), answer)
			blade = blade.lerp(Vector3(-0.76, 0.23, 0.42), answer)
			turn = 0.44 * brace
			crouch -= 0.13 * brace
			if style == "wall":
				offset.z += 0.32 * answer
				spine.x += 0.17 * answer
				left += Vector3(0.26, -0.12, 0.0) * answer
				left_fore.x += 0.27 * answer
				right.y += 0.84 * answer
				right_fore.y += 0.65 * answer
				blade.y += 0.68 * answer
		"roar":
			turn = 0.32 * recoil
			crouch += 0.04 * answer
			spine.x -= 0.25 * answer
			head.x -= 0.13 * answer
			right = Vector3(-0.71, -0.47 + 1.10 * answer, 0.34)
			right_fore = Vector3(-0.32, 0.78 * answer, 0.58)
			left = Vector3(0.93, -0.57 + 1.04 * answer, 0.22)
			left_fore = Vector3(0.50, 0.72 * answer, 0.54)
			blade = Vector3(-0.61, 0.86, 0.32)
		"fury_roar":
			# Finish the lift before committing to the downswing. The hand
			# stays planted while the legs start to take the weight back.
			var lift := smoothstep(0.16, 0.38, t) * (1.0 - smoothstep(0.42, 0.55, t))
			var slam := smoothstep(0.41, LANDING, t) * (1.0 - smoothstep(0.67, 0.92, t))
			floor_weight = smoothstep(0.43, LANDING - 0.02, t) * (1.0 - smoothstep(0.70, 0.86, t))
			turn = 0.32 * recoil + 0.28 * lift - 0.23 * slam
			crouch += 0.16 * lift - 0.28 * slam
			spine.x += -0.43 * lift + 0.60 * slam
			head.x -= 0.17 * lift + 0.35 * slam
			right = Vector3(-0.53, -0.47 + 1.26 * lift - 0.14 * slam, 0.34 + 0.51 * slam)
			right_fore = Vector3(-0.21, 0.95 * lift - 0.51 * slam, 0.62)
			left = Vector3(0.83, -0.57 + 0.85 * lift, 0.37 - 0.78 * slam)
			left_fore = Vector3(0.40, 0.63 * lift - 0.44 * slam, 0.50)
			blade = Vector3(-0.49, 0.86 - 1.65 * slam, 0.35 + 0.49 * slam)
