class_name EBCameraDirector
extends Node3D

## Seamlessly blends between:
##  - Third-person SpringArm exploration follow behind knight
##  - Authentic Infinity Blade I over-the-shoulder 1v1 combat framing
##  - Dramatic tight Clash / Stab / Execution zooms + combat camera trauma shake

enum CamMode { EXPLORE, DUEL, CLASH_ZOOM, VICTORY_ORBIT }

var camera: Camera3D = null
var _spring_pivot: Node3D = null
var _spring_arm: SpringArm3D = null
var _follow_target: Node3D = null

var mode: int = CamMode.EXPLORE
var yaw: float = 0.0
var pitch: float = -0.24

var _duel_cam_pos: Vector3 = Vector3.ZERO
var _duel_look_at: Vector3 = Vector3.ZERO
var _clash_cam_pos: Vector3 = Vector3.ZERO
var _clash_look_at: Vector3 = Vector3.ZERO

var _shake_trauma: float = 0.0
var _shake_phase: float = 0.0
var _blend_speed: float = 7.5

func _ready() -> void:
	_spring_pivot = Node3D.new()
	add_child(_spring_pivot)

	_spring_arm = SpringArm3D.new()
	_spring_arm.spring_length = 4.5
	_spring_arm.collision_mask = 1
	_spring_arm.margin = 0.25
	_spring_pivot.add_child(_spring_arm)

	camera = Camera3D.new()
	camera.fov = 56.0
	camera.near = 0.1
	camera.far = 180.0
	camera.current = true
	add_child(camera)

	# Subtle moonlit hero/enemy rim fill light riding with the camera so dark PBR steel always gleams!
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.72, 0.84, 1.0)
	rim.light_energy = 1.65
	rim.omni_range = 14.0
	rim.shadow_enabled = false
	rim.position = Vector3(0.6, 0.8, -0.5)
	camera.add_child(rim)

func attach_player(player: Node3D) -> void:
	_follow_target = player
	yaw = 0.0
	pitch = -0.22
	_snap_explore()

func _snap_explore() -> void:
	if _follow_target == null:
		return
	_spring_pivot.global_position = _follow_target.global_position + Vector3(0.0, 1.85, 0.0)
	_spring_pivot.rotation = Vector3(pitch, yaw, 0.0)
	var target_pos: Vector3 = _spring_arm.to_global(Vector3(0.35, 0.15, _spring_arm.get_hit_length()))
	camera.global_position = target_pos
	camera.look_at(_follow_target.global_position + Vector3(0.0, 1.55, 0.0), Vector3.UP)

func apply_look_delta(delta: Vector2, invert_y: bool = false) -> void:
	if mode != CamMode.EXPLORE:
		return
	yaw -= delta.x * 0.0055
	var y_sign: float = 1.0 if invert_y else -1.0
	pitch = clampf(pitch + delta.y * 0.0045 * y_sign, -0.78, 0.36)

## Compute authentic IB1 over-the-shoulder duel framing:
## Camera sits over the player's RIGHT shoulder -> player silhouette frames lower-LEFT,
## towering enemy & full sword windup stay 100% unobstructed in center-RIGHT!
func enter_duel(player_pos: Vector3, enemy_pos: Vector3, enemy_height: float = 2.3) -> void:
	var to_enemy: Vector3 = (enemy_pos - player_pos)
	to_enemy.y = 0.0
	if to_enemy.length_squared() < 0.01:
		to_enemy = Vector3(0.0, 0.0, -1.0)
	var fwd: Vector3 = to_enemy.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()

	_duel_cam_pos = player_pos - fwd * 2.45 + right * 1.18 + Vector3(0.0, 2.02, 0.0)
	_duel_look_at = enemy_pos - right * 0.10 + Vector3(0.0, enemy_height * 0.58, 0.0)

	var mid: Vector3 = player_pos.lerp(enemy_pos, 0.5)
	_clash_cam_pos = mid + right * 2.05 - fwd * 0.55 + Vector3(0.0, 1.52, 0.0)
	_clash_look_at = mid + Vector3(0.0, 1.38, 0.0)

	mode = CamMode.DUEL

func set_clash_zoom(active: bool) -> void:
	if mode == CamMode.EXPLORE:
		return
	mode = CamMode.CLASH_ZOOM if active else CamMode.DUEL

func return_to_explore() -> void:
	mode = CamMode.EXPLORE

func add_shake(amount: float) -> void:
	_shake_trauma = clampf(_shake_trauma + amount, 0.0, 1.0)

func _process(dt: float) -> void:
	if _follow_target == null:
		return

	_shake_trauma = maxf(0.0, _shake_trauma - dt * 2.6)
	_shake_phase += dt * 42.0
	var shake_mag: float = _shake_trauma * _shake_trauma * 0.22
	var shake_off := Vector3(
		sin(_shake_phase * 1.3) * shake_mag,
		cos(_shake_phase * 1.7) * shake_mag,
		0.0
	)

	var desired_pos: Vector3
	var desired_look: Vector3
	var desired_fov: float = 56.0

	if mode == CamMode.EXPLORE:
		_spring_pivot.global_position = _follow_target.global_position + Vector3(0.0, 1.85, 0.0)
		_spring_pivot.rotation = Vector3(pitch, yaw, 0.0)
		var arm_len: float = maxf(1.2, _spring_arm.get_hit_length())
		desired_pos = _spring_arm.to_global(Vector3(0.32, 0.14, arm_len))
		desired_look = _follow_target.global_position + Vector3(0.0, 1.52, 0.0) + Vector3(-sin(yaw), 0.0, -cos(yaw)) * 1.5
		desired_fov = 58.0
	elif mode == CamMode.CLASH_ZOOM:
		desired_pos = _clash_cam_pos
		desired_look = _clash_look_at
		desired_fov = 44.0
	else:
		desired_pos = _duel_cam_pos
		desired_look = _duel_look_at
		desired_fov = 52.0

	var k: float = minf(1.0, dt * _blend_speed)
	camera.global_position = camera.global_position.lerp(desired_pos + shake_off, k)
	var target_xform: Transform3D = camera.global_transform.looking_at(desired_look, Vector3.UP)
	camera.global_transform.basis = camera.global_transform.basis.slerp(target_xform.basis, k)
	camera.fov = lerpf(camera.fov, desired_fov, k)
