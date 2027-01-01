extends "res://tests/test_practice.gd"

## The same viewport inputs in a headless regression and a native movie.
## No wounds, time scaling or phase changes are injected by the recorder.
const D := EBTypes.Dir8
const Zone := EBTypes.HitZone
const CUTS := [D.RIGHT, D.LEFT, D.UP, D.DOWN, D.RIGHT]
const JOINTS := ["Head", "Spine01", "RightArm", "Spine02", "Spine02"]
var output := ""
var scene := ""
var marks := {}

func _frame() -> void:
	if output:
		await RenderingServer.frame_post_draw
	else:
		await process_frame

func _mark(key: String) -> void:
	if marks.has(key):
		return
	marks[key] = game.combat.battle_time
	if output:
		var name := scene + "-" + key
		print("%04d  %s" % [Engine.get_frames_drawn(), name])
		_expect(root.get_texture().get_image().save_png(output.path_join(name + ".png")) == OK, name)

func _run() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		output = OS.get_cmdline_user_args()[0]
		if DisplayServer.get_name() == "headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK:
			push_error("Capture needs a native viewport and an absolute output directory")
			quit(1)
			return
		root.unresizable = true
	game = Main.new()
	game.save_manager = saves
	game._settings.muted = output.is_empty()
	root.add_child(game)
	await physics_frame
	var profile := game.progression.to_dict()
	var menu := game.hud.armory_menu
	if output:
		scene = "armory"
		menu.open_menu(game.progression, game._settings, "character")
		await _frame()
		# Keep the turntable still so rotation doesn't masquerade as breath.
		menu._char_preview._auto_spin = false
		for i in 270:
			await _frame()
			if i == 12:
				_mark("start")
		_mark("end")
		menu.closed.emit()
	menu.open_menu(game.progression, game._settings, "codex", "iron_guard")
	await _frame()
	book = menu._codex
	_tap(book.practice)
	await _frame()
	_pick(Slot.ARMOR, "arm_iron")
	_pick(Slot.SHIELD, "shd_iron_guard")
	_pick(Slot.WEAPON, "wpn_steel_edge")
	for pair in [["incoming", "iron_guard"], ["rush", "iron_guard"], ["paired", "assassin"], ["stone", "iron_golem"]]:
		scene = pair[0]
		marks.clear()
		book.select_enemy(pair[1], true)
		book.setup_panel.level.value = 36
		book._select_stage(1)
		book._select_chain(0)
		for i in 3:
			await _frame()
		_tap(book.launch)
		_expect(game._in_combat and game.combat.enemy.id == pair[1], scene + ": enter via codex")
		if not game._in_combat:
			break
		await _fight()
		game._on_menu_toggled()
		game.hud.retreat_battle_pressed.emit()
		await _frame()
		_expect(not game._in_combat and not paused, scene + ": leave through pause")
	_expect(game.progression.to_dict() == profile and saves.writes.is_empty(), "Practice leaves the campaign alone")
	game.sfx.muted = true
	game.free()
	await process_frame
	print("Counter rush: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _cut(index: int) -> void:
	var foe := game._active_enemy_rig
	var joint := foe.to_global(foe._bone_local_xform(JOINTS[index]).origin)
	var centre := game.cam_director.camera.unproject_position(joint)
	var half := 87.0 * Vector2.from_angle(EBTypes.dir_to_angle(CUTS[index]))
	var drag := InputEventScreenDrag.new()
	drag.index = 3
	drag.position = centre + half
	drag.relative = half * 2.0
	_touch(3, centre - half, true)
	root.push_input(drag, true)
	_touch(3, drag.position, false)

func _fight() -> void:
	var c := game.combat
	var defend := scene != "incoming"
	var handled := -1
	var slashes := 0
	var contacts := 0
	var since_break := 0.0
	var next := 0.34
	var tail := 0.0
	var dt := root.get_process_delta_time()
	var zones := []
	var gaps := []
	var face_gap := 0.0
	var foe := game._active_enemy_rig
	var checked := false
	var held := false
	for i in ceili((12.0 + c.arrival_left) / dt):
		await _frame()
		if not game._in_combat or game._in_execution:
			break
		_mark("start")
		if c.phase == Phase.ENEMY_WINDUP:
			_mark("tell%d" % c.chain_index)
			if c.phase_timer <= 0.54 * c.current_move.windup:
				_mark("load%d" % c.chain_index)
			if defend and c.chain_index != handled and c.phase_timer <= 0.105:
				handled = c.chain_index
				_tap(game.hud._btn_dodge_r if c.current_move.dodge_safe == EBTypes.DodgeSide.RIGHT else game.hud._btn_dodge_l)
		if c.phase == Phase.ENEMY_ACTIVE and c.move_resolved:
			_mark("meet%d" % c.chain_index)
		if c.phase == Phase.ENEMY_RECOVERY:
			_mark("exit%d" % c.chain_index)
		if not defend:
			if game._impact_frozen and not held:
				zones.append(game.player_rig.hit_zone)
				_expect(foe.strike_connected and game.vfx._flash.visible and game.hud.feedback._hurt > 0
					and is_equal_approx(foe._pose_time, foe._impact_time()), "Contact frame holds the incoming edge, light and body")
			held = game._impact_frozen
			if c.phase == Phase.NEUTRAL and c.stats.damage_taken:
				_mark("end")
				break
			continue
		if c.phase != Phase.BREAK_WINDOW:
			continue
		_mark("break")
		since_break += dt
		if not checked and since_break >= 0.26:
			checked = true
			_mark("open")
			_expect(c.rush_dodges == handled + 1 and c.stats.dodge_rushes == 1 and c.focus_rate() == 0.25
				and c.battle_time - marks["break"] < 0.08 and c.counter_seconds() > 2.4,
				scene + ": the enemy clock slows only after the last successful dodge")
			_expect(foe.cutscene_speed == 0.25 and game.player_rig.cutscene_speed == 1.0 and Engine.time_scale == 1.0
				and game.hud._counter_rail.visible and "连斩" in game.hud._e_stun_lbl.text,
				scene + ": the player can cut at full speed, even with an optional tap target")
		if game._impact_frozen and contacts < slashes:
			contacts += 1
			_mark("hit%d" % contacts)
			var edge := game.player_rig.get_blade_world_segment()
			var target := game.player_rig.to_global(game.player_rig._counter_target)
			var gap := target.distance_to(Geometry3D.get_closest_point_to_segment(target, edge[0], edge[1]))
			gaps.append(roundi(1000 * gap))
			zones.append(foe.hit_zone)
			_expect(foe._pose == "hit_react" and game.vfx._flash.visible and game.cam_director._contact_zoom > 1
				and gap < 0.05, scene + ": the edge, recoil, glint and impulse coincide on cut " + str(contacts))
			if contacts == 1:
				var hit: Dictionary = game.vfx._active_fx.back()
				face_gap = foe.hit_joint(Zone.HEAD).distance_to(hit.origin) / foe.rig_height
				_expect(hit.surface == ("stone" if scene == "stone" else "flesh") and
					game.vfx._spray.multimesh.visible_instance_count > 0, scene + ": the exposed surface owns the spray")
			if contacts == 1 and not game._settings.muted:
				_expect(game.sfx._duck_db < -3, "First impact clears the music without muting effects")
		if contacts == 1 and not game._impact_frozen:
			_mark("spray")
		if slashes < CUTS.size() and since_break >= next:
			_cut(slashes)
			slashes += 1
			next += 0.23
		if contacts == CUTS.size():
			tail += dt
			if tail > 0.57:
				_mark("end")
				break
	print("%s: %d evades, %d contacts, %d taken, %d dealt; zones %s, edge gaps (mm) %s, face %.1f%% of height" % [
		scene, c.stats.dodges, contacts, c.stats.damage_taken, c.stats.damage_dealt, zones, gaps, face_gap * 100.0])
	_expect(marks.has("end"), scene + ": finish the recorded exchange")
	if defend:
		_expect(c.stats.damage_taken == 0 and c.stats.dodges == handled + 1 and handled >= 2,
			scene + ": evade all attacks including the finisher")
		_expect(contacts == 5 and c.stats.ultra_hits == 1 and not c.stats.stabs, scene + ": five cuts, no auto-stab")
		_expect(zones.size() == 5 and zones[0] == Zone.HEAD and zones[1] == Zone.RIBS and zones[2] == Zone.RIGHT_ARM and face_gap < 0.105,
			scene + ": the first three swipes meet the selected head, ribs and sword arm")
	else:
		_expect(c.stats.damage_taken > 0 and c.stats.dodges == 0 and marks.has("meet2"), "Take three unguarded blows")
		_expect(zones == [Zone.LEFT_ARM, Zone.RIGHT_ARM, Zone.HEAD], "Mirror the two shoulders behind the player, then hit the helm")
