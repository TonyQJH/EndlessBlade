extends RefCounted

## Full-body skeletal choreography helpers for cutscene doubles.
## Drives hips, pitch, legs, spine, head, arms and weapon orientation cleanly.

static func _legs(actor: EBSkinnedRig, r_leg: Vector3, r_shin: Vector3, l_leg: Vector3, l_shin: Vector3) -> void:
	actor._cur_r_leg = r_leg.normalized()
	actor._cur_r_shin = r_shin.normalized()
	actor._cur_l_leg = l_leg.normalized()
	actor._cur_l_shin = l_shin.normalized()
	actor._cur_kick = Vector2.ZERO

static func body(actor: EBSkinnedRig, knees: float, spine: Vector3, look: Vector3, turn := 0.0, pitch := 0.0) -> void:
	actor._cur_hips_offset.y = -knees
	actor._cur_spine_rot = spine
	actor._cur_head_rot = look
	actor._cur_pivot_offset = Vector3.ZERO
	actor._cur_pivot_yaw = turn
	actor._cur_pivot_pitch = pitch
	actor._cur_r_arm = Vector3(-0.31, -0.94, 0.09)
	actor._cur_r_fore = Vector3(0.08, -0.82, 0.57)
	actor._cur_l_arm = Vector3(0.31, -0.94, 0.09)
	actor._cur_l_fore = Vector3(-0.08, -0.82, 0.57)
	actor._cur_blade_up = Vector3(0, 0.45, 0.89)
	var bend := clampf(knees * 1.35, 0.0, 0.65)
	_legs(actor,
		Vector3(-0.08, -1.0 + bend * 0.48, bend * 0.72),
		Vector3(-0.04, -1.0 + bend * 0.20, -bend * 0.55),
		Vector3(0.08, -1.0 + bend * 0.48, bend * 0.72),
		Vector3(0.04, -1.0 + bend * 0.20, -bend * 0.55))
	actor._apply_pose_immediate()

static func face(actor: EBSkinnedRig) -> Vector3:
	return actor.to_global(actor._bone_local_xform("Head").origin + Vector3.UP * 0.13)

## Two-link reach with a specified grip axis.
static func hold(actor: EBSkinnedRig, point: Vector3, axis := Vector3.UP, left := false) -> Vector3:
	var side := "Left" if left else "Right"
	var chain := actor._left_chain if left else actor._right_chain
	var pivot := actor._model_pivot
	var target := pivot.to_local(point)
	var start := actor._body_joint(side + "Arm")
	var out := 1.0 if left else -1.0
	var pole := Vector3(0.67 * out, -1.0, -0.36)
	var y := pivot.global_basis.orthonormalized().transposed() * axis.normalized()
	var a := chain._upper_length
	var b := chain._lower_length
	var upper := Vector3.DOWN
	var lower := start.direction_to(target)
	var basis := Basis.IDENTITY
	for pass_id in 3:
		var cross := y.cross(lower)
		if cross.length_squared() < 0.001:
			cross = y.cross(pole)
		var x := cross.normalized()
		basis = Basis(x, y, x.cross(y))
		var offset := target - basis * chain._grip - start
		var ray := offset.normalized()
		var distance := clampf(offset.length(), absf(a - b) + 0.04, a + b - 0.001)
		var along := (a * a - b * b + distance * distance) / (2.0 * distance)
		var elbow := ray * along + pole.slide(ray).normalized() * sqrt(maxf(0.0, a * a - along * along))
		upper = elbow.normalized()
		lower = (ray * distance - elbow).normalized()
	chain._write(actor, upper, lower, basis, Basis.IDENTITY, 1.0)
	actor._sync_equipment_sockets()
	return (actor.socket_shield_l if left else actor.socket_weapon_r).global_position

