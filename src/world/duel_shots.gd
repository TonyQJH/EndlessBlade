extends RefCounted

## Live combat coverage. A shot is measured from the existing two-shot,
## never from last frame's close-up. The combat and pose clocks are the
## only time sources, so a pause, hit stop or interrupted tell cannot drift.
const Phase := EBTypes.CombatPhase
const Kind := EBTypes.AttackKind
const Family := EBTypes.EnemyArchetype
const Zone := EBTypes.HitZone
const Finish := preload("res://src/combat/finish_beat.gd")
const Beat := EBEnemyCatalog.Motion.Beat
const D := EBTypes.Dir8
const READ_TIME := EBCombatEngine.PARRY_LEAD

enum Detail { NONE, EDGE, FEINT, SHIELD, ELBOW, FIST, KNEE, THRUST, SWEEP, HAMMER, CHARGE }

## Staging in duel space: extra travel toward the open shoulder (m),
## eye elevation change (m), and lens ratio at the closest framing.
## The attacking hand and real height determine the point of interest.
## Keep an individual line even when a trial changes the weapon affinity.
const PORTRAITS := {
	# Sword guards: leave the mouth of the shield open to the viewer.
	"iron_guard": Vector3(0.13, -0.26, 0.60),
	"hedge_knight": Vector3(0.24, 0.08, 0.64),
	"cavalier": Vector3(0.10, -0.39, 0.61),
	"rogue_knight": Vector3(0.34, -0.16, 0.59),
	"knight_templar": Vector3(0.19, -0.46, 0.63),
	"sun_champion": Vector3(0.37, -0.32, 0.60),
	"skeleton_knight": Vector3(0.18, -0.30, 0.57),
	# High, wall, flick and hook have different elbow heights.
	"inferno_paladin": Vector3(0.25, -0.48, 0.64),
	"frost_paladin": Vector3(0.33, -0.19, 0.61),
	"storm_paladin": Vector3(0.03, 0.12, 0.60),
	"venom_paladin": Vector3(0.26, -0.17, 0.62),
	# Paired knives: look past the near plate into the space over the knee.
	"assassin": Vector3(0.34, -0.28, 0.56),
	"wood_jester": Vector3(0.26, -0.37, 0.59),
	"marrow_fiend": Vector3(0.44, -0.22, 0.60),
	"shadow_reaver": Vector3(0.39, -0.46, 0.55),
	"void_stalker": Vector3(0.51, -0.13, 0.63),
	# Polearms read in profile. See both grips along the shaft.
	"horned_guardian": Vector3(0.29, -0.52, 0.63),
	"rookbane": Vector3(0.42, -0.42, 0.61),
	"plated_sorok": Vector3(0.18, -0.36, 0.65),
	"blood_sentinel": Vector3(0.47, -0.57, 0.62),
	# Shield walls and heavy hands.
	"warden": Vector3(0.06, -0.15, 0.59),
	"brute": Vector3(0.15, -0.34, 0.64),
	"executioner": Vector3(0.31, -0.30, 0.62),
	"iron_warden": Vector3(0.19, -0.28, 0.60),
	# Low, grounded eyes; follow the windup, not the flying weapon tip.
	"feral_troll": Vector3(0.08, -0.17, 0.58),
	"iron_golem": Vector3(0.24, -0.10, 0.55),
	"plated_golem": Vector3(0.38, 0.11, 0.59),
	"stone_titan": Vector3(0.45, -0.15, 0.61),
	"the_dark_knight": Vector3(0.30, -0.39, 0.54),
	"the_god_king": Vector3(0.37, -0.23, 0.52),
	"kuero": Vector3(0.54, -0.42, 0.58),
	"gortoel": Vector3(0.53, -0.08, 0.54),
	"ealoseum": Vector3(0.45, -0.33, 0.56),
	"zero_mech": Vector3(0.36, 0.07, 0.52),
	"archarin": Vector3(0.22, -0.31, 0.55),
	"wick_keeper": Vector3(0.21, -0.35, 0.61),
	"bell_founder": Vector3(0.26, -0.26, 0.63),
	"sluice_diver": Vector3(0.36, -0.31, 0.57),
	"bone_fisher": Vector3(0.32, -0.51, 0.64),
	"tide_bearer": Vector3(0.23, -0.17, 0.55),
	"mute_cantor": Vector3(0.29, -0.21, 0.59),
	"stone_scribe": Vector3(0.18, -0.22, 0.58),
}

