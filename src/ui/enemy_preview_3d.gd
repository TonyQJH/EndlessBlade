extends EBCharacterPreview3D

## A turntable and a pose clock, not a second battle. Only the selected
## opponent is mounted. No level changes, hit tests, rewards or battle RNG.
signal phase_changed
signal strike_started(kind: int)
signal progress_changed(fraction: float)

enum Phase { IDLE, WINDUP, STRIKE, RECOVERY, OPENING }
const Motion := EBEnemyCatalog.Motion

var phase := Phase.IDLE
var paused := false
var slow := false
var move_index := -1
var floor_fraction := 0.89
var _moves: Array = []
var _last := -1
var _evaded := false
var _remaining := 0.0
var _elapsed := 0.0
var _duration := 0.0
var _height := 0.0
var _floor_y := 0.0
var _low_edge := 0.0
var _mounts: Dictionary[Node3D, AABB] = {}
var _shadow := MeshInstance3D.new()
var _opening := EBIbIconButton.new()

func _ready() -> void:
	super()
	# Advance the skeleton exactly once, on the same clock as the cues.
	_rig.set_process(false)
	visibility_changed.connect(_on_visibility)
	_opening.kind = EBIbIconButton.IconKind.STAB_RETICLE
	_opening.size = Vector2(78, 78)
	_opening.hide()
	add_child(_opening)
	_opening.mouse_filter = MOUSE_FILTER_IGNORE
	# A soft footprint keeps the backstep readable even when paused in the
	# air. It lives on the stone, with no extra shadow map in the inspector.
	var falloff := GradientTexture2D.new()
	falloff.fill = GradientTexture2D.FILL_RADIAL
	falloff.fill_from = Vector2(0.5, 0.5)
	falloff.fill_to = Vector2(1.0, 0.5)
	falloff.gradient = Gradient.new()
	falloff.gradient.colors = PackedColorArray([Color.BLACK, Color(0, 0, 0, 0)])
	var ink := StandardMaterial3D.new()
	ink.albedo_texture = falloff
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var floor_mark := PlaneMesh.new()
	floor_mark.size = Vector2(1.12, 0.84)
	_shadow.mesh = floor_mark
	_shadow.material_override = ink
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.position.y = (_plinth.mesh as CylinderMesh).height * 0.5 + 0.003
	_plinth.add_child(_shadow)

func _place_shadow() -> void:
	var offset := _rig._cur_pivot_offset
	_shadow.position.z = offset.z / _plinth.scale.z
	var ink := _shadow.material_override as StandardMaterial3D
	ink.albedo_color.a = lerpf(0.82, 0.28, smoothstep(0, 0.42, offset.y))

func _on_visibility() -> void:
	if not is_visible_in_tree():
		stop()

func show_enemy(enemy: Dictionary) -> void:
	stop()
	_rig.apply_enemy_style(enemy)
	reset_view(0.04 if _rig._weapon_key == "boss_war_hammer" else 0.22)
	_rig.duel_opponent_height = EBSkinnedRig.PLAYER_HEIGHT
	_height = _rig.rig_height
	_plinth.scale = Vector3.ONE * (_height / EBSkinnedRig.PLAYER_HEIGHT)
	_plinth.position.y = -(_plinth.mesh as CylinderMesh).height * 0.5 * _plinth.scale.y
	# Leave the outer two thirds of the radius for the stance and boot tips.
	var radius := (_plinth.mesh as CylinderMesh).top_radius * _plinth.scale.z
	_rig.charge_stride_scale = radius / (3.0 * EBSkinnedRig.RETREAT_DISTANCE)
	_rig.advance_pose(0.30)
	_place_shadow()
	# Cache bounds in the hand/head frames. The back of a halberd, the
	# corners of a raised shield and a tall crest can all outrun the tip.
	_mounts.clear()
	for socket: Node3D in [_rig.socket_weapon_r, _rig.socket_shield_l, _rig.socket_helmet]:
		var local := socket.global_transform.affine_inverse()
		var box := AABB()
		for part: MeshInstance3D in socket.find_children("*", "MeshInstance3D", true, false):
			box = box.merge((local * part.global_transform) * part.get_aabb())
		if box.has_surface():
			_mounts[socket] = box
	_fit()

func _fit() -> void:
	if _height <= 0 or size.x <= 0 or size.y <= 0:
		return
	var center := Vector3.UP * (_height * 0.54)
	_cam.look_at_from_position(center + Vector3(0, 0.22, 2.6) * _height, center)
	_cam.size = _frame_size()
	_ground_camera()

func _ground_camera() -> void:
	# A wide sweep can double the orthographic extent. Re-centering on
	# the torso would lift the shadow into the sky. Keep it on the road,
	# reserving enough room below the boots for a low cut or pole butt.
	var rise := _floor_y + _cam.size * (floor_fraction - 0.5)
	_cam.v_offset = clampf(rise, 0.0, maxf(0.0, _low_edge + 0.48 * _cam.size))