## Regal throne sitting pose smoothly rising to an imposing standing draw (rise: 0=seated, 1=standing).
static func throne_sit(actor: EBSkinnedRig, rise: float, stress := 0.0) -> void:
	var r := clampf(rise, 0.0, 1.0)
	var sit := 1.0 - smoothstep(0.0, 0.78, r)
	var lean_fwd := sin(PI * smoothstep(0.18, 0.72, r))
	var draw := smoothstep(0.55, 1.0, r)
	actor._cur_hips_offset.y = -0.34 * sit - 0.14 * lean_fwd
	actor._cur_pivot_offset = Vector3(0.0, 0.0, 0.16 * lean_fwd)
	actor._cur_pivot_yaw = -0.10 * draw
	actor._cur_pivot_pitch = 0.0
	actor._cur_spine_rot = Vector3(-0.14 * sit + 0.28 * lean_fwd - 0.06 * draw, 0.12 * draw, 0.0)
	actor._cur_head_rot = Vector3(0.10 + 0.10 * stress - 0.08 * draw, -0.05 * sit, 0.0)
	# Seated: thighs forward ~75 deg, shins vertical down; smoothly straightens as he stands.
	_legs(actor,
		Vector3(-0.16, -0.22, 0.96).lerp(Vector3(-0.08, -0.98, 0.10), 1.0 - sit),
		Vector3(-0.08, -0.97, 0.20).lerp(Vector3(-0.05, -0.99, -0.06), 1.0 - sit),
		Vector3(0.16, -0.22, 0.96).lerp(Vector3(0.08, -0.98, 0.14), 1.0 - sit),
		Vector3(0.08, -0.97, 0.20).lerp(Vector3(0.05, -0.99, -0.05), 1.0 - sit))
	# Arms: resting on throne armrests while seated -> raising Eternal Blade forward on stand.
	actor._cur_r_arm = Vector3(-0.56, -0.62, 0.55).lerp(Vector3(-0.55, -0.12, 0.82), draw)
	actor._cur_r_fore = Vector3(-0.22, -0.32, 0.92).lerp(Vector3(-0.08, 0.45, 0.89), draw)
	actor._cur_l_arm = Vector3(0.58, -0.66, 0.48).lerp(Vector3(0.46, -0.52, 0.72), draw)
	actor._cur_l_fore = Vector3(0.18, -0.34, 0.92).lerp(Vector3(-0.18, -0.12, 0.97), draw)
	actor._cur_blade_up = Vector3(-0.35, 0.45, 0.82).lerp(Vector3(-0.18, 0.88, 0.44), draw)
	actor._apply_pose_immediate()

