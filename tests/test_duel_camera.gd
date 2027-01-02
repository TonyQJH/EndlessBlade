extends SceneTree

## Exercise the moving lens, not just its endpoints. Combat outcome and
## input timing are verified separately in the live touch replays.
const Shots := EBCameraDirector.Shots
const Guard := preload("res://tests/test_guard_readability.gd")
const Phase := EBTypes.CombatPhase
const Slot := EBTypes.EquipSlot
const Kind := EBTypes.AttackKind
const Head := EBTypes.HitZone.HEAD
const Kit := [
	["wpn_steel_edge", "shd_iron_guard", "arm_iron"],
	["wpn_winged_lance", "shd_crusader", "arm_plate"],
	["wpn_broad_mace", "shd_wooden", "arm_leather"],
]

var view := SubViewport.new()
var director := EBCameraDirector.new()
var battle := EBCombatEngine.new()
var hero := EBSkinnedRig.new()
var foe := EBSkinnedRig.new()
var camera: Camera3D
var dt: float
var subject := ""
var checks := 0
var failed := 0
var shots := 0
var frames := 0
var clear_knees := 0
var knees := 0
var hammers := 0
var widest_step := 0.0
var biggest := {}
var counts := {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	view.world_3d = World3D.new()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	view.add_child(hero)
	view.add_child(foe)
	view.add_child(director)
	camera = director.camera
	hero.rotation.y = PI
	director.attach_player(hero)
	await physics_frame
	await process_frame
	dt = root.get_process_delta_time()
	var ids := EBEnemyCatalog.all_standard_enemy_ids() + EBEnemyCatalog.all_boss_ids()
	for id in ids:
		battle.enemy = EBEnemyCatalog.build_enemy(id)
		foe.apply_enemy_style(battle.enemy)
		for stage in [1, 2, 3]:
			_fit(stage)
			for size in Guard.Screens:
				view.size = size
				subject = "%s/%d/%d" % [id, stage, size.x]
				director.enter_duel(hero.position, foe.position, foe.rig_height, foe._weapon_length, battle.enemy)
				director.frame_fighters(battle, hero, foe)
				director.duel_stage = stage
				director.set_duel_zoomed(stage == 2 and battle.enemy.get("has_three_phases", false))
				for chain in battle.enemy.chains:
					battle.current_chain = EBEnemyCatalog.stage_chain(chain, stage, stage == 2)
					for i in battle.current_chain.size():
						var move: Dictionary = battle.current_chain[i]
						battle.chain_index = i
						_check_draw(move)
				if stage == 1 and size == Guard.Screens[1]:
					_check_reply()
		_expect(biggest.get(id, 0.0) > 1.20, "No clear close-up", biggest.get(id, 0.0))
	_check_interrupt()
	await _check_wall()
	view.free()
	print("Moving camera: %d opponents; %d draws; %d frames at %d Hz. Widest lens step: %.2f°, knees clear %d/%d, overhead lifts %d" % [
		ids.size(), shots, frames, roundi(1.0 / dt), widest_step, clear_knees, knees, hammers])
	print("Failures by category: ", counts)
	print("Duel camera: %d checks, %d failed" % [checks, failed])
	quit(0 if not failed else 1)

func _expect(ok: bool, reason: String, value: Variant = "") -> void:
	checks += 1
	if ok:
		return
	failed += 1
	counts[reason] = counts.get(reason, 0) + 1
	if counts[reason] <= 6:
		var name: String = Shots.Detail.keys()[director._shots.detail] if director._shots else "exit"
		push_error("%s %s %s: %s" % [subject, name, reason, value])

func _fit(stage: int) -> void:
	battle.enemy_stage = stage
	var gear: Array = Kit[stage - 1]
	hero.apply_player_loadout({Slot.WEAPON: gear[0], Slot.SHIELD: gear[1], Slot.ARMOR: gear[2]})
	hero.duel_spacing = EBCameraDirector.measure_spacing(hero, foe)
	foe.duel_spacing = hero.duel_spacing
	hero.duel_opponent_height = foe.rig_height
	foe.duel_opponent_height = hero.rig_height
	hero.position.z = hero.duel_spacing

func _screen(point: Vector3) -> Vector2:
	return camera.unproject_position(point) / Vector2(view.size)

func _check_draw(move: Dictionary) -> void:
	shots += 1
	battle.phase = Phase.NEUTRAL
	battle.move_resolved = false
	hero.incoming_kind = move.kind
	hero.incoming_draw = 0.0
	hero.play_pose("block" if battle.enemy_stage == 2 else "idle")
	foe.play_pose("idle")
	hero.advance_pose(0.32)
	foe.advance_pose(0.32)
	director._process(1.0)
	var wide := camera.global_transform
	var fov := camera.fov
	var eye := wide.origin
	var peak := 0.0
	var angle := fov
	var locked := true
	var hidden_face := Vector2.INF
	var hidden_cue := Vector2.INF
	var knee_checked := false
	var hammer_checked := false
	battle.current_move = move
	battle.phase = Phase.ENEMY_WINDUP
	battle.phase_timer = move.windup
	foe.begin_windup(move)
	while battle.phase_timer > 0.000001:
		var step := minf(dt, battle.phase_timer)
		battle.phase_timer -= step
		hero.incoming_draw = 1.0 - battle.phase_timer / move.windup
		hero.advance_pose(step)
		foe.advance_pose(step)
		director._process(step)
		frames += 1
		widest_step = maxf(widest_step, absf(angle - camera.fov))
		angle = camera.fov
		var weight := director._shots.emphasis
		if weight > 0.09:
			var head := _screen(foe.hit_joint(Head))
			var cue := _screen(foe._telegraph_light.global_position)
			if not Rect2(0.04, 0.10, 0.92, 0.80).has_point(head):
				hidden_face = head
			if not Rect2(0.035, 0.085, 0.93, 0.84).has_point(cue):
				hidden_cue = cue
		if weight > peak:
			peak = weight
			var face := foe.hit_joint(Head)
			var scale := (wide.origin.distance_to(face) * tan(deg_to_rad(fov * 0.5))) \
				/ (camera.global_position.distance_to(face) * tan(deg_to_rad(angle * 0.5)))
			biggest[battle.enemy.id] = maxf(biggest.get(battle.enemy.id, 0), scale)
		elif move.kind == Kind.KICK and not knee_checked and peak > 0.0:
			knee_checked = true
			knees += 1
			var knee := camera.unproject_position(foe.to_global(foe._bone_local_xform("LeftLeg").origin))
			var plate := Guard.shield_outline(hero, camera)
			var clear := not Geometry2D.is_point_in_polygon(knee, plate)
			_expect(clear, "Knee behind player shield", knee / Vector2(view.size))
			if clear:
				clear_knees += 1
		if move.kind == Kind.TITAN_SMASH and move.dir == EBTypes.Dir8.DOWN and not hammer_checked and hero.incoming_draw >= 0.58:
			# The face can be in the frustum yet entirely behind the free fist.
			hammer_checked = true
			hammers += 1
			var face := camera.unproject_position(foe.hit_joint(Head))
			var elbow := camera.unproject_position(foe.to_global(foe._bone_local_xform("LeftForeArm").origin))
			var hand := camera.unproject_position(foe.shield_contact(0.0))
			var gap := face.distance_to(Geometry2D.get_closest_point_to_segment(face, elbow, hand))
			_expect(gap > 0.09 * view.size.y, "Free arm across face", gap / view.size.y)
		if battle.phase_timer <= EBCombatEngine.PARRY_LEAD or battle.parry_open():
			locked = locked and camera.global_position.distance_to(eye) < 0.001 and absf(angle - fov) < 0.01 \
				and camera.global_basis.z.distance_to(wide.basis.z) < 0.0001
	var accent: bool = move.kind != Kind.SLASH or move.get("feint", false) or not move.dodgeable \
		or move.get("beat") == EBEnemyCatalog.Motion.Beat.FINISH or move.overreach != 0
	_expect((peak > 0.0) == accent, "Wrong framing accent")
	_expect(locked, "Lens moving in response window")
	_expect(not hidden_face.is_finite(), "Head outside composition", hidden_face)
	_expect(not hidden_cue.is_finite(), "Tell outside composition", hidden_cue)
	var mark := _screen(foe._telegraph_light.global_position)
	_expect(Rect2(0.04, 0.09, 0.92, 0.83).has_point(mark), "Tell at release", mark)
	var start := camera.unproject_position(foe.blade_tip.global_position)
	battle.phase = Phase.ENEMY_ACTIVE
	foe.begin_strike(move)
	foe.aim_attack(EBEnemyCatalog.Motion.attack_zone(move))
	var to_hit := foe._impact_time()
	while to_hit > 0.000001:
		var step := minf(dt, to_hit)
		foe.advance_pose(step)
		director._process(step)
		to_hit -= step
	_expect(director._shots.emphasis == 0.0 and camera.global_position.distance_to(eye) < 0.001, "Drift into impact")
	if move.kind == Kind.SLASH:
		var path := camera.unproject_position(foe.blade_tip.global_position) - start
		_expect(path.dot(Vector2.from_angle(move.angle)) > 0 and EBGestureDetector.is_parry_aligned(path.angle(), move.angle),
			"Slash no longer aligned", Vector2(rad_to_deg(move.angle), rad_to_deg(path.angle())))

func _check_reply() -> void:
	battle.phase = Phase.BREAK_WINDOW
	director.break_focus = true
	hero.incoming_draw = 0
	for action in ["super_cast", "cast", "reforge", "mend", "parry", "exec_stab", "guard_break"]:
		hero.play_pose("idle")
		foe.play_pose("idle")
		hero.advance_pose(0.3)
		foe.advance_pose(0.3)
		director._process(1.0)
		var from := camera.global_position
		if action == "exec_stab":
			hero.stab_at(foe.spell_target())
		else:
			hero.play_pose(action, 0.42)
		var shifted := false
		var in_view := true
		for i in ceili(hero._pose_duration / dt):
			hero.advance_pose(dt)
			director._process(dt)
			shifted = shifted or from.distance_to(camera.global_position) > 0.04
			in_view = in_view and camera.is_position_in_frustum(hero.hit_joint(Head)) \
				and camera.is_position_in_frustum(foe.spell_target())
		_expect(shifted and in_view, "Hero action " + action)
	director.break_focus = false

func _check_interrupt() -> void:
	# Cancel on the tightest frame. No lingering aim, focus or old move
	# may be reused by a new opening, restart or return to the castle.
	var move := EBEnemyCatalog.make_move(EBTypes.Dir8.DOWN, Kind.BASH, 0.7)
	battle.current_move = move
	battle.current_chain = [move]
	battle.chain_index = 0
	battle.phase = Phase.ENEMY_WINDUP
	battle.phase_timer = 0.43
	foe.begin_windup(move)
	foe.advance_pose(0.27)
	director._process(0.1)
	_expect(director._shots.emphasis > 0.72, "Interrupted shot never started")
	battle.phase = Phase.BREAK_WINDOW
	hero.play_pose("super_cast", 0.5)
	director._process(dt)
	_expect(director._shots.emphasis == 0.0 and director._shots.focus_depth == 0.0, "Super kept old focus")
	battle.phase = Phase.ENEMY_WINDUP
	director._process(0.1)
	director.cinematic_camera = false
	director._process(1.0)
	_expect(director._shots.emphasis == 0.0 and director.shake_enabled, "Independent action shot opt-out")
	director.return_to_explore()
	_expect(not director._shots, "Old opponent retained on exit")

func _check_wall() -> void:
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	wall.add_child(box)
	view.add_child(wall)
	wall.position = Vector3(2, 1, 0)
	await physics_frame
	var end := director._safe_travel(Vector3(0, 1, 0), Vector3(3, 1, 0))
	_expect(is_equal_approx(end.x, 1.5 - director._spring_arm.margin), "Lateral travel through a wall", end)
