extends SceneTree

## Native GPU inspection, no game scene, save data, debug hand replacements
## or special poses. Run with --resolution 640x640 --script res://tests/render_grips.gd
## Pass an optional output folder after -- (defaults to user://grip_audit).
const SUBJECTS := [
	"the_god_king", "iron_golem", "skeleton_knight", "horned_guardian",
	"iron_guard", "assassin", "feral_troll", "void_stalker",
	"hedge_knight", "sun_champion", "zero_mech", "player",
]
const VIEWS := ["body", "palm", "side", "guard", "windup", "swing"]
const TILE := 280
var camera: Camera3D
var stage: Node3D
var folder := "user://grip_audit"
var failed := false

func _initialize() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		folder = OS.get_cmdline_user_args()[0]
	if DisplayServer.get_name() == "headless":
		printerr("A GPU viewport is required.")
		quit(1)
		return
	call_deferred("_capture")

func _capture() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	stage = Node3D.new()
	root.add_child(stage)
	var world := WorldEnvironment.new()
	world.environment = EBMaterialsLib.build_dark_citadel_environment()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("242e3c")
	world.environment.fog_enabled = false
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("dae6ff")
	world.environment.ambient_light_energy = 0.52
	stage.add_child(world)
	for angle: Vector3 in [Vector3(-30, -42, 0), Vector3(-15, 125, 0), Vector3(20, 18, 0)]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = angle
		light.light_energy = 1.7 if angle.x < -20 else 0.78
		stage.add_child(light)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(camera)
	var sheet := Image.create_empty(TILE * VIEWS.size(), TILE * SUBJECTS.size(), false, Image.FORMAT_RGB8)
	for row in SUBJECTS.size():
		var id: String = SUBJECTS[row]
		var rig := EBSkinnedRig.new()
		if id == "player":
			rig.apply_player_loadout(EBItemCatalog.starter_loadout())
		else:
			rig.apply_enemy_style(EBEnemyCatalog.build_enemy(id))
		stage.add_child(rig)
		rig.set_process(false)
		for step in 12:
			rig._process(1.0/60.0)
		for col in VIEWS.size():
			var view: String = VIEWS[col]
			if view == "windup" or view == "swing":
				rig.play_pose(view, 0.5, EBTypes.Dir8.RIGHT)
				for step in (22 if view == "windup" else 9):
					rig._process(1.0/60.0)
			_frame(rig, view)
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			_save(img, id + "_" + view)
			_tile(sheet, img, col, row)
		rig.free()
	_save(sheet, "hands")
	await _weapons()
	await _shields()
	await _helmets()
	stage.queue_free()
	await process_frame
	await process_frame
	print("Inspection: ", ProjectSettings.globalize_path(folder), " (", SUBJECTS.size(), " x ", VIEWS.size(), " + ", EBAssetRegistry.WEAPONS.size(), " weapons)")
	quit(1 if failed else 0)

func _frame(rig: EBSkinnedRig, view: String) -> void:
	var hand := rig.socket_shield_l if view == "guard" else rig.socket_weapon_r
	var aim := hand.global_position
	var direction := hand.global_basis * Vector3(0.50, 0.18, 1.0)
	camera.size = rig._palm_width * 3.75
	if view == "body":
		aim = Vector3.UP * rig.rig_height * 0.66
		direction = Vector3(-0.32, 0.05, 1.0)
		camera.size = rig.rig_height * 1.64
	elif view == "side":
		direction = hand.global_basis * Vector3(-1.0, -0.05, 0.55)
	elif view == "guard":
		direction = hand.global_basis * Vector3(1.0, 0.25, -0.85)
		camera.size = rig._palm_width * 4.2
	elif view == "windup" or view == "swing":
		direction = Vector3(-0.66, 0.2, 1.0)
		camera.size = rig._palm_width * 6.0
	# Keep all equipment visible, including any intervening shield or arm.
	var dist := camera.size * 1.2
	camera.look_at_from_position(aim + direction.normalized() * dist, aim, Vector3.UP if view == "body" else hand.global_basis.y)