## True 4-phase weighted throne leap: anticipation crouch -> airborne cleaving arc ->
## heavy superhero staggered landing with blade slam -> menacing rise & sword point.
static func leap_slam(actor: EBSkinnedRig, t: float, origin: Vector3, dest: Vector3) -> float:
	var u := clampf(t, 0.0, 1.0)
	var crouch := 0.0
	var pitch := 0.0
	var yaw := 0.0
	var spine := Vector3.ZERO
	var head := Vector3.ZERO
	var r_leg := Vector3(-0.06, -1.0, 0.0)
	var r_shin := Vector3(-0.04, -1.0, 0.0)
	var l_leg := Vector3(0.06, -1.0, 0.0)
	var l_shin := Vector3(0.04, -1.0, 0.0)
	var r_arm := Vector3(-0.35, -0.85, 0.35)
	var r_fore := Vector3(0.05, -0.45, 0.89)
	var l_arm := Vector3(0.42, -0.72, 0.55)
	var l_fore := Vector3(-0.12, -0.25, 0.96)
	var blade := Vector3(-0.18, 0.82, 0.54)
	var impact := 0.0

	if u < 0.22:
		# Phase 1: Deep coiled anticipation crouch on the edge of the dais.
		var p := smoothstep(0.0, 0.22, u)
		actor.position = origin
		crouch = 0.40 * p
		spine = Vector3(0.46 * p, -0.22 * p, 0.0)
		head = Vector3(-0.34 * p, 0.16 * p, 0.0)
		r_leg = Vector3(-0.06, -1.0, 0.0).lerp(Vector3(-0.24, -0.60, 0.76), p)
		r_shin = Vector3(-0.04, -1.0, 0.0).lerp(Vector3(-0.12, -0.80, -0.58), p)
		l_leg = Vector3(0.06, -1.0, 0.0).lerp(Vector3(0.20, -0.50, 0.84), p)
		l_shin = Vector3(0.04, -1.0, 0.0).lerp(Vector3(0.08, -0.86, -0.50), p)
		r_arm = Vector3(-0.35, -0.85, 0.35).lerp(Vector3(-0.78, -0.42, -0.46), p)
		r_fore = Vector3(0.05, -0.45, 0.89).lerp(Vector3(-0.36, -0.55, -0.75), p)
		l_arm = Vector3(0.42, -0.72, 0.55).lerp(Vector3(0.24, -0.35, 0.90), p)
		l_fore = Vector3(-0.12, -0.25, 0.96).lerp(Vector3(-0.48, 0.10, 0.87), p)
		blade = Vector3(-0.18, 0.82, 0.54).lerp(Vector3(-0.55, -0.35, -0.76), p)
	elif u < 0.56:
		# Phase 2: Dynamic airborne cleaving arc over the golden stairs!
		var air := (u - 0.22) / 0.34
		var travel := smoothstep(0.0, 1.0, air)
		var arc := sin(PI * air) * 2.45
		actor.position = origin.lerp(dest, travel) + Vector3.UP * arc
		var peak := sin(PI * air)
		var cleave := smoothstep(0.48, 1.0, air)
		crouch = 0.22 * (1.0 - peak) + 0.18 * cleave
		pitch = 0.24 * peak + 0.14 * cleave
		yaw = -0.22 * (1.0 - cleave) + 0.24 * cleave
		spine = Vector3(-0.16 * (1.0 - cleave) + 0.44 * cleave, -0.32 * (1.0 - cleave) + 0.28 * cleave, 0.0)
		head = Vector3(0.10 - 0.25 * cleave, 0.15 * (1.0 - cleave), 0.0)
		# Athletic tucked lead knee (left) + trailing extended rear leg (right)
		l_leg = Vector3(0.18, -0.14, 0.97)
		l_shin = Vector3(0.06, -0.82, -0.56)
		r_leg = Vector3(-0.14, -0.74, -0.65).lerp(Vector3(-0.18, -0.78, -0.60), cleave)
		r_shin = Vector3(-0.08, -0.42, -0.90)
		# Hoist Eternal Blade HIGH OVERHEAD then whip downward for impact!
		r_arm = Vector3(-0.38, 0.90, -0.20).lerp(Vector3(-0.22, 0.26, 0.94), cleave)
		r_fore = Vector3(-0.18, 0.94, 0.28).lerp(Vector3(0.05, -0.35, 0.93), cleave)
		l_arm = Vector3(0.68, -0.18, 0.71)
		l_fore = Vector3(0.22, 0.12, 0.96)
		blade = Vector3(-0.24, 0.92, -0.30).lerp(Vector3(0.06, -0.65, 0.75), cleave)
	elif u < 0.78:
		# Phase 3: Heavy superhero staggered landing with blade slammed into marble!
		var land := (u - 0.56) / 0.22
		impact = 1.0 - smoothstep(0.0, 1.0, land)
		var settle := smoothstep(0.0, 0.35, land) * (1.0 - 0.20 * smoothstep(0.55, 1.0, land))
		actor.position = dest
		crouch = 0.50 * settle + 0.36 * (1.0 - settle)
		pitch = 0.08 * impact
		yaw = 0.24 * (1.0 - land * 0.4)
		spine = Vector3(0.56 * settle + 0.42 * (1.0 - settle), 0.28 * (1.0 - land * 0.5), 0.0)
		head = Vector3(-0.42 * settle, -0.18 * (1.0 - land * 0.5), 0.0)
		# Front knee bent 90 deg, back knee dropped nearly to the stone carpet!
		l_leg = Vector3(0.18, -0.22, 0.96)
		l_shin = Vector3(0.06, -0.99, -0.08)
		r_leg = Vector3(-0.22, -0.86, -0.45)
		r_shin = Vector3(-0.10, -0.32, -0.94)
		# Right hand drives glowing blade point down into the stone
		r_arm = Vector3(-0.34, -0.78, 0.52)
		r_fore = Vector3(0.12, -0.92, 0.36)
		l_arm = Vector3(0.76, -0.50, 0.42)
		l_fore = Vector3(0.28, -0.42, 0.86)
		blade = Vector3(0.08, -0.95, 0.30)
	else:
		# Phase 4: Menacing rise out of the crater, raising the glowing blade to challenge!
		var up := smoothstep(0.0, 1.0, (u - 0.78) / 0.22)
		actor.position = dest
		crouch = lerpf(0.46, 0.04, up)
		yaw = lerpf(0.15, -0.12, up)
		spine = Vector3(lerpf(0.48, -0.04, up), lerpf(0.14, 0.12, up), 0.0)
		head = Vector3(lerpf(-0.36, 0.04, up), lerpf(-0.08, -0.06, up), 0.0)
		l_leg = Vector3(0.18, -0.22, 0.96).lerp(Vector3(0.09, -0.98, 0.16), up)
		l_shin = Vector3(0.06, -0.99, -0.08).lerp(Vector3(0.05, -0.99, -0.06), up)
		r_leg = Vector3(-0.22, -0.86, -0.45).lerp(Vector3(-0.10, -0.98, -0.14), up)
		r_shin = Vector3(-0.10, -0.32, -0.94).lerp(Vector3(-0.05, -0.99, -0.12), up)
		r_arm = Vector3(-0.34, -0.78, 0.52).lerp(Vector3(-0.48, -0.12, 0.87), up)
		r_fore = Vector3(0.12, -0.92, 0.36).lerp(Vector3(-0.05, 0.16, 0.98), up)
		l_arm = Vector3(0.76, -0.50, 0.42).lerp(Vector3(0.44, -0.58, 0.68), up)
		l_fore = Vector3(0.28, -0.42, 0.86).lerp(Vector3(-0.24, -0.10, 0.96), up)
		blade = Vector3(0.08, -0.95, 0.30).lerp(Vector3(0.04, 0.24, 0.97), up)

	actor._cur_hips_offset.y = -crouch
	actor._cur_pivot_offset = Vector3.ZERO
	actor._cur_pivot_pitch = pitch
	actor._cur_pivot_yaw = yaw
	actor._cur_spine_rot = spine
	actor._cur_head_rot = head
	actor._cur_r_arm = r_arm.normalized()
	actor._cur_r_fore = r_fore.normalized()
	actor._cur_l_arm = l_arm.normalized()
	actor._cur_l_fore = l_fore.normalized()
	actor._cur_blade_up = blade.normalized()
	_legs(actor, r_leg, r_shin, l_leg, l_shin)
	actor._apply_pose_immediate()
	return impact

