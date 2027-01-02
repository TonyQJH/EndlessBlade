extends RefCounted

## Local metres relative to the two standing marks. Root travel belongs
## to the model, never to the colliders or the gesture/target coordinates.
const Kind := EBTypes.AttackKind
const Family := EBTypes.EnemyArchetype
const Cast := preload("res://src/combat/duel_performance.gd")
const Beat := EBEnemyCatalog.Motion.Beat

# Targets of the front and rear boots in the unturned stance. Their
# lift and travel are independent: a planted foot waits for the hips.
var lead := Vector3.ZERO
var trail := Vector3.ZERO
var active := false
var _start_z := 0.0
var _front_start := Vector3.ZERO
var _rear_start := Vector3.ZERO

func arrive(t: float, role: Cast, hero: bool) -> void:
	active = true
	var distance := 0.40 if hero else role.approach
	var first := smoothstep(0.08, Cast.PLANT, t)
	var second := smoothstep(0.235, 0.41, t)
	lead = Vector3(0, 0.093 * sin(PI * first), -distance * (1.0 - first))
	trail = Vector3(0, 0.082 * sin(PI * second), -distance * (1.0 - second))
	if not hero and role.family == Family.DUAL_BLADE:
		lead.x -= role.lean * 0.29 * (first - smoothstep(0.69, 0.93, t))
	if not hero and role.taunt in [Cast.Sign.FLINCH, Cast.Sign.PROD, Cast.Sign.QUAKE]:
		var feint := smoothstep(0.714, 0.819, t)
		var out := smoothstep(0.86, 0.975, t)
		lead.z += 0.26 * (feint - out)
		lead.y += 0.068 * (sin(PI * feint) + sin(PI * out))
	if hero and role.giant():
		var step := smoothstep(0.46, Cast.ANSWER, t)
		var back := smoothstep(0.77, 1.0, t)
		trail.z -= 0.23 * (step - back)
		trail.y += 0.057 * (sin(PI * step) + sin(PI * back))

func closing(time: float, root: Vector3, side: float, distance: float) -> void:
	active = true
	var front := smoothstep(-0.78, -0.15, time)
	var back := smoothstep(-0.56, 0.07, time)
	var leave := smoothstep(0.29, 0.93, time)
	var gather := smoothstep(0.19, 0.73, time)
	# Move first on the lead foot, brake on it while the rear catches up,
	# reverse the order on the way out. Targets are marks, not hip offsets.
	var rest := minf(0.0, root.z)
	lead = Vector3(root.x + 0.08 * side, 0.10 * sin(PI * front) + 0.08 * sin(PI * leave),
		lerpf(rest, distance + 0.12, front - leave))
	trail = Vector3(root.x - 0.12 * side, 0.08 * sin(PI * back) + 0.10 * sin(PI * gather),
		lerpf(rest, maxf(0.0, distance - 0.27), back - gather))

func measure(seconds: float, player: bool, guard: float, incoming: float, mass: float) -> Vector3:
	# Probe with the front boot, rock onto the back heel, gather. On an
	# incoming tell, yield the line instead of walking into the weapon.
	active = true
	var period := (1.03 if player else 1.23) + 0.47 * mass
	var t := fposmod(seconds / period, 1.0)
	var forward := smoothstep(0.0, 0.24, t)
	var retreat := smoothstep(0.44, 0.74, t)
	var pressure := forward - retreat
	var read := smoothstep(0.02, 0.48, incoming)
	var length := (0.23 if guard > 0.0 else 0.15) * (1.0 - 0.30 * mass)
	var set_foot := sin(PI * forward) + sin(PI * retreat)
	lead = Vector3(0.035 * pressure, 0.045 * set_foot, length * pressure) * (1.0 - read)
	trail = Vector3(0, 0.046 * sin(PI * read), -0.14 * read)
	lead.z += guard
	trail.z += maxf(0.0, guard - 0.24)
	var sway := sin(TAU * t) * (1.0 - read)
	return Vector3(0.046 * sway, -0.042 * set_foot, (length * pressure + 0.044 * sway) * (1.0 - read) - 0.10 * read)

