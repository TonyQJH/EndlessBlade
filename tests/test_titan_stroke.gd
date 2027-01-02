extends SceneTree

## Measure the drawn weapon and the bones, not the path requested of IK.
## The same swing has three physically different exits and only one hit.
const D := EBTypes.Dir8
const K := EBTypes.AttackKind
const Motion := EBEnemyCatalog.Motion
const Gear := preload("res://tests/test_equipment_fit.gd")
var hero := EBSkinnedRig.new()
var foe := EBSkinnedRig.new()
var dt := 0.0
var checks := 0
var failed := 0
var label := ""
var min_floor := INF
var max_plate := 0.0
var max_bind := 0.0
var worst_roll := 0.0
var min_head := INF

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(label + ": " + message)

func _run() -> void:
	root.add_child(hero)
	root.add_child(foe)
	hero.set_process(false)
	foe.set_process(false)
	hero.rotation.y = PI
	hero.apply_player_loadout(EBItemCatalog.starter_loadout())
	await physics_frame
	await process_frame
	dt = root.get_process_delta_time()
	var forms := {}
	for id in EBEnemyCatalog.all_standard_enemy_ids() + EBEnemyCatalog.all_boss_ids():
		var enemy := EBEnemyCatalog.build_enemy(id)
		if enemy.archetype not in [EBTypes.EnemyArchetype.GIANT_TITAN, EBTypes.EnemyArchetype.HEAVY_SHIELD]:
			continue
		foe.apply_enemy_style(enemy)
		hero.duel_spacing = EBCameraDirector.measure_spacing(hero, foe)
		foe.duel_spacing = hero.duel_spacing
		hero.duel_opponent_height = foe.rig_height
		foe.duel_opponent_height = hero.rig_height
		hero.position.z = foe.duel_spacing
		label = id
		if enemy.archetype == EBTypes.EnemyArchetype.HEAVY_SHIELD:
			_carrier(enemy)
			continue
		forms[foe._titan.form] = true
		var moves := {}
		for chain in enemy.chains:
			for move: Dictionary in EBEnemyCatalog.stage_chain(chain, 3, true):
				moves[Vector2i(move.kind, move.dir)] = move
		_expect(moves.size() == 5, "Two swings, overhead, fist and charge")
		for move: Dictionary in moves.values():
			label = "%s %s %s" % [id, K.keys()[move.kind], D.keys()[move.dir]]
			if move.kind == K.TITAN_SMASH:
				_blade(move)
			else:
				_body(move)
	_expect(forms.size() == 7, "Seven different weight and grip profiles")
	print("Titan geometry at %d Hz: lowest tip %.3f m, dodge clearance %.3f m, guard %.1f mm, bind %.1f mm, peak hand step %.1f°" % [
		roundi(1 / dt), min_floor, min_head, 1000 * max_plate, 1000 * max_bind, worst_roll])
	hero.free()
	foe.free()
	print("Titan stroke: %d checks, %d failed" % [checks, failed])
	quit(int(failed > 0))

func _play(actor: EBSkinnedRig, duration: float) -> void:
	while duration > 0.000001:
		actor.advance_pose(minf(dt, duration))
		duration -= dt

func _load(move: Dictionary, early := 0.0) -> void:
	foe.guard_target = Vector3.INF
	foe.play_pose("idle")
	foe.advance_pose(0.45)
	foe.begin_windup(move)
	_play(foe, move.windup - early)

func _strike(move: Dictionary, plate := false) -> void:
	foe.begin_strike(move)
	foe.aim_attack(Motion.attack_zone(move))
	if plate:
		hero.play_pose("block")
		hero.advance_pose(0.40)
		foe.guard_target = hero.shield_contact()
	_play(foe, foe._impact_time())

func _distance(actor: EBSkinnedRig, point: Vector3) -> float:
	return point.distance_to(Geometry3D.get_closest_point_to_segment(point, Gear._bind_start(actor), Gear._bind_end(actor)))

