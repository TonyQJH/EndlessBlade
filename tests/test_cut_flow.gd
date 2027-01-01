extends "res://tests/test_practice.gd"

## Compare the same gestures, loadout and opening before/after an animation
## change. In native mode the cues are drawn frames, not physics ticks.
const D := EBTypes.Dir8
const Link := EBSkinnedRig.PlayerPose.Link
const DOUBLE := [D.RIGHT, D.RIGHT, D.LEFT, D.LEFT]
const CASES := {
	"sword": ["iron_guard", "wpn_steel_edge", DOUBLE],
	"heavy": ["iron_guard", "wpn_colossus_blade", DOUBLE],
	"paired": ["assassin", "wpn_ember", [D.LEFT, D.RIGHT, D.LEFT]],
	"staff": ["horned_guardian", "wpn_winged_lance", [D.UP, D.DOWN, D.LEFT, D.RIGHT, D.DOWN]],
	"wall": ["iron_warden", "wpn_broad_mace", [D.DOWN_RIGHT, D.UP_LEFT, D.DOWN_RIGHT]],
	"giant": ["iron_golem", "wpn_poison_scythe", [D.UP, D.DOWN, D.UP]],
}

class RangeOfMotion:
	var yaw := Vector2(INF, -INF)
	var lean := Vector2(INF, -INF)
	var lateral := Vector2(INF, -INF)
	var depth := Vector2(INF, -INF)
	var tip := Vector2(INF, -INF)

	func _include(span: Vector2, n: float) -> Vector2:
		return Vector2(minf(span.x, n), maxf(span.y, n))

	func sample(actor: EBSkinnedRig, axis: Vector2) -> void:
		var a := actor._bone_local_xform("RightArm").origin
		var b := actor._bone_local_xform("LeftArm").origin
		var arm := b - a
		var spine := a.lerp(b, 0.5) - actor._bone_local_xform("Hips").origin
		var point := actor.to_local(actor.blade_tip.global_position)
		yaw = _include(yaw, atan2(-arm.z, arm.x))
		lean = _include(lean, atan2(spine.z, spine.y))
		lateral = _include(lateral, actor._model_pivot.position.x)
		depth = _include(depth, actor._model_pivot.position.y)
		tip = _include(tip, Vector2(point.x, point.y).dot(axis))

	func turn() -> float:
		return rad_to_deg(yaw.y - yaw.x)

	func report() -> String:
		return "%.1f° yaw, %.1f° lean, %.3f m side, %.3f m dip, %.3f m tip" % [
			turn(), rad_to_deg(lean.y - lean.x), lateral.y - lateral.x, depth.y - depth.x, tip.y - tip.x]

var capture := ""
var shot := ""
var frames := {}
var sword_turn := 0.0
var worst_aim := 0.0

func _frame() -> void:
	if capture:
		await RenderingServer.frame_post_draw
	else:
		await process_frame