## Heavy mechanical drop-in & hydraulic ground slam for Zero Mech.
static func mech_slam(actor: EBSkinnedRig, t: float, origin: Vector3, dest: Vector3) -> void:
	var u := clampf(t, 0.0, 1.0)
	if u < 0.36:
		var drop := smoothstep(0.04, 0.36, u)
		actor.position = origin.lerp(dest, drop * drop)
		actor._cur_hips_offset.y = -0.18
		actor._cur_pivot_pitch = 0.22 * drop
		actor._cur_pivot_yaw = 0.0
		actor._cur_spine_rot = Vector3(0.26, 0.0, 0.0)
		actor._cur_head_rot = Vector3(0.18, 0.0, 0.0)
		_legs(actor, Vector3(-0.22, -0.58, 0.78), Vector3(-0.14, -0.82, -0.55),
			Vector3(0.22, -0.58, 0.78), Vector3(0.14, -0.82, -0.55))
		actor._cur_r_arm = Vector3(-0.62, 0.62, 0.48).normalized()
		actor._cur_r_fore = Vector3(-0.15, 0.85, 0.50).normalized()
		actor._cur_l_arm = Vector3(0.72, 0.15, 0.68).normalized()
		actor._cur_l_fore = Vector3(0.45, -0.20, 0.87).normalized()
		actor._cur_blade_up = Vector3(-0.35, 0.88, 0.32).normalized()
	elif u < 0.68:
		var hold_u := (u - 0.36) / 0.32
		var compress := 1.0 - 0.25 * smoothstep(0.45, 1.0, hold_u)
		actor.position = dest
		actor._cur_hips_offset.y = -0.26 * compress
		actor._cur_pivot_pitch = 0.05 * (1.0 - hold_u)
		actor._cur_pivot_yaw = 0.18 * compress
		actor._cur_spine_rot = Vector3(0.46 * compress, 0.18 * compress, 0.0)
		actor._cur_head_rot = Vector3(-0.30 * compress, 0.0, 0.0)
		_legs(actor, Vector3(-0.24, -0.78, 0.56), Vector3(-0.14, -0.94, -0.28),
			Vector3(0.24, -0.78, 0.56), Vector3(0.14, -0.94, -0.28))
		actor._cur_r_arm = Vector3(-0.66, -0.70, 0.28).normalized()
		actor._cur_r_fore = Vector3(-0.26, -0.90, 0.34).normalized()
		actor._cur_l_arm = Vector3(0.68, -0.58, 0.44).normalized()
		actor._cur_l_fore = Vector3(0.32, -0.68, 0.66).normalized()
		actor._cur_blade_up = Vector3(-0.26, -0.92, 0.28).normalized()
	else:
		var rise := smoothstep(0.0, 1.0, (u - 0.68) / 0.32)
		actor.position = dest
		actor._cur_hips_offset.y = lerpf(-0.20, -0.02, rise)
		actor._cur_pivot_pitch = 0.0
		actor._cur_pivot_yaw = lerpf(0.14, -0.08, rise)
		actor._cur_spine_rot = Vector3(lerpf(0.35, -0.06, rise), lerpf(0.14, -0.10, rise), 0.0)
		actor._cur_head_rot = Vector3(lerpf(-0.24, 0.06, rise), 0.0, 0.0)
		_legs(actor,
			Vector3(-0.24, -0.78, 0.56).lerp(Vector3(-0.14, -0.98, 0.06), rise),
			Vector3(-0.14, -0.94, -0.28).lerp(Vector3(-0.08, -0.99, -0.05), rise),
			Vector3(0.24, -0.78, 0.56).lerp(Vector3(0.14, -0.98, 0.08), rise),
			Vector3(0.14, -0.94, -0.28).lerp(Vector3(0.08, -0.99, -0.05), rise))
		actor._cur_r_arm = Vector3(-0.66, -0.70, 0.28).lerp(Vector3(-0.62, -0.18, 0.76), rise).normalized()
		actor._cur_r_fore = Vector3(-0.26, -0.90, 0.34).lerp(Vector3(-0.12, 0.28, 0.95), rise).normalized()
		actor._cur_l_arm = Vector3(0.68, -0.58, 0.44).lerp(Vector3(0.55, -0.58, 0.60), rise).normalized()
		actor._cur_l_fore = Vector3(0.32, -0.68, 0.66).lerp(Vector3(0.10, -0.24, 0.96), rise).normalized()
		actor._cur_blade_up = Vector3(-0.26, -0.92, 0.28).lerp(Vector3(-0.12, 0.66, 0.74), rise).normalized()
	actor._cur_pivot_offset = Vector3.ZERO
	actor._apply_pose_immediate()

