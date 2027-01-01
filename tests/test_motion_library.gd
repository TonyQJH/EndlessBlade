extends SceneTree

## No scene, save, audio, combat timers or imported animation player needed.
## Check both the source samples AND the posed destination skeleton. In
## particular a motion on the wrong clock can look fine on a turntable.
const Clips := preload("res://src/characters/motion_library.gd")
const Gait := preload("res://src/characters/travel_cycle.gd")
const Guard := preload("res://tests/test_guard_readability.gd")
const Track := Clips.Track
const Dir := EBTypes.Dir8
const Kind := EBTypes.AttackKind
const Slot := EBTypes.EquipSlot

var checks := 0
var failures := 0
var dt := 0.0
var contacts: Array[bool] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 12:
			push_error(note)

func _play(rig: EBSkinnedRig, span: float) -> void:
	while span > 0.000001:
		var step := minf(span, dt)
		rig.advance_pose(step)
		span -= step

func _library() -> void:
	var lib := Clips.LIBRARY
	_check(lib.get_animation_list().size() == 18, "16 KayKit actions and two independent gait cycles")
	var tracks := 0
	for name in lib.get_animation_list():
		var clip := lib.get_animation(name)
		var gait := name == Gait.WALK or name == Gait.RUN
		var paths := ["Root", "Trunk", "Belt"]
		for side in ["Right", "Left"]:
			paths.append_array([side + "Arm", side + "Fore", side + ("Foot" if gait else "Grip"),
				side + ("Roll" if gait else "Edge")])
		for i in paths.size():
			var count := clip.track_get_key_count(i)
			tracks += 1
			_check(clip.track_get_path(i) == NodePath(paths[i]) and count > 10
				and count == roundi(clip.length * 30.0) + 1 and clip.track_get_type(i) == Animation.TYPE_POSITION_3D,
				"%s: invalid source channel %s" % [name, paths[i]])
	var slash := lib.get_animation(&"1H_Melee_Attack_Slice_Horizontal")
	var beats: Vector3 = slash.get_meta(&"beats")
	var before := slash.position_track_interpolate(Track.R_EDGE, beats.x)
	var after := slash.position_track_interpolate(Track.R_EDGE, beats.z)
	var grip := slash.position_track_interpolate(Track.R_GRIP, beats.x)
	_check(before.x > 0.96 and after.x < -0.93 and grip.z > 0.5, "The source is a right-hand backhand")
	_check(slash.position_track_interpolate(Track.ROOT, beats.y).z > 0.135,
		"Retain the original forward hip drive independent of sword reach")
	print("Source library: %d clips, %d motion tracks" % [lib.get_animation_list().size(), tracks])

func _contact(left: bool, rig: EBSkinnedRig) -> void:
	var shoe := rig._gait.left if left else rig._gait.right
	var ankle := rig._bone_local_xform(shoe.side + "Foot").origin
	_check(shoe.planted and absf(ankle.y - shoe.home.y) < 0.004, "Cue must coincide with a visible heel strike")
	contacts.append(left)

func _ground(size: Vector3, center: Vector3) -> void:
	var stone := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	stone.add_child(shape)
	stone.position = center
	root.add_child(stone)

func _controller() -> void:
	_ground(Vector3(7, 0.20, 80), Vector3(0, -0.10, -17))
	_ground(Vector3(6, 2.4, 0.18), Vector3(0, 1.2, -14.5))
	var player := EBPlayerController.new()
	root.add_child(player)
	var rig := EBSkinnedRig.new()
	player.add_child(rig)
	player.rig = rig
	rig.apply_player_loadout({})
	rig.set_process(false)
	rig.rotation.y = PI
	rig.foot_planted.connect(_contact.bind(rig))
	var ticks := Engine.physics_ticks_per_second
	var audio_at_wall := -1
	for i in 4 * ticks:
		await physics_frame
		var step := 1.0 / ticks
		player.step_movement(step, Vector2.UP, i > ticks, 0.0)
		rig.set_locomotion(player.move_speed_ratio)
		rig.advance_pose(step)
		if i == 3 * ticks:
			audio_at_wall = contacts.size()
	_check(player.is_on_wall() and player.move_speed_ratio < 0.005 and rig._pose == "idle" and not rig._gait.active,
		"Pressing forward against masonry must stop the walk")
	_check(contacts.size() >= 8 and contacts.size() == audio_at_wall,
		"No timer-driven footsteps at a wall (%d, %d)" % [contacts.size(), audio_at_wall])
	for i in range(1, contacts.size()):
		_check(contacts[i] != contacts[i - 1], "Alternate real left and right contacts through acceleration")
	print("Controller: %d grounded steps, %d extra at wall" % [contacts.size(), contacts.size() - audio_at_wall])
	player.free()