func _mark(tag: String) -> void:
	if frames.has(tag):
		return
	frames[tag] = game.combat.battle_time
	if capture:
		var name := shot + "-" + tag
		print("%04d  %s" % [Engine.get_frames_drawn(), name])
		if root.get_texture().get_image().save_png(capture.path_join(name + ".png")) != OK:
			push_error("Unable to save " + name)
			failed += 1

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		capture = args[0]
		if DisplayServer.get_name() == "headless" or not capture.is_absolute_path() or DirAccess.make_dir_recursive_absolute(capture) != OK:
			push_error("Native capture needs an absolute output path")
			quit(1)
			return
		# Resizing between a guard press and its release moves the GUI
		# target and invalidates the movie's fixed-size contact samples.
		root.unresizable = true
	game = Main.new()
	game.save_manager = saves
	game._settings.muted = capture.is_empty()
	root.add_child(game)
	await physics_frame
	var profile := game.progression.to_dict()
	var menu := game.hud.armory_menu
	menu.open_menu(game.progression, game._settings, "codex", "iron_guard")
	await _frame()
	book = menu._codex
	_tap(book.practice)
	await _frame()
	_pick(Slot.ARMOR, "arm_iron")
	_pick(Slot.SHIELD, "shd_iron_guard")
	for key in CASES:
		var row: Array = CASES[key]
		shot = key
		frames.clear()
		book.select_enemy(row[0], true)
		book.setup_panel.level.value = 36
		book._select_stage(1)
		book._select_chain(0)
		_pick(Slot.WEAPON, row[1])
		for i in 3:
			await _frame()
		_tap(book.launch)
		_expect(game._in_combat and game.combat.enemy.id == row[0] and game.combat.enemy.level == 36
			and game.player_rig._weapon_key == EBItemCatalog.get_item(row[1]).mesh_key,
			key + ": practice entry and selected weapon")
		if not game._in_combat:
			break
		await _exchange(row[2])
		game._on_menu_toggled()
		game.hud.retreat_battle_pressed.emit()
		await _frame()
		_expect(not game._in_combat and not paused, key + ": exit to equipment selection")
	_expect(game.progression.to_dict() == profile and saves.writes.is_empty() and saves.deletes.is_empty(),
		"No trial gear or settlement in the campaign")
	game.sfx.muted = true
	game.free()
	await process_frame
	print("Held edge to target: %.1f mm maximum" % (worst_aim * 1000))
	print("Cut flow: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _slash(dir: int) -> void:
	var from := root.get_visible_rect().get_center()
	var drag := InputEventScreenDrag.new()
	drag.index = 4
	drag.relative = 180.0 * Vector2.from_angle(EBTypes.dir_to_angle(dir))
	drag.position = from + drag.relative
	_touch(4, from, true)
	root.push_input(drag, true)
	_touch(4, drag.position, false)

func _exchange(dirs: Array) -> void:
	var c := game.combat
	var hero := game.player_rig
	var foe := game._active_enemy_rig
	var shield := game.hud.get_shield_rect().get_center()
	var handled := -1
	var guarding := false
	var expected_blocks := 0
	var incoming_power := 0
	var strikes := 0
	var hits := 0
	var next := INF
	var enemy_path := RangeOfMotion.new()
	var player_path := RangeOfMotion.new()
	var direction := -Vector2.from_angle(EBTypes.dir_to_angle(dirs[0]))
	var chambers: Array[Vector3] = []
	for i in ceili((12.0 + c.arrival_left) / root.get_process_delta_time()):
		await _frame()
		if i == 0:
			_mark("start")
		if guarding and c.move_resolved:
			_touch(2, shield, false)
			guarding = false
		if c.phase == Phase.ENEMY_WINDUP:
			var index := c.chain_index
			var move := c.current_move
			_mark("open%d" % index)
			if c.phase_timer <= 0.55 * move.windup:
				_mark("draw%d" % index)
			if c.phase_timer <= 0.07:
				_mark("load%d" % index)
			if index != handled and c.phase_timer <= 0.115:
				handled = index
				if move.blockable and (index > 0 or not move.dodgeable):
					expected_blocks += 1
					incoming_power += EBCombatEngine.Elements.tell_power(c.enemy, move)
					_touch(2, shield, true)
					guarding = true
				else:
					_tap(game.hud._btn_dodge_r if move.dodge_safe == EBTypes.DodgeSide.RIGHT else game.hud._btn_dodge_l)
		if c.chain_index == 0 and c.phase in [Phase.ENEMY_WINDUP, Phase.ENEMY_ACTIVE, Phase.ENEMY_RECOVERY]:
			enemy_path.sample(foe, Vector2.RIGHT)
		if c.phase == Phase.ENEMY_ACTIVE and c.move_resolved:
			var key := "meet%d" % c.chain_index
			if not frames.has(key):
				_mark(key)
				var move := c.current_move
				_expect(foe._beat == move.beat and foe._left_lead == move.offhand
					and foe._pose == EBSkinnedRig.ATTACK_POSES[move.kind],
					shot + ": retain the attack beat and striking hand through " + key)
		if c.phase == Phase.ENEMY_RECOVERY:
			_mark("pass%d" % c.chain_index)
		if c.phase == Phase.BREAK_WINDOW and not frames.has("break"):
			_mark("break")
			next = c.battle_time + 0.18
		if strikes == 1:
			player_path.sample(hero, direction)
		if strikes > 0 and hero._pose in ["swing", "jump_finisher"]:
			var fraction := hero._pose_time / hero._pose_duration
			if fraction >= 0.17 and chambers.size() < strikes:
				_mark("coil%d" % strikes)
				chambers.append(hero.socket_weapon_r.position)
			if game._impact_frozen and hits < strikes:
				hits += 1
				_mark("hit%d" % hits)
				var expected := Vector2.from_angle(EBTypes.dir_to_angle(dirs[hits - 1]))
				var edge := hero.get_blade_world_segment()
				var target := hero.to_global(hero._counter_target)
				var gap := target.distance_to(Geometry3D.get_closest_point_to_segment(target, edge[0], edge[1]))
				worst_aim = maxf(worst_aim, gap)
				_expect(gap < 0.05 and hero.stroke_direction().dot(expected) > 0.999
					and is_equal_approx(hero._pose_time, hero.contact_delay(hits == dirs.size())),
					"%s hit %d: keep direction and meet the aimed point on time (%.1f mm)" % [shot, hits, gap * 1000])
			if fraction >= 0.62:
				_mark("sweep%d" % strikes)
		if hits == dirs.size() and c.battle_time >= frames["hit%d" % hits] + 0.46:
			_mark("end")
			break
		if c.phase == Phase.BREAK_WINDOW and not game._impact_frozen and c.battle_time >= next and strikes < dirs.size():
			_mark("cut%d" % (strikes + 1))
			_slash(dirs[strikes])
			var expected := Link.FIRST
			if strikes > 0:
				if dirs[strikes - 1] == dirs[strikes]:
					expected = Link.CIRCLE
				elif EBTypes.is_opposite(dirs[strikes - 1], dirs[strikes]):
					expected = Link.RETURN
				else:
					expected = Link.CHANGE
			_expect(hero._cut_link == expected, "%s cut %d: link from previous input even on a finisher" % [shot, strikes + 1])
			strikes += 1
			next = c.battle_time + 0.245
	# At 30 Hz the last frame can be a poison tick later. Compare the
	# full cost of the guarded hits, including unpaid damage at the cut.
	var pending := 0
	for dot in c.incoming_dots:
		pending += dot.remaining
	print("%s: enemy %s; player %s; %d/%d strikes, %d damage, %d blocks %d evades, lost %d (%d elemental, %d pending)" % [
		shot, enemy_path.report(), player_path.report(), hits, dirs.size(), c.stats.damage_dealt,
		c.stats.blocks, c.stats.dodges, c.stats.damage_taken, c.stats.elemental_taken, pending])
	_expect(frames.has("end") and c.stats.blocks == expected_blocks and c.stats.dodges > 0
		and c.stats.blocks + c.stats.dodges == handled + 1,
		shot + ": guard or dodge each strike, then earn a full window")
	_expect(c.stats.damage_taken == c.stats.elemental_taken
		and c.stats.elemental_taken + c.stats.elemental_blocked + pending == incoming_power,
		shot + ": only the announced elemental damage on guarded strikes")
	_expect(hits == dirs.size() and c.stats.combos == 1 and not c.stats.stabs and c.enemy_stage == 1,
		shot + ": one contact per swipe, one combo")
	# Guard against regressing to the old arm-only sweep. Measure the
	# solved models, not constants in either actor's animation targets.
	_expect(enemy_path.turn() > 75.0 and enemy_path.turn() < 180.0
		and enemy_path.lateral.y - enemy_path.lateral.x > 0.18
		and enemy_path.depth.y - enemy_path.depth.x > 0.16, shot + ": enemy winds up through hips and shoulders")
	var horizontal := absf(direction.x) > 0.90
	_expect(player_path.turn() > (88.0 if horizontal else 40.0) and player_path.turn() < 160.0
		and player_path.lateral.y - player_path.lateral.x > 0.08
		and player_path.tip.y - player_path.tip.x > (2.32 if horizontal else 1.65),
		shot + ": the first counter moves hips, shoulders and tip")
	if dirs == DOUBLE:
		_expect(chambers.size() == 4 and chambers[0].distance_to(chambers[1]) > 0.09,
			shot + ": two identical swipes draw from different positions")
		if shot == "sword":
			sword_turn = player_path.turn()
		else:
			_expect(player_path.turn() > sword_turn + 10.0, "The heavy cut turns farther on the same input")
