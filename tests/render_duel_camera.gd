extends "res://tests/test_counter_rush.gd"

## Same touch inputs with and without action shots. Pose times, defense
## decisions, damage, music and hit stops come from the actual practice duel.
const TAKES := {
	"shield": ["iron_guard", 1, 1],
	"paired": ["assassin", 0, 2],
	"thrust": ["horned_guardian", 1, 0],
	"wall": ["iron_warden", 1, 1],
	"feint": ["inferno_paladin", 1, 2],
	"hammer": ["iron_golem", 0, 2],
	"charge": ["zero_mech", 1, 0],
	"crown": ["the_god_king", 0, 2],
}

func _frame() -> void:
	# Resizes and a renderer warm-up may submit more than one draw for a
	# process tick. A gesture, including the tap on the joint, fires once.
	await process_frame
	await RenderingServer.frame_post_draw

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless" or not args[0].is_absolute_path():
		push_error("Use a native 60 fps viewport and -- /absolute/output [wide]")
		quit(1)
		return
	output = args[0]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(1)
		return
	# With --disable-render-loop, draw after each simulation step even if
	# the native window is covered. MovieWriter otherwise repeats the last
	# visible image while the duel (and its input deadlines) keep advancing.
	if not RenderingServer.render_loop_enabled:
		process_frame.connect(func(): RenderingServer.force_draw.call_deferred(false, root.get_process_delta_time()))
		await process_frame
		await process_frame
	root.unresizable = true
	game = Main.new()
	game.save_manager = saves
	game._settings.cinematic_camera = not args.has("wide")
	root.add_child(game)
	await physics_frame
	_expect(game.cam_director.cinematic_camera == (not args.has("wide")), "Use the selected camera setting")
	var original := game.progression.to_dict()
	var menu := game.hud.armory_menu
	menu.open_menu(game.progression, game._settings, "codex", "iron_guard")
	await _frame()
	book = menu._codex
	_tap(book.practice)
	await _frame()
	_pick(Slot.ARMOR, "arm_iron")
	_pick(Slot.SHIELD, "shd_iron_guard")
	var selected := args.slice(1)
	if selected.has("wide"):
		selected.remove_at(selected.find("wide"))
	for key in TAKES:
		if not selected.is_empty() and not selected.has(key):
			continue
		scene = key
		marks.clear()
		var row: Array = TAKES[scene]
		book.select_enemy(row[0], true)
		book.setup_panel.level.value = 36
		book._select_stage(3 if scene == "crown" else 1)
		book._select_chain(row[1])
		_pick(Slot.WEAPON, "wpn_colossus_blade" if scene == "wall" else "wpn_steel_edge")
		for i in 3:
			await _frame()
		_tap(book.launch)
		_expect(game._in_combat and game.combat.enemy.id == row[0], scene + ": choose the real loadout")
		if not game._in_combat:
			break
		await _record(row[2])
		game._on_menu_toggled()
		game.hud.retreat_battle_pressed.emit()
		await _frame()
		_expect(not game._in_combat and not paused, scene + ": return to book")
	_expect(game.progression.to_dict() == original and saves.writes.is_empty(), "No real gear or save edits")
	game.sfx.muted = true
	game.free()
	await process_frame
	await process_frame
	print("Duel camera: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)

func _parry(angle: float) -> void:
	var p := root.get_visible_rect().get_center()
	var q := p + Vector2.from_angle(angle) * 171
	_touch(5, p, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 5
	drag.position = q
	drag.relative = q - p
	root.push_input(drag, true)
	_touch(5, q, false)

func _record(feature: int) -> void:
	var c := game.combat
	var hud := game.hud
	var shield := hud.get_shield_rect().get_center()
	var last := -1
	var raised := false
	var cuts := 0
	var landed := 0
	var next := 0.0
	var tail := 0.0
	var stop_at := 5 if scene in ["shield", "paired"] else 3
	var stab := scene in ["thrust", "charge"]
	for frame in 1440:
		await _frame()
		_mark("start")
		if not game._in_combat or game._in_execution:
			break
		if game.player_rig._pose == "ready" and game.player_rig._pose_time > 0.29:
			_mark("ready")
		if raised and c.move_resolved:
			_touch(2, shield, false)
			raised = false
		if c.phase == Phase.ENEMY_WINDUP:
			var i := c.chain_index
			var m := c.current_move
			var ratio := 1.0 - c.phase_timer / float(m.windup)
			_mark("wind%d" % i)
			if ratio >= 0.39:
				_mark("frame%d" % i)
			if i == feature:
				_mark("begin")
				var peak := 0.59 if scene == "hammer" else 0.36 if scene in ["feint", "paired", "crown"] else 0.42
				if ratio >= peak:
					_mark("detail")
				if c.phase_timer <= 0.135:
					_mark("read")
			if i != last and c.phase_timer <= 0.10:
				last = i
				if scene == "shield" and i == 0:
					continue # Deflect this attack in the active window.
				if (scene == "wall" and i != feature) or (scene == "crown" and i < feature):
					_touch(2, shield, true)
					raised = true
				else:
					_tap(hud._btn_dodge_r if m.dodge_safe == EBTypes.DodgeSide.RIGHT else hud._btn_dodge_l)
		if c.phase == Phase.ENEMY_ACTIVE:
			if scene == "shield" and c.chain_index == 0 and not c.move_resolved:
				if c.phase_timer <= float(c.current_move.active) * 0.69:
					_parry(c.current_move.angle)
			if c.move_resolved:
				_mark("passed%d" % c.chain_index)
				if c.chain_index == feature:
					_mark("meet")
		if game.player_rig._pose == "parry" and game._impact_frozen:
			_mark("parry")
		if game.player_rig._pose == "block_hit":
			_mark("guard")
		if stab and not c.stats.stabs and hud.stab_visible():
			_mark("mark")
			if c.battle_time - float(marks.mark) > 0.17:
				_tap(hud._btn_stab)
		if c.phase != Phase.BREAK_WINDOW:
			continue
		_mark("break")
		if stab and not c.stats.stabs:
			continue # A single charge offers its target *after* the break opens.
		if game._impact_frozen:
			if game.player_rig._pose == "exec_stab":
				_mark("stab")
			elif cuts > landed:
				landed += 1
				_mark("hit%d" % landed)
			continue
		if not marks.has("counter"):
			if c.battle_time - float(marks["break"]) < 0.125 or (stab and
					(not marks.has("stab") or c.battle_time - float(marks.stab) < 0.23)):
				continue
			_mark("counter")
		if cuts < stop_at and c.battle_time >= next:
			var index: int = [0, 1, 0][cuts] if stop_at == 3 else cuts
			_cut(index)
			next = c.battle_time + 0.19
			cuts += 1
		if landed == stop_at:
			tail += root.get_process_delta_time()
			if tail >= 0.46:
				_mark("end")
				break
	_expect(marks.has("detail") and marks.has("read") and marks.has("meet") and marks.has("end"),
		scene + ": feature, decision, impact and return")
	_expect(c.stats.stabs == int(stab) and c.stats.parries == int(scene == "shield")
		and c.stats.combos == 1 and c.stats.damage_taken == c.stats.elemental_taken,
		scene + ": every intended defense and counter lands")
	print("%s  %d dodges, %d blocks, %d parries, %d stabs, %d cuts, %d dealt" % [
		scene, c.stats.dodges, c.stats.blocks, c.stats.parries, c.stats.stabs, landed, c.stats.damage_dealt])