func start_cut(z: float) -> void:
	# A queued return can begin before the old step has come back. Keep
	# both boots and the remaining reach, including across a hit stop.
	_start_z = maxf(0.0, z)
	_front_start = lead if active else Vector3.BACK * _start_z
	_rear_start = trail if active else Vector3.BACK * maxf(0.0, _start_z - 0.24)

func start_recoil(position: Vector3) -> void:
	# Preserve the supporting shoe across a second hit during recovery.
	_front_start = lead.slide(Vector3.UP) if active else position.slide(Vector3.UP)
	_rear_start = trail.slide(Vector3.UP) if active else position.slide(Vector3.UP)

func recoil(t: float, lateral: float, force: float, guarded: bool) -> void:
	active = true
	# The rear boot catches the load after the shoulder is hit. The front
	# stays planted, then gathers only if the hit actually gave ground.
	var brace := smoothstep(0.07, 0.38, t)
	var recover := smoothstep(0.60, 0.98, t)
	var trail_step := Vector3(0.16 * lateral, 0, -0.33) * force
	trail = _rear_start.lerp(trail_step, brace).lerp(Vector3.ZERO, recover)
	trail.y = (0.043 * sin(PI * brace) + 0.032 * sin(PI * recover)) * force
	var gather := smoothstep(0.34, 0.73, t)
	lead = _front_start.lerp(Vector3.ZERO, gather)
	if not guarded:
		lead.y += 0.063 * sin(PI * gather) * force

func cut(t: float, contact: float, distance: float, root_z: float, guard: float) -> float:
	active = true
	var chase := smoothstep(0.37, 1.05, distance - _start_z)
	var plant := smoothstep(0.0, contact - 0.05, t)
	var back := smoothstep(0.64, 0.99, t)
	var follow := smoothstep(lerpf(contact - 0.04, 0.025, chase), contact + lerpf(0.20, 0.035, chase), t)
	var recover := smoothstep(0.54, 0.91, t)
	lead = _front_start.lerp(Vector3(0.072, 0, distance + 0.12), plant).lerp(Vector3.BACK * guard, back)
	lead.y += 0.096 * sin(PI * plant) + 0.061 * sin(PI * back)
	trail = _rear_start.lerp(Vector3.BACK * maxf(0.0, distance - 0.32), follow)
	trail = trail.lerp(Vector3.BACK * maxf(0.0, guard - 0.24), recover)
	trail.y += (0.052 + 0.084 * chase) * sin(PI * follow) + 0.06 * sin(PI * recover)
	# Keep the contact position exact. Only change where the stroke begins
	# and ends; the free hand, edge solver and combat timer need no delay.
	var free := 1.0 - clampf(root_z / maxf(0.01, distance), 0.0, 1.0)
	return free * (_start_z if t < contact else guard)

## A slash has a hip path even with a blade long enough to reach without
## a lunge. Put the arc before the final read and let the actual limb or
## blade solver own contact. Y is a knee bend, not levitation.
static func chamber(kind: int, family: int, beat: int, direction: int, elapsed: float, duration: float, mass: float) -> Vector3:
	var span := maxf(0.08, duration - EBCombatEngine.PARRY_LEAD)
	var t := clampf(elapsed / span, 0.0, 1.0)
	var side := cos(EBTypes.dir_to_angle(direction))
	if absf(side) < 0.1:
		side = -1.0 if kind in [Kind.KICK, Kind.BASH] else 1.0
	var path := Vector3(-0.17 * side, -0.10, -0.31)
	match family:
		Family.DUAL_BLADE: path = Vector3(0.24 * side, -0.12, -0.23)
		Family.POLEARM: path = Vector3(-0.18 * side, -0.115, -0.43)
		Family.HEAVY_SHIELD: path = Vector3(-0.145 * side, -0.16, -0.34)
	match kind:
		Kind.THRUST: path = Vector3(-0.16, -0.14, -0.49)
		Kind.KICK: path = Vector3(-0.07, -0.08, -0.25)
		Kind.BASH: path.x = 0.15
		Kind.STEPBACK_CHARGE: return Vector3.ZERO
	var force := (0.68 if beat == Beat.RETURN else 1.0) * smoothstep(0.09, 0.47, span)
	var low := sin(PI * smoothstep(0.0, 0.86, t))
	var load := sin(PI * smoothstep(0.0, 0.94, t))
	var arc := sin(PI * smoothstep(0.0, 1.0, t))
	return path * Vector3(arc, low, load) * force * (1.0 - 0.22 * mass)