func _turn() -> void:
	var body := CharacterBody3D.new()
	root.add_child(body)
	var rig := EBSkinnedRig.new()
	body.add_child(rig)
	rig.apply_player_loadout({})
	rig.set_process(false)
	_play(rig, 0.35)
	var prior := {}
	var worst := 0.0
	var reversed := false
	for i in ceili(3.0 / dt):
		var t := i * dt
		var angle := 1.50 * smoothstep(0.55, 1.60, t)
		var speed := 0.30 + 7.1 * smoothstep(0.25, 1.35, t) * (1.0 - smoothstep(1.65, 2.75, t))
		body.position += Vector3.BACK.rotated(Vector3.UP, angle) * speed * dt
		rig.rotation.y = angle
		var old := rig._gait.phase
		rig.set_locomotion(speed / EBPlayerController.SPRINT_SPEED)
		rig.advance_pose(dt)
		reversed = reversed or not rig._gait.active or fposmod(rig._gait.phase - old, 1.0) > 0.26
		for shoe in [rig._gait.left, rig._gait.right]:
			var p := rig.to_global(rig._bone_local_xform(shoe.side + "Foot").origin)
			if not shoe.planted:
				prior.erase(shoe.side)
			elif not prior.has(shoe.side):
				prior[shoe.side] = p
			else:
				worst = maxf(worst, p.distance_to(prior[shoe.side]))
	print("Walking turn and sprint transition: maximum planted drift %.2f mm" % (1000.0 * worst))
	_check(not reversed and worst < 0.01, "No phase reset or ankle skating during a moving turn")
	body.free()

func _walk(speed: float, armor: String) -> void:
	var root_body := CharacterBody3D.new()
	root.add_child(root_body)
	var rig := EBSkinnedRig.new()
	root_body.add_child(rig)
	rig.apply_player_loadout({Slot.ARMOR: armor})
	rig.set_process(false)
	_play(rig, 0.30)
	var prior := {}
	var steps := 0
	var slide := 0.0
	var lift := 0.0
	var roll := 0.0
	var float_time := 0.0
	var head := AABB(rig.hit_joint(EBTypes.HitZone.HEAD), Vector3.ZERO)
	var separation := Vector2(INF, -INF)
	for i in ceili(3.0 / dt):
		root_body.position.z += speed * dt
		rig.set_locomotion(speed / EBPlayerController.SPRINT_SPEED)
		rig.advance_pose(dt)
		if i * dt < 0.45:
			continue
		var air := true
		for shoe in [rig._gait.left, rig._gait.right]:
			var foot := rig.to_global(rig._bone_local_xform(shoe.side + "Foot").origin)
			lift = maxf(lift, foot.y - shoe.home.y)
			roll = maxf(roll, absf(shoe.pitch))
			if shoe.planted:
				air = false
				if prior.has(shoe.side):
					slide = maxf(slide, foot.distance_to(prior[shoe.side]))
				else:
					prior[shoe.side] = foot
					steps += 1
			else:
				prior.erase(shoe.side)
		if air:
			float_time += dt
		head = head.expand(rig.hit_joint(EBTypes.HitZone.HEAD))
		var reach := rig.socket_weapon_r.position.z - rig.socket_shield_l.position.z
		separation = Vector2(minf(separation.x, reach), maxf(separation.y, reach))
	var label := "%s %.2f m/s" % [armor, speed]
	print("%s: %d steps, planted drift %.2f mm, lift %.0f mm, toe %.1f°, hand swing %.0f mm, airborne %.2f s" % [
		label, steps, slide * 1000, lift * 1000, rad_to_deg(roll), (separation.y - separation.x) * 1000, float_time])
	_check(slide < 0.004 and steps >= 5, label + ": measured planted ankle must not skate")
	_check(roll > 0.27 and lift > (0.22 if speed > 3.5 else 0.06), label + ": articulate heel, toe and knee")
	_check(head.size.y > 0.024 and separation.y - separation.x > 0.065, label + ": torso and both arms contribute")
	_check(float_time > 0.40 if speed > 3.5 else float_time == 0, label + ": flight only while running")
	rig.set_locomotion(0.0)
	_play(rig, 0.5)
	for shoe in [rig._gait.left, rig._gait.right]:
		_check(not rig._gait.active and rig._bone_local_xform(shoe.side + "Foot").origin.distance_to(shoe.home) < 0.01,
			label + ": gather to the support stance on release")
	root_body.free()

