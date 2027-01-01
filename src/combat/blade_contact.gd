extends RefCounted

## Gestures are full-screen, not pixel-perfect hit tests. A stroke crossing
## a visible joint chooses that joint. A stroke in empty space still cuts.
const Zone := EBTypes.HitZone
const Kind := EBTypes.AttackKind
const REGIONS := ["torso", "head", "shoulder", "shoulder", "ribs", "leg", "leg"]

static func swipe_zone(victim: EBSkinnedRig, camera: Camera3D, start: Vector2, end: Vector2) -> int:
	var chest := victim.hit_joint(Zone.TORSO)
	if camera.is_position_behind(chest):
		return Zone.TORSO
	var centre := camera.unproject_position(chest)
	var scale := centre.distance_to(camera.unproject_position(chest + Vector3.UP * victim.rig_height * 0.25)) * 4.0
	var mid := start.lerp(end, 0.5)
	var best := 0.105 * scale
	var result := Zone.TORSO
	for zone in REGIONS.size():
		var joint := victim.hit_joint(zone)
		if camera.is_position_behind(joint):
			continue
		var p := camera.unproject_position(joint)
		if zone == Zone.HEAD:
			# Foreshortening can put the raised shoulder on the same scan
			# line as the chin. Pick along the face, not a single skull dot.
			var neck := victim.to_global(victim._bone_local_xform("Head").origin)
			p = Geometry2D.get_closest_point_to_segment(mid, camera.unproject_position(neck), p)
		var closest := Geometry2D.get_closest_point_to_segment(p, start, end)
		# Break ties between joints on a long line by where it was centred.
		var distance := p.distance_to(closest) + 0.24 * p.distance_to(mid)
		if distance < best:
			result = zone
			best = distance
	return result

static func technique(weapon: String, kind := Kind.SLASH) -> String:
	match kind:
		Kind.KICK: return "kick"
		Kind.BASH, Kind.STEPBACK_CHARGE: return "bash"
		Kind.THRUST: return "stab"
	if weapon in ["boss_war_hammer", "war_hammer", "flanged_mace", "inquisitor_mace", "wooden_training_sword"]:
		return "blunt"
	return "slash"

static func surface(victim: EBSkinnedRig, zone: int) -> String:
	# Never infer blood from damage or elemental colour. A brow piece
	# doesn't make a ghost human, and a blocked hit never comes here.
	match victim._model_key:
		"stone_golem": return "stone"
		"skeleton_warrior": return "bone"
		"robot_mech": return "machine"
		"wraith": return "spectral"
	if zone == Zone.HEAD and victim._helm_key:
		return "plate"
	match victim._model_key:
		"captain":
			return "flesh" if zone in [Zone.HEAD, Zone.RIBS] else "plate"
		"knight", "armored_knight_gold":
			return "flesh" if zone == Zone.RIBS else "plate"
		"man_at_arms":
			return "plate" if zone in [Zone.HEAD, Zone.LEFT_ARM, Zone.RIGHT_ARM] else "flesh"
	return "flesh"

static func point(attacker: EBSkinnedRig, victim: EBSkinnedRig, zone: int, kind := Kind.SLASH) -> Vector3:
	var joint := victim.hit_joint(zone)
	var touch: Vector3
	match kind:
		Kind.KICK:
			touch = attacker.to_global(attacker._bone_local_xform("LeftFoot").origin)
		Kind.BASH, Kind.STEPBACK_CHARGE:
			touch = attacker.shield_contact(0.0)
			if attacker._is_dual_wield and kind == Kind.BASH:
				touch = attacker.to_global(attacker._bone_local_xform("LeftForeArm").origin)
		_:
			var blade := attacker.get_blade_world_segment()
			touch = Geometry3D.get_closest_point_to_segment(joint, blade[0], blade[1])
	# Keep the glint on the near surface, even for a broad hammer or a
	# short blade that can only just reach a moving limb.
	return joint + (touch - joint).limit_length(victim.rig_height * (0.17 if zone == Zone.TORSO else 0.105))
