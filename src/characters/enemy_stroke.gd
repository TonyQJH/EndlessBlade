extends RefCounted

## Attack in the leading hand's frame. The rig mirrors an off-hand attack
## once, then solves the wrist, the second grip and the actual contact.
## Draw runs 0..1 in anticipation; phase is 0 at release, 1 at impact.
const Motion := preload("res://src/core/duel_motion.gd")
const Family := EBTypes.EnemyArchetype
const Form := Motion.Form
const Beat := Motion.Beat
const Kind := EBTypes.AttackKind

var arm: Vector3
var fore: Vector3
var blade: Vector3
var other: Vector3
var other_fore: Vector3
var spine: Vector3
var head: Vector3
var offset: Vector3
var yaw: float
var crouch: float
var staff: float
var stride: float
var knee: float

func sample(family: int, form: int, beat: int, mass: float, line: Vector2, offhand: bool,
		draw: float, phase: float, release: float, blocked: bool, landed: bool) -> void:
	if offhand:
		line.x = -line.x
	var quick := beat == Beat.RETURN
	var final := beat == Beat.FINISH
	var coil := sin(PI * draw)
	var loaded := draw * (1.0 - smoothstep(0.0, 0.78, phase))
	var plant := smoothstep(0.03, 0.76, phase) * (1.0 - release)
	var unwind := smoothstep(0.85, 1.68 + 0.21 * mass, phase)
	var settle := smoothstep(0.44 if quick else 0.62, 1.0, release)
	# A blade stopped by a shield must spring back on the near side.
	# A miss takes the whole shoulder past the vacant target instead.
	var recoil := sin(PI * smoothstep(1.0, 2.35 + 0.38 * mass, phase)) if blocked else 0.0
	var follow := (0.0 if blocked else unwind) * (1.0 - settle)
	if landed:
		# A body absorbs part of the stroke. The unopposed swing on a
		# successful dodge can run much farther through the same opening.
		follow *= 0.56
	var finish := follow * (1.25 if final else (0.76 if quick else 1.0))
	var withdraw := recoil * (0.52 + 0.24 * mass)
	var drive := smoothstep(0.01 if quick else 0.08 + 0.09 * mass, 1.30 if quick else 1.48, phase)
	var side := (2.0 * drive - 1.0) * lerpf(0.22, 1.0, draw)
	if blocked:
		side = -1.0 + smoothstep(0.02, 1.05, phase) - withdraw
	elif landed:
		side *= 1.0 - 0.56 * unwind
	side *= 1.0 - settle
	var swing := line * side
	var through := 1.0 - side * side
	var across := absf(line.x)
	var twist := line.x - 0.47 * line.y * absf(line.y)
	var low := maxf(line.y, 0.0)
	var down := maxf(-line.y, 0.0)
	var tuck := (0.62 if quick else 1.12 if final else 0.91) * coil
	# Keep the last part of the four school-specific tells on their
	# authored line. Their guards and their exits do not have to match.
	var open := loaded if form == Form.COMMON else 0.0
	var wind := (0.20 * open + 0.38 * tuck) * (0.70 if quick else 1.0)
	var arc := finish - withdraw
	yaw = twist * (0.46 * arc - wind)
	# The belt changes direction before the shoulder; the wrist trails
	# both. By the time the edge crosses the target the twist has released.
	var shift := sin(PI * smoothstep(0.0, 0.91, phase)) * (0.68 if quick else 1.0)
	yaw += twist * (0.19 + 0.08 * mass) * shift
	spine = Vector3(0.07 + 0.24 * plant, 0.10 + 0.52 * swing.x, -0.10 * swing.x)
	spine.y += twist * (0.18 * arc - 0.28 * tuck - 0.09 * open)
	spine.y -= twist * 0.15 * shift
	spine.x += 0.22 * tuck - 0.28 * recoil + 0.45 * down * finish + 0.26 * low * (open - finish)
	spine.z -= 0.19 * twist * (tuck + arc)
	crouch = -0.06 - 0.05 * plant - (0.14 + 0.10 * mass) * tuck
	crouch -= 0.12 * low * open + (0.12 + 0.11 * down) * finish + 0.055 * shift
	offset = Vector3(0.0, 0.0, -(0.13 + 0.08 * mass) * recoil)
	offset.x = -line.x * (0.18 + 0.14 * absf(line.y)) * loaded + twist * (0.16 * arc - 0.08 * tuck)
	offset.z -= (0.10 + 0.065 * mass) * tuck
	stride = 0.15 * across * loaded + 0.09 * plant * (1.0 - unwind)
	knee = sin(PI * smoothstep(0.05, 0.88, draw)) * (0.28 if quick else 0.56)
	staff = 1.0
	arm = Vector3(-0.22 + 0.68 * swing.x, -0.19 + 0.56 * swing.y, 0.72 + 0.26 * through)
	fore = Vector3(0.23 + 0.53 * swing.x, 0.07 + 0.54 * swing.y, 0.82 + 0.15 * through)
	blade = Vector3(0.06 + swing.x, 0.10 + 0.94 * swing.y - 0.09 * absf(swing.x), 0.64 + 0.36 * through)
	other = Vector3(0.80, -0.49, -0.16 - 0.28 * through)
	other_fore = Vector3(0.34, -0.25, 0.88)
	# With a return, fold in the elbow and draw under the first stroke.
	# With a finisher, raise the hilt first, then let the point catch up.
	var loop := (-0.37 if quick else 0.49 if final else 0.19) * tuck
	arm.y += loop - 0.26 * finish + 0.30 * recoil
	fore.y += 0.53 * loop + 0.46 * recoil
	blade.y += 0.69 * loop - 0.26 * finish + 0.62 * recoil
	arm.z -= 0.45 * tuck + 0.24 * finish
	blade.z -= 0.42 * finish + 0.26 * recoil
	match family:
		Family.DUAL_BLADE:
			# Scissor the spare blade back as the lead shoulder dives in.
			var slip := 0.74 * tuck + 0.18 * open
			yaw += twist * (0.18 * finish - 0.28 * slip)
			offset.x += 0.065 * open - 0.14 * slip
			offset.z -= 0.13 * open
			crouch -= 0.16 * slip + 0.10 * plant
			spine.x += 0.31 * slip + 0.25 * finish
			other = Vector3(0.74, -0.61 + 0.57 * slip, -0.28 - 0.58 * plant + 0.91 * tuck)
			other_fore = Vector3(0.49, -0.43 + 0.86 * follow + 0.62 * tuck, 0.79 - 0.90 * plant)
			fore.z -= 0.32 * tuck
			# The low pass happens *before* the last tell. Bring the edge
			# back to shoulder height so a slash cannot read as an uppercut.
			arm.y += 0.32 * loaded * across
			blade.y += 0.09 * loaded * across - 0.28 * tuck
			if offhand:
				# Lead the cross-cut with a high elbow and the point trailing.
				# Open the elbow laterally too: lowering the point straight
				# over the other sword hides it behind a tall defender's plate.
				offset.x += 0.10 * open
				crouch += 0.08 * open
				yaw += 0.42 * open
				arm.x -= 0.48 * open
				arm.y += 0.70 * open
				fore.x -= 0.24 * open
				fore.y += 0.18 * open
				blade.y -= 0.39 * open
			else:
				# Draw the low blade out with the arm. The shoulder and
				# point come forward together from the opposite hip.
				var scoop := low * loaded
				offset.x -= 0.13 * scoop
				fore.x -= 0.48 * scoop
				blade.x -= 0.51 * scoop
		Family.POLEARM:
			# The hands lever a single shaft from the waist, not two swords.
			staff = 1.0 - 0.54 * coil
			yaw += twist * (0.21 * finish - 0.18 * tuck)
			spine.y -= 0.28 * twist * tuck
			arm.z -= 0.57 * tuck
			blade.y -= 0.47 * tuck
			crouch -= 0.12 * tuck
		Family.HEAVY_SHIELD:
			# Screen the windup with the plate; drag it behind on release.
			var cover := 0.85 * coil + 0.21 * open
			other = other.lerp(Vector3(0.11, -0.29, 0.92), cover)
			other.z -= 0.56 * follow + 0.56 * open
			other_fore = other_fore.lerp(Vector3(-0.43, 0.32, 0.89), cover)
			other_fore = other_fore.lerp(Vector3(0.75, -0.42, -0.49), open)
			arm.y += 0.31 * open * across * across
			spine.x += 0.28 * tuck + 0.25 * finish
			crouch -= 0.16 * tuck + 0.06 * plant
			blade.z -= 0.43 * tuck
			# The shield shoulder leads the step. Pull it in to the ribs
			# as the weapon passes, then bend the elbow to lift the head.
			var heavy := smoothstep(0.26, 0.74, mass)
			var brake := heavy * follow * smoothstep(1.24, 2.32, phase)
			yaw -= twist * heavy * 0.18 * tuck
			other.x -= heavy * 0.30 * plant
			other_fore.z += 0.39 * heavy * plant
			arm.z -= 0.17 * brake
			fore.y += (0.21 + 0.19 * down) * brake
			blade.y += 0.32 * brake
			spine.x -= 0.18 * brake
		_:
			arm.y += 0.16 * open * across
			other = other.lerp(Vector3(0.16, -0.39, 0.82), coil * (0.34 + mass * 0.46))
			other_fore.y += 0.46 * coil
			match form:
				Form.HIGH:
					arm.y += 0.39 * tuck
					fore.y += 0.48 * tuck
					spine.x += 0.34 * finish
				Form.WALL:
					other_fore.x -= 0.63 * tuck
					other.z += 0.79 * tuck + 0.57 * recoil
					crouch -= 0.16 * tuck
				Form.FLICK:
					yaw -= 0.34 * twist * tuck
					other.z -= 0.71 * plant
					fore.z -= 0.53 * tuck
				Form.HOOK:
					offset.x -= 0.14 * tuck
					arm.y -= 0.54 * tuck
					crouch -= 0.17 * tuck
					spine.z += 0.27 * tuck
	# The shoulder and thigh are nearer the eye than the hand at the
	# start of a cut. Let the hips lead a little farther and chamber the
	# point lower: a level sweep mustn't look like a second overhead chop.
	# This is in the leading hand's frame and fully released before contact.
	var chamber := smoothstep(0.38, 0.87, loaded)
	if across > 0.99:
		offset.x -= 0.13 * line.x * chamber
		offset.z += 0.14 * chamber
		var lower := 0.39 if line.x > 0.0 else (0.51 if family == Family.POLEARM else 0.25)
		if family == Family.HEAVY_SHIELD and line.x > 0.0:
			# The tall carriers already strike down towards human height.
			lower -= 0.14 * smoothstep(0.32, 0.79, mass)
		blade.y -= lower * chamber
		fore.y -= 0.11 * chamber
	elif low > 0.0:
		# Knives need a deeper scoop than the already low hooked sword.
		var paired := family == Family.DUAL_BLADE
		offset.z += (0.28 if paired else 0.06) * chamber
		if paired:
			# Scoop from under the ribs, not outside the hip. Bring the
			# elbow across to keep the low tell clear of the lower HUD.
			fore.x += 0.32 * line.x * chamber
			blade.x += 1.10 * line.x * chamber
			offset.x += 0.22 * line.x * chamber
		blade.y -= (1.20 if paired else 0.30) * chamber
		fore.y -= (0.36 if paired else 0.09) * chamber
		crouch -= (0.055 if paired else 0.04) * chamber
	elif across > 0.5:
		offset.x -= 0.15 * line.x * chamber
		offset.z += 0.08 * chamber
		if form == Form.HOOK and line.x < 0.0:
			# Clear the inside of a raised tower shield on the return.
			arm.y += 0.17 * chamber
			blade.y += 0.15 * chamber
	else:
		# Bring the hooked guard back over the brow for the vertical chop.
		blade.x += (0.42 if form == Form.HOOK else 0.19) * chamber
		if form == Form.HOOK:
			fore.x += 0.10 * chamber
	head = Vector3(-0.54 * spine.x, -0.72 * (yaw + spine.y), -0.39 * spine.z)
	# Do not reach straight out at the opponent between guard and draw.
	# The return stroke starts tucked; the last blow recovers lower.
	var guard := maxf(1.0 - smoothstep(0.0, 0.29, draw), settle)
	arm = arm.lerp(Vector3(-0.46, -0.74, 0.28), guard)
	fore = fore.lerp(Vector3(-0.20, -0.30 if final else 0.10, 0.97), guard)
	blade = blade.lerp(Vector3(-0.70, -0.18 if final else 0.65, 0.49), guard)

