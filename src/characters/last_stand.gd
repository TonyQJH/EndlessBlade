extends RefCounted

## Layer the victim's failed recovery over the real lethal stroke. The
## contact pose is held by the rig; every curve here starts after it.
const Finish := preload("res://src/combat/finish_beat.gd")
const Pose := preload("res://src/characters/regroup_pose.gd")
const Loss := Finish.Role.Loss
const Call := Finish.Role.Call

## Between being hit and going down, play the opponent's decision. The
## impulse on the answer is fast even during a long boss performance.
static func _resist(p: Pose, finish: Finish, t: float, height: float) -> void:
	var role := finish.opponent
	var time := finish.answer_time(t)
	var side := role.lean
	var gather := smoothstep(0.11, role.accent, t) * (1.0 - smoothstep(-0.57, 0.0, time))
	var try_again := smoothstep(-0.90, -0.19, time) * (1.0 - smoothstep(0.0, 0.19, time))
	var impulse := smoothstep(-0.015, 0.13, time) * (1.0 - smoothstep(0.16, 0.62, time))
	var return_step := sin(PI * smoothstep(-0.83, -0.17, time))
	var breathe := sin(PI * smoothstep(0.12, 0.34, t))
	p.spine.x += 0.16 * breathe - 0.17 * gather
	p.head.x -= 0.37 * gather
	p.head.y -= 0.28 * side * gather
	p.offset.z -= 0.23 * breathe
	if not finish.physical():
		# Magic/poison: try to pull the energy away from the breast. No
		# physical re-engagement, synthetic second stroke or damage tick.
		p.left_fore = p.left_fore.lerp(Vector3(-0.88, 0.43, 0.28), try_again)
		p.spine.z += side * 0.30 * try_again
		p.head.x += 0.48 * impulse
		p.crouch -= 0.14 * impulse
		return
	var strength := 1.0 - 0.35 * finish.mass
	p.step += side * return_step
	p.offset.z += (0.35 + 0.095 * absf(side)) * try_again
	p.crouch -= 0.11 * return_step
	p.head.x -= 0.29 * try_again
	match role.loss:
		Loss.RIM, Loss.TOWER:
			# The rim first slips below the eyes, then the arm tries one
			# last time to close the opening. Let the struggle be seen.
			p.left = p.left.lerp(Vector3(0.71, -0.71, 0.33), gather)
			p.left_fore = p.left_fore.lerp(Vector3(0.26, -0.47, 0.72), gather)
			p.left = p.left.lerp(Vector3(0.06, -0.46, 0.92), try_again)
			p.left_fore = p.left_fore.lerp(Vector3(-0.53, 0.14, 0.79), try_again)
			p.right.z -= 0.75 * gather
			p.turn += (0.38 * gather - 0.54 * try_again) * side
			p.left = p.left.lerp(Vector3(1, 0.18, -0.39), impulse)
		Loss.TURN, Loss.SLIP, Loss.SCISSORS:
			# A cut from the blind side; the other hand covers the head.
			var pass_by := 2.0 * smoothstep(-0.55, -0.04, time) - 1.0
			p.offset.x -= side * 0.33 * return_step
			p.turn += (0.88 * gather - 0.98 * try_again) * side
			p.left = p.left.lerp(Vector3(0.85, 0.17, -0.26), try_again)
			p.right = p.right.lerp(Vector3(0.48 * pass_by, -0.12, 0.83), try_again)
			p.right_fore = p.right_fore.lerp(Vector3(0.73 * pass_by, -0.12, 0.62), try_again)
			p.blade = p.blade.lerp(Vector3(0.92 * pass_by, 0.41, 0.54), try_again)
			if role.loss == Loss.SCISSORS:
				# The attempted cross-cut is knocked wide before the rise.
				# Keep the losing edge outside the traveller's visor.
				var peel := smoothstep(-0.30, -0.085, time) * (1.0 - smoothstep(0.09, 0.37, time))
				p.right = p.right.lerp(Vector3(-0.84, 0.14, 0.51), peel)
				p.right_fore = p.right_fore.lerp(Vector3(-0.42, 0.64, 0.67), peel)
				p.blade = p.blade.lerp(Vector3(-0.72, 0.64, -0.15), peel)
		Loss.PROP, Loss.LEVER:
			p.staff = maxf(p.staff, try_again)
			p.right = p.right.lerp(Vector3(-0.67, -0.60, 0.62), try_again)
			p.blade = p.blade.lerp(Vector3(0.42 * side, 0.23, 0.87), try_again)
			p.turn += side * (0.69 * gather - 0.54 * try_again)
			p.spine.y += 0.51 * try_again
		Loss.REACH, Loss.DRAG, Loss.RATTLE:
			p.spine.x += 0.50 * try_again
			p.left = p.left.lerp(Vector3(0.03, -0.12, 1.0), try_again)
			p.left_fore = p.left_fore.lerp(Vector3(-0.29, -0.16, 0.92), try_again)
			p.right.y += 0.72 * gather
			p.turn += 0.58 * side * try_again
		Loss.KNEEL, Loss.ROCK, Loss.ROLL:
			# Hold the failed rise low. A giant opens its unarmed side
			# instead of returning to its full standing height.
			p.crouch -= height * (0.09 * try_again if role.giant() else 0.04 * return_step)
			p.spine.x += 0.24 * try_again
			p.left = p.left.lerp(Vector3(0.66, 0.36, 0.57), try_again)
			p.left_fore = p.left_fore.lerp(Vector3(-0.19, 0.37, 0.96), try_again)
			p.right.y += 0.48 * try_again
			p.head.x -= 0.37 * gather
			if role.id == "feral_troll":
				# Pull the axe behind the wing before raking with the bare
				# hand. The near haft must not eclipse the rising counter.
				var rake := smoothstep(-0.84, -0.26, time) * (1.0 - smoothstep(0.11, 0.49, time))
				p.right = p.right.lerp(Vector3(-0.58, -0.42, -0.84), rake)
				p.right_fore = p.right_fore.lerp(Vector3(-0.21, 0.74, -0.42), rake)
				p.blade = p.blade.lerp(Vector3(-0.14, 0.81, -0.76), rake)
				p.left = p.left.lerp(Vector3(0.72, -0.08, 0.73), rake)
				p.spine.x += 0.23 * rake
				p.head.x -= 0.25 * rake
			elif role.reply in [Finish.Role.Reply.HIGH, Finish.Role.Reply.PLUNGE]:
				# The raised near arm fails before the far one. Expose the
				# shoulder to the descending blow and keep the face clear.
				p.left = p.left.lerp(Vector3(0.94, -0.61, -0.26), try_again)
				p.left_fore = p.left_fore.lerp(Vector3(0.51, -0.45, 0.68), try_again)
				p.right = p.right.lerp(Vector3(-0.71, 0.53, 0.61), try_again)
				p.right_fore = p.right_fore.lerp(Vector3(-0.24, 0.85, 0.45), try_again)
				p.head.x += 0.22 * try_again
		Loss.STALL:
			var cutout := smoothstep(-0.64, -0.56, time) - smoothstep(-0.45, -0.37, time)
			p.head.z -= 0.53 * cutout
			p.turn += 0.47 * cutout
			p.right.z += 0.88 * try_again
		Loss.OATH, Loss.CROWN:
			p.head.x += 0.46 * gather
			p.right = p.right.lerp(Vector3(-0.69, 0.45, 0.41), try_again)
			p.right_fore = p.right_fore.lerp(Vector3(0.40, 0.83, 0.48), try_again)
			p.blade = p.blade.lerp(Vector3(-0.44, 0.84, -0.31), try_again)
			p.left.z -= 0.85 * try_again
	var recoil := impulse * strength
	p.spine.x -= 0.59 * recoil
	p.head.x -= 0.38 * recoil
	p.spine.z += 0.48 * side * recoil
	p.turn -= 0.43 * side * recoil
	p.right.x -= 0.69 * recoil
	p.left.x += 0.80 * recoil
	p.offset.z -= 0.24 * recoil
	if role.reply in [Finish.Role.Reply.HIGH, Finish.Role.Reply.PLUNGE, Finish.Role.Reply.LOW]:
		p.crouch -= 0.22 * impulse
		p.spine.x += 1.01 * recoil
	# Once the weapon leaves, let its empty hand lag, then reach for it.
	# A failed grasp should not follow the prop all the way to the floor.
	var reach := smoothstep(0.12, 0.39, time) * (1.0 - smoothstep(0.44, 1.02, time))
	if role.release in [Finish.Role.Release.SWORD, Finish.Role.Release.BOTH]:
		p.right = p.right.lerp(Vector3(-0.95, -0.31, 0.41), reach)
		p.right_fore = p.right_fore.lerp(Vector3(-0.83, -0.47, 0.18), reach)
		p.head.y -= 0.48 * reach
	elif role.release == Finish.Role.Release.GUARD:
		p.left_fore = p.left_fore.lerp(Vector3(0.51, -0.28, 0.74), reach)
		p.head.y += 0.43 * reach

