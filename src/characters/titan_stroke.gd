extends RefCounted

## Giant attacks are blocked in the unturned stance (+Z towards the
## defender). A planted boot, not a drifting root, carries the weight.
## The shoulder leads, then elbow, then edge. Only the edge owns the
## impact path; it never samples the position of a dodging character.
const K := EBTypes.AttackKind
const D := EBTypes.Dir8
const Beat := EBEnemyCatalog.Motion.Beat
const Steps := preload("res://src/characters/duel_steps.gd")
const Stroke := preload("res://src/characters/enemy_stroke.gd")
enum Form { AXE, MAUL, BEARD, SWORD, TIDE, ANVIL, PISTON }

const FORMS := {
	"feral_troll": Form.AXE, "iron_golem": Form.MAUL, "plated_golem": Form.BEARD,
	"stone_titan": Form.SWORD, "tide_bearer": Form.TIDE, "gortoel": Form.ANVIL,
	"zero_mech": Form.PISTON,
}
## Chamber tilt, belt turn, lateral follow-through in metres, stance
## depth and fraction of the windup spent lifting the implement.
const STYLE := [
	[0.16, 0.83, 1.33, 0.46, 0.66], # A wide, loose, shoulder-led axe.
	[0.34, 0.59, 0.91, 0.32, 0.76], # Stone lifts from the knees.
	[0.26, 0.72, 1.21, 0.39, 0.71], # Draw the long bit behind the wrist.
	[0.45, 0.64, 1.27, 0.34, 0.62], # A high hanging sword guard.
	[0.04, 0.91, 1.17, 0.48, 0.73], # Short pendulum from a low stance.
	[0.47, 0.51, 0.85, 0.29, 0.77], # Hammer rests just above the elbow.
	[0.18, 0.58, 1.07, 0.37, 0.57], # Ratchet, lock, then a piston stroke.
]

var form := Form.MAUL
var _height := 3.2
var _shoe := 1.0
var _raise := 0.0
var _stride := 0.0
var _arc := 0.0
var _hip := 0.0
var _chamber := 0.0
var _next := 0.0
var _returning := false
var _intercept := 0.0
var _head_start := Vector3.ZERO
var _fist_start := Vector3.ZERO

var right: Vector3
var fore: Vector3
var blade: Vector3
var left: Vector3
var spare: Vector3
var spine: Vector3
var head: Vector3
var hips: float
var offset: Vector3
var turn: float
var speed: float
var shoulder: float
var target: Vector3
var contact_weight: float
var on_edge: float
var punching: bool
var dropping: bool
var side: float

func _init(id: String, height: float, blade_length: float) -> void:
	form = FORMS.get(id, Form.MAUL)
	var style: Array = STYLE[form]
	_height = height
	_shoe = height / 3.2
	_raise = style[0]
	_hip = style[1]
	_arc = style[2]
	_stride = style[3]
	_chamber = style[4]
	# A broad head strikes on its outer cheek. The swords can bind
	# farther down the cutting edge, especially against a raised plate.
	on_edge = 0.77 if form in [Form.SWORD, Form.PISTON] else 0.90
	if blade_length < 1.25:
		on_edge = 0.96

func prepare(rig: EBSkinnedRig, direction: int) -> void:
	_returning = rig._pose == "smash" and _next != 0.0 and direction != rig._pose_dir \
		and direction in [D.LEFT, D.RIGHT]

func release(rig: EBSkinnedRig) -> void:
	var edge := rig.get_blade_world_segment()
	_head_start = rig.to_local(edge[0].lerp(edge[1], on_edge))
	_fist_start = rig.socket_shield_l.position
	_intercept = clampf(rig._pose_time / rig._impact_time(), 0.0, 1.0) if rig._pose == "smash" else 0.0
	_next = 0.0

func follow(following: Dictionary) -> void:
	if following.get("kind") == K.TITAN_SMASH:
		_next = float(following.dir == D.LEFT) - float(following.dir == D.RIGHT)

func carry_into(bridge: Stroke) -> void:
	bridge.arm = right
	bridge.fore = fore
	bridge.blade = blade
	bridge.other = left
	bridge.other_fore = spare
	bridge.crouch = hips
	bridge.offset = offset
	bridge.yaw = turn
	bridge.spine = spine
	bridge.head = head

