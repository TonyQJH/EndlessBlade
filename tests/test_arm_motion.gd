extends SceneTree

## An attached weapon alone is not proof of a believable hand. Read the
## posed bones, including the non-striking side and the empty hand after
## a disarm. No angles from the solver are used as ground truth.
const Finish := preload("res://src/combat/finish_beat.gd")
const Slot := EBTypes.EquipSlot
const Dir := EBTypes.Dir8
const SIDES := ["Right", "Left"]

var hero := EBSkinnedRig.new()
var foe := EBSkinnedRig.new()
var dt: float
var checks := 0
var failed := 0
var subject := ""
var samples := 0
var backwards := 0
var previous := {}
var peaks := {}
var cases := {}
var overall := {}

func _initialize() -> void:
	_run.call_deferred()

func _peak(key: String, value: float, actor: EBSkinnedRig, side: String) -> void:
	if value > peaks.get(key, 0.0):
		peaks[key] = value
		cases[key] = "%s %s %s @ %.3f" % ["hero" if actor == hero else subject, side, actor._pose, actor._pose_time]

func _check(key: String, ceiling: float) -> void:
	checks += 1
	var actual: float = peaks.get(key, 0.0)
	overall[key] = maxf(overall.get(key, 0.0), actual)
	if not is_finite(actual) or actual > ceiling:
		failed += 1
		if failed <= 12:
			push_error("%s: %s %.3f exceeds %.3f (%s)" % [subject, key, actual, ceiling, cases.get(key, "")])

func _sample(actor: EBSkinnedRig) -> void:
	var sk := actor._skel
	for side: String in SIDES:
		var left := side == "Left"
		var shoulder := actor._bone_local_xform(side + "Arm").origin
		var elbow := actor._bone_local_xform(side + "ForeArm").origin
		var wrist := actor._bone_local_xform(side + "Hand")
		var fist := (wrist * (actor._left_grip if left else actor._right_grip)).orthonormalized()
		var fore := elbow.direction_to(wrist.origin)
		var socket := actor.socket_shield_l if left else actor.socket_weapon_r
		var index := sk.find_bone(side + "Hand")
		var parent := sk.get_bone_parent(index)
		var local := sk.get_bone_pose(index).basis * sk.get_bone_rest(index).basis.inverse()
		var lower := sk.get_bone_pose(parent).basis * sk.get_bone_rest(parent).basis.inverse()
		if not fist.is_finite() or not lower.is_finite() or not local.is_finite():
			push_error(subject + ": non-finite arm pose")
			failed += 1
			return
		samples += 1
		backwards += int(fore.dot(fist.basis.z) < 0)
		_peak("knuckles", rad_to_deg(fore.angle_to(fist.basis.z)), actor, side)
		_peak("wrist", rad_to_deg(local.y.angle_to(Vector3.UP)), actor, side)
		_peak("elbow", rad_to_deg(shoulder.direction_to(elbow).angle_to(fore)), actor, side)
		_peak("twist", absf(rad_to_deg(atan2(lower.z.x - lower.x.z, lower.x.x + lower.z.z))), actor, side)
		_peak("wrist spin", absf(rad_to_deg(atan2(local.z.x - local.x.z, local.x.x + local.z.z))), actor, side)
		if not actor.loose_gear.has(left):
			_peak("grip mm", 1000.0 * fist.origin.distance_to(socket.position), actor, side)
			_peak("thumb", rad_to_deg(fist.basis.y.angle_to(socket.basis.y)), actor, side)
		var marker := 2 * int(actor == hero) + int(left)
		var current := fist.basis.get_rotation_quaternion()
		var sleeve := actor._bone_local_xform(side + "Arm").basis.orthonormalized().get_rotation_quaternion()
		if previous.has(marker):
			_peak("frame", rad_to_deg(current.angle_to(previous[marker])), actor, side)
			# A stationary grip can hide an entire half turn in the sleeve.
			_peak("upper frame", rad_to_deg(sleeve.angle_to(previous[marker + 4])), actor, side)
		previous[marker] = current
		previous[marker + 4] = sleeve
	if actor.archetype == EBTypes.EnemyArchetype.POLEARM and actor.loose_gear.is_empty():
		var shaft := actor.socket_weapon_r
		var palm := actor.socket_shield_l
		var desired := Vector3.UP * actor._weapon_length * EBSkinnedRig.WeaponProfile.STAFF_HAND_SPAN
		_peak("shaft mm", 1000 * shaft.to_local(palm.global_position).distance_to(desired), actor, "Left")
		_peak("shaft thumb", rad_to_deg(shaft.basis.y.angle_to(palm.basis.y)), actor, "Left")

func _play(actor: EBSkinnedRig, seconds: float) -> void:
	while seconds > 0.00001:
		var step := minf(dt, seconds)
		actor.advance_pose(step)
		_sample(actor)
		seconds -= step