static func apply(p: Pose, finish: Finish, t: float, height: float) -> float:
	var role := finish.opponent
	var side := role.lean
	var floor_t := finish.floor_beat()
	var down := finish.fall(t)
	var catch := smoothstep(0.035, role.accent, t) * (1.0 - smoothstep(role.accent, floor_t, t))
	var slip := smoothstep(role.answer_hit - 0.06, floor_t, t)
	var struggle := sin(PI * smoothstep(role.accent, role.answer_hit + 0.15, t))
	var settle := smoothstep(floor_t - 0.09, floor_t + 0.09, t)
	var bounce := sin(PI * smoothstep(floor_t - 0.016, floor_t + 0.058, t))
	var twist := 0.0
	match role.loss:
		Loss.RIM:
			# Try to keep the sword behind a falling shield.
			p.left = p.left.lerp(Vector3(0.12, -0.28, 0.87), catch)
			p.left_fore = p.left_fore.lerp(Vector3(-0.61, 0.07, 0.74), catch)
			p.right.z -= 0.73 * catch
			p.offset.z -= 0.29 * slip
			p.turn += side * 0.58 * slip
			twist = -0.28
		Loss.OATH:
			# Sink to one knee with the hilt at the breast, then tip away.
			p.crouch -= 0.24 * height * catch
			p.step = -side * catch
			p.spine.x += 0.49 * catch
			p.right_fore = p.right_fore.lerp(Vector3(0.75, 0.62, 0.30), catch)
			p.blade = p.blade.lerp(Vector3(-0.24, 0.97, 0.10), catch)
			p.turn -= 0.79 * side * slip
			twist = 0.37
		Loss.TURN:
			p.turn += 1.18 * side * slip
			p.spine.z -= 0.68 * side * catch
			p.offset.x += 0.32 * side * slip
			p.right.y += 0.74 * catch
			p.left.z -= 0.83 * catch
			twist = 0.54
		Loss.CROWN:
			# Hold upright for a moment, fail to raise the sword, then fall.
			p.crouch -= 0.17 * height * catch
			p.head.x += 0.51 * catch - 0.78 * struggle
			p.spine.x += 0.25 * catch - 0.48 * struggle
			p.right.y += 1.04 * struggle
			p.blade = p.blade.lerp(Vector3(-0.16, 0.90, 0.38), struggle)
			p.left.x += 0.52 * catch
			p.offset.z -= 0.41 * slip
			p.turn -= 0.24 * side * slip
		Loss.RATTLE:
			var tremor := sin(t * 37.0) * catch
			p.head.y += 0.58 * tremor
			p.left_fore.y -= 0.72 * tremor
			p.right_fore.x += 0.61 * tremor
			p.crouch -= 0.35 * catch
			p.turn += 0.66 * side * down
			twist = -0.43
		Loss.SCISSORS:
			# Cross the hands on the way in and fling them apart on one heel.
			p.right_fore = p.right_fore.lerp(Vector3(0.92, 0.51, 0.42), catch)
			p.left_fore = p.left_fore.lerp(Vector3(-0.93, 0.24, 0.43), catch)
			p.blade = p.blade.lerp(Vector3(0.73, 0.62, 0.09), catch)
			p.turn += side * 1.58 * slip
			p.offset.x -= 0.24 * side * catch
			p.spine.z += 0.83 * side * catch
			twist = 0.91
		Loss.SLIP:
			p.crouch -= 0.36 * catch
			p.offset.x += 0.47 * side * slip
			p.turn -= 0.89 * side * slip
			p.spine.z -= 0.89 * side * catch
			p.left.y += 1.10 * catch
			p.step = side * catch
			twist = -1.07
		Loss.REACH:
			p.left = p.left.lerp(Vector3(0.04, -0.07, 1.0), catch)
			p.left_fore = p.left_fore.lerp(Vector3(-0.31, 0.03, 1.0), catch)
			p.spine.x += 0.76 * catch
			p.offset.z += 0.24 * catch - 0.37 * slip
			p.turn += 0.49 * side * slip
			twist = 0.31
		Loss.PROP:
			p.staff = catch
			p.blade = p.blade.lerp(Vector3(0.25 * side, -0.93, 0.25), catch)
			p.spine.x += 0.58 * catch
			p.crouch -= 0.31 * catch
			p.turn += 0.79 * side * slip
			p.offset.x += 0.24 * side * struggle
			twist = 0.26
		Loss.LEVER:
			p.staff = 0.92 * catch
			p.blade = p.blade.lerp(Vector3(0.84 * side, 0.82 - 1.38 * struggle, 0.16), catch)
			p.turn -= 1.04 * side * slip
			p.spine.y -= 0.59 * side * catch
			p.right.y += 0.87 * catch
			p.offset.z -= 0.27 * slip
			twist = -0.30
		Loss.TOWER:
			p.left = p.left.lerp(Vector3(0.38, -0.84, 0.59), catch)
			p.left_fore = p.left_fore.lerp(Vector3(-0.27, -0.34, 0.83), catch)
			p.crouch -= 0.20 * height * catch
			p.spine.z += 0.71 * side * struggle
			p.turn += 0.65 * side * slip
			twist = -0.37
		Loss.DRAG:
			p.offset.x -= 0.39 * side * slip
			p.turn -= 0.92 * side * slip
			p.left = p.left.lerp(Vector3(0.87, -0.38, -0.47), catch)
			p.spine.y += 0.67 * catch
			p.right_fore.y += 0.85 * struggle
			twist = 0.44
		Loss.ROLL:
			p.spine.z += 0.79 * side * catch
			p.turn += 0.98 * side * down
			p.right.y += 0.85 * catch
			p.offset.x += 0.38 * side * slip
			p.offset.z -= 0.23 * catch
			twist = 0.97
		Loss.KNEEL:
			# The giant checks its fall on one knee, tries to rise and
			# loses the supporting hand. Keep this distinct from a stagger.
			p.crouch -= height * (0.20 * catch - 0.064 * struggle)
			p.step = side * catch
			p.spine.x += 0.58 * catch - 0.63 * struggle
			p.head.x -= 0.61 * struggle
			p.left_fore = p.left_fore.lerp(Vector3(0.29, -0.87, 0.45), catch)
			p.turn -= 0.53 * side * down
			twist = -0.24
		Loss.ROCK:
			p.crouch -= height * 0.115 * catch
			p.offset.x += 0.41 * side * slip
			p.left.y += 1.13 * catch
			p.right.z -= 0.88 * struggle
			p.spine.z += 0.69 * side * catch
			p.turn += 0.88 * side * down
			twist = 0.43
		Loss.STALL:
			var lock := smoothstep(0.09, 0.14, t) - smoothstep(0.44, 0.48, t)
			p.right.y += 1.24 * lock
			p.left_fore.y -= 0.87 * lock
			p.head.x += 0.65 * lock
			p.crouch -= height * (0.19 * catch - 0.08 * lock)
			p.turn += 0.28 * lock - 0.42 * down
			p.spine.x += 0.67 * struggle
	_resist(p, finish, t, height)
	# Echo the opening with different final silhouettes, even on the
	# same body. Keep hands above the stone as the body rolls onto a side.
	match role.opening:
		Call.KNOCK, Call.WALL:
			p.left_fore = p.left_fore.lerp(Vector3(-0.60, 0.12, 0.68), settle)
		Call.POINT, Call.HUNT:
			p.right = p.right.lerp(Vector3(-0.35, 0.89, 0.24), settle)
			p.blade = p.blade.lerp(Vector3(-0.48, 0.95, 0.07), settle)
		Call.SALUTE, Call.CROSS:
			p.right_fore = p.right_fore.lerp(Vector3(0.86, -0.15, 0.49), settle)
			p.blade = p.blade.lerp(Vector3(0.38, -0.89, 0.14), settle)
		Call.HOIST, Call.WHEEL:
			p.blade = p.blade.lerp(Vector3(-0.89, 0.37, 0.07), settle)
		_:
			p.left = p.left.lerp(Vector3(0.80, 0.54, 0.14), settle)
	# A planted knee turns a forward fall away from the hero. The weapon
	# goes out to the side and the other palm tries to catch the chest.
	if role.prone():
		var brace := smoothstep(0.02, 0.73, down)
		p.pitch = 1.51 * down + 0.14 * catch - 0.06 * bounce
		p.turn = lerpf(p.turn, -0.94 * side - 0.10 * finish.axis.x, down)
		p.offset.z -= 0.19 * down
		p.spine = p.spine.lerp(Vector3(-0.08, -0.12 * side, 0.07 * side), down)
		p.head.x -= 0.22 * down
		p.left = p.left.lerp(Vector3(0.78, -0.45, 0.49), brace)
		p.left_fore = p.left_fore.lerp(Vector3(-0.39, 0.68, 0.53), brace)
		if role.loss in [Loss.DRAG, Loss.OATH]:
			# A retained shield cannot fold under a face-down torso.
			# Fan it out beside the shoulder and let the elbow lead.
			p.left = p.left.lerp(Vector3(0.86, -0.45, -0.55), brace)
			p.left_fore = p.left_fore.lerp(Vector3(0.51, 0.78, -0.13), brace)
		p.right = p.right.lerp(Vector3(-0.83, 0.42 * side, -0.07), brace)
		p.right_fore = p.right_fore.lerp(Vector3(-0.36, 0.71 * side, 0.23), brace)
		p.blade = p.blade.lerp(Vector3(-0.89, 0.47 * side, 0.04), brace)
	else:
		p.pitch -= 0.097 * down - 0.053 * bounce
	p.offset.y += height * (0.018 * bounce + 0.035 * absf(twist) * settle)
	p.head.y += side * 0.52 * settle
	var roll := twist * side
	p.left.z += maxf(0.0, roll) * settle
	p.right.z += maxf(0.0, -roll) * settle
	# The head and forearm come to rest a fraction after the torso. The
	# solver will roll the armour against the stone on the same beat.
	var lag := sin(PI * smoothstep(floor_t + 0.006, floor_t + 0.096, t))
	p.head.x += 0.17 * lag * (-1.0 if role.prone() else 1.0)
	p.right_fore.y += 0.24 * lag * side
	p.left_fore.x -= 0.20 * lag
	return roll * slip
