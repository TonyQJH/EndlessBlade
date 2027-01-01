extends SceneTree

## A projection budget, not a substitute for recognising an attack by eye.
## Sample actual shield vertices, not the much smaller grip or a HUD icon.
const Sample := preload("res://tests/test_equipment_fit.gd")
const Slot := EBTypes.EquipSlot
const Forms := EBEnemyCatalog.Motion.FORMS
const Screens := [Vector2i(1200, 900), Vector2i(1600, 900), Vector2i(1950, 900)]
const Kits := [
	["wpn_oathborn", "shd_wooden", "arm_leather"],
	["wpn_colossus_blade", "shd_crusader", "arm_iron"],
	["wpn_winged_lance", "shd_frost_ward", "arm_plate"],
]

var view := SubViewport.new()
var director := EBCameraDirector.new()
var hero := EBSkinnedRig.new()
var foe := EBSkinnedRig.new()
var checks := 0
var failed := 0
var crowded := 0
var total := 0
var blocked := 0
var worst_contact := 0.0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	view.world_3d = World3D.new()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	view.add_child(director)
	view.add_child(hero)
	view.add_child(foe)
	hero.rotation.y = PI
	director.attach_player(hero)
	await physics_frame
	# The low dual-blade finish can disappear completely behind an iron
	# round shield even when its projected angle is correctly parryable.
	for id in Forms.keys() + ["assassin"]:
		var enemy := EBEnemyCatalog.build_enemy(id)
		foe.apply_enemy_style(enemy)
		var before := crowded
		var kits := Kits.duplicate()
		if id == "assassin":
			kits.append(["wpn_ember", "shd_iron_guard", "arm_iron"])
		for kit in kits:
			hero.apply_player_loadout({Slot.WEAPON: kit[0], Slot.SHIELD: kit[1], Slot.ARMOR: kit[2]})
			var gap := EBCameraDirector.measure_spacing(hero, foe)
			hero.duel_spacing = gap
			foe.duel_spacing = gap
			hero.duel_opponent_height = foe.rig_height
			foe.duel_opponent_height = hero.rig_height
			hero.position.z = gap
			hero.play_pose("block")
			Sample._advance(hero, 0.45)
			for screen in Screens:
				view.size = screen
				director.enter_duel(hero.position, foe.position, foe.rig_height, foe._weapon_length, enemy)
				for stage in [1, 2, 3]:
					director.duel_stage = stage
					director._process(1.0)
					var outline := shield_outline(hero, director.camera)
					_expect(outline.size() > 4, "Projected outline must come from the equipped shield")
					for chain in enemy.chains:
						for m: Dictionary in EBEnemyCatalog.stage_chain(chain, stage):
							if m.kind == EBTypes.AttackKind.SLASH:
								_probe("%s %s %s stage %d dir %d" % [id, kit[1], screen, stage, m.dir], m, outline)
		print(id, ": ", crowded - before, " crowded tells")
	_check_shield_recoil()
	_check_stroke_exits()
	_expect(total == 720, "540 school and 180 paired-knife tells over all three stages and displays")
	print("Guard visibility: ", crowded, "/", total, " crowded, ", blocked,
		" shield intersections. Peak shield miss: %.2f mm" % (worst_contact * 1000))
	view.free()
	print("Guard readability: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		if failed <= 10:
			push_error(message)

func _check_shield_recoil() -> void:
	var travel: Array[float] = []
	for plate in ["shd_copper_buckler", "shd_crusader"]:
		hero.apply_player_loadout({Slot.ARMOR: "arm_iron", Slot.SHIELD: plate})
		for dir in [EBTypes.Dir8.RIGHT, EBTypes.Dir8.LEFT, EBTypes.Dir8.DOWN]:
			hero.play_pose("block")
			Sample._advance(hero, 0.45)
			var depth := hero._cur_pivot_offset.z
			var crouch := hero._cur_hips_offset.y
			hero.receive_blow(dir, 0.84, true)
			Sample._advance(hero, 0.09)
			if dir == EBTypes.Dir8.DOWN:
				_expect(hero._cur_hips_offset.y < crouch - 0.05, plate + ": bend the knees under an overhead blow")
			else:
				var side := 1.0 if dir == EBTypes.Dir8.RIGHT else -1.0
				_expect(hero._cur_pivot_offset.x * side < -0.025, plate + ": the rear foot catches the incoming side")
			if dir == EBTypes.Dir8.RIGHT:
				travel.append(depth - hero._cur_pivot_offset.z)
	_expect(travel[0] > travel[1] + 0.025 and travel[1] > 0.08, "Same impact moves the buckler farther than the tower shield")

func _check_stroke_exits() -> void:
	# Same windup, same sample time. Project the actual tip along the
	# attack axis so both horizontal directions and a chop can be compared.
	var enemy := EBEnemyCatalog.build_enemy("iron_guard")
	foe.apply_enemy_style(enemy)
	hero.apply_player_loadout({Slot.WEAPON: "wpn_steel_edge", Slot.SHIELD: "shd_iron_guard", Slot.ARMOR: "arm_iron"})
	hero.duel_spacing = EBCameraDirector.measure_spacing(hero, foe)
	foe.duel_spacing = hero.duel_spacing
	hero.duel_opponent_height = foe.rig_height
	foe.duel_opponent_height = hero.rig_height
	hero.position.z = hero.duel_spacing
	hero.play_pose("block")
	Sample._advance(hero, 0.45)
	for move: Dictionary in enemy.chains[0]:
		var travel := {}
		for result in ["miss", "body", "guard"]:
			foe.play_pose("idle")
			Sample._advance(foe, 0.4)
			foe.begin_windup(move)
			Sample._advance(foe, move.windup)
			foe.begin_strike(move)
			if result == "guard":
				foe.guard_target = hero.shield_contact()
			var impact := foe._impact_time()
			Sample._advance(foe, impact)
			var start := foe.blade_tip.global_position
			foe.strike_connected = result == "body"
			Sample._advance(foe, impact)
			var delta := foe.blade_tip.global_position - start
			travel[result] = Vector2(delta.x, -delta.y).dot(Vector2.from_angle(move.angle))
		_expect(travel.miss > travel.body + 0.15 and travel.body > 0.0 and travel.guard < -0.10,
			"Direction %d: pass on a miss, check on a body, rebound on a shield: %s" % [move.dir, travel])

static func shield_outline(player: EBSkinnedRig, camera: Camera3D) -> PackedVector2Array:
	var points := PackedVector2Array()
	for part: MeshInstance3D in player._shield_holder_l.find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			var vertices: PackedVector3Array = part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				points.append(camera.unproject_position(part.to_global(vertex)))
	return Geometry2D.convex_hull(points)

## The renderer uses the same test on the live camera during connected moves.
## X: clear samples. Y: samples inside the projected shield.
static func edge_visibility(player: EBSkinnedRig, enemy: EBSkinnedRig, camera: Camera3D,
		size: Vector2, outline: PackedVector2Array) -> Vector2i:
	var edge := enemy.get_blade_world_segment()
	var head := camera.unproject_position(player.to_global(player._bone_local_xform("Head").origin))
	var hilt := camera.unproject_position(player.socket_weapon_r.global_position)
	var tip := camera.unproject_position(player.blade_tip.global_position)
	var result := Vector2i.ZERO
	for i in 5:
		var point := camera.unproject_position(edge[0].lerp(edge[1], 0.1 + 0.2 * i))
		if Geometry2D.is_point_in_polygon(point, outline):
			result.y += 1
			continue
		if not Rect2(0.03, 0.09, 0.94, 0.84).has_point(point / size):
			continue
		if point.distance_to(head) < 0.074 * size.y:
			continue
		if point.distance_to(Geometry2D.get_closest_point_to_segment(point, hilt, tip)) < 0.027 * size.y:
			continue
		result.x += 1
	return result

func _clear_points(outline: PackedVector2Array) -> int:
	var result := edge_visibility(hero, foe, director.camera, Vector2(view.size), outline)
	blocked += result.y
	return result.x

func _face_visible(outline: PackedVector2Array) -> bool:
	# A visible point isn't enough if the entire attacker is behind the
	# player's helmet. Check the face above the neck, not the model pivot.
	var camera := director.camera
	var face := camera.unproject_position(foe.to_global(foe._bone_local_xform("Head").origin + Vector3.UP * 0.10))
	var helm := camera.unproject_position(hero.to_global(hero._bone_local_xform("Head").origin + Vector3.UP * 0.10))
	if face.distance_to(helm) < 0.13 * view.size.y or Geometry2D.is_point_in_polygon(face, outline):
		return false
	for i in range(1, outline.size()):
		var rim := Geometry2D.get_closest_point_to_segment(face, outline[i - 1], outline[i])
		if face.distance_to(rim) < 0.027 * view.size.y:
			return false
	return true

func _probe(label: String, move: Dictionary, outline: PackedVector2Array) -> void:
	foe.play_pose("idle")
	Sample._advance(foe, 0.40)
	foe.begin_windup(move)
	Sample._advance(foe, move.windup - 0.16)
	var clear := 0
	var paired := foe.archetype == EBTypes.EnemyArchetype.DUAL_BLADE
	var visible := true
	for i in 3:
		if i > 0:
			Sample._advance(foe, 0.08)
		clear += _clear_points(outline)
		if paired:
			visible = visible and _face_visible(outline)
	if paired:
		_expect(visible, label + ": guard obscures the face behind the attacking hand")
	total += 1
	_expect(clear >= 9, "%s: only %d/15 edge samples clear in the final 160 ms" % [label, clear])
	if clear < 9:
		crowded += 1
	var camera := director.camera
	var start := camera.unproject_position(foe.blade_tip.global_position)
	foe.begin_strike(move)
	Sample._advance(foe, move.active * EBCombatEngine.IMPACT_FRACTION)
	var travel := camera.unproject_position(foe.blade_tip.global_position) - start
	_expect(travel.dot(Vector2.from_angle(move.angle)) > 0 and EBGestureDetector.is_parry_aligned(travel.angle(), move.angle),
		label + " projected attack %.1f°" % rad_to_deg(travel.angle()))
	var plate := hero.shield_contact()
	foe.begin_windup(move)
	Sample._advance(foe, move.windup)
	foe.begin_strike(move)
	foe.guard_target = plate
	Sample._advance(foe, move.active * EBCombatEngine.IMPACT_FRACTION)
	var miss := plate.distance_to(Geometry3D.get_closest_point_to_segment(plate, Sample._bind_start(foe), Sample._bind_end(foe)))
	worst_contact = maxf(worst_contact, miss)
	_expect(miss < 0.025, label + " missed guard by %.1f mm" % (miss * 1000))
