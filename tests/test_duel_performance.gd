extends SceneTree

## Keep the killing swipe identical across the roster. Compare solved hands
## and rotations in the fighter's frame, not IDs, animation names or skins.
const Finish := preload("res://src/combat/finish_beat.gd")
const Role := Finish.Role
const Screens := preload("res://tests/test_guard_readability.gd").Screens
const Kind := EBTypes.AttackKind
const Phase := EBTypes.CombatPhase
const Head := EBTypes.HitZone.HEAD
const Slot := EBTypes.EquipSlot
const D := EBTypes.Dir8
const SUPPORTS := ["Head", "Spine02", "Hips", "LeftLeg", "RightLeg", "LeftFoot", "RightFoot",
	"LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "RightHand", "LeftHand"]

var view := SubViewport.new()
var hero := EBSkinnedRig.new()
var foe := EBSkinnedRig.new()
var director := EBCameraDirector.new()
var combat := EBCombatEngine.new(16)
var role: Role
var dt: float
var subject: String
var checks := 0
var failed := 0
var signatures := {}
var introductions := {}
var counts := {}
var strokes := 0
var min_travel := Vector3.INF
var closest := INF
var worst_floor := INF
var worst_edge := INF
var widest_gap := 0.0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, reason: String, detail: Variant = "") -> void:
	checks += 1
	if ok:
		return
	failed += 1
	counts[reason] = counts.get(reason, 0) + 1
	if counts[reason] <= 6:
		push_error("%s %d %s: %s" % [subject, view.size.x, reason, detail])

func _run() -> void:
	view.world_3d = World3D.new()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	view.add_child(hero)
	view.add_child(foe)
	view.add_child(director)
	director.attach_player(hero)
	hero.rotation.y = PI
	await physics_frame
	await process_frame
	dt = root.get_process_delta_time()
	var ids := EBEnemyCatalog.all_standard_enemy_ids() + EBEnemyCatalog.all_boss_ids()
	for id in ids:
		subject = id
		var enemy := EBEnemyCatalog.build_enemy(id)
		role = Role.new(enemy)
		_check(Role.CAST.has(id), "Missing entrance or fall")
		_check(role.portrait_in < Role.CHALLENGE and role.portrait_out > Role.CHALLENGE
			and role.portrait_out < Role.ANSWER and role.accent < role.answer_hit
			and role.answer_hit < role.fall_start() and role.fall_start() < role.floor_beat(),
			"Unordered entrance or closing beats")
		foe.apply_enemy_style(enemy)
		hero.apply_player_loadout({Slot.WEAPON: "wpn_steel_edge", Slot.SHIELD: "shd_iron_guard", Slot.ARMOR: "arm_iron"})
		hero.duel_spacing = EBCameraDirector.measure_spacing(hero, foe)
		foe.duel_spacing = hero.duel_spacing
		hero.duel_opponent_height = foe.rig_height
		foe.duel_opponent_height = hero.rig_height
		hero.position.z = hero.duel_spacing
		_check_clock(enemy)
		for size in Screens:
			view.size = size
			director.enter_duel(hero.position, foe.position, foe.rig_height, foe._weapon_length, enemy)
			director.frame_fighters(combat, hero, foe)
			_entrance()
			_finish()
		_attack_paths()
	_check(signatures.size() == ids.size(), "Every opponent finished")
	print("Performance: %d opponents × %d displays; %d XYZ paths, minimum X/Y/Z (m) %s" % [
		ids.size(), Screens.size(), strokes, min_travel])
	print("Nearest fall separation %.3f; lowest joint %.3f m, edge %.3f m. Issues: %s" % [
		closest, worst_floor, worst_edge, counts])
	print("Individual introductions: %d; paired contact gap %.3f m" % [introductions.size(), widest_gap])
	view.free()
	print("Duel performance: %d checks, %d failed" % [checks, failed])
	quit(0 if not failed else 1)

