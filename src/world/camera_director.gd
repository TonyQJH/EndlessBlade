class_name EBCameraDirector
extends Node3D

## Seamlessly blends between:
##  - Third-person SpringArm exploration follow behind knight
##  - Over-the-shoulder duel framing sized to the opponent
##  - God King Phase 2 intense zoomed duel framing
##  - Dramatic 2/3 HP & 1/3 HP mid-battle cutscene low-angle sweeps
##  - Tight Clash / Stab / 0 HP Death Execution camera orbits + combat trauma shake

enum CamMode { EXPLORE, DUEL, DUEL_ZOOMED, CLASH_ZOOM, CUTSCENE, EXECUTION }

const DUEL_DISTANCE := 2.65

var camera: Camera3D = null
var _spring_pivot: Node3D = null
var _spring_arm: SpringArm3D = null
var _eye_ray := PhysicsRayQueryParameters3D.new()
var _follow_target: Node3D = null

var mode: int = CamMode.EXPLORE
var yaw: float = 0.0
var pitch: float = -0.24

var _duel_cam_pos: Vector3 = Vector3.ZERO
var _duel_look_at: Vector3 = Vector3.ZERO
var _duel_fov := 46.0
var _duel_key: SpotLight3D
var _zoom_cam_pos: Vector3 = Vector3.ZERO
var _zoom_look_at: Vector3 = Vector3.ZERO
var _clash_cam_pos: Vector3 = Vector3.ZERO
var _clash_look_at: Vector3 = Vector3.ZERO
var _cutscene_center: Vector3 = Vector3.ZERO
var _cutscene_fwd: Vector3 = Vector3.FORWARD
var _cutscene_right: Vector3 = Vector3.RIGHT
var _cutscene_height: float = 2.0
var _cutscene_clock: float = 0.0

var _shake_trauma: float = 0.0
var _shake_phase: float = 0.0
var _blend_speed: float = 7.5

func _ready() -> void:
	_spring_pivot = Node3D.new()
	add_child(_spring_pivot)

	_spring_arm = SpringArm3D.new()
	_spring_arm.spring_length = 4.2
	_spring_arm.collision_mask = 1
	_spring_arm.margin = 0.25
	_spring_pivot.add_child(_spring_arm)

	camera = Camera3D.new()
	camera.fov = 54.0
	camera.near = 0.1
	camera.far = 180.0
	camera.current = true
	add_child(camera)

	# Moonlit steel specular rim fill riding with camera so realistic plate armor gleams vividly!
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.80, 0.88, 1.0)
	rim.light_energy = 2.1
	rim.omni_range = 15.0
	rim.shadow_enabled = false
	rim.position = Vector3(0.6, 0.9, -0.4)
	camera.add_child(rim)

	# A soft key from the weapon side makes the palm readable even under
	# a dungeon ceiling. It stays fixed in the room during camera movement.
	_duel_key = SpotLight3D.new()
	_duel_key.light_color = Color(1.0, 0.90, 0.78)
	_duel_key.spot_angle = 51.0
	_duel_key.spot_range = 7.0
	_duel_key.visible = false
	add_child(_duel_key)

func attach_player(player: Node3D) -> void:
	_follow_target = player
	_spring_arm.clear_excluded_objects()
	_eye_ray.collision_mask = _spring_arm.collision_mask
	_eye_ray.exclude = []
	if player is CollisionObject3D:
		_spring_arm.add_excluded_object(player.get_rid())
		_eye_ray.exclude = [player.get_rid()]
	yaw = 0.0
	pitch = -0.22
	_snap_explore()

func _snap_explore() -> void:
	if _follow_target == null:
		return
	_spring_pivot.global_position = _follow_target.global_position + Vector3(0.0, 1.78, 0.0)
	_spring_pivot.rotation = Vector3(pitch, yaw, 0.0)
	var target_pos: Vector3 = _spring_arm.to_global(Vector3(0.32, 0.12, _spring_arm.get_hit_length()))
	camera.global_position = target_pos
	camera.look_at(_follow_target.global_position + Vector3(0.0, 1.48, 0.0), Vector3.UP)

func apply_look_delta(delta: Vector2, invert_y: bool = false) -> void:
	if mode != CamMode.EXPLORE:
		return
	yaw -= delta.x * 0.0055
	var y_sign: float = 1.0 if invert_y else -1.0
	pitch = clampf(pitch + delta.y * 0.0045 * y_sign, -0.78, 0.36)

