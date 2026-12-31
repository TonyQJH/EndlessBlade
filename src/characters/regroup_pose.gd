extends RefCounted

## Reusable body-space targets for the break between exchanges. The rig
## still solves the palms, weapon, knees and feet on every frame.
const LANDING := 0.59

var spine: Vector3
var head: Vector3
var right: Vector3
var right_fore: Vector3
var left: Vector3
var left_fore: Vector3
var blade: Vector3
var offset: Vector3
var turn: float
var crouch: float
var step: float
var staff: float
var floor_weight: float

## Preserve the reason the guard opened. A missed cut carries the shoulder
## forward; a shield stops it cold; a parry sends the hands apart.
func stagger(kind: int, elapsed: float, remaining: float, family: int, weight: float) -> void:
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
		"guard":
			# The shield stays up, but the near blade drops out of the
			# opponent's silhouette as the camera pushes past the shoulder.
			offset = Vector3(-0.08 * away, 0, -0.21 * away)
			spine = Vector3(0.09 + 0.22 * recoil, 0.18 + 0.29 * drift, 0.0)
			head = Vector3(-0.12, -0.32 * drift, 0)
			right = Vector3(-0.64, -0.70, 0.18)
			right_fore.y -= 0.44 * away
			blade = Vector3(-0.60, 0.20 - 0.48 * away, 0.46)
			left = Vector3(0.35 - 0.33 * drift, -0.66 + 0.40 * drift, 0.86)
			left_fore = Vector3(-0.43, 0.28, 0.89)
		"retreat", "rally":
			# Catch the blow behind the shield, or lift the sword in salute.
			var salute := answer if style == "rally" else 0.0
			turn -= 0.56 * answer
			left = left.lerp(Vector3(0.02, -0.24, 0.97), answer)
			left_fore = left_fore.lerp(Vector3(-0.50, 0.31, 0.87), answer)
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