func _check_clock(enemy: Dictionary) -> void:
	var stats := EBProgression.new().get_effective_stats()
	stats.magic_charge = 0.0
	combat.start_battle(stats, enemy)
	var normal := combat.phase_timer
	combat.stage_arrival(role.duration + Role.SETTLE)
	combat.step(combat.arrival_left * 0.53)
	_check(combat.battle_time == 0.0 and combat.magic_charge == 0.0 and combat.arrival_left > 0.0,
		"No free charge or lost time on approach")
	combat.set_block(true)
	_check(combat.is_blocking and combat.arrival_left == 0.0 and is_equal_approx(combat.phase_timer, normal),
		"Immediate guard skips only the approach")
	combat.restart_battle()
	combat.stage_arrival(role.duration + Role.SETTLE)
	combat.step(combat.phase_timer + 0.02)
	_check(combat.phase == Phase.ENEMY_WINDUP and is_equal_approx(combat.battle_time, normal + 0.02)
		and is_equal_approx(combat.phase_timer, combat.current_move.windup - 0.02), "Long-frame entry boundary")

func _head_in_frame(rig: EBSkinnedRig) -> bool:
	var point := rig.hit_joint(Head)
	var pos := director.camera.unproject_position(point) / Vector2(view.size)
	return director.camera.is_position_in_frustum(point) and Rect2(0.015, 0.075, 0.97, 0.85).has_point(pos)

func _entrance() -> void:
	combat.restart_battle()
	combat.stage_arrival(role.duration + Role.SETTLE)
	hero.begin_arrival(role)
	foe.begin_arrival(role)
	director.snap_duel_entry()
	var from := foe._model_pivot.position.z
	var reach := 0.0
	var raised := 0.0
	var staff_gap := INF
	var visible := true
	var high_tip := true
	var miss := -1.0
	var portrait := false
	var sample := PackedVector3Array()
	var marks := [0.16, 0.44, 0.815]
	var index := 0
	for i in ceili(role.duration / dt):
		combat.step(dt)
		hero.advance_pose(dt)
		foe.advance_pose(dt)
		director._process(dt)
		var t := (i + 1) * dt / role.duration
		reach = maxf(reach, foe._model_pivot.position.z - from)
		# The middle shot intentionally isolates the challenger. The
		# establishing shot and response must include both actors.
		var single := t >= role.portrait_in and t < role.portrait_out
		portrait = portrait or single
		if not _head_in_frame(foe) or (not single and not _head_in_frame(hero)) \
				or director.camera.get_cull_mask_value(EBCameraDirector.HERO_LAYER) == single:
			miss = t
			visible = false
		if index < marks.size() and t >= marks[index]:
			sample.append(foe.socket_weapon_r.position / foe.rig_height)
			sample.append(foe.socket_shield_l.position / foe.rig_height)
			sample.append(foe._cur_blade_up)
			sample.append(foe._cur_head_rot)
			sample.append(foe._cur_spine_rot)
			index += 1
		if role.opening == Role.Call.PLANT and absf(t - Role.CHALLENGE) < 0.04:
			var weapon := foe._weapon_holder_r.get_child(0) as Node3D
			var pommel := weapon.to_global(EBAssetRegistry.WEAPONS[foe._weapon_key].pommel)
			staff_gap = minf(staff_gap, absf(pommel.y - foe.global_position.y))
		if role.giant() and t >= 0.51 and t <= 0.68:
			raised = maxf(raised, foe.socket_weapon_r.position.y / foe.rig_height)
			var tip := director.camera.unproject_position(foe.blade_tip.global_position) / Vector2(view.size)
			high_tip = high_tip and Rect2(0.025, 0.08, 0.95, 0.84).has_point(tip)
	_check(visible and portrait, "Entrance portrait cropped", miss)
	if view.size == Screens[1]:
		for other in introductions:
			var gap := 0.0
			for k in sample.size():
				gap = maxf(gap, sample[k].distance_to(introductions[other][k]))
			_check(gap > 0.17, "Same body language at entry", [other, gap])
		introductions[subject] = sample
	_check(reach > 0.40 and absf(foe._model_pivot.position.z) < 0.10, "No approach / overshot mark", reach)
	_check(combat.phase == Phase.NEUTRAL and not combat.stats.damage_taken and not combat.stats.damage_dealt,
		"Entrance must not hit")
	if role.giant():
		_check(raised > 0.86 and high_tip, "Giant must visibly raise the weapon", raised)
	if role.opening == Role.Call.PLANT:
		_check(staff_gap < 0.065, "Shaft misses the floor on the plant cue", staff_gap)