var eye: Vector3
var aim: Vector3
var lens: float
var bank: float
var response := 0.0
var detail := Detail.NONE
var emphasis := 0.0
var focus_depth := 0.0

var _combat: EBCombatEngine
var _hero: EBSkinnedRig
var _foe: EBSkinnedRig
var _forward: Vector3
var _outside: Vector3
var _right: Vector3
var _portrait: Vector3
var _aspect: float
var _plate: float
var _anchor := Vector3.INF
var _move := {}
var _featured := false
var _portrait_live := false

func _init(battle: EBCombatEngine, hero: EBSkinnedRig, foe: EBSkinnedRig, forward: Vector3, outside: Vector3) -> void:
	_combat = battle
	_hero = hero
	_foe = foe
	_forward = forward
	_outside = outside
	_right = forward.cross(Vector3.UP)
	_plate = hero.plate_size()
	_portrait = PORTRAITS.get(battle.enemy.get("id", ""), Vector3(0.16, -0.20, 0.63))

func reset() -> void:
	_move = {}
	_portrait_live = false
	_anchor = Vector3.INF
	detail = Detail.NONE
	emphasis = 0.0
	response = 0.0
	focus_depth = 0.0

static func technique(move: Dictionary, family: int) -> int:
	match int(move.kind):
		Kind.STEPBACK_CHARGE: return Detail.CHARGE
		Kind.TITAN_SMASH: return Detail.HAMMER if move.dir == D.DOWN else Detail.SWEEP
		Kind.THRUST: return Detail.THRUST
		Kind.KICK: return Detail.KNEE
		Kind.BASH:
			if family == Family.DUAL_BLADE:
				return Detail.ELBOW
			return Detail.FIST if family == Family.GIANT_TITAN else Detail.SHIELD
	if move.get("feint", false):
		return Detail.FEINT
	if move.get("beat") == Beat.FINISH or move.get("overreach", 0) or not move.get("dodgeable", true):
		return Detail.EDGE
	return Detail.NONE

## One principal close-up in a phrase. A second unusual move gets a
## shorter shift of the same eye, never a second full in/out zoom.
static func _priority(kind: int) -> int:
	match kind:
		Detail.CHARGE, Detail.HAMMER, Detail.FEINT: return 3
		Detail.SHIELD, Detail.ELBOW, Detail.FIST, Detail.KNEE, Detail.THRUST: return 2
		Detail.EDGE: return 1
	return 0

func _choose(move: Dictionary) -> void:
	_move = move
	_anchor = Vector3.INF
	detail = technique(move, _foe.archetype)
	_featured = true
	for i in _combat.current_chain.size():
		var rank := _priority(technique(_combat.current_chain[i], _foe.archetype))
		if rank > _priority(detail) or (rank == _priority(detail) and i < _combat.chain_index):
			_featured = false
			break

func compose(dt: float, position: Vector3, target: Vector3, fov: float, roll: float, aspect: float, entry: float) -> void:
	eye = position
	aim = target
	lens = fov
	bank = roll
	_aspect = aspect
	response = 0.0
	emphasis = 0.0
	focus_depth = 0.0
	if not is_instance_valid(_hero) or not is_instance_valid(_foe):
		return
	if _portrait_live and not (_combat.phase == Phase.NEUTRAL and _foe.entrance and _hero.entrance):
		# A player can interrupt a close-up. Go directly to the playable
		# bearing, never slide through their helmet on the way back.
		_portrait_live = false
		response = 240.0
	if _combat.phase == Phase.ENEMY_WINDUP:
		if _foe._pose in ["windup", "stepback"]:
			if not is_same(_move, _combat.current_move):
				_choose(_combat.current_move)
			if detail != Detail.NONE:
				_anticipate(dt)
		return
	if detail != Detail.NONE:
		reset()
	if _combat.phase == Phase.ENEMY_ACTIVE and not _combat.move_resolved:
		return
	if _combat.phase == Phase.CLASH_QTE:
		# Both hands meet on this moving point. Follow their contest, not
		# every tap; keep both visors in the side-on composition.
		var bind := _hero.clash_contact()
		var push := clampf(_hero._bind_travel / 0.32, -1.0, 1.0)
		eye += _forward * (0.13 * push) - _outside * (0.14 * absf(push))
		aim = aim.lerp(bind, 0.48)
		bank += 0.022 * push
		return
	if _combat.phase == Phase.NEUTRAL and _foe.entrance and _hero.entrance:
		_arrival(entry)
		return
	var spot := _combat.stab_spot()
	if spot:
		# A knee exposed between strikes is below the normal chest insert.
		# Leave room for the next attack if the player declines the tap.
		var joint := _foe.stab_target(spot)
		aim = aim.lerp(joint, 0.31)
		eye += _outside * 0.14
		response = 12.0
		return
	_player()