func _weapons() -> void:
	var cols := 7
	var sheet := Image.create_empty(TILE * cols, TILE * ceili(EBAssetRegistry.WEAPONS.size()/float(cols)), false, Image.FORMAT_RGB8)
	var row := 0
	var rig := EBSkinnedRig.new()
	rig.apply_player_loadout(EBItemCatalog.starter_loadout())
	stage.add_child(rig)
	rig.set_process(false)
	for key: String in EBAssetRegistry.WEAPONS:
		rig._mount_weapon(key)
		var inst := rig._weapon_holder_r.get_child(0) as Node3D
		var pommel: Vector3 = inst.global_transform * EBAssetRegistry.WEAPONS[key].pommel
		camera.size = maxf(rig._weapon_length * 1.22, 1.26)
		var aim := pommel.lerp(rig.blade_tip.global_position, 0.5)
		aim.x *= 0.56
		camera.look_at_from_position(aim + Vector3(0, 0, 5), aim)
		await RenderingServer.frame_post_draw
		_tile(sheet, root.get_texture().get_image(), row % cols, row / cols)
		row += 1
	_save(sheet, "weapons")
	rig.free()

func _shields() -> void:
	# Same shield at both ends of the palm-width range. Inspect the face as
	# well as the fist: a well-centred handle can still poke through the plate.
	var sheet := Image.create_empty(TILE * EBAssetRegistry.SHIELDS.size(), TILE * 4, false, Image.FORMAT_RGB8)
	for row in 2:
		var rig := EBSkinnedRig.new()
		if row == 0:
			rig.apply_player_loadout(EBItemCatalog.starter_loadout())
		else:
			rig.apply_enemy_style(EBEnemyCatalog.build_enemy("iron_warden"))
		stage.add_child(rig)
		rig.set_process(false)
		for step in 12:
			rig._process(1.0/60.0)
		var col := 0
		for key: String in EBAssetRegistry.SHIELDS:
			rig._mount_shield(key, Color.WHITE)
			var hand := rig.socket_shield_l
			var outward := hand.global_basis.z
			var aim := hand.global_position + outward * rig._palm_width
			camera.size = rig.rig_height * float(EBAssetRegistry.SHIELDS[key].ratio) * 1.12
			camera.look_at_from_position(aim + outward * camera.size, aim, hand.global_basis.y)
			await RenderingServer.frame_post_draw
			_tile(sheet, root.get_texture().get_image(), col, row * 2)
			_frame(rig, "guard")
			await RenderingServer.frame_post_draw
			_tile(sheet, root.get_texture().get_image(), col, row * 2 + 1)
			col += 1
		rig.free()
	_save(sheet, "shields")

func _helmets() -> void:
	# One row for each distinct wearable body; front and rear for each helmet.
	var bodies := {}
	for item in EBItemCatalog.items_by_slot(EBTypes.EquipSlot.ARMOR):
		bodies[item.mesh_key] = item.id
	var helmets := {}
	for item in EBItemCatalog.items_by_slot(EBTypes.EquipSlot.HELM):
		helmets[item.mesh_key] = item.id
	var sheet := Image.create_empty(TILE * 2 * helmets.size(), TILE * bodies.size(), false, Image.FORMAT_RGB8)
	var rig := EBSkinnedRig.new()
	stage.add_child(rig)
	rig.set_process(false)
	camera.size = 0.71
	var row := 0
	for armor: String in bodies.values():
		var col := 0
		for helmet: String in helmets.values():
			rig.apply_player_loadout({EBTypes.EquipSlot.ARMOR: armor, EBTypes.EquipSlot.HELM: helmet})
			for frame in 10:
				rig._process(1.0 / 60.0)
			var aim := rig.socket_helmet.global_position + Vector3.UP * 0.06
			for side in [1, -1]:
				camera.look_at_from_position(aim + Vector3(0.54, 0.16, side), aim)
				await RenderingServer.frame_post_draw
				_tile(sheet, root.get_texture().get_image(), col, row)
				col += 1
		row += 1
	_save(sheet, "helmets")
	rig.free()

func _tile(sheet: Image, img: Image, x: int, y: int) -> void:
	img.convert(Image.FORMAT_RGB8)
	img.resize(TILE, TILE, Image.INTERPOLATE_LANCZOS)
	sheet.blit_rect(img, Rect2i(0, 0, TILE, TILE), Vector2i(x, y) * TILE)

func _save(img: Image, key: String) -> void:
	if img.save_png(folder.path_join(key + ".png")) != OK:
		printerr("Unable to write ", key)
		failed = true