func _finish() -> void:
	var finish := Finish.new("slash", Vector2.RIGHT, 0.4, 0, foe.inertia, 0.10, role)
	combat.phase = Phase.VICTORY
	foe.play_pose("idle")
	hero.play_pose("idle")
	foe.advance_pose(0.26)
	hero.advance_pose(0.26)
	var held := foe.spell_target()
	foe.fall_after_hit(finish)
	director.enter_execution_camera(foe.position, foe.rig_height, finish)
	foe.reach_contact(true)
	_check(held.distance_to(foe.spell_target()) < 0.001 and foe._cur_pivot_pitch == 0.0,
		"Fall must wait for the real contact")
	foe.contact_limit = INF
	hero.withdraw(finish, finish.duration - finish.lead)
	director._process(finish.lead)
	var sample := PackedVector3Array()
	var markers := [0.39, 0.62, 0.98]
	var index := 0
	var visible := true
	var floor_y := INF
	var edge_y := INF
	var knee_y := INF
	var contact_gap := INF
	var reveal := false
	var expected_drop := 0
	for left in [true, false]:
		expected_drop += int(EBSkinnedRig.GearFall.released(finish, left))
	for i in ceili((finish.duration - finish.lead) / dt):
		hero.advance_pose(dt)
		foe.advance_pose(dt)
		director._process(dt)
		for joint in SUPPORTS:
			floor_y = minf(floor_y, foe._bone_local_xform(joint).origin.y)
		var t := finish.phase(foe._pose_time)
		if t > 0.05:
			var single := director._shots._portrait_live
			reveal = reveal or single
			visible = visible and _head_in_frame(foe) and (single or _head_in_frame(hero)) \
				and director.camera.get_cull_mask_value(EBCameraDirector.HERO_LAYER) != single
		if absf(finish.answer_time(t)) <= 0.052:
			var point := finish.target()
			var blade := hero.get_blade_world_segment()
			var actual := hero.shield_contact(0.0) if role.reply == Role.Reply.BARGE else \
				Geometry3D.get_closest_point_to_segment(point, blade[0], blade[1])
			var error := actual.distance_to(point)
			if role.reply == Role.Reply.BIND:
				blade = foe.get_blade_world_segment()
				error = maxf(error, point.distance_to(Geometry3D.get_closest_point_to_segment(point, blade[0], blade[1])))
			contact_gap = minf(contact_gap, error)
		if absf(t - role.accent) < 0.085:
			knee_y = minf(knee_y, minf(foe._bone_local_xform("LeftLeg").origin.y, foe._bone_local_xform("RightLeg").origin.y))
		edge_y = minf(edge_y, foe.blade_tip.global_position.y)
		var plate := foe.socket_shield_l
		if foe._is_dual_wield:
			edge_y = minf(edge_y, (plate.transform * foe.blade_tip.position).y)
		elif foe._has_shield:
			edge_y = minf(edge_y, plate.position.y - 0.5 * foe.shield_height() * Vector3.UP.slide(plate.basis.z).length())
		if index < markers.size() and t >= markers[index]:
			visible = visible and _head_in_frame(foe) and _head_in_frame(hero)
			sample.append(foe.socket_weapon_r.position / foe.rig_height)
			sample.append(foe.socket_shield_l.position / foe.rig_height)
			sample.append(Vector3(foe._cur_pivot_yaw, foe._body_twist, foe._cur_pivot_pitch))
			index += 1
	worst_floor = minf(worst_floor, floor_y)
	worst_edge = minf(worst_edge, edge_y)
	widest_gap = maxf(widest_gap, contact_gap)
	_check(contact_gap < 0.095, "Coda missed its partner", contact_gap)
	_check(foe.loose_gear.size() == expected_drop, "Wrong item fell")
	for left: bool in foe.loose_gear:
		var item := foe.socket_shield_l if left else foe.socket_weapon_r
		_check(item.position.y < foe.rig_height * 0.12
			and item.position.distance_to(foe.loose_gear[left]._from.origin) > 0.17,
			"Released equipment did not land", item.position)
	_check(floor_y >= 0.0, "Body below stone", floor_y)
	_check(edge_y >= -0.01, "Equipment below stone", edge_y)
	if role.kneels():
		_check(knee_y < 0.12 * foe.rig_height, "Support knee floats", knee_y)
	_check(visible and reveal and index == markers.size(), "Closing portrait or two-shot cropped")
	var direction := 1.0 if role.prone() else -1.0
	_check(foe._cur_pivot_pitch * direction > 1.38 and foe.hit_joint(Head).y < foe.rig_height * 0.31
		and foe._bone_local_xform("Hips").origin.y < 0.17 * foe.rig_height, "Did not settle")
	if view.size == Screens[1]:
		for id in signatures:
			var gap := 0.0
			for k in sample.size():
				gap = maxf(gap, sample[k].distance_to(signatures[id][k]))
			closest = minf(closest, gap)
			_check(gap > 0.045, "Same solved ending", id)
		signatures[subject] = sample

