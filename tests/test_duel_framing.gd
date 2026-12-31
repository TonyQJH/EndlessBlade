extends SceneTree

## Deterministic projection checks, not a combat bot. The headless root can
## be square even with --resolution: give the camera a real sized viewport.
const Main := preload("res://src/main.gd")
const ScratchSaves := preload("res://tests/render_m35.gd").ScratchSaves
const Sample := preload("res://tests/test_equipment_fit.gd")
const Kind := EBTypes.AttackKind
const SCREENS := [Vector2i(1200, 900), Vector2i(1600, 900), Vector2i(1950, 900)]
const WEAPONS := ["wpn_oathborn", "wpn_broad_mace", "wpn_winged_lance", "wpn_poison_scythe"]

var view := SubViewport.new()
var game := Main.new()
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	view.size = SCREENS[0]
	view.world_3d = World3D.new()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	game.save_manager = ScratchSaves.new()
	game._settings.muted = true
	view.add_child(game)
	game.set_physics_process(false)
	game.castle.open_gate("gate_throne_inner", true)
	game.castle.sync_locks()
	await physics_frame
	await process_frame
	var encounters := 0
	for it in game.castle.interactables:
		if it.kind != EBInteractable.Kind.ENEMY:
			continue
		encounters += 1
		var approach := Vector3.LEFT if it.interact_id.begins_with("enc_balcony") else Vector3.BACK
		for weapon in WEAPONS:
			var gear := EBItemCatalog.starter_loadout()
			gear[EBTypes.EquipSlot.WEAPON] = weapon
			game.player_rig.apply_player_loadout(gear)
			game.player.global_position = it.global_position + approach * 2.65
			game._begin_duel(it)
			if not game._in_combat:
				push_error("Failed to stage " + it.interact_id)
				failed += 1
				continue
			var blocked := _check_approaches(approach)
			for screen in SCREENS:
				view.size = screen
				var errors := blocked.duplicate()
				_check_tells(errors)
				_check_counters(errors)
				checks += 1
				if not errors.is_empty():
					failed += 1
					push_error("%s / %s / %s: %s" % [it.interact_id, weapon, screen, errors])
			game._end_combat_to_explore()
	view.free()
	print("Duel framing: %d encounters × %d grips × %d screens = %d checks, %d failed" % [
		encounters, WEAPONS.size(), SCREENS.size(), checks, failed])
	quit(0 if failed == 0 and encounters == 10 else 1)

func _check_approaches(approach: Vector3) -> Array[String]:
	var issues: Array[String] = []
	var director := game.cam_director
	var rig := game._active_enemy_rig
	var enemy := game.combat.enemy
	var center := rig.global_position
	# Probe all eight approach sectors, including the far side of the
	# parapets. End on the normal approach for the subsequent motion checks.
	for i in range(7, -1, -1):
		var start := center + approach.rotated(Vector3.UP, PI * 0.25 * i) * 2.65
		var spot := director.duel_position(start, center, rig.rig_height, rig.duel_spacing, enemy)
		director.enter_duel(spot, center, rig.rig_height, rig._weapon_length, enemy)
		director._process(1.0)
		if game.castle.room_at(spot).is_empty() or director.camera.global_position.distance_to(director._duel_cam_pos) > 0.05:
			issues.append("no clear floor/camera at approach %d°" % (i * 45))
	return issues

func _check_tells(errors: Array[String]) -> void:
	var director := game.cam_director
	var camera := director.camera
	var enemy := game.combat.enemy
	var rig := game._active_enemy_rig
	director.break_focus = false
	for stage in [1, 2, 3]:
		director.duel_stage = stage
		director.set_duel_zoomed(stage == 2 and enemy.get("has_three_phases", false))
		director._process(1.0)
		var speed: float = [1.0, 0.92, 0.85][stage - 1]
		for chain in enemy.chains:
			for move in chain:
				rig.play_pose("idle")
				Sample._advance(rig, 0.3)
				rig.incoming_kind = move.kind
				var load_time := maxf(0.28, move.windup * speed)
				rig.play_pose("stepback" if move.kind == Kind.STEPBACK_CHARGE else "windup", load_time, move.dir, Color.WHITE)
				Sample._advance(rig, load_time)
				# Check the physical tell on a limb, shield or blade, not
				# the far tip alone: an overhead weapon can leave the frame.
				var signal_pos := rig._telegraph_light.global_position
				var pos := camera.unproject_position(signal_pos) / Vector2(view.size)
				var blade: bool = move.kind in [Kind.SLASH, Kind.THRUST, Kind.TITAN_SMASH]
				if not camera.is_position_in_frustum(signal_pos) or not Rect2(0.04, 0.09, 0.92, 0.83).has_point(pos) \
						or not rig._telegraph_light.visible or rig._lit != blade:
					errors.append("stage %d tell %s/%d at %s" % [stage, EBSkinnedRig.ATTACK_POSES[move.kind], move.dir, pos])
				if move.kind != Kind.SLASH:
					continue
				var start := camera.unproject_position(rig.blade_tip.global_position)
				Sample._impact(rig, "swing", move.active, move.dir)
				var path := camera.unproject_position(rig.blade_tip.global_position) - start
				if path.dot(Vector2.from_angle(move.angle)) <= 0 or not EBGestureDetector.is_parry_aligned(path.angle(), move.angle):
					errors.append("stage %d slash %d projects to %.1f°" % [stage, move.dir, rad_to_deg(path.angle())])

func _check_counters(errors: Array[String]) -> void:
	var player := game.player_rig
	var director := game.cam_director
	director.break_focus = true
	director._process(1.0)
	for dir in range(EBTypes.Dir8.RIGHT, EBTypes.Dir8.UP_RIGHT + 1):
		player.play_pose("idle")
		Sample._advance(player, 0.30)
		player.play_pose("swing", 0.28, dir)
		Sample._advance(player, 0.28 * 0.24)
		var start := director.camera.unproject_position(player.blade_tip.global_position)
		Sample._advance(player, 0.28 * 0.50)
		var path := director.camera.unproject_position(player.blade_tip.global_position) - start
		if EBTypes.angle_to_dir8(path.angle()) != dir or path.length() < view.size.y * 0.18:
			errors.append("counter %d projects to %s" % [dir, path])
