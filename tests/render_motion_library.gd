extends SceneTree

## Native GPU contact sheet from the same rig and pose entry points used
## in the field. No scene, saves or gameplay state. Pass an absolute image
## path after --, e.g. -- /private/tmp/eb-motion.png.
const Slot := EBTypes.EquipSlot
const SIZE := 256
const COLS := 7
# Enemy id, chain, move index. Sample the catalog including real handedness,
# load, school and timing, not a pose constructed only for this picture.
const ACTIONS := [
	["iron_guard", 0, 1],
	["assassin", 0, 0],
	["horned_guardian", 0, 1],
	["iron_warden", 0, 0],
	["player", 0, 0],
]

var view := SubViewport.new()
var camera := Camera3D.new()
var sheet := Image.create_empty(SIZE * COLS, SIZE * (2 + ACTIONS.size()), false, Image.FORMAT_RGB8)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty() or not args[0].is_absolute_path():
		printerr("Use a GPU viewport and an absolute output PNG path after --")
		quit(1)
		return
	view.world_3d = World3D.new()
	view.size = Vector2i(512, 512)
	view.msaa_3d = Viewport.MSAA_2X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("525b68")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c7d7ef")
	environment.ambient_light_energy = 0.86
	camera.environment = environment
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	view.add_child(camera)
	for euler: Vector3 in [Vector3(-39, -57, 0), Vector3(-35, 144, 0), Vector3(-15, 32, 0)]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = euler
		light.light_energy = 1.3 if euler.x < -30 else 0.58
		light.shadow_enabled = euler.x < -36
		view.add_child(light)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(128, 128)
	floor_mesh.mesh = plane
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("444851")
	stone.roughness = 1.0
	floor_mesh.material_override = stone
	view.add_child(floor_mesh)
	for row in 2 + ACTIONS.size():
		var rig := EBSkinnedRig.new()
		view.add_child(rig)
		rig.set_process(false)
		var hero: bool = row < 2 or ACTIONS[row - 2][0] == "player"
		var move: Dictionary
		if hero:
			rig.apply_player_loadout({Slot.ARMOR: "arm_iron", Slot.WEAPON: "wpn_steel_edge", Slot.SHIELD: "shd_iron_guard"})
		else:
			var action: Array = ACTIONS[row - 2]
			var enemy := EBEnemyCatalog.build_enemy(action[0])
			rig.apply_enemy_style(enemy)
			move = enemy.chains[action[1]][action[2]]
		if row < 2:
			var speed := 1.55 if row == 0 else 7.4
			rig.set_locomotion(speed / EBPlayerController.SPRINT_SPEED)
			_play(rig, 0.65)
			var cycle := rig._gait._travel / speed
			_play(rig, (1.0 - rig._gait.phase) * cycle)
			for i in COLS:
				await _take(rig, i, row)
				_play(rig, cycle / COLS)
		else:
			rig.duel_spacing = 2.05
			rig.duel_opponent_height = 1.89
			_play(rig, 0.54)
			if hero:
				rig.begin_cut(EBTypes.Dir8.RIGHT, EBTypes.ComboKind.NONE)
				rig.aim_counter(Vector3(0, 1.21, 1.97))
				var hit := rig.contact_delay(false)
				var times := [0.016, 0.038, hit * 0.70, hit, hit + 0.034, hit + 0.073, rig._pose_duration * 0.94]
				for i in times.size():
					_play(rig, times[i] - rig._pose_time)
					await _take(rig, i, row)
			else:
				rig.begin_windup(move)
				for i in 3:
					_play(rig, [0.14, 0.43, 1.0][i] * move.windup - rig._pose_time)
					await _take(rig, i, row)
				rig.begin_strike(move)
				rig.aim_attack(EBEnemyCatalog.Motion.attack_zone(move))
				var hit := rig._impact_time()
				for i in 4:
					_play(rig, [hit * 0.55, hit, hit + 0.082, hit + 0.24][i] - rig._pose_time)
					await _take(rig, i + 3, row)
		rig.free()
	var status := sheet.save_png(args[0])
	view.free()
	print("Two gait cycles and five attack arcs: ", args[0])
	quit(0 if status == OK else 1)

func _play(rig: EBSkinnedRig, seconds: float) -> void:
	while seconds > 0.000001:
		var step := minf(seconds, 1.0 / 60)
		rig.advance_pose(step)
		seconds -= step

func _take(rig: EBSkinnedRig, col: int, row: int) -> void:
	var gait := row < 2
	var pivot := Vector3(0, 0.53 * rig.rig_height, 0.21)
	var from := Vector3(-1.0, 0.09, 0.04) if gait else Vector3(-0.72, 0.27, 1.0)
	if rig._is_dual_wield:
		from.x = 0.80
	elif rig.archetype == EBTypes.EnemyArchetype.POLEARM:
		from = Vector3(-1.0, 0.22, 0.36)
		pivot.z += 0.32
	camera.size = rig.rig_height * (1.24 if gait else 1.49)
	camera.look_at_from_position(pivot + from * 4.7, pivot, Vector3.UP)
	await RenderingServer.frame_post_draw
	var tile := view.get_texture().get_image()
	tile.convert(Image.FORMAT_RGB8)
	tile.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	sheet.blit_rect(tile, Rect2i(0, 0, SIZE, SIZE), Vector2i(col, row) * SIZE)
