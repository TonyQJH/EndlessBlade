extends RefCounted

## Regression against imported geometry, not just asset paths. All positions
## below are relative to the *visible* weapon or hand in the instantiated rig.
const POSES := ["idle", "walk", "run", "block", "block_hit", "parry", "dodge_l",
	"dodge_r", "hit_react", "staggered", "clash", "stepback", "phase_retreat",
	"phase_roar", "phase_kneel", "super_cast", "jump_finisher", "exec_stab", "death",
	"bash", "kick", "thrust", "smash", "charge"]

static func run(t: RefCounted, stage: Node) -> bool:
	var failures: int = t.failed
	var slots := [EBAssetRegistry.WEAPONS, EBAssetRegistry.SHIELDS, EBAssetRegistry.HELMETS, EBAssetRegistry.CHARACTERS]
	for item in EBItemCatalog.all_items().values():
		if item.slot != EBTypes.EquipSlot.RING:
			t.expect(slots[item.slot].has(item.mesh_key), "%s has a model in the right slot" % item.id)
	var rig := EBSkinnedRig.new()
	rig.apply_player_loadout(EBItemCatalog.starter_loadout())
	stage.add_child(rig)
	_check_player_cuts(t, rig, stage)
	_check_melee_spacing(t, rig, stage)
	_check_guard_contacts(t, rig, stage)
	_check_clash(t, rig, stage)
	for id: String in EBAssetRegistry.WEAPONS:
		rig._mount_weapon(id)
		var inst := rig._weapon_holder_r.get_child(0) as Node3D
		var def: Dictionary = EBAssetRegistry.WEAPONS[id]
		var tip: Vector3 = inst.transform * def.tip
		var pommel: Vector3 = inst.transform * def.pommel
		t.expect(tip.y > 0 and pommel.y < -rig._palm_width * 0.5 and
			absf(tip.distance_to(pommel) / rig.rig_height - def.ratio) < 0.015 and
			tip.distance_to(rig.blade_tip.position) < 0.001, id + ": length, pommel and VFX tip")
		# Intersect triangles, including sparse low-poly grips and multi-surface
		# weapons. A marker can be correct even when there is no shaft underneath!
		var cut := _section(inst, rig.socket_weapon_r)
		var offset := cut.get_center().length()
		var radius := cut.size.length() / sqrt(8.0)
		t.expect(cut.has_area() and offset < 0.0015 and radius > 0.009 and radius < 0.035,
			"%s grip: section centre offset %.2f mm, radius %.2f mm" % [id, offset * 1000.0, radius * 1000.0])
		# A centred hilt can still be a quarter turn out. _section returns
		# (X, Z) in the fist: the wide axis belongs along the knuckles.
		if def.has("heel"):
			t.expect(tip.z > (inst.transform * def.heel).z, id + ": hook faces the knuckles")
		elif not id.ends_with("_mace") and not id.ends_with("_hammer"):
			var edge := _section(inst, rig.socket_weapon_r, tip.y * 0.78)
			t.expect(edge.size.y > 1.4 * edge.size.x, id + ": edge, not flat, in fist plane")
			if id in ["battle_axe", "halberd", "holy_war_halberd"]:
				t.expect(edge.get_center().y > 0.0, id + ": bit forward, not towards the elbow")
	for id: String in EBAssetRegistry.SHIELDS:
		rig._mount_shield(id, Color.WHITE)
		_check_shield(t, rig, id)
	var bodies := {}
	for item in EBItemCatalog.items_by_slot(EBTypes.EquipSlot.ARMOR):
		rig.apply_player_loadout({EBTypes.EquipSlot.ARMOR: item.id})
		t.expect(rig._model_key == item.mesh_key and rig.socket_armor.get_child_count() == 1,
			item.id + ": equipped body matches the preview")
		if not bodies.has(item.mesh_key):
			bodies[item.mesh_key] = true
			if item.mesh_key == "armored_knight_gold":
				_check_crest(t, rig)
			_check_kneel(t, rig)
			for key: String in EBAssetRegistry.WEAPONS:
				rig._mount_weapon(key)
				_check_contact(t, rig, item.mesh_key + " / " + key, rig._weapon_holder_r, rig.socket_weapon_r)
	var helmets := {}
	for item in EBItemCatalog.items_by_slot(EBTypes.EquipSlot.HELM):
		rig.apply_player_loadout({EBTypes.EquipSlot.HELM: item.id})
		var inst := rig._helm_holder.get_child(0) as Node3D
		var mi := inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var height := (_relative(mi, rig.socket_helmet) * mi.get_aabb()).size.y
		t.expect(rig._helm_holder.get_child_count() == 1 and height > 0.23 and height < 0.46,
			"%s: helmet is head-sized (%.3f m)" % [item.id, height])
		var crest := inst.get_node_or_null("HelmCrest") as MeshInstance3D
		var shape := "%s/%s" % [item.mesh_key, item.crest]
		var mounted := crest != null and crest.mesh != null and crest.get_aabb().has_volume()
		t.expect(not helmets.has(shape) and mounted == (item.crest != ""), item.id + ": distinct shell/ornament with visible geometry")
		helmets[shape] = true
	rig.free()

	var seen := {}
	var ids := EBEnemyCatalog.all_standard_enemy_ids() + EBEnemyCatalog.all_boss_ids()
	for id: String in ids:
		var enemy := EBEnemyCatalog.build_enemy(id)
		var style := EBAssetRegistry.enemy_visual_profile(id, enemy.archetype)
		var actor := EBSkinnedRig.new()
		actor.apply_enemy_style(enemy)
		stage.add_child(actor)
		t.expect(enemy.id == id and actor._model_key == style.model and actor._weapon_key == style.weapon and
			actor._shield_key == style.shield and actor._helm_key == style.get("helmet", ""),
			id + ": no silent fallback or duplicate default equipment")
		_check_rig(t, actor, id, seen)
		_check_enemy_attacks(t, actor, id)
		if id == "iron_warden":
			# Stress every shield with the widest pair of hands.
			for key: String in EBAssetRegistry.SHIELDS:
				actor._mount_shield(key, Color.WHITE)
				_check_shield(t, actor, id + " / " + key)
		actor.free()
	t.expect(seen.size() == EBAssetRegistry.CHARACTERS.size(), "Every imported character is used by an actual loadout")
	if t.failed == failures:
		print("PASS: Equipment geometry (%d skins, %d player bodies x %d weapons, %d enemy loadouts, %d pose/direction cases each)" % [
			seen.size(), bodies.size(), EBAssetRegistry.WEAPONS.size(), ids.size(), POSES.size() + 16])
	return true