func _attacks() -> void:
	var rig := EBSkinnedRig.new()
	root.add_child(rig)
	rig.set_process(false)
	for row in [
		["iron_guard", Dir.LEFT, Kind.SLASH, "1H_Melee_Attack_Slice_Horizontal"],
		["iron_guard", Dir.DOWN_LEFT, Kind.SLASH, "1H_Melee_Attack_Slice_Diagonal"],
		["iron_guard", Dir.DOWN, Kind.SLASH, "1H_Melee_Attack_Chop"],
		["assassin", Dir.RIGHT, Kind.SLASH, "Dualwield_Melee_Attack_Chop"],
		["horned_guardian", Dir.RIGHT, Kind.SLASH, "2H_Melee_Attack_Slice"],
		["horned_guardian", Dir.DOWN, Kind.THRUST, "2H_Melee_Attack_Stab"],
		["iron_warden", Dir.DOWN, Kind.BASH, "Block_Attack"],
	]:
		rig.apply_enemy_style(EBEnemyCatalog.build_enemy(row[0]))
		rig.duel_spacing = 2.15
		rig.duel_opponent_height = 1.89
		rig.play_pose("idle")
		_play(rig, 0.55)
		var move := EBEnemyCatalog.make_move(row[1], row[2], 0.63)
		rig.begin_windup(move)
		var path := AABB(rig.socket_weapon_r.position, Vector3.ZERO)
		var elbow := AABB(rig._bone_local_xform("RightForeArm").origin, Vector3.ZERO)
		var sampled := 0.0
		while rig._pose_time < move.windup - 0.000001:
			rig.advance_pose(minf(dt, move.windup - rig._pose_time))
			if rig._motion.clip and rig._motion.clip.resource_name == row[3]:
				sampled += rig._motion.weight * dt
			path = path.expand(rig.socket_weapon_r.position)
			elbow = elbow.expand(rig._bone_local_xform("RightForeArm").origin)
		_check(sampled > 0.055 and elbow.size.length() > 0.13 and path.size.length() > 0.20,
			"%s: retargeted draw must move the solved elbow and grip (%.3f, %.3f, %.3f)" % [
				row[3], sampled, elbow.size.length(), path.size.length()])
		rig.begin_strike(move)
		rig.aim_attack(EBEnemyCatalog.Motion.attack_zone(move))
		rig.contact_limit = rig._impact_time()
		_play(rig, rig.contact_limit * 0.76)
		var support := rig._bone_local_xform("LeftFoot").origin
		_play(rig, rig.contact_limit - rig._pose_time)
		var drift := rig._bone_local_xform("LeftFoot").origin.distance_to(support)
		_check(drift < 0.01, "%s: planted lead foot moved %.1f mm through impact" % [row[3], drift * 1000])
		var hold := rig.socket_weapon_r.transform
		var at := rig._motion.seconds
		rig.advance_pose(dt * 4)
		_check(is_equal_approx(at, rig._motion.seconds) and rig.socket_weapon_r.transform == hold
			and is_equal_approx(at, rig._motion.clip.get_meta(&"beats").y), row[3] + ": freeze at the source impact key")
		rig.reach_contact()
		_play(rig, 0.14)
		_check(rig._motion.weight > 0.12, row[3] + ": the source stroke continues into recovery")
	rig.free()