func _arrival(entry: float) -> void:
	var role := _foe.entrance
	var t := clampf(_foe._pose_time / role.duration, 0.0, 1.0)
	var solo := t >= role.portrait_in and t < role.portrait_out
	response = 240.0 if solo != _portrait_live else 13.0
	_portrait_live = solo
	var face := _foe.hit_joint(Zone.HEAD)
	var hero := _hero.hit_joint(Zone.HEAD)
	var h := _foe.rig_height
	var body := _foe.spell_target()
	if not solo:
		# Show the walk, then cut back on the rival's flinch. Leave a
		# clean, stationary beat before the first real attack.
		var wide := 1.0 - smoothstep(0.71, 0.96, t)
		var start := 1.0 - smoothstep(0.0, role.portrait_in, t)
		eye += (_outside * (0.38 + 0.56 * start) - _forward * (0.32 + 0.32 * entry)) * wide
		eye.y -= 0.26 * start
		# Open on fixed marks. In particular the first eye on a retry
		# cannot depend on where the last exhale left either rib cage.
		var marks := _hero.global_position.lerp(_foe.global_position, 0.60) + Vector3.UP * (0.72 + h * 0.37)
		aim = aim.lerp(marks.lerp(hero.lerp(body, 0.60), 1.0 - start), 0.51 * wide)
		lens += 4.0 * wide
		bank += 0.023 * role.lean * wide
		if t >= role.portrait_out:
			# Cut to the traveller's side of the exchange, briefly see
			# what he does with the shield, then swing behind his shoulder.
			var answer := 1.0 - smoothstep(maxf(role.portrait_out, 0.75), 0.954, t)
			var center := _hero.spell_target().lerp(body, 0.49) + Vector3.UP * 0.16
			var reverse := center + _outside * maxf(3.12, h * 1.25) - _forward * (0.64 + 0.33 * role.lean)
			reverse.y = _hero.global_position.y + (0.91 if role.giant() else 1.39)
			eye = eye.lerp(reverse, answer)
			aim = aim.lerp(center, answer)
			lens = lerpf(lens, 45.0, answer)
			bank -= 0.046 * role.lean * answer
		if wide > 0.0:
			_fit(face, hero, 0.68)
			if role.giant() and t > 0.6:
				_fit(_foe.blade_tip.global_position, hero, 0.70)
		return
	# Isolate the challenger. Truck around the weapon side and lift with
	# the chest, not with every small vibration of the wrist.
	var track := smoothstep(role.portrait_in, role.portrait_out, t)
	var raise := smoothstep(0.30, 0.50, t)
	var angle := 0.49 + _portrait.x * 0.46 + role.lean * (track - 0.5) * 0.41
	var distance := h * (1.26 - 0.19 * track)
	var height := h * (0.57 + 0.13 * track) + _portrait.y * 0.32
	var hand := _foe.socket_weapon_r.global_position
	aim = body.lerp(face, 0.31 + 0.31 * raise)
	lens = 36.5 - 4.5 * track
	match role.family:
		Family.GIANT_TITAN:
			height = h * (0.26 + 0.11 * track)
			angle *= 0.58
			distance = (1.42 - 0.12 * track) * h
			aim = body.lerp(face, 0.43).lerp(hand, 0.30 * raise)
			aim.y += 0.09 * h * raise
			lens = 42.0
		Family.DUAL_BLADE:
			height = h * (0.66 - 0.20 * track)
			distance += 0.32 * h
			aim = aim.lerp(hand.lerp(_foe.socket_shield_l.global_position, 0.5), 0.18)
			lens += 3.5
		Family.POLEARM:
			distance += 0.22 * h
			height = h * (0.38 + 0.24 * track)
			aim = aim.lerp(_foe.socket_shield_l.global_position, 0.14)
		Family.HEAVY_SHIELD:
			angle = 0.25 - 0.45 * track
			aim = aim.lerp(_foe.shield_contact(), 0.11)
			distance += 0.15 * h
		_:
			angle = 0.27 - 0.45 * track if _outside.dot(_right) > 0.0 else angle * 0.78
			height += 0.08 * h
			aim = aim.lerp(hand, 0.14)
	eye = _foe.global_position + (_outside * sin(angle) - _forward * cos(angle)) * distance + Vector3.UP * height
	bank = role.lean * lerpf(-0.039, 0.021, track)
	_fit(face + Vector3.UP * 0.096 * h, body, 0.68)
	if role.giant():
		_fit(_foe.blade_tip.global_position, _foe.socket_shield_l.global_position, 0.66)
	elif role.family == Family.SWORD_SHIELD:
		_fit(hand, hand.lerp(_foe.blade_tip.global_position, 0.38), 0.76)
	emphasis = 0.83
	focus_depth = maxf(eye.distance_to(face), eye.distance_to(body)) + 0.20