static func _advance(rig: EBSkinnedRig, seconds: float) -> void:
	while seconds > 0.000001:
		var dt := minf(seconds, 1.0 / 60.0)
		rig._process(dt)
		seconds -= dt

static func _check_kneel(t: RefCounted, rig: EBSkinnedRig) -> void:
	for key: String in EBAssetRegistry.SHIELDS:
		rig._mount_shield(key, Color.WHITE)
		rig.play_pose("collapse", 1.26, EBTypes.Dir8.DOWN)
		_advance(rig, 1.26)
		var knee := rig._bone_local_xform("RightLeg").origin.y
		var rim := rig.socket_shield_l.position.y - 0.5 * rig.shield_height()
		t.expect(absf(knee - 0.10) < 0.01 and rim >= 0.0 and rim < 0.04,
			"%s / %s: kneeling joint %.3f m, rim %.3f m" % [rig._model_key, key, knee, rim])
		rig.play_pose("idle")
		_advance(rig, 0.45)

static func _check_player_cuts(t: RefCounted, rig: EBSkinnedRig, stage: Node) -> void:
	# Use the actual shoulder camera, off the world axes. A correct local
	# direction alone would not detect a mirrored or foreshortened stroke.
	var director := EBCameraDirector.new()
	stage.add_child(director)
	var away := Vector3(0.6, 0, 0.8)
	rig.position = away * EBCameraDirector.DUEL_DISTANCE
	rig.rotation.y = atan2(-away.x, -away.z)
	director.attach_player(rig)
	var camera := director.camera
	var view := camera.get_viewport().get_visible_rect()
	for pose: String in ["swing", "jump_finisher"]:
		var duration := 0.28 if pose == "swing" else 0.46
		rig.duel_opponent_height = 2.0 if pose == "swing" else 3.45
		director.enter_duel(rig.position, Vector3.ZERO, rig.duel_opponent_height)
		director._process(0.25)
		for dir in range(EBTypes.Dir8.RIGHT, EBTypes.Dir8.UP_RIGHT + 1):
			rig.play_pose("idle")
			rig._process(0.30)
			var planted := rig._bone_local_xform("RightFoot").origin
			rig.play_pose(pose, duration, dir)
			_advance(rig, duration * 0.24)
			var start := camera.unproject_position(rig.blade_tip.global_position)
			var hand := camera.unproject_position(rig.socket_weapon_r.global_position)
			_advance(rig, duration * 0.50)
			var path := camera.unproject_position(rig.blade_tip.global_position) - start
			var grip_path := camera.unproject_position(rig.socket_weapon_r.global_position) - hand
			t.expect(EBTypes.angle_to_dir8(path.angle()) == dir and path.length() > 0.18 * view.size.y and
				view.has_point(start + path * 0.5) and grip_path.dot(path.normalized()) > 0.05 * view.size.y,
				"%s %d: projected tip %s, hand %s" % [pose, dir, path, grip_path])
			if pose == "swing":
				t.expect(planted.distance_to(rig._bone_local_xform("RightFoot").origin) < 0.01,
					"Ordinary cut keeps the supporting foot planted: %d" % dir)
	director.free()
	rig.transform = Transform3D.IDENTITY
	rig.duel_opponent_height = 0.0
	rig.play_pose("idle")
	rig._process(0.30)