func _return_cuts() -> void:
	var rig := EBSkinnedRig.new()
	rig.apply_player_loadout(EBItemCatalog.starter_loadout())
	root.add_child(rig)
	rig.set_process(false)
	rig.duel_opponent_height = 2.0
	var worst_slide := 0.0
	var max_flex := 0.0
	for dir in [Dir.RIGHT, Dir.LEFT, Dir.UP_LEFT, Dir.DOWN_RIGHT]:
		rig.play_pose("idle")
		_play(rig, 0.4)
		var planted := rig._bone_local_xform("RightFoot").origin
		rig.begin_cut(dir, EBTypes.ComboKind.NONE)
		var sweep := AABB(rig.socket_weapon_r.position, Vector3.ZERO)
		while rig._pose == "swing":
			rig.advance_pose(dt)
			if rig._pose != "swing":
				break
			var shoe := rig._bone_local_xform("RightFoot").origin
			var elbow := rig._bone_local_xform("RightForeArm").origin
			var fist := rig._bone_local_xform("RightHand").origin
			var fore := elbow.direction_to(fist)
			var flex := rad_to_deg(fore.angle_to(rig.socket_weapon_r.basis.z))
			max_flex = maxf(max_flex, flex)
			sweep = sweep.expand(rig.socket_weapon_r.position)
			worst_slide = maxf(worst_slide, shoe.distance_to(planted))
		_check(sweep.size.length() > 0.42, "Cut %d must travel from the shoulder" % dir)
	_check(worst_slide < 0.004 and max_flex < 40.0, "Grounded backswing without a folded palm")
	print("Unassisted cuts: planted drift %.2f mm, peak flex %.2f°" % [worst_slide * 1000, max_flex])
	rig.free()

func _staff() -> void:
	var hero := EBSkinnedRig.new()
	var foe := EBSkinnedRig.new()
	root.add_child(hero)
	root.add_child(foe)
	hero.set_process(false)
	foe.set_process(false)
	hero.apply_player_loadout({Slot.ARMOR: "arm_iron", Slot.WEAPON: "wpn_steel_edge", Slot.SHIELD: "shd_iron_guard"})
	hero.rotation.y = PI
	for id in ["horned_guardian", "rookbane", "plated_sorok", "blood_sentinel", "bone_fisher"]:
		var enemy := EBEnemyCatalog.build_enemy(id)
		foe.apply_enemy_style(enemy)
		foe.duel_spacing = EBCameraDirector.measure_spacing(hero, foe)
		foe.duel_opponent_height = hero.rig_height
		var role := EBSkinnedRig.Finish.Role.new(enemy)
		foe.begin_arrival(role)
		_play(foe, role.duration)
		foe.play_pose("idle")
		_play(foe, 0.7)
		var peak := Vector2.ZERO
		for chain in enemy.chains:
			for move in EBEnemyCatalog.stage_chain(chain, 3, true):
				foe.begin_windup(move)
				peak = peak.max(_measure_staff(foe, move.windup, id))
				foe.begin_strike(move)
				foe.aim_attack(EBEnemyCatalog.Motion.attack_zone(move))
				peak = peak.max(_measure_staff(foe, move.active + move.recovery, id))
		for dir in range(Dir.RIGHT, Dir.UP_RIGHT + 1):
			var last := foe._bone_local_xform("RightArm").basis.orthonormalized().get_rotation_quaternion()
			foe.receive_blow(dir, 0.82, false, Vector2.from_angle(EBTypes.dir_to_angle(dir)))
			var instant := foe._bone_local_xform("RightArm").basis.orthonormalized().get_rotation_quaternion()
			foe.advance_pose(dt)
			var posed := foe._bone_local_xform("RightArm").basis.orthonormalized().get_rotation_quaternion()
			var spin := rad_to_deg(last.angle_to(posed))
			peak.y = maxf(peak.y, spin)
			if "--trace" in OS.get_cmdline_user_args() and spin > 18.0 + 1000.0 * dt:
				print("%s recoil %d: immediate %.1f°, next %.1f°, total %.1f°" % [
					id, dir, rad_to_deg(last.angle_to(instant)), rad_to_deg(instant.angle_to(posed)), spin])
			peak = peak.max(_measure_staff(foe, 0.31 - dt, id))
		print("%s: staff gap %.2f mm, peak sleeve %.1f°" % [id, peak.x * 1000, peak.y])
		_check(peak.x < 0.004 and peak.y < minf(95.0, 19 + 3200 * dt), id + ": pole arc and rear elbow stay connected")
	foe.free()
	hero.free()