func _fit(a: Vector3, b: Vector3, vertical: float) -> void:
	var axes := (Basis.looking_at(aim - eye, Vector3.UP) * Basis(Vector3.BACK, bank)).transposed()
	var space := maxf(_extent(axes * (a - eye), vertical), _extent(axes * (b - eye), vertical))
	lens = maxf(lens, minf(77.0, rad_to_deg(2.0 * atan(space))))

func conclude(beat: Finish, t: float, position: Vector3, target: Vector3, fov: float, aspect: float) -> void:
	# First stay with the actual diagonal / stab. Cut on the opponent
	# catching their breath, then on the hero committing the lead foot.
	_aspect = aspect
	eye = position
	aim = target
	lens = fov
	bank = 0.0
	emphasis = 0.0
	focus_depth = 0.0
	var role := beat.opponent
	var cut_in := role.accent * 0.43
	var cut_out := role.accent - 0.014
	var solo := t >= cut_in and t < cut_out
	response = 240.0 if solo != _portrait_live else 12.0
	_portrait_live = solo
	if t < cut_in:
		return
	var h := _foe.rig_height
	var face := _foe.hit_joint(Zone.HEAD)
	var hero := _hero.hit_joint(Zone.HEAD)
	var chest := _foe.spell_target()
	var high := role.giant()
	if solo:
		var move := smoothstep(cut_in, cut_out, t)
		var arc := 0.47 + 0.38 * move + 0.13 * role.lean
		if _foe._has_shield and _outside.dot(_right) > 0.0:
			arc = 0.20 - 0.52 * move
		eye = chest + (_outside * sin(arc) - _forward * cos(arc)) * h * (1.06 - 0.12 * move)
		eye.y = _foe.global_position.y + h * (0.65 - 0.22 * move if role.kneels() else 0.74)
		aim = chest.lerp(face, 0.39 + 0.19 * move)
		lens = 36.0
		bank = role.lean * (0.061 - 0.041 * move)
		_fit(face + Vector3.UP * 0.098 * h, chest, 0.65)
		focus_depth = maxf(eye.distance_to(chest), eye.distance_to(face)) + 0.13
		emphasis = 0.90
		return
	var give_way := smoothstep(role.answer_hit + 0.029, role.floor_beat() - 0.015, t)
	var commit := sin(PI * smoothstep(role.answer_hit - 0.16, role.answer_hit + 0.17, t))
	var through := smoothstep(0.34, role.answer_hit + 0.19, t)
	var angle := lerpf(1.16, 1.46 if high else 1.66, through) + 0.11 * role.lean
	var pivot := _hero.spell_target().lerp(chest, 0.54) + Vector3.UP * (0.11 * h)
	var point := beat.target()
	if point.is_finite():
		pivot = pivot.lerp(point, 0.23 * commit)
	var radius := maxf(2.75, 1.16 * h) + (0.23 if role.family == Family.POLEARM else 0.0)
	if role.id == "feral_troll":
		radius += 0.22 * h
		angle -= 0.21 * commit
	var low := role.reply in [Finish.Role.Reply.LOW, Finish.Role.Reply.RISE] or high
	var track := pivot + (_outside * sin(angle) - _forward * cos(angle)) * (radius - 0.32 * commit)
	track.y = _foe.global_position.y + (0.96 if low else 1.62) + 0.19 * role.lean * through
	eye = track.lerp(position, give_way)
	aim = pivot.lerp(target, give_way)
	# Continue a small movement through the settling of the last prop,
	# rather than stopping dead while the actors are still breathing.
	var settle := smoothstep(role.floor_beat() - 0.04, 1.0, t)
	eye += (aim - eye).normalized() * 0.24 * settle - _forward * 0.15 * role.lean * settle
	aim = aim.lerp(chest.lerp(_hero.spell_target(), 0.38), 0.28 * settle)
	bank = role.lean * 0.042 * commit
	lens = lerpf(42.0 - 2.5 * commit, fov, give_way)
	_fit(hero + Vector3.UP * 0.17, face + Vector3.UP * 0.12 * h, 0.66)
	if point.is_finite() and commit > 0.1:
		_fit(point, hero, 0.71)
	focus_depth = maxf(eye.distance_to(hero), eye.distance_to(face)) + 0.24
	emphasis = 0.64 * (1.0 - give_way)