func _attack_paths() -> void:
	var entry := true
	for chain in combat.enemy.chains:
		for m: Dictionary in EBEnemyCatalog.stage_chain(chain, 2, entry):
			foe.play_pose("idle")
			foe.advance_pose(0.4)
			var travel := AABB(foe._model_pivot.position, Vector3.ZERO)
			foe.begin_windup(m)
			for span: float in [m.windup, m.active]:
				var left := span
				while left > 0.000001:
					var step := minf(left, dt)
					foe.advance_pose(step)
					travel = travel.expand(foe._model_pivot.position)
					left -= step
				if foe._pose in ["windup", "stepback"]:
					foe.begin_strike(m)
					foe.aim_attack(EBEnemyCatalog.Motion.attack_zone(m))
			strokes += 1
			min_travel = min_travel.min(travel.size)
			_check(travel.size.x > 0.035 and travel.size.y > 0.045 and travel.size.z > 0.10,
				"Flat attack", [Kind.keys()[m.kind], m.dir, travel.size])
		entry = false
	hero.opening_kind = EBTypes.BreakKind.NONE
	hero.play_pose("idle")
	hero.advance_pose(0.3)
	var guard := AABB(hero._model_pivot.position, Vector3.ZERO)
	var rear := AABB(hero._bone_local_xform("RightFoot").origin, Vector3.ZERO)
	for i in ceili(1.35 / dt):
		hero.advance_pose(dt)
		guard = guard.expand(hero._model_pivot.position)
		rear = rear.expand(hero._bone_local_xform("RightFoot").origin)
	_check(guard.size.z > 0.10, "Stationary player guard", guard.size.z)
	_check(rear.size.length() < 0.01, "Guard slides on its supporting foot", rear.size)
	foe.play_pose("idle")
	foe.advance_pose(0.4)
	hero.begin_cut(D.RIGHT, EBTypes.ComboKind.NONE)
	hero.aim_counter(foe.spell_target())
	var lift := 0.0
	var front := hero._bone_local_xform("LeftFoot").origin
	var distance := 0.0
	for i in ceili(hero._pose_duration / dt):
		hero.advance_pose(dt)
		var step := hero._bone_local_xform("LeftFoot").origin - front
		distance = maxf(distance, step.z)
		lift = maxf(lift, step.y)
	_check(distance > 0.19 and lift > 0.03, "No leading attack step", Vector2(distance, lift))