func _lift(t: float, beat: int) -> float:
	var end := _chamber - (0.09 if beat == Beat.RETURN else 0.0)
	if form == Form.PISTON:
		return 0.61 * smoothstep(0.035, 0.31, t) + 0.39 * smoothstep(0.38, end + 0.06, t)
	if form in [Form.MAUL, Form.ANVIL]:
		return 0.24 * smoothstep(0.02, 0.36, t) + 0.76 * smoothstep(0.25, end, t)
	return smoothstep(0.04, end, t)

func sample(rig: EBSkinnedRig, action: String, t: float, preparing: bool, impact: float, elapsed: float) -> void:
	punching = action in ["charge", "bash"]
	dropping = not punching and rig._pose_dir == D.DOWN
	side = -1.0 if rig._pose_dir == D.LEFT else 1.0
	var path_phase := elapsed / impact
	var phase := path_phase
	if action == "deflected" and phase < 1.0:
		# A late parry starts with the arm already in flight. Only the
		# remaining distance to the crossing belongs to the new path.
		phase = lerpf(_intercept, 1.0, phase)
	var draw := t if preparing else 1.0
	var load := _lift(draw, rig._beat)
	if _returning and not dropping and not punching:
		load = lerpf(0.63, 1.0, load)
	var tail := maxf(0.001, rig._pose_duration - impact)
	var recover := clampf((elapsed - impact) / tail, 0.0, 1.0)
	var checked := rig.guard_target.is_finite()
	var hit := rig.strike_connected
	var plant := smoothstep(0.66, 1.0, draw)
	# Accelerate from a readable hold. Heel plants before the edge moves.
	var drive := 0.17 * plant + 0.83 * smoothstep(0.0, 0.91, phase)
	var cut := smoothstep(0.06, 1.10, phase)
	var settle := smoothstep(0.45 if not dropping else 0.56, 1.0, recover)
	var through := smoothstep(0.96, 1.78, phase)
	var carry := 1.0 - settle
	var compression := sin(PI * smoothstep(0.01, 0.58, draw))
	var lean := -1.0 if punching else (0.52 if dropping else side)
	var reach := smoothstep(0.12, 1.03, phase)
	var step := _stride
	var brace := load * (1.0 - drive)
	var pressure := drive * carry
	var coast := through * carry * (-0.35 if checked else (0.30 if hit else 1.0))
	var bounce := sin(PI * smoothstep(1.0, 2.28, phase)) if checked else 0.0
	var twist := lean * _hip
	var shift := sin(PI * smoothstep(0.0, 0.89, phase))
	var sink := 0.25 if form in [Form.AXE, Form.TIDE] else 0.16
	speed = 17.0 if preparing and t < 0.54 else 38.0
	shoulder = (0.63 * load + 0.25 * compression) * carry
	if _returning:
		shoulder *= smoothstep(0.0, 0.22, draw)
	offset = Vector3(lean * (-0.16 * brace + 0.11 * coast - 0.09 * compression), 0,
		-0.22 * brace - 0.08 * compression + step * (0.68 * pressure + 0.22 * coast) - 0.11 * bounce)
	turn = twist * (-0.78 * brace + 0.37 * pressure + 0.45 * coast + 0.25 * shift)
	spine = Vector3(0.10 + 0.28 * compression + 0.34 * pressure + 0.12 * coast - 0.15 * bounce,
		0.14 + twist * (-0.46 * brace + 0.32 * pressure + 0.47 * coast), lean * (-0.13 * brace + 0.11 * coast))
	hips = -_shoe * (0.09 + 0.24 * compression + sink * brace + 0.28 * pressure + 0.07 * coast)
	target = Vector3.ZERO
	contact_weight = 0.0
	if punching:
		var range_z := rig.duel_spacing if rig.duel_spacing > 0 else 2.65
		var stride := clampf(range_z - 0.36 * _height - 0.24, 0.73, 1.31)
		_fist(rig, action == "charge", draw, load, phase, recover, reach, carry, stride)
		step = stride * 0.78
	elif dropping:
		_overhead(load, brace, cut, carry, bounce, coast)
	else:
		_sweep(load, brace, cut, carry, coast, bounce, draw)
	if not preparing:
		if checked:
			# The front rim is closer than the standing line. Check the
			# weight over the front knee rather than folding the elbow.
			offset.z -= (0.36 if punching else 0.39) * reach * carry
		_path(rig, path_phase, recover, checked, hit)
	if action != "charge":
		_plant(rig._steps, preparing, draw, phase, recover, step, lean)
	head = Vector3(-0.62 * spine.x + 0.10 * pressure, -0.74 * (spine.y + turn),
		-0.50 * spine.z + 0.06 * lean * bounce)