func _measure_staff(foe: EBSkinnedRig, span: float, id: String) -> Vector2:
	var peak := Vector2.ZERO
	var target := Vector3.UP * foe._weapon_length * EBSkinnedRig.WeaponProfile.STAFF_HAND_SPAN
	while span > 0.000001:
		var last := foe._bone_local_xform("RightArm").basis.orthonormalized()
		var last_grip := foe.socket_weapon_r.position
		var step := minf(span, dt)
		foe.advance_pose(step)
		span -= step
		var arm := foe._bone_local_xform("RightArm").basis.orthonormalized()
		var rotation := rad_to_deg(arm.get_rotation_quaternion().angle_to(last.get_rotation_quaternion()))
		var palm := foe.socket_weapon_r.to_local(foe.socket_shield_l.global_position)
		peak = peak.max(Vector2(palm.distance_to(target), rotation))
		if "--trace" in OS.get_cmdline_user_args() and (rotation > 11.0 + 2250.0 * dt or palm.distance_to(target) > 0.003):
			var spin := rad_to_deg((Quaternion(last.y, arm.y) * last.x).signed_angle_to(arm.x, arm.y))
			print("%s %s %d @ %.4f, change %.2f°, roll %.2f°, axis %.2f°, grip %.1f mm, phase %.3f/w %.2f" % [
				id, foe._pose, foe._pose_dir, foe._pose_time, rotation, spin, rad_to_deg(arm.y.angle_to(last.y)),
				1000 * last_grip.distance_to(foe.socket_weapon_r.position), foe._motion.seconds, foe._motion.weight])
	return peak

func _left_blade() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1200, 900)
	view.world_3d = World3D.new()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	var hero := EBSkinnedRig.new()
	var foe := EBSkinnedRig.new()
	var director := EBCameraDirector.new()
	view.add_child(hero)
	view.add_child(foe)
	view.add_child(director)
	hero.rotation.y = PI
	var enemy := EBEnemyCatalog.build_enemy("assassin")
	foe.apply_enemy_style(enemy)
	hero.apply_player_loadout({Slot.WEAPON: "wpn_winged_lance", Slot.ARMOR: "arm_plate", Slot.SHIELD: "shd_frost_ward"})
	foe.duel_spacing = EBCameraDirector.measure_spacing(hero, foe)
	hero.duel_spacing = foe.duel_spacing
	hero.duel_opponent_height = foe.rig_height
	foe.duel_opponent_height = hero.rig_height
	hero.position.z = foe.duel_spacing
	hero.play_pose("block")
	_play(hero, 0.45)
	director.attach_player(hero)
	director.enter_duel(hero.position, foe.position, foe.rig_height, foe._weapon_length, enemy)
	director.duel_stage = 3
	director._process(1.0)
	var plate := Guard.shield_outline(hero, director.camera)
	var move: Dictionary = EBEnemyCatalog.stage_chain(enemy.chains[0], 3)[0]
	foe.play_pose("idle")
	_play(foe, 0.4)
	foe.begin_windup(move)
	_play(foe, move.windup - 0.16)
	var clear := 0
	for i in 3:
		if i:
			_play(foe, 0.08)
		var visible := Guard.edge_visibility(hero, foe, director.camera, Vector2(view.size), plate)
		clear += visible.x
		if "--trace" in OS.get_cmdline_user_args():
			var eye := director.camera
			print("offhand %.4f, clear/plate %s, edge %s -> %s, shaft %s, grip %s, elbow %s" % [
				foe._pose_time, visible, eye.unproject_position(foe.blade_base.global_position),
				eye.unproject_position(foe.blade_tip.global_position), foe.socket_shield_l.basis.y,
				foe.socket_shield_l.position, foe._bone_local_xform("LeftForeArm").origin])
	_check(foe._left_lead and clear >= 9, "Left blade clears the raised shield over the final 160 ms: %d/15" % clear)
	view.free()

func _run() -> void:
	await physics_frame
	await process_frame
	dt = root.get_process_delta_time()
	_library()
	for skin in ["arm_leather", "arm_iron", "arm_plate"]:
		for speed in [1.55, 4.6, 7.4]:
			_walk(speed, skin)
	_turn()
	_attacks()
	_return_cuts()
	_staff()
	_left_blade()
	await _controller()
	print("Motion library at %d Hz: %d checks, %d failed" % [roundi(1 / dt), checks, failures])
	quit(1 if failures else 0)