func start_attack() -> void:
	# Keep the foot that is already carrying the fighter when a draw is
	# interrupted, or when a release follows a shortened windup.
	_front_start = lead if active else Vector3.ZERO
	_rear_start = trail if active else Vector3.ZERO

## Return the belt's distance along the same runway as the two soles.
## The caller owns how far the shoulder pitches over the front knee.
func rush(draw: float, phase: float, recovery: float, distance: float, scale: float) -> float:
	active = true
	var back := smoothstep(0.0, 0.32, draw)
	var pull := smoothstep(0.32, 0.66, draw)
	# Both soles have to carry the crouch at the end of the retreat.
	# Front foot plants first, then the rear digs in just before impact.
	var set_off := smoothstep(0.0, 0.49, phase)
	var overtake := smoothstep(0.49, 0.99, phase)
	var brake := smoothstep(0.30, 0.62, recovery)
	var leave := smoothstep(0.64, 0.99, recovery)
	var start := minf(scale, 1.0)
	trail = _rear_start.lerp(Vector3(-0.12, 0, -0.97 * start), back)
	lead = _front_start.lerp(Vector3(0.14, 0, -0.55 * start), pull)
	lead = lead.lerp(Vector3(0.09, 0, distance * 0.79 * scale), set_off) * (1.0 - leave)
	trail = trail.lerp(Vector3(-0.15, 0, (distance + 0.07) * scale), overtake) * (1.0 - brake)
	trail.y = 0.12 * sin(PI * back) + 0.18 * sin(PI * overtake) + 0.10 * sin(PI * brake)
	lead.y = 0.14 * sin(PI * pull) + 0.19 * sin(PI * set_off) + 0.11 * sin(PI * leave)
	var retreat := smoothstep(0.05, 0.62, draw)
	var push := smoothstep(0.73, 1.0, draw)
	var sprint := smoothstep(0.0, 1.04, phase)
	var give := 0.17 * sin(PI * smoothstep(0.96, 1.87, phase))
	return (lerpf(-0.96 * retreat + 0.28 * push, distance, sprint) + give) * scale

func strike(t: float, phase: float, preparing: bool, distance: float, load_step: float, side: float) -> void:
	active = true
	# Targets are marks on the floor, not a fraction of the animated
	# hips. Following root.z each frame made a planted shoe slide through
	# the entire thrust, even during the opponent's reaction window.
	var front := Vector3(0.055 * side, 0, distance + 0.12)
	var rear := Vector3(-0.035 * side, 0, maxf(0.0, distance - 0.34))
	if preparing:
		var load := smoothstep(0.0, 0.32, t)
		var stride := smoothstep(0.22, 0.69, t)
		var push := smoothstep(0.51, 0.91, t)
		var set_back := Vector3(-0.042 * side, 0, -0.10)
		var gather := maxf(0.0, distance * load_step - 0.42)
		trail = _rear_start.lerp(set_back, load).lerp(Vector3.BACK * gather, push)
		trail.y += 0.052 * sin(PI * load) + 0.045 * sin(PI * push)
		front.z = distance * load_step + 0.10
		lead = _front_start.lerp(front, stride)
		lead.y += 0.085 * sin(PI * stride)
	else:
		var drive := smoothstep(0.0, 0.74, phase)
		var drag := smoothstep(0.53, 1.42, phase)
		var recover := smoothstep(0.57, 0.98, t)
		var leave := smoothstep(0.44, 0.83, t)
		var chase := smoothstep(0.025, 0.27, front.distance_to(_front_start))
		lead = _front_start.lerp(front, drive).lerp(Vector3.ZERO, recover)
		trail = _rear_start.lerp(rear, drag).lerp(Vector3.ZERO, leave)
		lead.y += 0.075 * chase * sin(PI * drive) + 0.069 * sin(PI * recover)
		trail.y += 0.064 * sin(PI * drag) + 0.046 * sin(PI * leave)