func _anticipate(dt: float) -> void:
	# Reserve the whole parry window. At 120 Hz the pose also advances
	# between physics ticks; never run the accent past either clock.
	var read := _combat.parry_lead() if _move.parryable else READ_TIME
	var span := float(_move.windup) - read
	var elapsed := maxf(_foe._pose_time, float(_move.windup) - _combat.phase_timer)
	if span <= 0.065:
		return
	var t := clampf(elapsed / span, 0.0, 1.0)
	# A hammer must clear the stooped shoulders first. A false push
	# belongs much earlier, before the true hand starts to come through.
	var crest := 0.41
	match detail:
		Detail.HAMMER: crest = 0.57
		Detail.FEINT: crest = 0.32
		Detail.CHARGE: crest = 0.38
	var envelope := smoothstep(0.0, crest, t) * (1.0 - smoothstep(crest + 0.15, 1.0, t))
	# Suppress lens pumping on a short hasted move, but retain the cue.
	var force := 0.24 + 0.76 * smoothstep(0.09, 0.45, span)
	if not _featured:
		force *= 0.24 if detail in [Detail.SWEEP, Detail.EDGE] else 0.51
	emphasis = envelope * force
	# Catch up progressively as the lens opens; leave no small pan trying
	# to settle while the player must decide the direction of a parry.
	response = 32.0 + 88.0 * smoothstep(0.45, 0.94, t)
	if emphasis <= 0.0:
		return
	var face := _foe.hit_joint(Zone.HEAD)
	var torso := _foe.spell_target()
	var cue := _foe._telegraph_light.global_position
	var key := cue
	var truck := _portrait.x
	var lift := _portrait.y
	var advance := 0.66
	var split := 0.52
	var cant := 0.0
	var ratio := _portrait.z
	var lead := 0.115
	match detail:
		Detail.SHIELD:
			# Look over the outside rim into the gap between chin and boss.
			key = _foe.shield_contact(0.04)
			truck += 0.19
			lift -= 0.12
			cant = -0.032
			if _foe.archetype == Family.HEAVY_SHIELD:
				lead = -0.09
		Detail.KNEE:
			# Open a sightline past even a raised plate. The old low eye
			# made a chambered knee disappear behind the player's shield.
			truck += 1.10 + 0.32 * _plate + (0.56 if _hero._pose == "block" else 0.0)
			lift += 0.24
			advance = 1.14
			lead = 0.03
			split = 0.59
			cant = 0.047
		Detail.ELBOW, Detail.FIST:
			truck += 0.32
			lift += 0.20 if detail == Detail.FIST else -0.26
			split = 0.61
			cant = -0.041
		Detail.THRUST:
			# Keep the two grips in the plane of the shot, not end-on.
			key = _foe.socket_shield_l.global_position.lerp(_foe.socket_weapon_r.global_position, 0.30)
			truck += 0.47
			lift -= 0.21
			advance = 0.90
			cant = 0.036
		Detail.HAMMER, Detail.SWEEP:
			key = _foe.blade_base.global_position.lerp(_foe.blade_tip.global_position, 0.51)
			lift -= 0.24
			truck += 0.29
			advance = 0.89
			lead = 0.21
			split = 0.41
			cant = -0.039 if detail == Detail.HAMMER else 0.03
		Detail.CHARGE:
			# Counter the backstep with a long lens, then reveal the runway.
			key = torso
			advance = 0.42
			truck -= 0.14
			lift -= 0.19
			ratio -= 0.08
		Detail.EDGE, Detail.FEINT:
			var hilt := _foe.socket_shield_l if _foe._left_lead else _foe.socket_weapon_r
			key = hilt.global_position.lerp(cue, 0.54)
			var across := cos(EBTypes.dir_to_angle(_move.dir))
			truck += 0.20 * across + (0.24 if detail == Detail.FEINT else 0.0)
			lift += 0.14 * sin(EBTypes.dir_to_angle(_move.dir))
			cant = 0.041 * across - 0.014
			if _move.dir == D.DOWN or detail == Detail.FEINT:
				lead = 0.32
			# A stage-three enchanted finisher is still a normal, readable
			# technique. Bias the composition to its actual leading edge.
			if _combat.enemy_stage == 3 and _move.get("element", 0) and _move.get("beat") == Beat.FINISH:
				key = key.lerp(cue, 0.64)
				truck += 0.20
				lift -= 0.15
				split = 0.62
	var subject := face.lerp(key, split).lerp(torso, 0.16)
	if detail in [Detail.SWEEP, Detail.FEINT]:
		# Low axes and feinted hooks pass beside the knee before the
		# shoulder turns. Keep some space below the actual leading hand.
		subject.y -= 0.12 * smoothstep(0.7, 1.45, face.y - cue.y)
	if detail in [Detail.EDGE, Detail.FEINT] and _move.dir == D.DOWN:
		# Lead a vertical draw. The point rises faster than the filtered
		# palm, especially during a short third-stage false start.
		subject.y += 0.064 * _foe.rig_height
	# Let the point lead the frame; never whip the eye after the tip.
	var goal := subject - _outside * lead
	if detail in [Detail.SHIELD, Detail.SWEEP] and _aspect < 1.6:
		# The load step goes out towards the edge of a tablet display.
		# Reserve horizontal space only on the weapon side.
		var room := 1.0 - smoothstep(1.34, 1.60, _aspect)
		goal += _right * clampf((cue - goal).dot(_right), -0.52, 0.52) * room * 0.44
	_anchor = goal if not _anchor.is_finite() else _anchor.lerp(goal, 1.0 - exp(-dt * 20.0))
	var close := eye + eye.direction_to(_anchor) * advance + _outside * (truck + 0.17 * (t - 0.5)) + Vector3.UP * lift
	var roll := bank + cant * signf(_outside.dot(_right))
	var axes := (Basis.looking_at(_anchor - close, Vector3.UP) * Basis(Vector3.BACK, roll)).transposed()
	# Keep the face and actual warning inside the crop at any aspect.
	var half := _extent(axes * (face - close), 0.62)
	half = maxf(half, _extent(axes * (cue - close), 0.73))
	half = maxf(half, _extent(axes * (key - close), 0.76))
	var portrait_lens := maxf(lens * ratio, rad_to_deg(2.0 * atan(half)))
	# Smoothstep's peak speed is 1.5 times its mean. Budget the return
	# travel in degrees/second; don't cram a full lens pull into a fast jab.
	var budget := 108.0 * span * minf(crest, 0.85 - crest)
	eye = eye.lerp(close, emphasis)
	aim = aim.lerp(_anchor, emphasis)
	bank = lerpf(bank, roll, emphasis)
	lens = maxf(lens - budget * envelope, lerpf(lens, clampf(portrait_lens, 21.5, lens + 3.0), emphasis))
	focus_depth = maxf(eye.distance_to(face), eye.distance_to(key)) + 0.24