func _blade(move: Dictionary) -> void:
	var down: bool = move.dir == D.DOWN
	var side := 1.0 if move.dir == D.RIGHT else -1.0
	_expect(move.parryable == (not down), "Only a lateral sweep can be turned")
	_load(move)
	var start := foe.blade_tip.position
	var raised := foe.blade_tip.global_position
	_strike(move)
	hero.play_pose("idle")
	hero.advance_pose(0.45)
	var side_input := EBTypes.DodgeSide.RIGHT if move.dir == D.RIGHT else EBTypes.DodgeSide.LEFT
	var age := 0.082 + foe._impact_time()
	var clear := foe._impact_time() * ((foe.SLAM_LANDING if down else 2.02) - 1.0)
	hero.begin_evade(side_input, EBCombatEngine.DODGE_WINDOW_BASE, move)
	_play(hero, age)
	hero.extend_dodge(age + clear + 0.14 - EBCombatEngine.DODGE_WINDOW_BASE)
	var at := foe.blade_tip.global_position
	var target := foe.to_global(foe._standing_target)
	var edge := foe.get_blade_world_segment()
	_expect(target.distance_to(Geometry3D.get_closest_point_to_segment(target, edge[0], edge[1])) < 0.05,
		"Cut missed its assigned shoulder/head at contact")
	var follow := foe._impact_time() * (foe.SLAM_LANDING - 1.0)
	var nearest := INF
	var travel := 0.0
	while travel < follow - 0.000001:
		var step := minf(dt, follow - travel)
		hero.advance_pose(step)
		foe.advance_pose(step)
		travel += step
		nearest = minf(nearest, _distance(foe, hero.hit_joint(EBTypes.HitZone.HEAD)))
	var exit := foe.blade_tip.global_position
	if down:
		_expect(raised.y > foe.rig_height and raised.y - at.y > 1.65 and exit.y > 0.0 and exit.y < 0.36,
			"Only the overhead miss should hit stone: %s -> %s -> %s" % [raised, at, exit])
	else:
		_expect((at.x - raised.x) * side > 1.22 and (exit.x - at.x) * side > 0.50 and exit.y > 0.76,
			"Sweep must cross and clear the standing line: %s -> %s -> %s" % [raised, at, exit])
	var floor_height := exit.y
	var remaining := foe._pose_duration - foe._pose_time
	while remaining > 0.000001:
		var step := minf(dt, remaining)
		foe.advance_pose(step)
		travel += step
		if travel <= clear + 0.08:
			hero.advance_pose(step)
			nearest = minf(nearest, _distance(foe, hero.hit_joint(EBTypes.HitZone.HEAD)))
		floor_height = minf(floor_height, foe.blade_tip.global_position.y)
		remaining -= step
	min_head = minf(min_head, nearest)
	_expect(nearest > 0.25, "The missed edge must clear the dodging head: %.3f" % nearest)
	min_floor = minf(min_floor, floor_height)
	_expect(floor_height > 0.0 and foe.blade_tip.position == start, "Penetration or moving socket: %.3f" % floor_height)
	_load(move)
	_strike(move)
	foe.bite(1.0)
	_play(foe, follow)
	_expect(foe.blade_tip.global_position.distance_to(at) < exit.distance_to(at) * 0.80, "Body hit did not arrest momentum")
	if move.blockable:
		_load(move)
		_strike(move, true)
		var gap := _distance(foe, foe.guard_target)
		max_plate = maxf(max_plate, gap)
		_play(foe, follow)
		var check := foe.blade_tip.global_position - foe.guard_target
		var checked := check.y > 0.0 and check.z < 0.0 if down else check.x * side < 0.15
		_expect(gap < 0.025 and checked, "Shield gap %.1f mm; recoil %s" % [gap * 1000, check])
	if not down:
		_parry(move, true)
		_parry(move, false)
		for weapon in ["wpn_broad_mace", "wpn_winged_lance", "wpn_poison_scythe"]:
			hero.apply_player_loadout({EBTypes.EquipSlot.WEAPON: weapon})
			_parry(move, false)
		hero.apply_player_loadout(EBItemCatalog.starter_loadout())

func _parry(move: Dictionary, early: bool) -> void:
	_load(move, 0.31 if early else 0.0)
	if not early:
		foe.begin_strike(move)
		foe.aim_attack(Motion.attack_zone(move))
		_play(foe, 0.88 * foe._impact_time())
	hero.play_pose("idle")
	hero.advance_pose(0.32)
	hero.play_pose("parry", 0.34, move.dir)
	foe.play_pose("deflected", 0.33, move.dir)
	var left := EBSkinnedRig.SWEEP_BIND
	var peak := 0.0
	while left > 0.00001:
		var frame := minf(dt, left)
		var before := foe.socket_weapon_r.quaternion
		foe.advance_pose(frame)
		hero.advance_pose(frame)
		peak = maxf(peak, rad_to_deg(foe.socket_weapon_r.quaternion.angle_to(before)))
		left -= frame
	worst_roll = maxf(worst_roll, peak)
	var point := hero.clash_contact()
	var gap := maxf(_distance(foe, point), _distance(hero, point))
	max_bind = maxf(max_bind, gap)
	_expect(gap < 0.025 and peak < minf(85.0, 12.0 + 2100 * dt),
		"%s %s parry %.1f / %.1f mm, peak %.1f°" % [
			hero._weapon_key, "early" if early else "late", 1000 * _distance(foe, point), 1000 * _distance(hero, point), peak])

func _body(move: Dictionary) -> void:
	_load(move)
	var foot := foe._bone_local_xform("RightFoot").origin
	var fist := foe.socket_shield_l.position
	_strike(move)
	var impact := foe.socket_shield_l.position
	_expect(not move.parryable and impact.distance_to(foe._standing_target) < 0.27 and impact.z > fist.z + 0.80,
		"Offhand must lead into the standing line: %s -> %s" % [fist, impact])
	if move.kind == K.STEPBACK_CHARGE:
		var planted := foe._bone_local_xform("RightFoot").origin
		_expect(foot.z < -0.75 and planted.z > foot.z + 1.40 and absf(planted.y - foot.y) < 0.035,
			"Rear foot must plant before and after the charge: %s -> %s" % [foot, planted])

func _carrier(enemy: Dictionary) -> void:
	for chain in enemy.chains:
		for move: Dictionary in EBEnemyCatalog.stage_chain(chain, 3, true):
			_load(move)
			var heel := foe._bone_local_xform("RightFoot").origin
			_strike(move)
			if move.kind == K.STEPBACK_CHARGE:
				var planted := foe._bone_local_xform("RightFoot").origin
				_expect(heel.z < -0.68 and planted.z - heel.z > 1.12 and absf(planted.y - heel.y) < 0.035,
					"Shielded rush must plant before impact: %s -> %s" % [heel, planted])
			var lowest := foe.blade_tip.global_position.y
			var left := foe._pose_duration - foe._pose_time
			while left > 0.00001:
				foe.advance_pose(minf(dt, left))
				left -= dt
				lowest = minf(lowest, foe.blade_tip.global_position.y)
			_expect(lowest > 0.0, "Weapon passed through stone after %s %s: %.3f" % [
				K.keys()[move.kind], D.keys()[move.dir], lowest])