## Weighted execution wind-up -> forward split-leg lunge -> downward impale.
static func impale_strike(actor: EBSkinnedRig, t: float) -> void:
	var lift := smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.22, 0.42, t))
	var plunge := smoothstep(0.22, 0.44, t)
	actor._cur_hips_offset.y = -0.08 * lift - 0.30 * plunge
	actor._cur_pivot_offset = Vector3(0.0, 0.0, -0.12 * lift + 0.42 * plunge)
	actor._cur_pivot_yaw = -0.34 * lift + 0.28 * plunge
	actor._cur_pivot_pitch = 0.06 * plunge
	actor._cur_spine_rot = Vector3(-0.18 * lift + 0.44 * plunge, -0.30 * lift + 0.24 * plunge, 0.0)
	actor._cur_head_rot = Vector3(0.08 * lift - 0.14 * plunge, 0.16 * lift - 0.14 * plunge, 0.0)
	_legs(actor,
		Vector3(-0.12, -0.92, -0.36 * plunge - 0.10),
		Vector3(-0.08, -0.82, -0.56 * plunge - 0.10),
		Vector3(0.14, -0.98 + 0.52 * plunge, 0.84 * plunge + 0.08),
		Vector3(0.08, -0.98, -0.18 * plunge))
	actor._cur_r_arm = Vector3(-0.42, 0.84, -0.34).lerp(Vector3(-0.22, -0.34, 0.91), plunge).normalized()
	actor._cur_r_fore = Vector3(-0.15, 0.92, 0.36).lerp(Vector3(0.14, -0.66, 0.74), plunge).normalized()
	actor._cur_l_arm = Vector3(0.55, -0.58, 0.60).lerp(Vector3(0.74, -0.46, 0.48), plunge).normalized()
	actor._cur_l_fore = Vector3(-0.10, -0.15, 0.98).lerp(Vector3(0.24, -0.35, 0.90), plunge).normalized()
	actor._cur_blade_up = Vector3(-0.20, 0.95, 0.22).lerp(Vector3(0.05, -0.78, 0.62), plunge).normalized()
	actor._apply_pose_immediate()