## A pose shared by the outgoing recovery and the next draw. Both hands
## are in the body's frame here (after mirroring a left-handed attack).
## The next technique determines what the free hand does with that time.
func transfer(family: int, move: Dictionary, following: Dictionary) -> void:
	var side := cos(float(move.angle))
	var low: bool = following.kind == Kind.THRUST or following.kind == Kind.KICK
	var high: bool = following.dir == EBTypes.Dir8.DOWN and not low
	var through := clampf(side, -0.83, 0.83)
	yaw = 0.32 * through
	offset = Vector3(0.12 * through, 0, 0.05)
	spine = Vector3(0.21, 0.23 * through, -0.13 * through)
	crouch = -0.15
	arm = Vector3(-0.50 + 0.43 * through, -0.52, 0.63)
	fore = Vector3(0.62 * through, 0.55 if high else 0.14, 0.66)
	blade = Vector3(0.95 * through, 0.58 if high else 0.30, 0.38)
	other = Vector3(0.63, -0.64, -0.27)
	other_fore = Vector3(0.42, -0.29, 0.74)
	staff = 0.0
	match family:
		Family.DUAL_BLADE:
			# The knife that just passed drops behind the hip; the other
			# elbow is already rising. Keep this scissor through a hand swap.
			var next_left: bool = following.get("offhand", false)
			var sign_x := -1.0 if next_left else 1.0
			offset.x = -0.16 * sign_x
			yaw = -0.34 * sign_x
			spine = Vector3(0.45, 0.20 * sign_x, -0.23 * sign_x)
			crouch = -0.29 if low else -0.22
			arm = Vector3(-0.79, -0.44 if next_left else -0.21, -0.48 if next_left else 0.49)
			fore = Vector3(-0.45, -0.44 if next_left else 0.39, 0.61)
			other = Vector3(0.79, -0.21 if next_left else -0.44, 0.49 if next_left else -0.48)
			other_fore = Vector3(0.45, 0.39 if next_left else -0.44, 0.61)
			blade = Vector3(0.73 * through, -0.42, 0.72)
		Family.POLEARM:
			staff = 0.78 if low else 0.39
			yaw = -0.38 if low else 0.26 * through
			arm = Vector3(-0.37, -0.54, -0.29 if low else 0.44)
			blade = Vector3(0.23, -0.17, 0.94) if low else Vector3(through, 0.56, 0.47)
			offset.z = -0.14 if low else 0.06
		Family.HEAVY_SHIELD:
			other = Vector3(0.22, -0.43, 0.77)
			other_fore = Vector3(-0.34, 0.23, 0.87)
			arm = Vector3(-0.68, -0.56, -0.34)
			fore = Vector3(-0.40, 0.46, 0.77)
			blade = Vector3(-0.82, 0.34, -0.40)
			yaw = -0.26
			crouch = -0.23
		_:
			if following.kind == Kind.BASH:
				other = Vector3(0.19, -0.40, 0.80)
				other_fore = Vector3(-0.31, 0.25, 0.81)
				blade.x = -0.60
	head = Vector3(-0.65 * spine.x, -0.86 * (yaw + spine.y), -0.40 * spine.z)