func _sweep(load: float, brace: float, cut: float, carry: float, coast: float, bounce: float, draw: float) -> void:
	var back := side < 0
	# One right-handed weapon. For the return bring the pommel across
	# the belt, elbow down. Do not mirror the shoulder through the chest.
	var upper := Vector3(0.28, -0.62, 0.78) if back else Vector3(-0.63, -0.69, -0.24)
	var lower := Vector3(0.72, 0.24, 0.63) if back else Vector3(-0.44, 0.18, 0.78)
	var edge := Vector3(0.80, _raise, 0.58) if back else Vector3(-0.83, _raise, 0.51)
	if form == Form.AXE and back:
		# Reach across with a bent forearm. Turning the whole body here
		# hides the axe and the eyes behind the near wing on the bridge.
		turn -= 0.38 * brace
		spine.y -= 0.32 * brace
		upper.x += 0.18
		lower.y += 0.14
		edge.z -= 0.28
	elif form == Form.SWORD:
		upper.y += 0.17
		lower.y += 0.26
	elif form == Form.TIDE:
		lower.y -= 0.10
		spine.x += 0.13 * brace
	elif form == Form.PISTON:
		upper.z += 0.23
		lower.y += 0.12
		edge.z -= 0.24
	elif form == Form.BEARD:
		upper.y += 0.17
		edge.y += 0.09
	elif form == Form.ANVIL:
		lower.y += 0.28
		upper.x -= 0.17
	var early := sin(PI * smoothstep(0.02, 0.72, draw)) * (0.34 if _returning else 1.0)
	right = Vector3(-0.46, -0.84, 0.20).lerp(upper, load)
	fore = Vector3(-0.20, -0.21, 0.91).lerp(lower, load)
	blade = Vector3(-0.41, 0.74, 0.37).lerp(edge, load)
	blade.y -= 0.28 * early
	fore.z += 0.27 * early
	right = right.lerp(Vector3(-0.43, -0.53, 0.78), cut)
	fore = fore.lerp(Vector3(0.25, -0.24, 0.90), cut)
	blade = blade.lerp(Vector3(0.30, -0.36, 0.91), smoothstep(0.08, 1.0, cut))
	right.x += side * (0.62 * coast - 0.21 * bounce)
	fore.x += side * 0.67 * coast
	blade.x += side * 1.08 * coast
	blade.y += 0.57 * bounce - 0.15 * coast
	# Fold the spare elbow against the ribs on the way in. Throw it
	# behind the shoulder to brake the turn, never a horizontal T-pose.
	left = Vector3(0.43, -0.78, -0.16 + 0.63 * brace * side - 0.33 * cut)
	spare = Vector3(-0.43 + 0.78 * cut, 0.46 - 0.82 * cut, 0.78)
	if back:
		left.x += 0.20 * brace
		spare = spare.lerp(Vector3(0.50, 0.28, 0.64), brace)
	# At a true change of direction the next chamber is already on the
	# exit side. Avoid a trip back to the standing mark and a second windup.
	var link := 0.0 if cut == 0.0 or _next != side else (1.0 - carry) * 0.73
	right = right.lerp(Vector3(-0.45 + side * 0.54 * link, -0.83, 0.28 + 0.45 * link), 1.0 - carry)
	fore = fore.lerp(Vector3(-0.21 + side * 0.91 * link, -0.18, 0.92), 1.0 - carry)
	blade = blade.lerp(Vector3(-0.46, 0.78, 0.34).lerp(Vector3(side, -0.07, 0.6), link), 1.0 - carry)
	# Bring the pommel home low. A direct interpolation from the far
	# hip to high guard lifts the head straight across the face.
	var fold := sin(PI * carry) * (1.0 - link)
	if form == Form.AXE:
		# The hooked beard swings wide of the horn on the way back.
		var wide := (1.0 - carry) * (1.0 - link)
		right.x -= 0.32 * wide
		blade.x -= 0.52 * wide
		blade.y -= 0.29 * wide
	elif form == Form.TIDE:
		spine.x -= 0.19 * maxf(0.0, coast)
		hips += 0.08 * maxf(0.0, coast)
	right.y -= 0.26 * fold
	fore.y -= 0.37 * fold
	blade.y -= 0.68 * fold
	blade.x -= 0.24 * fold
	spine.x -= 0.14 * fold
	turn += side * 0.45 * link