static func _check_melee_spacing(t: RefCounted, hero: EBSkinnedRig, stage: Node) -> void:
	# Test reach separately from grip. A perfect hand attachment can still
	# leave a short blade a metre short of the other fighter.
	for id in ["iron_guard", "assassin", "horned_guardian", "iron_golem", "iron_warden"]:
		var foe := EBSkinnedRig.new()
		foe.apply_enemy_style(EBEnemyCatalog.build_enemy(id))
		stage.add_child(foe)
		hero.duel_opponent_height = foe.rig_height
		foe.duel_opponent_height = hero.rig_height
		hero.apply_player_loadout(EBItemCatalog.starter_loadout())
		foe.duel_spacing = EBCameraDirector.measure_spacing(hero, foe)
		var kind: int = {"iron_guard": EBTypes.AttackKind.BASH, "iron_warden": EBTypes.AttackKind.BASH, "assassin": EBTypes.AttackKind.KICK,
			"horned_guardian": EBTypes.AttackKind.THRUST, "iron_golem": EBTypes.AttackKind.TITAN_SMASH}[id]
		_windup(foe, kind)
		_impact(foe, EBSkinnedRig.ATTACK_POSES[kind], 0.24)
		var point := foe.blade_tip.global_position
		if id == "assassin":
			point = foe._bone_local_xform("LeftFoot").origin
		elif kind == EBTypes.AttackKind.BASH:
			point = foe.socket_shield_l.position
		var gap := foe.duel_spacing - point.z
		# This is the boot/handle bone, not the outer plate or toe.
		t.expect(gap <= 0.52 and gap >= -0.30 and absf(point.x) < 0.60,
			"%s impact reaches the guard plane: gap %.2f, point %s" % [id, gap, point])
		if id in ["iron_guard", "iron_golem"]:
			for weapon in EBAssetRegistry.WEAPONS:
				hero._mount_weapon(weapon)
				hero.duel_spacing = EBCameraDirector.measure_spacing(hero, foe)
				hero.play_pose("idle")
				hero._process(0.3)
				hero.play_pose("swing", 0.28, EBTypes.Dir8.RIGHT)
				var closest := INF
				for frame in 13:
					hero._process(1.0 / 60.0)
					if frame < 5:
						continue
					var tip := hero.blade_tip.global_position
					var hand := hero.socket_weapon_r.global_position
					var contact := Geometry2D.get_closest_point_to_segment(Vector2(0, hero.duel_spacing),
						Vector2(hand.x, hand.z), Vector2(tip.x, tip.z))
					closest = minf(closest, contact.distance_to(Vector2(0, hero.duel_spacing)))
				t.expect(closest <= foe.rig_height * 0.21,
					"%s vs %s: horizontal blade sweep approaches torso axis to %.2f m" % [weapon, id, closest])
		foe.free()
	hero.duel_opponent_height = 0.0
	hero.duel_spacing = 0.0
	hero.play_pose("idle")
	hero._process(0.30)

static func _bind_start(rig: EBSkinnedRig) -> Vector3:
	# Spears bind on the wooden haft between the palm and metal tip.
	if rig.blade_base.position.y > 0.65:
		return rig.socket_weapon_r.global_position
	return rig.blade_base.global_position

static func _bind_end(rig: EBSkinnedRig) -> Vector3:
	# A scythe binds on the actual haft up to its heel, not an imaginary
	# diagonal from the grip to the crescent's far tip.
	return rig.blade_base.global_position if rig._weapon_key == "scythe" else rig.blade_tip.global_position