func _eye_offset(away: Vector3, giant: float) -> Vector3:
	return (away * (1.40 + 0.16 * giant)
		+ Vector3.UP.cross(away) * (1.95 + 0.39 * giant)
		+ Vector3.UP * (1.75 + 0.44 * giant))

## Entering from an arbitrary side of a bridge, gate or pillar can put the
## camera outside the room. Choose the closest clear angle once, at entry.
func duel_position(approach: Vector3, enemy_pos: Vector3, enemy_height: float) -> Vector3:
	var away := (approach - enemy_pos).slide(Vector3.UP)
	away = away.normalized() if away.length_squared() > 0.04 else Vector3.BACK
	var giant := smoothstep(2.22, 3.45, enemy_height)
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	if _follow_target is CollisionObject3D:
		ray.exclude = [_follow_target.get_rid()]
	for angle in [0, 20, -20, 40, -40, 60, -60, 90, -90, 120, -120, 150, -150, 180]:
		var dir := away.rotated(Vector3.UP, deg_to_rad(angle))
		var spot := enemy_pos + dir * DUEL_DISTANCE
		var eye := spot + _eye_offset(dir, giant)
		ray.from = spot + Vector3.UP * 0.5
		ray.to = spot - Vector3.UP * 0.16
		if space.intersect_ray(ray).is_empty():
			continue
		ray.from = enemy_pos + Vector3.UP * 0.82
		ray.to = spot + dir * 0.43 + Vector3.UP * 0.82
		if not space.intersect_ray(ray).is_empty():
			continue
		ray.to = eye + ray.from.direction_to(eye) * 0.25
		if not space.intersect_ray(ray).is_empty():
			continue
		ray.from = spot + Vector3.UP * 1.15
		if space.intersect_ray(ray).is_empty():
			return spot
	return enemy_pos + away * DUEL_DISTANCE

## Separate the player's blade from the opponent's face. Reserve the space
## above the opponent's weapon for the windup, below the fixed HUD.
func enter_duel(player_pos: Vector3, enemy_pos: Vector3, enemy_height := 2.2, weapon_length := 1.1) -> void:
	var to_enemy: Vector3 = (enemy_pos - player_pos)
	to_enemy.y = 0.0
	if to_enemy.length_squared() < 0.01:
		to_enemy = Vector3(0.0, 0.0, -1.0)
	var fwd: Vector3 = to_enemy.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()

	var giant := smoothstep(2.22, 3.45, enemy_height)
	var reach := clampf(weapon_length - enemy_height * 0.56, 0.0, 1.0)
	var aim := enemy_height * (0.64 + 0.05 * giant) + reach * 0.13
	_duel_cam_pos = player_pos + _eye_offset(-fwd, giant)
	_duel_look_at = enemy_pos - right * (1.04 + 0.24 * giant) + Vector3.UP * aim
	_duel_fov = 45.0 + 10.5 * giant + 3.5 * reach
	_zoom_cam_pos = _duel_cam_pos + fwd * 0.18 - right * 0.12
	_zoom_look_at = _duel_look_at + Vector3.UP * 0.09

	_duel_key.light_energy = 4.2 + giant * 2.8
	_duel_key.look_at_from_position(enemy_pos - fwd * 2.25 - right * 1.5 + Vector3.UP * (enemy_height + 0.48),
		enemy_pos + Vector3.UP * (enemy_height * 0.61))
	_duel_key.visible = true

	var mid: Vector3 = player_pos.lerp(enemy_pos, 0.5)
	_clash_cam_pos = mid + right * 1.95 - fwd * 0.45 + Vector3(0.0, 1.48, 0.0)
	_clash_look_at = mid + Vector3(0.0, 1.38, 0.0)

	_cutscene_center = enemy_pos
	_cutscene_fwd = fwd
	_cutscene_right = right
	_cutscene_height = enemy_height
	mode = CamMode.DUEL

func set_duel_zoomed(zoomed: bool) -> void:
	if mode == CamMode.EXPLORE:
		return
	mode = CamMode.DUEL_ZOOMED if zoomed else CamMode.DUEL

func set_clash_zoom(active: bool) -> void:
	if mode == CamMode.EXPLORE:
		return
	mode = CamMode.CLASH_ZOOM if active else CamMode.DUEL

## Dramatic 2/3 HP & 1/3 HP mid-battle cutscene low-angle sweep around the enemy!
func enter_mid_battle_cutscene(enemy_pos: Vector3, enemy_height: float = 2.2) -> void:
	_cutscene_center = enemy_pos
	_cutscene_height = enemy_height
	_cutscene_clock = 0.0
	mode = CamMode.CUTSCENE