func _pair(enemy: Dictionary) -> void:
	foe.apply_enemy_style(enemy)
	hero.duel_spacing = EBCameraDirector.measure_spacing(hero, foe)
	foe.duel_spacing = hero.duel_spacing
	hero.duel_opponent_height = foe.rig_height
	foe.duel_opponent_height = hero.rig_height
	hero.position.z = hero.duel_spacing
	var role := Finish.Role.new(enemy)
	previous.clear()
	peaks.clear()
	cases.clear()
	for actor in [hero, foe]:
		actor.begin_arrival(role)
		_play(actor, role.duration)
		actor.play_pose("idle")
		_play(actor, 0.70)
	for chain in enemy.chains:
		for move: Dictionary in EBEnemyCatalog.stage_chain(chain, 3, true):
			foe.begin_windup(move)
			_play(foe, move.windup)
			foe.begin_strike(move)
			foe.aim_attack(EBEnemyCatalog.Motion.attack_zone(move))
			_play(foe, move.active + move.recovery)
	for dir in range(Dir.RIGHT, Dir.UP_RIGHT + 1):
		hero.play_pose("idle")
		_play(hero, 0.11)
		hero.begin_cut(dir, EBTypes.ComboKind.NONE)
		hero.aim_counter(foe.spell_target())
		_play(hero, hero._pose_duration)
		foe.receive_blow(dir, 0.82, false, hero.stroke_direction())
		_play(foe, 0.31)
	for action in ["block", "block_hit", "parry", "clash", "super_cast", "dodge_l", "dodge_r", "channel", "cast", "walk", "run"]:
		hero.play_pose(action, 0.42)
		_play(hero, 0.42)
	var end := Finish.new("slash", Vector2.RIGHT, hero.inertia, 0, foe.inertia, 0.10, role)
	foe.fall_after_hit(end)
	hero.withdraw(end, end.duration - end.lead)
	foe.reach_contact()
	for i in ceili((end.duration - end.lead) / dt):
		hero.advance_pose(dt)
		foe.advance_pose(dt)
		_sample(foe)
		_sample(hero)
	_check("knuckles", 50.0)
	_check("wrist", 54.0)
	_check("wrist spin", 1.0)
	_check("twist", 96.0)
	_check("elbow", 150.0)
	_check("thumb", 0.1)
	_check("grip mm", 1.0)
	_check("frame", minf(85.0, 12.0 + 2100.0 * dt))
	_check("upper frame", minf(95.0, 19.0 + 3200.0 * dt))
	if role.family == EBTypes.EnemyArchetype.POLEARM:
		_check("shaft mm", 4.0)
		_check("shaft thumb", 0.2)

func _resistance() -> void:
	# Compare at equal time after contact, not equal fractions of strokes
	# with different durations. The loaded edge must never travel backwards.
	var light_delay := 0.0
	for weapon: String in ["wpn_oathborn", "wpn_doom_hammer"]:
		hero.apply_player_loadout({Slot.WEAPON: weapon})
		hero.begin_cut(Dir.RIGHT, EBTypes.ComboKind.NONE)
		var hit := hero.contact_delay(false)
		hero.advance_pose(hit)
		var duration := hero._pose_duration
		var last := hero._edge_time()
		hero.bite(0.8)
		var continuous := is_equal_approx(last, hit) and is_equal_approx(hero._edge_time(), hit)
		hero.advance_pose(0.02)
		var delay := hero._pose_time - hero._edge_time()
		var heavy := weapon == "wpn_doom_hammer"
		if not heavy:
			light_delay = delay
		for step in ceili((duration - hit) / dt):
			if hero._pose == "idle":
				break
			var edge := hero._edge_time()
			continuous = continuous and edge > last and edge <= duration
			last = edge
			hero.advance_pose(minf(dt, duration - hero._pose_time))
		checks += 1
		if not continuous or delay <= 0.0 or (heavy and delay <= light_delay) or hero._bite != 0.0 or hero._pose != "idle":
			push_error(weapon + ": impact must load the edge and release before the next action")
			failed += 1

func _run() -> void:
	root.add_child(hero)
	root.add_child(foe)
	hero.rotation.y = PI
	hero.apply_player_loadout({Slot.WEAPON: "wpn_steel_edge", Slot.ARMOR: "arm_iron", Slot.SHIELD: "shd_iron_guard"})
	hero.set_process(false)
	foe.set_process(false)
	await physics_frame
	await process_frame
	dt = root.get_process_delta_time()
	for id in EBEnemyCatalog.all_standard_enemy_ids() + EBEnemyCatalog.all_boss_ids():
		subject = id
		_pair(EBEnemyCatalog.build_enemy(id))
	print("%d Hz: %d hand samples, %d behind forearm. Peaks: %s" % [roundi(1.0 / dt), samples, backwards, overall])
	_resistance()
	foe.free()
	hero.free()
	print("Arm motion: %d checks, %d failed" % [checks, failed])
	quit(1 if failed or backwards else 0)