static func _check_guard_contacts(t: RefCounted, hero: EBSkinnedRig, stage: Node) -> void:
	var kits := [
		["wpn_oathborn", "shd_wooden", "arm_leather"],
		["wpn_winged_lance", "shd_crusader", "arm_iron"],
		["wpn_poison_scythe", "shd_night_ward", "arm_adamant"],
	]
	var worst := 0.0
	var farthest_shove := 0.0
	for id in ["iron_guard", "assassin", "horned_guardian", "iron_golem", "iron_warden", "feral_troll",
			"skeleton_knight", "inferno_paladin", "the_dark_knight", "the_god_king"]:
		var enemy := EBEnemyCatalog.build_enemy(id)
		var foe := EBSkinnedRig.new()
		foe.apply_enemy_style(enemy)
		stage.add_child(foe)
		for kit in kits:
			var slots := EBTypes.EquipSlot
			hero.apply_player_loadout({slots.WEAPON: kit[0], slots.SHIELD: kit[1], slots.ARMOR: kit[2]})
			var gap := EBCameraDirector.measure_spacing(hero, foe)
			hero.position.z = gap
			hero.rotation.y = PI
			hero.duel_spacing = gap
			foe.duel_spacing = gap
			hero.duel_opponent_height = foe.rig_height
			foe.duel_opponent_height = hero.rig_height
			var shove := 0.0
			for hz: int in [30, 60, 120]:
				hero.play_pose("idle")
				hero.advance_pose(0.30)
				hero.play_pose("super_cast", 0.50)
				for frame in ceili(hz * 0.15):
					hero.advance_pose(1.0 / hz)
				shove = maxf(shove, hero.shield_contact(0.0).distance_to(hero.burst_target()))
			farthest_shove = maxf(farthest_shove, shove)
			t.expect(shove < 0.05, "%s / %s: shield to burst flash %.1f mm" % [id, kit[1], shove * 1000.0])
			hero.play_pose("block")
			hero.advance_pose(0.3)
			var plate := hero.shield_contact()
			var error := 0.0
			var worst_case := ""
			for chain in enemy.chains:
				for move: Dictionary in chain:
					if not move.blockable:
						continue
					for rate: int in [30, 60, 120]:
						foe.begin_windup(move)
						foe.advance_pose(move.windup)
						foe.begin_strike(move)
						foe.guard_target = plate
						for i in ceili(move.active * 0.55 * rate):
							foe.advance_pose(1.0 / rate)
						var closest := Geometry3D.get_closest_point_to_segment(plate, _bind_start(foe), _bind_end(foe))
						if closest.distance_to(plate) > error:
							error = closest.distance_to(plate)
							worst_case = "%s dir %d at %d Hz; plate %s, nearest %s" % [
								foe._pose, move.dir, rate, plate, closest]
			t.expect(error < 0.025, "%s / %s: guard contact missed by %.1f mm (%s)" % [id, kit[1], error * 1000, worst_case])
			worst = maxf(worst, error)
		foe.free()
	print("Raised shield: 10 opponents × 3 kits at 30/60/120 Hz; maximum axis error %.2f mm, burst %.2f mm" %
		[worst * 1000.0, farthest_shove * 1000.0])
	hero.transform = Transform3D.IDENTITY
	hero.duel_spacing = 0.0
	hero.duel_opponent_height = 0.0
	hero.play_pose("idle")
	hero.advance_pose(0.30)