func _frame_size() -> float:
	var ratio := size.y / maxf(size.x, 1.0)
	var width := 1.36 if _rig._model_key == "wraith" else (1.18 if _rig._model_key == "brute" else 1.04)
	var extent := _height * maxf(1.31, width * ratio)
	var view := _cam.global_transform.affine_inverse()
	_floor_y = (view * _turntable.global_position).y
	_low_edge = _floor_y
	for socket in _mounts:
		var box := (view * socket.global_transform) * _mounts[socket]
		_low_edge = minf(_low_edge, box.position.y)
		var right := maxf(absf(box.position.x), absf(box.end.x))
		# Leave room for the caption above the turntable.
		extent = maxf(extent, maxf(2.14 * right * ratio, maxf(-2.1 * box.position.y, 2.40 * box.end.y)))
	return extent

func play_moves(moves: Array, single := -1) -> void:
	if not is_visible_in_tree() or moves.is_empty() or single >= moves.size() or single < -1:
		return
	_moves = moves
	move_index = maxi(0, single)
	_last = single if single >= 0 else moves.size() - 1
	# Full chains show the unmodified offense. Only the single-move lesson
	# demonstrates what follows a successful dodge.
	_evaded = single >= 0 and moves[single].get("overreach", 0) != 0
	paused = false
	_elapsed = 0.0
	_duration = 0.0
	for i in range(move_index, _last + 1):
		var move: Dictionary = moves[i]
		_duration += move.windup + move.active + move.recovery
		if _evaded:
			_duration += Motion.OVERREACH if i == moves.size() - 1 else maxf(0.0, Motion.OVERREACH - move.recovery)
	_rig.play_pose("idle")
	_rig.advance_pose(0.30)
	_begin_move()
	progress_changed.emit(0.0)

func stop() -> void:
	_opening.hide()
	phase = Phase.IDLE
	paused = false
	move_index = -1
	_moves = []
	_evaded = false
	_remaining = 0.0
	_rig.play_pose("idle")
	phase_changed.emit()
	progress_changed.emit(0.0)

func _begin_move() -> void:
	phase = Phase.WINDUP
	_remaining = _moves[move_index].windup
	_rig.begin_windup(_moves[move_index])
	phase_changed.emit()

func _advance_phase() -> void:
	var move: Dictionary = _moves[move_index]
	match phase:
		Phase.WINDUP:
			phase = Phase.STRIKE
			_remaining = move.active
			_rig.begin_strike(move, _moves[move_index + 1] if move_index < _last else {})
			strike_started.emit(move.kind)
		Phase.STRIKE:
			# Follow-through is part of recovery, not extra time between moves.
			if _evaded and move_index < _moves.size() - 1:
				_show_miss(maxf(Motion.OVERREACH, move.recovery))
			else:
				phase = Phase.RECOVERY
				_remaining = move.recovery
		Phase.RECOVERY:
			if _evaded:
				_show_miss(EBCombatEngine.BREAK_DURATIONS[EBTypes.BreakKind.DODGE])
			elif move_index == _last:
				stop()
				return
			else:
				move_index += 1
				_begin_move()
				return
		Phase.OPENING:
			stop()
			return
	phase_changed.emit()

func _show_miss(pose_length: float) -> void:
	phase = Phase.OPENING
	_remaining = minf(pose_length, Motion.OVERREACH)
	_rig.begin_stagger(EBTypes.BreakKind.DODGE, pose_length)

func _process(delta: float) -> void:
	if _height <= 0 or not is_visible_in_tree():
		return
	if phase == Phase.IDLE:
		super(delta)
		_rig.advance_pose(delta)
	elif not paused:
		var left := delta * (0.5 if slow else 1.0)
		while left > 0.0 and phase != Phase.IDLE:
			var dt := minf(left, minf(_remaining, 1.0 / 60.0))
			_rig.advance_pose(dt)
			_remaining -= dt
			_elapsed += dt
			left -= dt
			if _remaining <= 0.000001:
				_advance_phase()
		if phase != Phase.IDLE:
			progress_changed.emit(_elapsed / _duration)
	_place_shadow()
	# Keep the whole swing in view at any user-selected yaw. Hold the
	# widest framing through a chain rather than pumping between strikes.
	var target := _frame_size()
	if target > _cam.size:
		_cam.size = target
	elif phase == Phase.IDLE:
		_cam.size = lerpf(_cam.size, target, 1.0 - exp(-delta * 5.0))
	_ground_camera()
	_show_opening()

func _show_opening() -> void:
	var ratio := Motion.opening_ratio(_rig._pose_time - Motion.RECOIL) if phase == Phase.OPENING else 0.0
	_opening.visible = ratio > 0.0
	if _opening.visible:
		var joint := _rig.stab_target(_moves[move_index].overreach)
		_opening.position = _cam.unproject_position(joint) * size / Vector2(_viewport.size) - _opening.size * 0.5
		_opening.charge_ratio = ratio