## Reverent single-knee oath kneel (pledge dark ending).
static func kneel_pose(actor: EBSkinnedRig, bow := 1.0) -> void:
	actor._cur_hips_offset.y = -0.46
	actor._cur_pivot_offset = Vector3.ZERO
	actor._cur_pivot_yaw = 0.0
	actor._cur_pivot_pitch = 0.0
	actor._cur_spine_rot = Vector3(0.32 * bow, 0.0, 0.0)
	actor._cur_head_rot = Vector3(0.38 * bow, 0.0, 0.0)
	_legs(actor, Vector3(-0.16, -0.88, -0.44), Vector3(-0.08, -0.22, -0.97),
		Vector3(0.16, -0.22, 0.96), Vector3(0.06, -0.99, -0.06))
	actor._cur_r_arm = Vector3(-0.28, -0.78, 0.56).normalized()
	actor._cur_r_fore = Vector3(0.24, -0.56, 0.79).normalized()
	actor._cur_l_arm = Vector3(0.28, -0.78, 0.56).normalized()
	actor._cur_l_fore = Vector3(-0.24, -0.56, 0.79).normalized()
	actor._cur_blade_up = Vector3(0.0, -0.75, 0.66).normalized()
	actor._apply_pose_immediate()

## Two-handed lunge plunge into the White Obelisk slot.
static func plunge_obelisk(actor: EBSkinnedRig, t: float, blade_pos: Vector3) -> void:
	var plunge := smoothstep(0.15, 0.58, t)
	var tremor := sin(t * 95.0) * 0.015 * smoothstep(0.50, 0.72, t) * (1.0 - smoothstep(0.75, 1.0, t))
	actor._cur_hips_offset.y = -0.05 - 0.34 * plunge
	actor._cur_pivot_offset = Vector3(0.0, 0.0, 0.32 * plunge)
	actor._cur_pivot_yaw = 0.0
	actor._cur_pivot_pitch = 0.08 * plunge
	actor._cur_spine_rot = Vector3(-0.12 + 0.44 * plunge, 0.0, 0.0)
	actor._cur_head_rot = Vector3(-0.22 + 0.32 * plunge, 0.0, 0.0)
	_legs(actor, Vector3(-0.14, -0.90, -0.42 * plunge), Vector3(-0.08, -0.84, -0.54 * plunge),
		Vector3(0.14, -0.96 + 0.56 * plunge, 0.80 * plunge + 0.12), Vector3(0.06, -0.99, -0.10))
	actor._apply_pose_immediate()
	var grip := blade_pos + Vector3(tremor, 0.22, 0.04)
	hold(actor, grip + Vector3(0.05, 0.04, 0.0), Vector3.UP, false)
	hold(actor, grip + Vector3(-0.05, -0.04, 0.0), Vector3.UP, true)

static func tap(seconds: float) -> float:
	return smoothstep(-0.17, 0.0, seconds) * (1.0 - smoothstep(0.0, 0.18, seconds))