static func _check_clash(t: RefCounted, hero: EBSkinnedRig, stage: Node) -> void:
	for id in ["iron_guard", "assassin", "horned_guardian", "skeleton_knight", "inferno_paladin", "iron_warden", "the_dark_knight", "the_god_king"]:
		var foe := EBSkinnedRig.new()
		var enemy := EBEnemyCatalog.build_enemy(id)
		foe.apply_enemy_style(enemy)
		stage.add_child(foe)
		for weapon in ["wpn_oathborn", "wpn_ember", "wpn_broad_mace", "wpn_winged_lance", "wpn_poison_scythe"]:
			var items := EBItemCatalog.starter_loadout()
			items[EBTypes.EquipSlot.WEAPON] = weapon
			hero.apply_player_loadout(items)
			var gap := EBCameraDirector.measure_spacing(hero, foe)
			hero.position.z = gap
			hero.rotation.y = PI
			hero.duel_opponent_height = foe.rig_height
			foe.duel_opponent_height = hero.rig_height
			for actor: EBSkinnedRig in [hero, foe]:
				actor.duel_spacing = gap
				actor.play_pose("idle")
				actor._process(0.30)
				actor.play_pose("clash", EBCombatEngine.CLASH_DURATION)
			var worst := 0.0
			for i in 45:
				hero._process(1.0 / 60.0)
				foe._process(1.0 / 60.0)
				if i >= 15:
					var contact := Geometry3D.get_closest_points_between_segments(
						_bind_start(hero), _bind_end(hero), _bind_start(foe), _bind_end(foe))
					worst = maxf(worst, contact[0].distance_to(contact[1]))
			t.expect(worst < 0.025, "%s / %s: settled clash centre lines separated by %.3f m" % [id, weapon, worst])
			var origin := hero.clash_contact()
			var hand := hero.socket_weapon_r.global_position
			var toward := hero.global_position.direction_to(foe.global_position)
			for tap in range(1, EBCombatEngine.CLASH_TAPS_NEEDED):
				for actor: EBSkinnedRig in [hero, foe]:
					actor.push_bind(float(tap) / EBCombatEngine.CLASH_TAPS_NEEDED)
				for frame in 6:
					hero.advance_pose(1.0 / 60)
					foe.advance_pose(1.0 / 60)
					var joint := hero.clash_contact()
					worst = maxf(worst, joint.distance_to(foe.clash_contact()))
					for actor: EBSkinnedRig in [hero, foe]:
						var on_weapon := Geometry3D.get_closest_point_to_segment(joint, _bind_start(actor), _bind_end(actor))
						worst = maxf(worst, joint.distance_to(on_weapon))
			var push := (hero.clash_contact() - origin).dot(toward)
			t.expect(push > 0.16 and (hero.socket_weapon_r.global_position - hand).dot(toward) > 0.09 and worst < 0.025,
				"%s / %s: seven taps moved the bind %.3f m, max contact gap %.3f m" % [id, weapon, push, worst])
			_check_parry_contact(t, hero, foe, enemy, weapon)
		foe.free()
	hero.transform = Transform3D.IDENTITY
	hero.duel_spacing = 0.0
	hero.duel_opponent_height = 0.0
	hero.play_pose("idle")
	hero._process(0.30)

## A brief deflection has no time to settle for the 15 frames allowed to a
## sustained bind. Start from a real windup, including a two-handed thrust.
static func _check_parry_contact(t: RefCounted, hero: EBSkinnedRig, foe: EBSkinnedRig, enemy: Dictionary, weapon: String) -> void:
	var attacks: Array = enemy.chains[0].filter(func(move: Dictionary): return move.parryable)
	for rate: int in [30, 60, 120]:
		var dt := 1.0 / rate
		var worst := 0.0
		for move: Dictionary in attacks:
			hero.play_pose("block" if rate == 60 else "idle")
			hero.advance_pose(0.3)
			foe.begin_windup(move)
			_advance(foe, move.windup - 0.1)
			hero.play_pose("parry", 0.34, move.dir)
			hero.advance_pose(dt) # The touch may precede the physics event.
			foe.play_pose("deflected", 0.20, move.dir)
			for frame in range(1, roundi(rate * 0.10) + 1):
				hero.advance_pose(dt)
				foe.advance_pose(dt)
				if frame * dt < 0.066:
					continue
				var center := hero.clash_contact()
				for actor: EBSkinnedRig in [hero, foe]:
					var point := Geometry3D.get_closest_point_to_segment(center, _bind_start(actor), _bind_end(actor))
					worst = maxf(worst, point.distance_to(center))
		t.expect(worst < 0.025, "%s / %s at %d Hz: early parry %.1f mm from sparks" % [enemy.id, weapon, rate, worst * 1000])

static func _windup(rig: EBSkinnedRig, kind: int, dir := EBTypes.Dir8.DOWN) -> void:
	rig.incoming_kind = kind
	rig.play_pose("stepback" if kind == EBTypes.AttackKind.STEPBACK_CHARGE else "windup", 0.45, dir)
	_advance(rig, 0.45)

static func _impact(rig: EBSkinnedRig, pose: String, active: float, dir := EBTypes.Dir8.DOWN) -> void:
	rig.play_pose(pose, active + 0.15, dir)
	_advance(rig, active * 0.55)