func _overhead(load: float, brace: float, cut: float, carry: float, bounce: float, coast: float) -> void:
	# First roll the haft up past the shoulder. The elbow stays in
	# front and below the fist, the counter-arm clears the face.
	var high := (1.0 - cut) * load
	var low := 1.0 - carry
	var backswing := 0.60 if form == Form.PISTON else (0.84 if form in [Form.MAUL, Form.ANVIL] else 0.98)
	var rise := 0.19 if form == Form.SWORD else (0.02 if form == Form.TIDE else 0.10)
	right = Vector3(-0.38, -0.78, 0.39).lerp(Vector3(-0.42, rise, 0.83), load)
	fore = Vector3(-0.13, -0.13, 0.92).lerp(Vector3(0.28, 0.87, 0.45), load)
	blade = Vector3(-0.43, 0.78, 0.24).lerp(Vector3(0.28, 0.80, -backswing), load)
	right = right.lerp(Vector3(-0.21, -0.57, 0.90), cut)
	fore = fore.lerp(Vector3(0.32, -0.43, 0.88), cut)
	blade = blade.slerp(Vector3(0.18, -0.31, 0.96), smoothstep(0.0, 1.0, cut))
	blade.y -= 0.61 * coast
	blade.y += 0.78 * bounce
	right.y -= 0.45 * coast
	right.y += 0.29 * bounce
	fore.y -= 0.28 * coast
	left = Vector3(0.61 + 0.22 * high, -0.77, 0.39 - 0.25 * high - 0.68 * cut)
	spare = Vector3(0.29 + 0.18 * high, -0.51, 0.80 - 0.54 * cut)
	offset.x -= 0.10 * brace - 0.08 * coast
	offset.z -= 0.16 * brace
	turn += 0.17 * (brace - coast)
	spine.x += -0.26 * brace + 0.28 * cut * carry + 0.27 * coast
	hips += (0.10 * brace - 0.16 * coast) * _shoe
	if low > 0.0:
		var drag := sin(low * PI)
		right = right.lerp(Vector3(-0.45, -0.84, 0.21), low)
		fore = fore.lerp(Vector3(-0.23, -0.21, 0.86), low)
		blade = blade.lerp(Vector3(-0.54, 0.77, 0.43), low)
		blade.x -= 0.53 * drag
		blade.y -= 0.38 * drag
		fore.y -= 0.28 * drag
		spine.x += 0.08 * drag

func _fist(rig: EBSkinnedRig, charge: bool, draw: float, load: float, phase: float,
		recover: float, reach: float, carry: float, forward: float) -> void:
	# A close punch from the rear hip, not another overhead hammer.
	var drive := reach * carry
	var cock := load * (1.0 - reach)
	var guard := Vector3(-0.35, 0.41, 0.87)
	left = Vector3(0.40, -0.76, 0.28).lerp(Vector3(0.62, -0.55, -0.42), cock)
	left = left.lerp(Vector3(0.03, -0.61, 0.87), drive)
	spare = guard.lerp(Vector3(-0.11, -0.45, 0.94), drive)
	right = Vector3(-0.38, -0.85, 0.32 - 0.62 * drive)
	fore = Vector3(-0.18, -0.21 + 0.32 * cock, 0.85 - 0.34 * drive)
	blade = Vector3(-0.55, 0.75, 0.45).lerp(Vector3(-0.58, -0.09, -0.88), drive)
	turn += 0.21 * cock - 0.20 * drive
	spine.x += 0.14 * drive
	hips -= 0.09 * drive
	offset.z += (forward - _stride * 0.68) * drive
	if not charge:
		return
	# Drop-step backwards (rear, lead), brace low and pass the rear
	# leg through on the rush. Neither foot leaves on the same beat.
	offset.z = rig._steps.rush(draw, phase, recover, forward, rig.charge_stride_scale) * carry
	offset.x = (0.13 * cock - 0.12 * reach) * carry
	spine.x += 0.36 * cock + 0.13 * drive
	hips -= _shoe * (0.18 * cock + 0.12 * drive)
	turn -= 0.21 * drive
	left = left.lerp(Vector3(0.01, -0.41, 0.94), load * carry)
	spare = spare.lerp(Vector3(-0.78, 0.31, 0.32), load * carry)
	blade = blade.lerp(Vector3(-0.47, 0.20, -0.92), load * carry)

