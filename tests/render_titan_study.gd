extends SceneTree

## A fixed, slightly elevated witness camera outside the duel. It must
## see the rear heel, the whole striking head and the unarmed hand, even
## when the playable camera deliberately crops the floor or the point.
## godot --disable-render-loop --audio-driver Dummy --fixed-fps 60 \
##   --script res://tests/render_titan_study.gd -- /tmp/titans [side] [ids ...]
const D := EBTypes.Dir8
const K := EBTypes.AttackKind
const F := EBTypes.EnemyArchetype
const Motion := EBEnemyCatalog.Motion
const SIZE := Vector2i(366, 338)
const FILM := [0.0, 0.33, 0.68, 1.0, 1.44, 1.77, 2.0, 2.62, 3.65, 4.66]
const ACTIONS := ["forehand", "reverse", "drop", "fist", "rush", "shield"]
var room := SubViewport.new()
var eye := Camera3D.new()
var hero := EBSkinnedRig.new()
var target := ""
var side := false
var outputs := {}
var row := 0
var dt := 1.0 / 60.0

func _initialize() -> void:
	_run.call_deferred()

func _light(angle: Vector3, power: float, tint: Color) -> void:
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = angle
	lamp.light_color = tint
	lamp.light_energy = power
	lamp.shadow_enabled = power > 1.4
	room.add_child(lamp)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path() or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		quit(1)
		return
	target = args[0]
	args.remove_at(0)
	if "side" in args:
		side = true
		args.remove_at(args.find("side"))
	room.size = SIZE * 2
	room.world_3d = World3D.new()
	room.msaa_3d = Viewport.MSAA_2X
	room.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(room)
	room.add_child(eye)
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("445361")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d8e2ef")
	env.ambient_light_energy = 0.82
	eye.environment = env
	_light(Vector3(-47, -32, 0), 1.72, Color("#ffe9d9"))
	_light(Vector3(-23, 133, 0), 1.3, Color("#acdffe"))
	_light(Vector3(-5, 57, 0), 0.72, Color("#eff9ff"))
	var ground := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(50, 50)
	ground.mesh = mesh
	ground.material_override = EBMaterialsLib.stone_floor()
	room.add_child(ground)
	if not RenderingServer.render_loop_enabled:
		process_frame.connect(func(): RenderingServer.force_draw.call_deferred(false, dt))
	room.add_child(hero)
	hero.set_process(false)
	hero.apply_player_loadout(EBItemCatalog.starter_loadout())
	hero.rotation.y = PI
	await process_frame
	dt = root.get_process_delta_time()
	var cast := EBEnemyCatalog.all_standard_enemy_ids() + EBEnemyCatalog.all_boss_ids()
	for id in cast:
		if not args.is_empty() and id not in args:
			continue
		var enemy := EBEnemyCatalog.build_enemy(id)
		if enemy.archetype != F.GIANT_TITAN and id not in args:
			continue
		var rig := EBSkinnedRig.new()
		rig.apply_enemy_style(enemy)
		room.add_child(rig)
		rig.set_process(false)
		rig.duel_spacing = EBCameraDirector.measure_spacing(hero, rig)
		rig.duel_opponent_height = hero.rig_height
		hero.duel_spacing = rig.duel_spacing
		hero.duel_opponent_height = rig.rig_height
		hero.position.z = rig.duel_spacing
		var center := Vector3(0, rig.rig_height * 0.62, 0.60)
		eye.size = rig.rig_height * (1.54 if side else 1.66)
		eye.look_at_from_position(center + (Vector3(-7, 1.1, 1.0) if side else Vector3(-2.3, 0.95, 6.9)), center)
		var moves := {}
		for chain in enemy.chains:
			for move: Dictionary in chain:
				if move.kind == K.TITAN_SMASH or move.kind == K.SLASH:
					var key := "drop" if move.dir == D.DOWN else "forehand" if move.dir == D.RIGHT else "reverse"
					if not moves.has(key):
						moves[key] = move
					if move.blockable and not moves.has("shield"):
						moves.shield = move
				if move.kind == K.BASH:
					moves.fist = move
				if move.kind == K.STEPBACK_CHARGE:
					moves.rush = move
		if not moves.has("rush"):
			moves.rush = EBEnemyCatalog.stage_chain(enemy.chains.front(), 2, true).front()
		for key in ACTIONS:
			if moves.has(key):
				await _capture(id, key, rig, moves[key])
		row += 1
		rig.free()
	for key in outputs:
		var sheet: Image = outputs[key]
		sheet.crop(sheet.get_width(), row * SIZE.y)
		sheet.save_webp(target.path_join(key + ".webp"), true, 0.93)
	print("%d opponents, %d views" % [row, outputs.size()])
	room.free()
	quit()

func _capture(id: String, key: String, rig: EBSkinnedRig, move: Dictionary) -> void:
	var draw := float(move.windup)
	var at: float = move.active * EBCombatEngine.IMPACT_FRACTION
	var recovery := float(move.active) + float(move.recovery) - at
	var shield := key == "shield"
	hero.visible = side or shield
	hero.play_pose("block" if shield else "idle", 3.0)
	hero.advance_pose(0.48)
	rig.play_pose("idle")
	rig.guard_target = Vector3.INF
	rig.advance_pose(0.54)
	rig.begin_windup(move)
	if not outputs.has(key):
		outputs[key] = Image.create_empty(FILM.size() * SIZE.x, 10 * SIZE.y, false, Image.FORMAT_RGB8)
	var sheet: Image = outputs[key]
	var trace := PackedStringArray()
	for i in FILM.size():
		var beat: float = FILM[i]
		if i == 4:
			rig.begin_strike(move)
			rig.aim_attack(Motion.attack_zone(move))
			if shield:
				rig.guard_target = hero.shield_contact()
		var time := beat * draw if beat <= 1.0 else (beat - 1.0) * at if beat < 3.0 \
			else at + recovery * ((beat - 3.0) / 1.75)
		var left := time - rig._pose_time
		while left > 0.000001:
			rig.advance_pose(minf(dt, left))
			left -= dt
		if side and beat == 1.77 and not shield:
			hero.begin_evade(EBTypes.DodgeSide.RIGHT if move.dodge_safe == EBTypes.DodgeSide.RIGHT else EBTypes.DodgeSide.LEFT, 0.54, move)
			hero.advance_pose(0.19)
		await process_frame
		await RenderingServer.frame_post_draw
		var frame := room.get_texture().get_image()
		frame.convert(Image.FORMAT_RGB8)
		frame.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, SIZE), Vector2i(i * SIZE.x, row * SIZE.y))
		var tip := rig.blade_tip.global_position
		trace.append("%.2f/%.2f/%.2f" % [tip.x, tip.y, tip.z])
	print("%s %s  %s" % [id, key, "  ".join(trace)])