static func _check_enemy_attacks(t: RefCounted, rig: EBSkinnedRig, id: String) -> void:
	var height := rig.rig_height
	if id == "iron_guard":
		for dir in range(EBTypes.Dir8.RIGHT, EBTypes.Dir8.UP_RIGHT + 1):
			_windup(rig, EBTypes.AttackKind.SLASH, dir)
			var loaded := rig.blade_tip.global_position
			_impact(rig, "swing", 0.22, dir)
			var path := rig.blade_tip.global_position - loaded
			var swipe := Vector2(path.x, -path.y)
			t.expect(EBTypes.angle_to_dir8(swipe.angle()) == dir and swipe.length() > 0.4 * height,
				"Enemy slash %d: windup to contact %s" % [dir, swipe])
		_windup(rig, EBTypes.AttackKind.BASH)
		var shield := rig.socket_shield_l
		var drawn := shield.position.z
		_impact(rig, "bash", 0.24)
		t.expect(shield.position.z > drawn + 0.3 and shield.position.z > rig.socket_weapon_r.position.z + 0.3 and
			shield.basis.z.z > 0.95, "Bash drives the shield face ahead of the sword")
	if id == "assassin":
		_windup(rig, EBTypes.AttackKind.BASH)
		var elbow := rig._bone_local_xform("LeftForeArm").origin
		_impact(rig, "bash", 0.22)
		var strike := rig._bone_local_xform("LeftForeArm").origin
		t.expect(strike.z > elbow.z + 0.25 and strike.z > rig.socket_shield_l.position.z, "Unshielded bash leads with elbow")
		var planted := rig._bone_local_xform("RightFoot").origin
		_windup(rig, EBTypes.AttackKind.KICK)
		var tucked := rig._bone_local_xform("LeftFoot").origin
		_impact(rig, "kick", 0.22)
		var foot := rig._bone_local_xform("LeftFoot").origin
		t.expect(tucked.y > planted.y + 0.12 * height and foot.y > planted.y + 0.28 * height and
			foot.z > tucked.z + 0.22 * height and planted.distance_to(rig._bone_local_xform("RightFoot").origin) < 0.01,
			"Kick chambers, extends and keeps support: %s -> %s" % [tucked, foot])
	if rig.archetype == EBTypes.EnemyArchetype.POLEARM and not rig._has_shield:
		_windup(rig, EBTypes.AttackKind.THRUST)
		var drawn := rig.blade_tip.global_position
		_impact(rig, "thrust", 0.20)
		var grip := rig.socket_weapon_r.to_local(rig.socket_shield_l.global_position)
		var advance := rig.blade_tip.global_position.z - drawn.z
		t.expect(advance > 0.20 and rig.socket_weapon_r.basis.y.z > 0.94 and Vector2(grip.x, grip.z).length() < 0.004 and
			absf(grip.y - 0.174 * rig._weapon_length) < 0.004, "%s thrust: advance %.3f, second palm %s" % [id, advance, grip])
	if id == "stone_titan":
		for dir in [EBTypes.Dir8.RIGHT, EBTypes.Dir8.LEFT, EBTypes.Dir8.DOWN]:
			_windup(rig, EBTypes.AttackKind.TITAN_SMASH, dir)
			var raised := rig.blade_tip.global_position
			_impact(rig, "smash", 0.26 if dir == EBTypes.Dir8.DOWN else 0.24, dir)
			var strike := (rig.blade_tip.global_position - raised) / height
			var lateral := strike.x if dir == EBTypes.Dir8.RIGHT else -strike.x
			t.expect(strike.y < -0.3 and (lateral > 0.4 if dir != EBTypes.Dir8.DOWN else absf(lateral) < 0.15),
				"Smash %d: falls with direction %s" % [dir, strike])
	if id == "zero_mech":
		_windup(rig, EBTypes.AttackKind.STEPBACK_CHARGE)
		var back := rig._bone_local_xform("RightFoot").origin.z
		_impact(rig, "charge", 0.26)
		var front := rig._bone_local_xform("RightFoot").origin.z
		t.expect(back < -0.8 and front - back > 1.4 and rig._bone_local_xform("Head").origin.z > front + 0.3,
			"Charge drives the entire body from the retreat: %.2f -> %.2f" % [back, front])