func _plant(steps: Steps, preparing: bool, draw: float, phase: float, recovery: float, step: float, lean: float) -> void:
	steps.active = true
	var brace := smoothstep(0.03, 0.36, draw)
	var plant := smoothstep(0.56, 0.96, draw)
	var rear := smoothstep(0.17, 1.07, phase) if punching else smoothstep(0.78, 1.55, phase)
	var reset := smoothstep(0.38, 0.65, recovery)
	var gather := smoothstep(0.66, 0.995, recovery)
	var lead := Vector3(0.085 + 0.045 * lean, 0, step)
	if punching:
		lead.z *= 0.54 + 0.46 * smoothstep(0.0, 0.54, phase)
	var trail := Vector3(-0.075, 0, -0.17)
	if preparing:
		steps.lead = steps._front_start.lerp(lead, plant)
		steps.trail = steps._rear_start.lerp(trail, brace)
	else:
		steps.lead = lead * (1.0 - gather)
		steps.trail = trail.lerp(Vector3(-0.15, 0, step * (1.02 if punching else 0.36)), rear) * (1.0 - reset)
		if punching:
			steps.lead.y += 0.09 * sin(PI * smoothstep(0, 0.54, phase))
	steps.lead.y += _shoe * (0.133 * sin(PI * plant) + 0.090 * sin(PI * gather))
	steps.trail.y += _shoe * (0.086 * sin(PI * brace) + 0.075 * sin(PI * rear) + 0.048 * sin(PI * reset))

func _path(rig: EBSkinnedRig, phase: float, recover: float, checked: bool, hit: bool) -> void:
	var h := rig.duel_opponent_height if rig.duel_opponent_height > 0.0 else rig.PLAYER_HEIGHT
	var range_z := rig.duel_spacing if rig.duel_spacing > 0 else 2.65
	var center := Vector3(0.0, h * 0.68, range_z - h * 0.12)
	if rig._standing_target.is_finite():
		center = rig._standing_target
	if checked:
		center = rig.to_local(rig.guard_target)
	var travel := minf(phase, 1.0)
	var u := travel * travel * (1.60 - 0.60 * travel)
	var exit := smoothstep(1.16 if checked else 1.0, 1.96, phase)
	contact_weight = smoothstep(0.02, 0.73, phase) * (1.0 - smoothstep(0.31, 0.76, recover))
	if punching:
		target = _fist_start.lerp(center, u)
		target.y += 0.18 * sin(PI * u)
		if checked:
			target += Vector3(0.08, 0.10, -0.28) * exit
		else:
			target += Vector3(0.12, -0.13, 0.12) * exit * (0.38 if hit else 1.0)
		return
	# Sweep an arc instead of pulling a straight line to the torso.
	# Stay on the same side of the plate on a block. A miss continues
	# across the vacated stance; only a vertical strike digs into stone.
	var pivot := Vector3(0.0, _height * (0.63 if dropping else 0.46), 0.0)
	target = pivot + (_head_start - pivot).slerp(center - pivot, u)
	if phase <= 1.0:
		return
	if checked:
		# A long sword catches partway down the edge. Withdraw the
		# protruding point as well, so it can't hang over the helmet.
		var withdraw := 0.24 + (1.0 - on_edge) * rig.blade_tip.position.length()
		target += Vector3(-0.36 * side, 0.31 if dropping else 0.17, -withdraw) * exit
	elif dropping:
		var sink := smoothstep(1.0, rig.SLAM_LANDING, phase)
		var floor_height := 0.27 if form == Form.MAUL else 0.16
		var end := Vector3(-0.12, floor_height, center.z - 0.29)
		target = center.lerp(end, sink * (0.40 if hit else 1.0))
		contact_weight = 1.0 - smoothstep(0.42, 0.83, recover)
	else:
		var pass_by := 1.0 - pow(1.0 - clampf((phase - 1.0) / 1.03, 0, 1), 2.0)
		pass_by *= 0.37 if hit else 1.0
		target += Vector3(side * _arc * pass_by, -0.19 * pass_by, -0.77 * pass_by * pass_by)
