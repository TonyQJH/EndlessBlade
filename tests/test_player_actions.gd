extends "res://tests/test_duel_integration.gd"

## One uninterrupted practice fight. Run at 60 Hz headless, or pass
## -- /absolute/capture/path to a native renderer for the same touch inputs.
## No injected charge, damage, attacks, poses, breaks or HP thresholds.
const Phase := EBTypes.CombatPhase
const Dir := EBTypes.Dir8
const Chains := [
	[Dir.RIGHT, Dir.LEFT, Dir.RIGHT],
	[Dir.LEFT, Dir.LEFT, Dir.RIGHT, Dir.RIGHT],
	[Dir.LEFT, Dir.RIGHT, Dir.UP, Dir.DOWN, Dir.RIGHT],
]
var output := ""
var tick := 0
var seen := {}
var lifts: Array[float] = []
var shields: Array[Vector3] = []

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		output = args[0]
		if DisplayServer.get_name() == "headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK:
			push_error("Capture needs a native renderer and an absolute output directory")
			quit(1)
			return
	game = Main.new()
	game.save_manager = saves
	game._settings.muted = output.is_empty()
	root.add_child(game)
	await physics_frame
	var profile := game.progression.to_dict()
	var menu := game.hud.armory_menu
	menu.open_menu(game.progression, game._settings, "codex", "iron_guard")
	await process_frame
	var book := menu._codex
	_tap(book.practice)
	await process_frame
	# At level 16 the first third of this opponent's health can absorb
	# all three chains. Use the same final direction for a fair comparison.
	book.setup_panel.level.value = 16
	await process_frame
	_tap(book.launch)
	_expect(game._in_combat and game.combat.enemy.level == 16, "Enter through the practice controls")
	if game._in_combat:
		await _fight()
		game._end_combat_to_explore()
	_expect(profile == game.progression.to_dict() and saves.writes.is_empty(), "The demonstration never touches actual progress")
	game.sfx.muted = true
	game.free()
	await process_frame
	print("Player actions: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _snap(key: String) -> void:
	if seen.has(key):
		return
	seen[key] = tick
	if not output.is_empty():
		if root.get_texture().get_image().save_png(output.path_join(key + ".png")) != OK:
			push_error("Cannot capture " + key)
			failed += 1
		print("%04d  %s" % [tick, key])

func _stroke(dir: int) -> void:
	var start := root.get_visible_rect().get_center()
	_touch(4, start, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 4
	drag.relative = Vector2.from_angle(EBTypes.dir_to_angle(dir)) * 180
	drag.position = start + drag.relative
	root.push_input(drag, true)
	_touch(4, drag.position, false)

func _lower_ankle(hero: EBSkinnedRig) -> float:
	return minf(hero._bone_local_xform("LeftFoot").origin.y, hero._bone_local_xform("RightFoot").origin.y)

func _fight() -> void:
	var c := game.combat
	var hero := game.player_rig
	var hud := game.hud
	var landings: Array[int] = []
	hero.landed.connect(func(combo: int): landings.append(combo))
	var previous := -1
	var age := 0
	var pattern := -1
	var stroke := 0
	var next := 0
	var held := false
	var last_hit := -1
	var planted := -1.0
	var total := 0
	for frame in 1100:
		if output.is_empty():
			await process_frame
		else:
			await RenderingServer.frame_post_draw
		tick = frame
		if not game._in_combat or game._in_execution:
			break
		age += 1
		if previous != c.phase:
			previous = c.phase
			age = 0
			if c.phase == Phase.BREAK_WINDOW:
				pattern += 1
				stroke = 0
				next = tick + (24 if pattern == 2 else 14)
		if held and c.move_resolved:
			_touch(2, hud.get_shield_rect().get_center(), false)
			held = false
		if last_hit >= 0 and landings.size() == lifts.size():
			_snap("land-%d" % (landings.size() + 2))
		if lifts.size() == 3 and tick - last_hit >= 36:
			break
		if game._impact_frozen:
			if hero._pose == "jump_finisher" and lifts.size() == pattern:
				_snap("hit-%d" % (pattern + 3))
				last_hit = tick
				lifts.append(hero._cur_pivot_offset.y)
				shields.append(hero.socket_shield_l.position)
				var edge := hero.get_blade_world_segment()
				var zone := game._active_enemy_rig.hit_zone
				var joint := game._active_enemy_rig.hit_joint(zone)
				var anchor := hero.to_global(hero._counter_target)
				var gap := joint.distance_to(Geometry3D.get_closest_point_to_segment(joint, edge[0], edge[1]))
				var error := anchor.distance_to(Geometry3D.get_closest_point_to_segment(anchor, edge[0], edge[1]))
				print("Chain %d: shield %s, blade to %s %.3f m, edge to aim %.3f m" % [
					pattern + 3, shields.back(), EBTypes.HitZone.find_key(zone), gap, error])
				# The sword arm crosses this central swipe on the turn. Its
				# shoulder is narrower than the chest and has its own limit.
				var radius := 0.11 if zone == EBTypes.HitZone.RIGHT_ARM else 0.21
				_expect(zone in [EBTypes.HitZone.TORSO, EBTypes.HitZone.RIGHT_ARM]
					and gap < game._active_enemy_rig.rig_height * radius and error < 0.05,
					"Contact reaches the selected point on the torso or sword shoulder")
				_expect(planted > 0.0 and _lower_ankle(hero) > planted + 0.07, "Both feet clear the ground at impact")
				_expect(hero._pose_dir == Dir.RIGHT and hero._combo_kind == pattern + 1 and c.stats.combos == pattern + 1,
					"Travel, hit stop and the combat combo agree on the same final stroke")
				_expect(game.cam_director.camera.is_position_in_frustum(hero.spell_target()) and game.player_trail.emitting,
					"Hero and live ribbon remain in the frame at contact")
			continue
		match c.phase:
			Phase.NEUTRAL:
				if hero._pose == "ready" and age == 17:
					_snap("ready")
				if hero._pose == "idle" and pattern == -1:
					planted = _lower_ankle(hero)
				if pattern == 1 and age == 10:
					_expect(c.super_charge == 100.0, "Actual defense and seven counters charge the shield drive")
					var hp := c.enemy_hp
					_tap(hud._btn_super)
					_expect(c.break_kind == EBTypes.BreakKind.SUPER and c.enemy_hp == hp and not c.super_charge,
						"Shield drive stuns once and does not grant a free damage hit")
			Phase.ENEMY_WINDUP:
				if tick < next or c.phase_timer > 0.10:
					continue
				if c.chain_index == c.current_chain.size() - 1:
					_touch(2, hud.get_shield_rect().get_center(), true)
					held = true
				else:
					_tap(hud._btn_dodge_l if c.current_move.dodge_safe == EBTypes.DodgeSide.LEFT else hud._btn_dodge_r)
				next = tick + 12
			Phase.ENEMY_ACTIVE:
				if c.move_resolved:
					_snap("block" if held or hero._pose == "block_hit" else hero._pose)
			Phase.BREAK_WINDOW:
				if c.break_kind == EBTypes.BreakKind.SUPER and age == 9:
					_snap("burst")
					_expect(hero._pose == "super_cast" and hero._cur_pivot_offset.z > 0.25 and hero._cur_pivot_offset.y < 0.01
						and hero.shield_contact(0.0).distance_to(hero.burst_target()) < 0.05,
						"The shield reaches the burst from a planted step, not a floating spell pose")
				if pattern >= Chains.size() or tick < next or stroke >= Chains[pattern].size():
					continue
				_stroke(Chains[pattern][stroke])
				total += 1
				stroke += 1
				next = tick + 17
	_expect(total == 12 and c.stats.huge_hits == 1 and c.stats.mega_hits == 1 and c.stats.ultra_hits == 1,
		"Twelve real swipes yield one finisher of each type")
	_expect(c.stats.dodges == 4 and c.stats.blocks == 2 and c.stats.damage_taken == 0 and c.stats.supers_used == 1,
		"Two clean defenses earn the two counters and the super")
	_expect(c.stats.damage_dealt == 297 and c.enemy_stage == 1 and not c.stats.stabs and hero._pose == "idle",
		"Normal and finishing strikes each settle once; return to guard")
	_expect(landings == [EBTypes.ComboKind.HUGE, EBTypes.ComboKind.MEGA, EBTypes.ComboKind.ULTRA],
		"One landing per completed jump, never a second step during hit stop")
	_expect(absf(_lower_ankle(hero) - planted) < 0.01, "Normal stance height after the last landing")
	print("Contact lifts (m): ", lifts)
	_expect(lifts.size() == 3 and lifts[0] > 0.08 and lifts[1] > lifts[0] + 0.06 and lifts[2] > lifts[1] + 0.04,
		"Chasing hop, turning cut and knee drive have distinct silhouettes")
	_expect(shields.size() == 3 and shields[0].distance_to(shields[1]) > 0.25 and shields[1].distance_to(shields[2]) > 0.25,
		"Shield tucks, counterbalances and then rises even for the same final direction")