func _extent(local: Vector3, vertical: float) -> float:
	return maxf(absf(local.x) / (_aspect * 0.84), absf(local.y) / vertical) / maxf(0.15, -local.z)

func _player() -> void:
	var t := clampf(_hero._pose_time / maxf(0.01, _hero._pose_duration), 0.0, 1.0)
	var face := _hero.hit_joint(Zone.HEAD)
	var scale := 1.0 - 0.45 * _foe.inertia
	match _hero._pose:
		"parry", "push_off":
			var bind := smoothstep(0, 0.064, _hero._pose_time) * (1.0 - smoothstep(0.36, 0.96, t))
			_slide(_hero.clash_contact().lerp(_foe.hit_joint(Zone.HEAD), 0.24),
				Vector3(0.31, -0.12, 0.34), 3.8, bind * scale, 0.48)
		"block_hit", "guard_break":
			var absorb := sin(PI * smoothstep(0.0, 0.94, t))
			var heavy := _hero._pose == "guard_break"
			_slide(face.lerp(_hero.shield_contact(), 0.67), Vector3(0.15 + 0.13 * _plate, -0.14, -0.09),
				2.7, absorb * (1.0 if heavy else 0.62), 0.30)
		"hit_react":
			# Let the contact impulse land first. Then catch the receiver
			# recoiling, lower for a leg than for a blow to the helmet.
			var catch := sin(PI * smoothstep(0.03, 0.96, t))
			var wound := _hero.hit_joint(_hero.hit_zone)
			_slide(wound.lerp(_foe.spell_target(), 0.36), Vector3(0.15, 0.05, -0.24),
				-1.2, catch * _hero._hit_strength, 0.42)
		"dodge_l", "dodge_r":
			if not _combat.move_resolved or not _combat.consecutive_dodges or _hero.incoming_kind == Kind.TITAN_SMASH:
				return
			# Follow only the paid escape; moving with the initial button
			# press would disguise a wrong-side dodge and bend the read.
			var side := -1.0 if _hero._pose == "dodge_l" else 1.0
			var clear := sin(PI * t)
			eye += _right * (0.22 * side * clear) - _forward * (0.18 * clear)
			aim = aim.lerp(face.lerp(_foe.spell_target(), 0.66), 0.40 * clear)
			bank -= side * 0.035 * clear
			lens += 2.4 * clear
			response = 13.0
		"exec_stab":
			if _hero._stab_point.is_finite():
				var strike := smoothstep(0, 0.26, t) * (1.0 - smoothstep(0.42, 1.0, t))
				_slide(_hero.to_global(_hero._stab_point), Vector3(0.22, -0.08, 0.43),
					3.8, strike * scale, 0.61)
		"super_cast":
			var drive := smoothstep(0, 0.24, t) * (1.0 - smoothstep(0.44, 1.0, t))
			_slide(face.lerp(_hero.shield_contact(), 0.61), Vector3(0.52, -0.44, 0.82),
				4.0, drive, 0.69)
		"cast", "mend", "reforge":
			var release := sin(PI * smoothstep(0.0, 0.97, t))
			var hand := _hero.shield_contact() if _hero._pose == "reforge" else _hero.casting_hand()
			_slide(face.lerp(hand, 0.57), Vector3(0.35, 0.18, 0.56), 3.8, release, 0.58)
		"swing", "jump_finisher":
			if not _hero._counter_target.is_finite() or _combat.phase != Phase.BREAK_WINDOW:
				return
			var leap := _hero._pose == "jump_finisher"
			var cut := smoothstep(0.0, 0.31, t) * (1.0 - smoothstep(0.44, 0.94, t))
			var line := _hero.stroke_direction()
			var tilt := line.y * (0.22 if leap else 0.11)
			var turn := 0.24 if leap else 0.09
			# Give rapid reversals one continuous tracking shot. The impact
			# projection handles the kick, not another full lens change.
			eye += (_right * (-line.x * turn) + Vector3.UP * tilt) * cut * scale
			var edge := _hero.to_global(_hero._counter_target)
			aim = aim.lerp(edge.lerp(face, 0.33), cut * (0.34 if leap else 0.17))
			bank -= line.x * cut * (0.036 if leap else 0.013)
			response = 13.0

func _slide(target: Vector3, offset: Vector3, zoom: float, strength: float, split: float) -> void:
	eye += (_outside * offset.x + Vector3.UP * offset.y + _forward * offset.z) * strength
	aim = aim.lerp(target, split * strength)
	lens -= zoom * strength
	response = 19.0