static func _relative(n: Node, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while n != root:
		if n is Node3D:
			xf = n.transform * xf
		n = n.get_parent()
	return xf

static func _section(root: Node3D, parent: Node3D, height := 0.0) -> Rect2:
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	var bounds := Rect2()
	var started := false
	for mi: MeshInstance3D in meshes:
		var xf := _relative(mi, parent)
		xf.origin.y -= height
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = xf * arr[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var count := verts.size() if indices.is_empty() else indices.size()
			for i in range(0, count, 3):
				for j in 3:
					var a := verts[i+j if indices.is_empty() else indices[i+j]]
					var k := i + (j+1)%3
					var b := verts[k if indices.is_empty() else indices[k]]
					if (a.y > 0) == (b.y > 0): continue
					var hit := a.lerp(b, -a.y / (b.y - a.y))
					var point := Vector2(hit.x, hit.z)
					bounds = bounds.expand(point) if started else Rect2(point, Vector2.ZERO)
					started = true
	return bounds

static func _check_contact(t: RefCounted, rig: EBSkinnedRig, id: String, holder: Node3D, socket: Node3D, height := 0.0) -> void:
	var cut := _section(holder, socket, height)
	var offset := cut.get_center().length()
	var ratio := cut.size.length() / (sqrt(8.0) * rig._palm_radius)
	t.expect(cut.has_area() and offset < 0.003 and ratio > 0.88 and ratio < 1.12,
		"%s: actual handle %.2f mm off centre, diameter %.1f%% of grip" % [id, offset * 1000, ratio * 100])

static func _check_shield(t: RefCounted, rig: EBSkinnedRig, id: String) -> void:
	var socket := rig.socket_shield_l
	var plate := rig._shield_holder_l.get_child(0) as Node3D
	var handle := rig._shield_holder_l.get_child(1) as MeshInstance3D
	_check_contact(t, rig, id, handle, socket)
	# Find the actual end caps. Their positions must lie between the first
	# and last triangle hit, not just inside a bounding box around the boss.
	var ends: Array[AABB] = [AABB(), AABB()]
	var points: PackedVector3Array = _relative(handle, socket) * handle.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for p in points:
		if p.z < rig._palm_width * 0.68:
			continue
		var k := int(p.y > 0)
		ends[k] = ends[k].expand(p) if ends[k].position.z > 0 else AABB(p, Vector3.ZERO)
	var clearance := INF
	var faces := PackedVector3Array()
	for mesh: MeshInstance3D in plate.find_children("*", "MeshInstance3D", true, false):
		faces.append_array(_relative(mesh, socket) * mesh.mesh.get_faces())
	for p in faces:
		if absf(p.x) < rig._palm_width * 0.55 and absf(p.y) < rig._palm_width * 0.55:
			clearance = minf(clearance, p.z)
	t.expect(clearance > rig._palm_width * 0.55 and clearance < rig._palm_width * 1.2,
		"%s: rear face %.1f mm from left hand centre" % [id, clearance * 1000.0])
	for cap in ends:
		var start := Vector3.UP * cap.get_center().y
		var rear := INF
		var front := -INF
		for i in range(0, faces.size(), 3):
			var hit = Geometry3D.segment_intersects_triangle(start, start + Vector3.BACK, faces[i], faces[i+1], faces[i+2])
			if hit != null:
				rear = minf(rear, hit.z)
				front = maxf(front, hit.z)
		t.expect(rear < cap.end.z and cap.end.z < front,
			"%s: bail ends at %.1f mm, plate spans %.1f–%.1f mm" % [id, cap.end.z*1000, rear*1000, front*1000])

static func _check_crest(t: RefCounted, rig: EBSkinnedRig) -> void:
	var mesh := rig._char_instance.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var arr := mesh.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var stride := int(ids.size() / verts.size())
	var plume := 0
	var bound := 0
	for i in verts.size():
		var p := verts[i]
		if p.y > 1.78 and p.z < -0.12 and absf(p.x) < 0.10:
			plume += 1
			for j in range(i*stride, (i+1)*stride):
				if weights[j] > 0.99 and mesh.skin.get_bind_name(ids[j]) == "Head":
					bound += 1
	t.expect(plume > 0 and bound == plume, "An external helmet replaces the built-in crest with the head")

static func _check_rig(t: RefCounted, rig: EBSkinnedRig, id: String, seen: Dictionary) -> void:
	t.expect(rig.is_inside_tree() and rig.is_visible_in_tree(), id + ": live skeleton")
	var sk := rig._skel
	for frame in 20:
		rig._process(1.0 / 60.0)
	_check_contact(t, rig, id, rig._weapon_holder_r, rig.socket_weapon_r)
	if rig._is_dual_wield:
		_check_contact(t, rig, id + " left", rig._weapon_holder_l, rig.socket_shield_l)
	elif rig.archetype == EBTypes.EnemyArchetype.POLEARM and not rig._has_shield:
		# The palm can be perfectly on-axis but rest on the blade or a ferrule.
		var secondary := rig.socket_weapon_r.to_local(rig.socket_shield_l.global_position)
		_check_contact(t, rig, id + " second grip", rig._weapon_holder_r, rig.socket_weapon_r, secondary.y)
	if not seen.has(rig._model_key):
		seen[rig._model_key] = true
		_check_fingers(t, rig, "RightHand", rig.socket_weapon_r)
		_check_fingers(t, rig, "LeftHand", rig.socket_shield_l)
		for foot: String in ["RightFoot", "LeftFoot"]:
			var rest := rig._skeleton_to_body * sk.get_bone_global_rest(sk.find_bone(foot))
			var posed := rig._bone_local_xform(foot)
			t.expect(absf(posed.origin.y - rest.origin.y * rig._body_scale) < 0.01 and
				posed.basis.y.normalized().dot(rest.basis.y.normalized()) > 0.999, id + ": planted " + foot)
		# Recovering from a thrust used to reverse the entire fist in one frame.
		var worst_turn := 0.0
		for pose: String in ["exec_stab", "idle", "windup", "swing", "bash", "kick", "thrust", "smash", "charge", "staggered", "clash", "idle"]:
			rig.play_pose(pose, 0.4)
			for frame in 22:
				var last := rig.socket_weapon_r.quaternion
				rig._process(1.0 / 60.0)
				worst_turn = maxf(worst_turn, last.angle_to(rig.socket_weapon_r.quaternion))
		t.expect(worst_turn < deg_to_rad(32), "%s: fastest wrist turn %.1f° in one 60 Hz frame" % [id, rad_to_deg(worst_turn)])
	var right := sk.find_bone("RightHand")
	var left := sk.find_bone("LeftHand")
	var max_error := 0.0
	var max_staff_error := 0.0
	var travel := 0.0
	var initial := rig.socket_weapon_r.position
	var worst := ""
	var poses := POSES.duplicate()
	for dir in 8:
		poses.append("windup")
		poses.append("swing")
	var step := 0
	for pose: String in poses:
		rig.play_pose(pose, 0.48, 1 + maxi(0, step - POSES.size()) / 2)
		step += 1
		for frame in 8:
			rig._process(0.05)
			var xf := _relative(sk, rig)
			var expected_r := (xf * sk.get_bone_global_pose(right) * rig._right_grip).orthonormalized()
			var expected_l := (xf * sk.get_bone_global_pose(left) * rig._left_grip).orthonormalized()
			var actual_r := rig.socket_weapon_r.transform
			var actual_l := rig.socket_shield_l.transform
			travel = maxf(travel, initial.distance_to(actual_r.origin))
			if not actual_r.is_finite() or not actual_l.is_finite():
				t.expect(false, id + ": non-finite socket in " + pose)
				return
			var error := maxf(actual_r.origin.distance_to(expected_r.origin), actual_l.origin.distance_to(expected_l.origin))
			error = maxf(error, maxf(actual_r.basis.y.distance_to(expected_r.basis.y), actual_l.basis.y.distance_to(expected_l.basis.y)))
			if error > max_error:
				max_error = error
				worst = pose
			if rig.archetype == EBTypes.EnemyArchetype.POLEARM and not rig._has_shield:
				var local: Vector3 = actual_r.affine_inverse() * actual_l.origin
				max_staff_error = maxf(max_staff_error, Vector2(local.x, local.z).length())
				if local.y < rig._palm_width or local.y > rig.blade_tip.position.y:
					t.expect(false, "%s: second hand outside shaft in %s" % [id, pose])
					return
	t.expect(max_error < 0.001, "%s: grip drift %.3f, pose %s" % [id, max_error, worst])
	t.expect(travel > 0.35, id + ": skeleton actually moved")
	t.expect(max_staff_error < 0.004, "%s: offhand missed pole by %.2f mm" % [id, max_staff_error * 1000])

static func _check_fingers(t: RefCounted, rig: EBSkinnedRig, hand: String, socket: Node3D) -> void:
	var sk := rig._skel
	var mi := rig._char_instance.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var bi := sk.find_bone(hand)
	var bind := -1
	for i in mi.skin.get_bind_count():
		if mi.skin.get_bind_name(i) == hand or mi.skin.get_bind_bone(i) == bi:
			bind = i
			break
	if bind == -1 or not sk.has_meta("grip_width"):
		t.expect(false, "Missing imported grip on " + rig._model_key + " " + hand)
		return
	var xf := socket.transform.affine_inverse() * _relative(sk, rig) * sk.get_bone_global_pose(bi) * mi.skin.get_bind_pose(bind)
	var sectors := {}
	var near := 0
	var samples := 0
	for surface in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ids: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var stride := int(ids.size() / verts.size())
		for j in ids.size():
			if ids[j] != bind or weights[j] < 0.98:
				continue
			var p := xf * verts[j / stride]
			if absf(p.y) > rig._palm_width * 0.52:
				continue
			var radial := Vector2(p.x, p.z)
			if radial.length() > rig._palm_width * 0.56:
				continue
			samples += 1
			sectors[floori((radial.angle() + PI) * 8.0 / TAU) % 8] = true
			if radial.length() < rig._palm_radius * 1.32:
				near += 1
	t.expect(near > 2 and sectors.size() >= 6, "%s %s: %d/%d vertices near grip, %d/8 angular sectors" % [rig._model_key, hand, near, samples, sectors.size()])
