extends SceneTree

## Sample the solved skeleton, not the inputs to the oscillator or IK.
const Zone := EBTypes.HitZone
const Slot := EBTypes.EquipSlot
const D := EBTypes.Dir8
const Contact := preload("res://src/combat/blade_contact.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(label)

func _run() -> void:
	var hero := EBSkinnedRig.new()
	root.add_child(hero)
	hero.apply_player_loadout({})
	_idle(hero, "explore")
	hero.armory_stance = true
	var sword := _idle(hero, "wardrobe")
	hero.apply_player_loadout({Slot.WEAPON: "wpn_colossus_blade"})
	var heavy := _idle(hero, "greatsword")
	_check(heavy < sword, "The heavy point follows a smaller arc than the starter sword")
	hero.armory_stance = false
	hero.duel_opponent_height = 2.10
	_idle(hero, "duel")
	_reactions(hero, "hero")
	hero.free()
	var surfaces := {}
	for id in EBEnemyCatalog.all_standard_enemy_ids() + EBEnemyCatalog.all_boss_ids():
		var actor := EBSkinnedRig.new()
		root.add_child(actor)
		var enemy := EBEnemyCatalog.build_enemy(id)
		actor.apply_enemy_style(enemy)
		actor.duel_opponent_height = EBSkinnedRig.PLAYER_HEIGHT
		_idle(actor, id)
		surfaces[Contact.surface(actor, Zone.TORSO)] = true
		if id in ["iron_guard", "assassin", "horned_guardian", "iron_warden"] \
				or enemy.archetype == EBTypes.EnemyArchetype.GIANT_TITAN:
			_reactions(actor, id)
			_handoff(actor, enemy.chains[0], id)
		actor.free()
	_check(surfaces.size() == 6, "Every material is used by an actual rig")
	print("Contact poses: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)

func _idle(rig: EBSkinnedRig, label: String) -> float:
	rig.play_pose("idle")
	rig.advance_pose(0.45)
	var chest := AABB(rig.spell_target(), Vector3.ZERO)
	var grip := AABB(rig.socket_weapon_r.position, Vector3.ZERO)
	var offhand := AABB(rig.socket_shield_l.position, Vector3.ZERO)
	var tip := AABB(rig.blade_tip.global_position, Vector3.ZERO)
	var shaft := AABB(rig.socket_weapon_r.basis.y, Vector3.ZERO)
	var ankle := AABB(rig._bone_local_xform("RightFoot").origin, Vector3.ZERO)
	var front := AABB(rig._bone_local_xform("LeftFoot").origin, Vector3.ZERO)
	var slip := 0.0
	for frame in 150:
		rig.advance_pose(1.0 / 30)
		chest = chest.expand(rig.spell_target())
		grip = grip.expand(rig.socket_weapon_r.position)
		offhand = offhand.expand(rig.socket_shield_l.position)
		tip = tip.expand(rig.blade_tip.global_position)
		shaft = shaft.expand(rig.socket_weapon_r.basis.y)
		ankle = ankle.expand(rig._bone_local_xform("RightFoot").origin)
		front = front.expand(rig._bone_local_xform("LeftFoot").origin)
		var palm := rig._bone_local_xform("RightHand") * rig._right_grip
		slip = maxf(slip, palm.origin.distance_to(rig.socket_weapon_r.position))
	_check(chest.size.length() > 0.012 and grip.size.length() > 0.012 and offhand.size.length() > 0.012,
		label + ": the chest and both palms move, even in school guards")
	_check(shaft.size.length() > 0.02 and tip.size.length() > 0.035 and tip.size.length() < 0.25 * rig.rig_height,
		"%s: weapon sway without waving (axis %.3f, tip %.3f)" % [label, shaft.size.length(), tip.size.length()])
	var foot_drift := maxf(ankle.size.length(), front.size.length())
	_check(slip < 0.0001 and foot_drift < 0.004,
		"%s: no grip slippage or boot skating (%.3f / %.3f)" % [label, slip, foot_drift])
	if rig._is_player:
		print("%s: chest %.1f mm, palm %.1f mm, tip %.1f mm, axis %.1f°" % [label,
			1000 * chest.size.length(), 1000 * grip.size.length(), 1000 * tip.size.length(), rad_to_deg(shaft.size.length())])
	return shaft.size.length()

func _reactions(rig: EBSkinnedRig, label: String) -> void:
	var samples := {}
	for zone in Zone.values():
		rig.play_pose("idle")
		rig.advance_pose(0.50)
		rig.receive_blow(D.RIGHT, 0.90, false, Vector2.RIGHT, zone)
		for frame in 4:
			rig.advance_pose(1.0 / 60)
		samples[zone] = [rig._cur_head_rot.x, rig._cur_spine_rot.x,
			rig._cur_hips_offset.y, rig._cur_pivot_yaw, rig._cur_l_leg.z - rig._cur_r_leg.z]
	var centre: Array = samples[Zone.TORSO]
	_check(samples[Zone.HEAD][0] < centre[0] - 0.22 and samples[Zone.RIBS][1] > centre[1] + 0.34,
		label + ": the same swipe snaps a head but folds the ribs")
	_check(samples[Zone.LEFT_ARM][3] > samples[Zone.RIGHT_ARM][3] + 0.04,
		label + ": shoulder impacts turn the torso to opposite sides")
	_check(samples[Zone.LEFT_LEG][2] < centre[2] - 0.09 and samples[Zone.LEFT_LEG][4] > samples[Zone.RIGHT_LEG][4] + 0.24,
		label + ": the affected knee gives way")
	rig.play_pose("idle")
	rig.advance_pose(0.5)
	_check(not rig._jolt_power, label + ": idle does not replay the old injury")

func _handoff(actor: EBSkinnedRig, chain: Array, label: String) -> void:
	var first: Dictionary = chain[0]
	actor.begin_windup(first)
	actor.advance_pose(first.windup)
	actor.begin_strike(first, chain[1])
	actor.advance_pose(first.active)
	actor.advance_pose(first.recovery)
	var right := actor.socket_weapon_r.position
	var left := actor.socket_shield_l.position
	var bridge := actor._transfer
	actor.begin_windup(chain[1])
	actor.advance_pose(1.0 / 60)
	_check(bridge != null and actor._transfer == bridge and right.distance_to(actor.socket_weapon_r.position) < 0.08
		and left.distance_to(actor.socket_shield_l.position) < 0.08, label + ": handoff is continuous across the next draw")
	actor.begin_stagger(EBTypes.BreakKind.DODGE, 2.0)
	_check(actor._transfer == null, label + ": interrupt cancels the next handoff")