## Dramatic 0 HP Death Execution low-angle orbit!
func enter_execution_camera(enemy_pos: Vector3, enemy_height: float = 2.2) -> void:
	_cutscene_center = enemy_pos
	_cutscene_height = enemy_height
	_cutscene_clock = 0.0
	mode = CamMode.EXECUTION

func return_to_duel() -> void:
	mode = CamMode.DUEL

func return_to_explore() -> void:
	mode = CamMode.EXPLORE
	_duel_key.visible = false

func add_shake(amount: float) -> void:
	_shake_trauma = clampf(_shake_trauma + amount, 0.0, 1.0)

func _process(dt: float) -> void:
	if _follow_target == null:
		return

	_shake_trauma = maxf(0.0, _shake_trauma - dt * 2.5)
	_shake_phase += dt * 44.0
	var shake_mag: float = _shake_trauma * _shake_trauma * 0.24
	var shake_off := Vector3(
		sin(_shake_phase * 1.3) * shake_mag,
		cos(_shake_phase * 1.7) * shake_mag,
		0.0
	)

	var desired_pos: Vector3
	var desired_look: Vector3
	var desired_fov: float = 54.0
	var relocated := false

	match mode:
		CamMode.EXPLORE:
			var pivot := _follow_target.global_position + Vector3(0.0, 1.78, 0.0)
			# A portal changes rooms instantly. Neither the old camera position
			# nor the previous physics frame's spring length is valid there.
			relocated = pivot.distance_to(_spring_pivot.global_position) > _spring_arm.spring_length
			_spring_pivot.global_position = pivot
			_spring_pivot.rotation = Vector3(pitch, yaw, 0.0)
			var arm_len := _spring_arm.spring_length if relocated else maxf(0.25, _spring_arm.get_hit_length())
			desired_pos = _spring_arm.to_global(Vector3(0.30, 0.12, arm_len))
			desired_look = _follow_target.global_position + Vector3(0.0, 1.48, 0.0) + Vector3(-sin(yaw), 0.0, -cos(yaw)) * 1.5
			desired_fov = 56.0
		CamMode.DUEL_ZOOMED:
			desired_pos = _zoom_cam_pos
			desired_look = _zoom_look_at
			desired_fov = _duel_fov - 3.0
		CamMode.CLASH_ZOOM:
			desired_pos = _clash_cam_pos
			desired_look = _clash_look_at
			desired_fov = 42.0
		CamMode.CUTSCENE:
			_cutscene_clock += dt
			var ang := -0.45 + minf(_cutscene_clock * 0.65, 1.05)
			var dist := maxf(2.75, _cutscene_height * 1.2)
			var radial := (-_cutscene_fwd * cos(ang) + _cutscene_right * sin(ang)).normalized()
			desired_pos = _cutscene_center + radial * dist + Vector3(0.0, _cutscene_height * 0.42, 0.0)
			desired_look = _cutscene_center + Vector3(0.0, _cutscene_height * 0.64, 0.0)
			desired_fov = 40.0
		CamMode.EXECUTION:
			_cutscene_clock += dt
			var ang := 0.35 + _cutscene_clock * 0.95
			var radial := (-_cutscene_fwd * cos(ang) + _cutscene_right * sin(ang)).normalized()
			desired_pos = _cutscene_center + radial * 2.45 + Vector3(0.0, 1.15, 0.0)
			desired_look = _cutscene_center + Vector3(0.0, _cutscene_height * 0.52, 0.0)
			desired_fov = 42.0
		_:
			desired_pos = _duel_cam_pos
			desired_look = _duel_look_at
			desired_fov = _duel_fov

	var k: float = 1.0 if relocated else minf(1.0, dt * _blend_speed)
	var eye := camera.global_position.lerp(desired_pos + shake_off, k)
	if mode == CamMode.EXPLORE:
		# The spring tests its centre line, not the shoulder offset or the
		# interpolated eye. Clamp that final point on the near side of walls.
		_eye_ray.from = _spring_pivot.global_position
		_eye_ray.to = eye
		var wall := get_world_3d().direct_space_state.intersect_ray(_eye_ray)
		if not wall.is_empty():
			eye = wall.position + eye.direction_to(_eye_ray.from) * _spring_arm.margin
	camera.global_position = eye
	var target_xform: Transform3D = camera.global_transform.looking_at(desired_look, Vector3.UP)
	camera.global_transform.basis = camera.global_transform.basis.slerp(target_xform.basis, k)
	camera.fov = lerpf(camera.fov, desired_fov, k)
